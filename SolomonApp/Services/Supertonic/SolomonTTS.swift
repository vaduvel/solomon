import Foundation
import AVFoundation
import OnnxRuntimeBindings
import os

// MARK: - SolomonTTS
//
// Wrapper async deasupra Supertonic 3 (ONNX) pentru a vorbi în română on-device.
// Privacy: tot procesarea e locală — niciun text nu părăsește iPhone-ul.
// Inferență tipică pe A15+: ~0.1-0.3x RTF (audio de 10s în 1-3s).
//
// Notă: clasa NU e @MainActor — ORTEnv și TextToSpeech nu sunt Sendable, deci
// totul rulează pe un serial DispatchQueue intern; async API e construit prin
// withCheckedThrowingContinuation.

public final class SolomonTTS: @unchecked Sendable {

    public static let shared = SolomonTTS()

    public enum Voice: String, Sendable {
        case male    // M1 — voce caldă, sub 40 ani — default "Solomon"
        case female  // F1 — alternativă feminină
    }

    // MARK: - State (accesat doar pe ttsQueue)

    private var env: ORTEnv?
    private var textToSpeech: TextToSpeech?
    private var sampleRate: Int = 24000
    private var isPreloadedFlag: Bool = false

    private let ttsQueue = DispatchQueue(label: "ro.solomon.tts.queue", qos: .userInitiated)
    private static let logger = Logger(subsystem: "ro.solomon.tts", category: "SolomonTTS")

    private init() {}

    public var ready: Bool {
        ttsQueue.sync { isPreloadedFlag }
    }

    // MARK: - Preload

