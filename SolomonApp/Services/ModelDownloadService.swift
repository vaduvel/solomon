import Foundation
import Observation
import SwiftUI
import UIKit
import SolomonLLM

// MARK: - ModelDownloadService

@Observable @MainActor
public final class ModelDownloadService {

    public static let shared = ModelDownloadService()

    // MARK: - Observable state

    public private(set) var state: MLXLLMProvider.State = .notDownloaded
    public private(set) var config: MLXLLMProvider.Config = .gemmaE2B   // default: Llama 3.2 3B (sigur iPhone 13 Pro+)
    public private(set) var downloadedSizeBytes: Int64 = 0

    // MARK: - Internals

    private var provider: MLXLLMProvider?
    private let downloader = MLXModelDownloader()
    private var isDownloading: Bool = false

    // Metal GPU nu poate rula din background — tracked via UIApplication notifications
    private var isInBackground: Bool = false

    // UserDefaults key prefix — persistă starea descărcării între sesiuni
    private static func udKey(_ modelId: String) -> String {
        "solomon_llm_ready_\(modelId.replacingOccurrences(of: "/", with: "_"))"
    }

    private init() {
        Task { await loadInitialState() }
        setupAutoResume()
    }

    // Când userul deblochează telefonul după ce ecranul s-a blocat în timpul descărcării,
    // reluăm automat de unde a rămas (.part file intact → resume HTTP Range).
    private func setupAutoResume() {
        // Reluăm descărcarea când userul revine în app după lock screen
        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isInBackground = false
                guard !GeminiAPIConfig.isConfigured else { return }
                if case .loadFailed = self.state {
                    await self.startDownloadAndLoad()
                }
            }
        }

        // Metal GPU nu poate rula comenzi din background — setăm flag-ul
        // astfel că preloadModel() nu pornește dacă app-ul e deja în background.
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isInBackground = true
            }
        }

        // Când iOS avertizează de presiune pe memorie, descărcăm modelul din RAM.
        // App-ul supraviețuiește — userul vede starea "Nedescărcat" și poate relua.
        // Fără acest handler, iOS ucide procesul → crash.
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                // Descărcăm doar dacă nu suntem în mijlocul unei descărcări
                guard case .loaded = self.state else { return }
                await self.provider?.unloadModel()
                await self.syncState()
            }
        }
    }

    // MARK: - Public API

    public var isGemmaActive: Bool {
        // True dacă orice LLM real (Gemini sau MLX) e activ — controlează badge-ul
        // verde din UI și ramurile de prompt din ChatViewModel.
        if GeminiAPIConfig.isConfigured { return true }
        if case .loaded = state { return true }
        return false
    }

    /// Numele provider-ului activ (pentru UI indicator)
    public var activeProviderLabel: String {
        if GeminiAPIConfig.isConfigured { return "GEMINI" }
        if case .loaded = state { return config.displayName.uppercased() }
        return "TEMPLATE"
    }

    public func setProvider(_ p: MLXLLMProvider) {
        self.provider = p
        Task { await syncState() }
    }

    /// True dacă fișierele modelului sunt pe disc (descărcat anterior) dar nu sunt încă
    /// încărcate în RAM — situație tipică la prima interacțiune după pornirea app-ului.
    public var isReadyOnDisk: Bool {
        UserDefaults.standard.bool(forKey: Self.udKey(config.modelId))
    }

    /// Re-încarcă modelul din disc în RAM dacă fișierele există.
    /// Apelat din ChatViewModel când detectăm .notDownloaded + isReadyOnDisk
    /// (situație tipică după memory warning care a descărcat modelul din RAM).
    func reloadModelIfNeeded() async {
        guard case .notDownloaded = state else { return }   // deja loaded sau în progres
        guard isReadyOnDisk else { return }                  // fișierele nu există
        guard !isInBackground else { return }                // Metal nu merge din background
        guard let provider else { return }
        do {
            try await provider.preloadModel()
            UserDefaults.standard.set(true, forKey: Self.udKey(config.modelId))
        } catch {
            UserDefaults.standard.removeObject(forKey: Self.udKey(config.modelId))
        }
        await syncState()
    }

    /// Returnează LLMProvider gata de inferență.
    /// Ordine de preferință:
    ///   1. Gemini API (cloud) — dacă e configurat → primary
    ///   2. MLX local — dacă Gemini lipsește (fallback pentru offline / fără cheie)
    /// Toate variantele sunt wrap-uite în SmartLLMProvider cu Template ca ultim fallback.
    public func makeLLMProvider() -> any LLMProvider {
        // Primary: Gemini API (stabil pe iOS 26, română nativă)
        if let key = GeminiAPIConfig.apiKey {
            let gemini = GeminiLLMProvider(apiKey: key, model: GeminiAPIConfig.model)
            return SmartLLMProvider(primary: gemini, fallback: TemplateLLMProvider(), timeout: 30)
        }
        // Fallback: MLX local (instabil pe iOS 26, dar disponibil offline)
        if let p = provider {
            return SmartLLMProvider(primary: p, fallback: TemplateLLMProvider())
        }
        let p = MLXLLMProvider(config: config)
        self.provider = p
        return SmartLLMProvider(primary: p, fallback: TemplateLLMProvider())
    }

    public func setConfig(_ newConfig: MLXLLMProvider.Config) {
        self.config = newConfig
        let wasReady = UserDefaults.standard.bool(forKey: Self.udKey(newConfig.modelId))
        self.state = wasReady ? .loaded : .notDownloaded
        Task {
            self.downloadedSizeBytes = await downloader.sizeOnDisk(modelId: newConfig.modelId)
        }
    }

    /// Download + load. Marchează în UserDefaults după succes.
    public func startDownloadAndLoad() async {
        guard !isDownloading else { return }
        isDownloading = true
        defer { isDownloading = false }

        if provider == nil { await createProvider() }
        guard let provider else { return }

        // Pornim un task de polling care actualizează state-ul la fiecare 300ms
        // în timp ce descărcarea rulează în background.
        // Fără asta, state rămâne .notDownloaded toată descărcarea → UI blocat.
        let pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.syncState()
                try? await Task.sleep(for: .milliseconds(300))
            }
        }

        do {
            try await provider.preloadModel()
            UserDefaults.standard.set(true, forKey: Self.udKey(config.modelId))
        } catch {
            // eroarea e reflectată în syncState de mai jos
        }

        pollingTask.cancel()
        await syncState()
    }

    public func deleteCurrentModel() async {
        // Șterge și modelul curent ȘI orice fișiere orfane din sesiuni anterioare
        await deleteAllModelFiles()
        UserDefaults.standard.removeObject(forKey: Self.udKey(config.modelId))
        await provider?.unloadModel()
        await syncState()
    }

    private func deleteAllModelFiles() async {
        // Curăță întregul folder SolomonModels — util când s-a schimbat modelul
        // și rămân fișiere vechi (ex: gemma-4-e2b descărcat dar incompatibil)
        guard let appSupport = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: false)
        else { return }
        let solomonModels = appSupport.appendingPathComponent("SolomonModels")
        try? FileManager.default.removeItem(at: solomonModels)
        // Resetăm toate flag-urile UserDefaults pentru modele cunoscute
        for cfg in [MLXLLMProvider.Config.gemma4E2B, .gemmaE2B, .gemmaE4B, .gemma3_4b] {
            UserDefaults.standard.removeObject(forKey: Self.udKey(cfg.modelId))
        }
    }

    // MARK: - Sync

    private func createProvider() async {
        let p = MLXLLMProvider(config: config)
        self.provider = p
        await syncState()
    }

    private func loadInitialState() async {
        await createProvider()
        guard let provider else { return }
        downloadedSizeBytes = await downloader.sizeOnDisk(modelId: config.modelId)

        // Încercăm să încărcăm dacă:
        // (a) flag-ul UserDefaults e setat (flow normal), SAU
        // (b) fișierele există pe disc dar flag-ul lipsește (ex: app rebuild în timp ce
        //     modelul se încărca în memorie → Phase 2 nu a apucat să seteze flag-ul)
        let wasReady = UserDefaults.standard.bool(forKey: Self.udKey(config.modelId))
        let filesOnDisk = await downloader.isModelDownloaded(modelId: config.modelId)

        // Dacă Gemini este configurat, nu încărcăm automat MLX în RAM.
        // Modelul local rămâne disponibil pentru descărcare/folosire explicită,
        // dar nu mai consumă memorie și Metal la pornirea aplicației.
        guard !GeminiAPIConfig.isConfigured else {
            await syncState()
            return
        }

        if wasReady || filesOnDisk {
            // Nu pornim Metal GPU dacă app-ul e deja în background — crash garantat
            guard !isInBackground else { return }
            do {
                try await provider.preloadModel()
                UserDefaults.standard.set(true, forKey: Self.udKey(config.modelId))
            } catch {
                // Fișierele au fost șterse sau corupte — resetăm flag-ul
                UserDefaults.standard.removeObject(forKey: Self.udKey(config.modelId))
            }
        }
        await syncState()
    }

    /// Refresh public — apelat din ChatViewModel înainte de inferență pentru state proaspăt.
    func refreshState() async {
        await syncState()
    }

    private func syncState() async {
        guard let provider else { return }
        state = await provider.currentState()
        downloadedSizeBytes = await downloader.sizeOnDisk(modelId: config.modelId)
    }

    // MARK: - Display helpers

    public var stateLabel: String {
        switch state {
        case .notDownloaded:    return "Nedescărcat"
        case .downloading(let p): return "Descărcare \(Int(p * 100))%"
        case .loaded:           return "Activ"
        case .loadFailed(let r): return "Eroare: \(r)"
        }
    }

    public var stateProgress: Double {
        if case .downloading(let p) = state { return p }
        if case .loaded = state { return 1.0 }
        return 0
    }

    public var sizeOnDiskFormatted: String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useGB, .useMB]
        f.countStyle = .binary
        return f.string(fromByteCount: downloadedSizeBytes)
    }

    public var configSizeFormatted: String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useGB, .useMB]
        f.countStyle = .binary
        return f.string(fromByteCount: config.approximateSizeBytes)
    }
}
