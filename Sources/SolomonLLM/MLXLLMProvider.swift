import Foundation
import SolomonCore

#if canImport(MLXLLM) && canImport(MLXLMCommon)
import MLX
import MLXLLM
import MLXLMCommon
import MLXHuggingFace
import CoreImage        // CIImage(data:) pentru input imagine în generate()
@preconcurrency import HuggingFace
@preconcurrency import Tokenizers
// MLXVLM înregistrează VLMModelFactory → necesar pentru Gemma 4 multimodal
// Importat condiționat: dacă nu e disponibil (build config vechi), text-only funcționează
#if canImport(MLXVLM)
import MLXVLM
#endif
#endif

// MARK: - MLXLLMProvider
//
// Provider on-device pentru Gemma 4 E2B (text + vision) folosind MLX Swift.
// Apple-native, optimizat Metal/Apple Silicon.
//
// Model principal:
//   - "unsloth/gemma-4-E2B-it-UD-MLX-4bit"  ~3GB · iPhone 13 Pro+ · PLE layers bf16 (fix quantization)
//
// Alternative (text-only):
//   - "mlx-community/Llama-3.2-3B-Instruct-4bit"   ~1.8GB · calitate excelentă română
//   - "mlx-community/Phi-3.5-mini-instruct-4bit"    ~2.1GB · Microsoft, bun pentru instrucțiuni