    /// Încarcă modelele ONNX în RAM (apelat de obicei la prima utilizare).
    /// Cost: ~1-2s pe A15+. Idempotent (no-op după prima reușită).
    public func preload() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            ttsQueue.async {
                if self.isPreloadedFlag {
                    continuation.resume()
                    return
                }
                let start = Date()
                do {
                    let onnxDir = try Self.locateOnnxDirInBundle()
                    let env = try ORTEnv(loggingLevel: .warning)
                    let tts = try loadTextToSpeech(onnxDir, false, env)
                    self.env = env
                    self.textToSpeech = tts
                    self.sampleRate = tts.sampleRate
                    self.isPreloadedFlag = true
                    Self.logger.info("Supertonic preloaded in \(Date().timeIntervalSince(start), privacy: .public)s")
                    continuation.resume()
                } catch {
                    Self.logger.warning("Supertonic preload failed: \(error.localizedDescription, privacy: .public)")
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Synthesize

    /// Generează audio pentru un text în română. Returnează URL-ul fișierului WAV temporar.
    /// `nfe` controlează calitatea: 8 = fast (default), 16 = mai bun, 32 = best.
    public func speak(
        _ text: String,
        voice: Voice = .male,
        nfe: Int = 8
    ) async throws -> URL {
        if !ready { try await preload() }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            ttsQueue.async {
                do {
                    guard let tts = self.textToSpeech else {
                        throw NSError(domain: "SolomonTTS", code: -1,
                                      userInfo: [NSLocalizedDescriptionKey: "TTS not preloaded"])
                    }
                    let sr = self.sampleRate
                    let styleURL = try Self.locateVoiceStyleURL(voice: voice)
                    let style = try loadVoiceStyle([styleURL.path], verbose: false)
                    let cleanText = Self.preprocessRomanian(text)
                    let (wav, duration) = try tts.call(cleanText, "ro", style, nfe)
                    let audioSeconds = Double(duration)
                    let wavLen = min(Int(Double(sr) * audioSeconds), wav.count)
                    let trimmed = Array(wav[0..<wavLen])

                    let tmpURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent("solomon_tts_\(UUID().uuidString).wav")
                    try writeWavFile(tmpURL.path, trimmed, sr)
                    continuation.resume(returning: tmpURL)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Romanian text preprocessing
    //
    // Curățăm output-ul Solomon înainte să-l trimitem la TTS:
    //  - Eliminăm tag-uri <TOOL> remaining (defensive)
    //  - Înlocuim simbole care nu sună bine (RON → "lei", → → "către", etc.)
    //  - Lăsăm emotion tags Supertonic intacte (<laugh>, <sigh>, <breath>)

    static func preprocessRomanian(_ raw: String) -> String {
        var text = raw

        // Elimină <TOOL>...</TOOL> (defensive)
        while let start = text.range(of: "<TOOL>"),
              let end = text.range(of: "</TOOL>") {
            let fullRange = start.lowerBound..<end.upperBound
            text.removeSubrange(fullRange)
        }

        // Înlocuiri pentru pronunție mai naturală în română
        let replacements: [(String, String)] = [
            (" RON", " lei"),
            ("RON.", "lei."),
            ("RON,", "lei,"),
            ("RON ", "lei "),
            (" → ", " către "),
            (" -> ", " către "),
            ("≈ ", "aproximativ "),
            ("%", " la sută"),
            ("/zi", " pe zi"),
            ("/lună", " pe lună"),
            ("/an", " pe an"),
        ]
        for (from, to) in replacements {
            text = text.replacingOccurrences(of: from, with: to)
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Resource location

    static func locateOnnxDirInBundle() throws -> String {
        let bundle = Bundle.main
        let fm = FileManager.default

        let required = [
            "tts.json",
            "duration_predictor.onnx",
            "text_encoder.onnx",
            "vector_estimator.onnx",
            "vocoder.onnx"
        ]
        func dirHasRequiredFiles(_ dir: URL) -> Bool {
            required.allSatisfy { fm.fileExists(atPath: dir.appendingPathComponent($0).path) }
        }

        var candidates: [URL] = []
        if let dir = bundle.resourceURL?.appendingPathComponent("Supertonic/onnx", isDirectory: true) { candidates.append(dir) }
        if let dir = bundle.resourceURL?.appendingPathComponent("onnx", isDirectory: true) { candidates.append(dir) }
        if let url = bundle.url(forResource: "tts", withExtension: "json", subdirectory: "Supertonic/onnx") { candidates.append(url.deletingLastPathComponent()) }
        if let url = bundle.url(forResource: "tts", withExtension: "json", subdirectory: "onnx") { candidates.append(url.deletingLastPathComponent()) }
        if let url = bundle.url(forResource: "tts", withExtension: "json", subdirectory: nil) { candidates.append(url.deletingLastPathComponent()) }

        for dir in candidates where dirHasRequiredFiles(dir) {
            return dir.path
        }

        throw NSError(domain: "SolomonTTS", code: -100, userInfo: [
            NSLocalizedDescriptionKey: "Nu am găsit folderul onnx în bundle. Verifică că Supertonic/onnx e adăugat în Copy Bundle Resources."
        ])
    }

    static func locateVoiceStyleURL(voice: Voice) throws -> URL {
        let fileName = (voice == .male) ? "M1" : "F1"
        let bundle = Bundle.main
        let candidates: [URL?] = [
            bundle.url(forResource: fileName, withExtension: "json", subdirectory: "Supertonic/voice_styles"),
            bundle.url(forResource: fileName, withExtension: "json", subdirectory: "voice_styles"),
            bundle.url(forResource: fileName, withExtension: "json", subdirectory: nil),
        ]
        for url in candidates {
            if let url { return url }
        }
        throw NSError(domain: "SolomonTTS", code: -102, userInfo: [
            NSLocalizedDescriptionKey: "Nu am găsit \(fileName).json. Verifică că Supertonic/voice_styles e în Copy Bundle Resources."
        ])
    }
}

// MARK: - SolomonAudioPlayer
//
// Player AVAudioPlayer simplu cu callback la finish.
// O singură instanță (singleton) — oprește audio anterior când userul apasă alt mesaj.

@MainActor
public final class SolomonAudioPlayer: NSObject, AVAudioPlayerDelegate {

    public static let shared = SolomonAudioPlayer()

    public private(set) var isPlaying: Bool = false
    public private(set) var currentMessageID: UUID?

    private var player: AVAudioPlayer?
    private var onFinish: (() -> Void)?

    private override init() { super.init() }

    public func play(url: URL, messageID: UUID? = nil, onFinish: (() -> Void)? = nil) {
        stop()
        self.onFinish = onFinish
        self.currentMessageID = messageID
        do {
            // Setăm sesiunea audio pentru playback (chiar dacă silent mode)
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [])
            try AVAudioSession.sharedInstance().setActive(true)

            let data = try Data(contentsOf: url)
            let p = try AVAudioPlayer(data: data)
            p.delegate = self
            p.prepareToPlay()
            p.play()
            self.player = p
            self.isPlaying = true
        } catch {
            isPlaying = false
            currentMessageID = nil
        }
    }

    public func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        currentMessageID = nil
        onFinish = nil
    }

    public nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.currentMessageID = nil
            self.onFinish?()
            self.onFinish = nil
        }
    }
}
