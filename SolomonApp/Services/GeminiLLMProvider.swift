import Foundation
import SolomonLLM
import os

// MARK: - GeminiLLMProvider
//
// Provider cloud care folosește Google Gemini API pentru chat.
// Avantaje față de MLX local (broken pe iOS 26):
//   - Zero crash-uri (cloud inference)
//   - Română nativă excelentă
//   - Latență ~1-2s
//   - Free tier generos (1500 req/zi)
//
// Endpoint: https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent

public final class GeminiLLMProvider: LLMProvider, @unchecked Sendable {

    private let apiKey: String
    private let model: String
    private let session: URLSession
    private static let logger = Logger(subsystem: "ro.solomon.llm", category: "GeminiLLMProvider")

    public init(
        apiKey: String,
        model: String = GeminiAPIConfig.model
    ) {
        self.apiKey = apiKey
        self.model = model

        // Timeout 30s — suficient pentru Gemini Flash care răspunde în 1-3s.
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: cfg)
    }

    // MARK: - LLMProvider conformance

    public func generate(
        systemPrompt: String,
        userContext: String,
        maxWords: Int
    ) async throws -> String {
        try await generate(systemPrompt: systemPrompt, userContext: userContext, maxWords: maxWords, imageData: nil)
    }

    public func generate(
        systemPrompt: String,
        userContext: String,
        maxWords: Int,
        imageData: Data?
    ) async throws -> String {
        // Încercăm cu cheia activă; la 429 rotăm și reîncercăm o singură dată.
        var lastError: Error?
        for attempt in 0..<GeminiAPIConfig.keyPool.count {
            let currentKey = GeminiAPIConfig.apiKey ?? apiKey
            do {
                return try await generateWithKey(
                    currentKey,
                    systemPrompt: systemPrompt,
                    userContext: userContext,
                    maxWords: maxWords,
                    imageData: imageData
                )
            } catch LLMError.generationFailed(let reason) where reason.contains("429") {
                Self.logger.warning("Gemini 429 pe cheia \(attempt, privacy: .public) — rotez la următoarea")
                if !GeminiAPIConfig.rotateToNextKey() { throw LLMError.generationFailed(reason: reason) }
                lastError = LLMError.generationFailed(reason: reason)
            } catch {
                throw error
            }
        }
        throw lastError ?? LLMError.generationFailed(reason: "Toate cheile Gemini epuizate")
    }

    private func generateWithKey(
        _ key: String,
        systemPrompt: String,
        userContext: String,
        maxWords: Int,
        imageData: Data?
    ) async throws -> String {
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(key)")!

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        // Construim payload conform schema Gemini v1beta:
        //   { contents: [{ role, parts: [{ text }] }], systemInstruction, generationConfig }
        var userParts: [[String: Any]] = [["text": userContext]]
        if let imageData {
            let base64 = imageData.base64EncodedString()
            userParts.append([
                "inlineData": [
                    "mimeType": "image/jpeg",
                    "data": base64
                ]
            ])
        }

        let body: [String: Any] = [
            "systemInstruction": [
                "parts": [["text": systemPrompt]]
            ],
            "contents": [
                ["role": "user", "parts": userParts]
            ],
            // Dezactivăm thinking-ul implicit (important la Gemini Flash).
            // Cu thinking activ, al doilea mesaj (context mai mare) dura 30-60s →
            // depășea timeout-ul SmartLLMProvider → cădea pe Template.
            // Cu thinkingBudget:0 răspunsul vine în ~1s indiferent de lungimea contextului.
            "generationConfig": [
                "maxOutputTokens": maxWords * 3,
                "temperature": 0.4,
                "topP": 0.9,
                "thinkingConfig": ["thinkingBudget": 0] as [String: Any]
            ] as [String: Any]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let http = response as? HTTPURLResponse else {
            throw LLMError.generationFailed(reason: "Gemini: răspuns invalid")
        }

        guard http.statusCode == 200 else {
            let errBody = String(data: data, encoding: .utf8) ?? "<no body>"
            Self.logger.warning("Gemini HTTP \(http.statusCode, privacy: .public): \(errBody, privacy: .public)")
            throw LLMError.generationFailed(reason: "Gemini HTTP \(http.statusCode)")
        }

        // Parse response: candidates[0].content.parts[0].text
        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let candidates = json["candidates"] as? [[String: Any]],
            let first = candidates.first,
            let content = first["content"] as? [String: Any],
            let parts = content["parts"] as? [[String: Any]]
        else {
            throw LLMError.generationFailed(reason: "Gemini: format răspuns invalid")
        }

        // Concatenăm toate părțile cu text (Gemini poate returna mai multe chunks)
        let text = parts.compactMap { $0["text"] as? String }.joined()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw LLMError.emptyResponse }
        return trimmed
    }
}