public actor MLXLLMProvider: LLMProvider {

    // MARK: - Config

    public struct Config: Sendable {
        public let modelId: String
        public let displayName: String
        public let approximateSizeBytes: Int64
        public let maxTokens: Int
        public let temperature: Float
        public let topP: Float

        /// Gemma 4 E2B — model multimodal principal (text + vision).
        /// ~3 GB, PLE layers bf16 (Unsloth fix), suportat nativ MLX 3.31.3.
        /// Recomandat iPhone 13 Pro+ (6GB RAM).
        public static let gemma4E2B = Config(
            modelId: "unsloth/gemma-4-E2B-it-UD-MLX-4bit",
            displayName: "Gemma 4 E2B",
            approximateSizeBytes: 3_000_000_000,
            maxTokens: 220,
            temperature: 0.4,
            topP: 0.9
        )

        /// Llama 3.2 3B — model text-only, calitate excelentă în română, 1.81 GB.
        /// maxTokens redus la 150 pentru a limita KV cache și presiunea pe RAM (iPhone 13 Pro).
        public static let gemmaE2B = Config(
            modelId: "mlx-community/Llama-3.2-3B-Instruct-4bit",
            displayName: "Llama 3.2 3B",
            approximateSizeBytes: 1_810_000_000,
            maxTokens: 150,
            temperature: 0.4,
            topP: 0.9
        )

        /// Phi-3.5 Mini — model alternativ Microsoft, 2.15 GB.
        public static let gemmaE4B = Config(
            modelId: "mlx-community/Phi-3.5-mini-instruct-4bit",
            displayName: "Phi-3.5 Mini",
            approximateSizeBytes: 2_150_000_000,
            maxTokens: 240,
            temperature: 0.4,
            topP: 0.9
        )

        /// Gemma 2 2B — fallback mic și stabil. ~1.5 GB, testat pe iPhone 13 Pro.
        public static let gemma3_4b = Config(
            modelId: "mlx-community/gemma-2-2b-it-4bit",
            displayName: "Gemma 2 2B",
            approximateSizeBytes: 1_500_000_000,
            maxTokens: 200,
            temperature: 0.4,
            topP: 0.9
        )

        public init(
            modelId: String,
            displayName: String,
            approximateSizeBytes: Int64,
            maxTokens: Int = 200,
            temperature: Float = 0.4,
            topP: Float = 0.9
        ) {
            self.modelId = modelId
            self.displayName = displayName
            self.approximateSizeBytes = approximateSizeBytes
            self.maxTokens = maxTokens
            self.temperature = temperature
            self.topP = topP
        }
    }

    // MARK: - State

    public enum State: Sendable, Equatable {
        case notDownloaded
        case downloading(progress: Double)
        case loaded
        case loadFailed(reason: String)
    }

    private let config: Config
    private var state: State = .notDownloaded

    #if canImport(MLXLLM) && canImport(MLXLMCommon)
    private var modelContainer: ModelContainer?
    #endif

    // MARK: - Init

    public init(config: Config = .gemma4E2B) {
        self.config = config
    }

    // MARK: - Public state queries

    public func currentState() async -> State { state }
    public func currentConfig() async -> Config { config }
    public func isModelLoaded() async -> Bool { if case .loaded = state { return true } else { return false } }

    // MARK: - Preload

    public func preloadModel() async throws {
        if case .loaded = state { return }

        #if canImport(MLXLLM) && canImport(MLXLMCommon)
        do {
            state = .downloading(progress: 0.0)

            // Faza 1 — Descărcare cu progres real la nivel de octeți
            let downloader = MLXModelDownloader()
            let localDir = try await downloader.modelDirectory(for: config.modelId)
            try await downloader.ensureModelDownloaded(
                modelId: config.modelId,
                progress: { progress in
                    Task { [weak self] in
                        await self?.updateProgress(progress)
                    }
                }
            )

            // Faza 2 — Încarcă modelul din directorul local (zero network)
            // loadModelContainer auto-rutează via ModelFactoryRegistry:
            //   model_type "gemma4" → VLMModelFactory (MLXVLM)
            //   model_type "llama" / "phi3" / "gemma" → LLMModelFactory (MLXLLM)
            state = .downloading(progress: 0.99)
            let container = try await loadModelContainer(
                from: localDir,
                using: #huggingFaceTokenizerLoader()
            )
            modelContainer = container
            state = .loaded
        } catch {
            state = .loadFailed(reason: error.localizedDescription)
            throw error
        }
        #else
        state = .loadFailed(reason: "MLX runtime nu e disponibil pe această platformă")
        throw LLMError.modelNotLoaded
        #endif
    }

    private func updateProgress(_ progress: Double) {
        if case .loaded = state { return }
        state = .downloading(progress: progress)
    }

    public func unloadModel() async {
        #if canImport(MLXLLM) && canImport(MLXLMCommon)
        modelContainer = nil
        #endif
        state = .notDownloaded
    }

    // MARK: - LLMProvider — generate (text only)

    public func generate(
        systemPrompt: String,
        userContext: String,
        maxWords: Int
    ) async throws -> String {
        try await generate(systemPrompt: systemPrompt, userContext: userContext, maxWords: maxWords, imageData: nil)
    }

    // MARK: - Multimodal generate (text + optional image)

    public func generate(
        systemPrompt: String,
        userContext: String,
        maxWords: Int,
        imageData: Data?
    ) async throws -> String {
        #if canImport(MLXLLM) && canImport(MLXLMCommon)
        guard let container = modelContainer else {
            throw LLMError.modelNotLoaded
        }

        let chatPrompt = """
        \(systemPrompt)

        \(userContext)

        Solomon:
        """

        let parameters = GenerateParameters(
            temperature: config.temperature,
            topP: config.topP
        )

        // Încearcă de două ori — primul inference poate produce output gol
        // din cauza Metal shader warm-up sau EOS sampling imediat.
        // Al doilea attempt prinde modelul deja cald și reușește consistent.
        var lastError: Error = LLMError.emptyResponse
        for attempt in 0..<2 {
            do {
                let result = try await container.perform { context in
                    // Construim UserInput — cu sau fără imagine
                    let userInput: UserInput
                    #if canImport(MLXVLM)
                    // MLXVLM disponibil: Gemma 4 VLM poate procesa imaginea direct
                    if let imageData, let ciImage = CIImage(data: imageData) {
                        userInput = UserInput(prompt: .text(chatPrompt), images: [.ciImage(ciImage)])
                    } else {
                        userInput = UserInput(prompt: .text(chatPrompt))
                    }
                    #else
                    // Text-only fallback (MLXVLM indisponibil)
                    userInput = UserInput(prompt: .text(chatPrompt))
                    #endif

                    let lmInput = try await context.processor.prepare(input: userInput)

                    var output = ""
                    let stream = try MLXLMCommon.generate(
                        input: lmInput,
                        parameters: parameters,
                        context: context
                    )
                    for await item in stream {
                        switch item {
                        case .chunk(let text):
                            output += text
                            let wordCount = output.split { $0.isWhitespace }.count
                            if wordCount > maxWords + 30 {
                                return output
                            }
                        case .info, .toolCall:
                            continue
                        @unknown default:
                            continue
                        }
                    }
                    return output
                }

                let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
                // Output gol — retry dacă mai avem attempts
                lastError = LLMError.emptyResponse
            } catch {
                lastError = error
                if attempt == 0 {
                    // Retry o singură dată pe eroare tranzitorie
                    continue
                }
            }
        }
        throw lastError
        #else
        throw LLMError.modelNotLoaded
        #endif
    }
}
