import Foundation
import Speech
import AVFoundation
import Observation

// MARK: - VoiceInputService
//
// Transcrie vocea utilizatorului local, fără cloud, folosind SFSpeechRecognizer.
// Suportă română (ro-RO) cu fallback la engleză (en-US) dacă locale-ul nu e disponibil.
//
// Permisiuni necesare în Info.plist:
//   NSMicrophoneUsageDescription
//   NSSpeechRecognitionUsageDescription

@Observable @MainActor
final class VoiceInputService {

    // MARK: - Observable state

    var isRecording: Bool = false
    var transcription: String = ""
    var permissionDenied: Bool = false
    var errorMessage: String?

    // MARK: - Internals

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private var isStarting: Bool = false
    private var interruptionObserver: NSObjectProtocol?
    private var hasPendingInterruption: Bool = false

    // MARK: - Permissions

    /// Solicită permisiunile necesare. Returnează true dacă ambele sunt acordate.
    func requestPermissionsIfNeeded() async -> Bool {
        permissionDenied = false

        // Speech recognition
        let speechStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            permissionDenied = true
            return false
        }

        // Microfon
        let micGranted: Bool = if #available(iOS 17.0, *) {
            await AVAudioApplication.requestRecordPermission()
        } else {
            await withCheckedContinuation { cont in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    cont.resume(returning: granted)
                }
            }
        }

        if !micGranted {
            permissionDenied = true
        }
        return micGranted
    }

    // MARK: - Start / Stop

    /// Pornește înregistrarea și transcrierea în timp real.
    /// - Returns: false dacă permisiunile lipsesc sau audio engine nu pornește
    @discardableResult
    func startRecording() async -> Bool {
        guard !isRecording else { return true }
        guard !isStarting else { return true }

        isStarting = true
        errorMessage = nil
        permissionDenied = false
        hasPendingInterruption = false
        cleanupAudioSession()
        defer {
            if !isRecording { isStarting = false }
        }

        // Permisiuni
        let granted = await requestPermissionsIfNeeded()
        guard granted else {
            errorMessage = "Permite microfonul și recunoașterea vocală pentru Solomon în Settings."
            cleanupAudioSession()
            isStarting = false
            return false
        }

        // Alege locale — preferăm română, fallback engleză
        let roLocale = Locale(identifier: "ro-RO")
        let enLocale = Locale(identifier: "en-US")
        if let roRec = SFSpeechRecognizer(locale: roLocale), roRec.isAvailable {
            speechRecognizer = roRec
        } else {
            speechRecognizer = SFSpeechRecognizer(locale: enLocale)
        }
        guard
            let activeRecognizer = speechRecognizer,
            activeRecognizer.isAvailable
        else {
            errorMessage = "Recunoașterea vocală nu este disponibilă pe acest device."
            cleanupAudioSession()
            isStarting = false
            return false
        }
        activeRecognizer.defaultTaskHint = .dictation

        // Audio session
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playAndRecord,
                mode: .spokenAudio,
                options: [.duckOthers, .defaultToSpeaker, .allowBluetooth]
            )
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            errorMessage = "Nu pot porni microfonul acum."
            cleanupAudioSession()
            isStarting = false
            return false
        }

        guard session.isInputAvailable else {
            errorMessage = "Nu găsesc un microfon disponibil."
            cleanupAudioSession()
            isStarting = false
            return false
        }

        // Recognition request (on-device preferred)
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest else {
            isStarting = false
            return false
        }
        recognitionRequest.shouldReportPartialResults = true
        recognitionRequest.requiresOnDeviceRecognition = false

        // Start task
        transcription = ""
        recognitionTask = activeRecognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self else { return }

            if let result {
                Task { @MainActor in
                    self.transcription = result.bestTranscription.formattedString
                }
            }

            if let error {
                Task { @MainActor in
                    // Cancellarea interogării la stop generează erori non-fatașe; evităm mesajul de panică.
                    let nsError = error as NSError
                    let silentCodes: Set<Int> = [203, 216, 1101]
                    if nsError.domain == "kAFAssistantErrorDomain" || silentCodes.contains(nsError.code) {
                        return
                    }
                    self.errorMessage = error.localizedDescription
                    self.stopRecording()
                }
            }

            if result?.isFinal == true {
                Task { @MainActor in
                    self.stopRecording()
                }
            }
        }

        // Installăm observer pentru întreruperi, altfel appul pare „blocat” după apelul Siri.
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            guard let info = note.userInfo,
                  let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            if type == .began {
                self.hasPendingInterruption = true
                Task { @MainActor in
                    self.errorMessage = "Înregistrarea a fost întreruptă."
                    self.stopRecording()
                }
            } else if type == .ended {
                let shouldResume = (info[AVAudioSessionInterruptionOptionKey] as? UInt)
                    .map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
                if shouldResume && self.hasPendingInterruption {
                    self.hasPendingInterruption = false
                    Task { @MainActor in
                        self.errorMessage = nil
                        await self.startRecording()
                    }
                }
            }
        }

        // Audio engine tap — folosim formatul real al input-ului.
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
            errorMessage = "Microfonul nu a oferit un format audio valid."
            cleanupAudioSession()
            isStarting = false
            return false
        }
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        do {
            audioEngine.prepare()
            try audioEngine.start()
        } catch {
            errorMessage = "Nu pot porni înregistrarea vocală acum."
            cleanupAudioSession()
            isStarting = false
            return false
        }

        isRecording = true
        isStarting = false
        return true
    }

    /// Oprește înregistrarea și returnează textul transcris final.
    @discardableResult
    func stopRecording() -> String {
        guard isRecording || recognitionTask != nil || recognitionRequest != nil else {
            return transcription
        }

        let finalText = transcription
        cleanupAudioSession()
        isRecording = false
        isStarting = false
        return finalText
    }

    // MARK: - Toggle

    /// Pornește dacă oprit, oprește dacă pornit. Returnează textul transcris când se oprește.
    func toggle() async -> String? {
        if isRecording {
            return stopRecording()
        } else {
            await startRecording()
            return nil
        }
    }

    private func cleanupAudioSession() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        speechRecognizer = nil
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            interruptionObserver = nil
        }
        hasPendingInterruption = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
