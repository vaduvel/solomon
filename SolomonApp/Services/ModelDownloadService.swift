import Foundation
import SolomonLLM

@MainActor
public final class ModelDownloadService {
    public static let shared = ModelDownloadService()

    private init() {}

    public var activeProviderLabel: String { "Gemini Hydrogen" }

    public func makeLLMProvider() -> any LLMProvider {
        GeminiLLMProvider()
    }
}
