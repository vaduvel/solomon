import Foundation
import os

// MARK: - EnableBankingClient
//
// REST client async pentru Enable Banking API.
// Endpoints implementate:
//   - GET /aspsps              (list bănci suportate, filter pe țară)
//   - POST /auth               (start authorization session, returnează URL pentru WebView)
//   - POST /sessions           (schimbă code de redirect cu session_id + accounts)
//   - GET /sessions/{id}/accounts/{accountId}/transactions
//   - GET /sessions/{id}/accounts/{accountId}/balances
//   - DELETE /sessions/{id}    (revocă consent)
//
// Auth: JWT RS256 cu credențiale din EnableBankingConfig.
// Toate cererile folosesc URLSession standard; JWT-ul e generat per request
// pentru simplicitate (cost ~1ms semnătură RSA pe A15+).

final class EnableBankingClient: @unchecked Sendable {

    enum ClientError: Error, LocalizedError {
        case notConfigured
        case httpError(Int, String)
        case decodingError(String)
        case networkError(Error)

        public var errorDescription: String? {
            switch self {
            case .notConfigured:
                return "Enable Banking nu e configurat. Verifică Info.plist (ENABLE_BANKING_APP_ID + private key)."
            case .httpError(let code, let body):
                return "Enable Banking HTTP \(code): \(body.prefix(200))"
            case .decodingError(let reason):
                return "Decoding error: \(reason)"
            case .networkError(let err):
                return "Network: \(err.localizedDescription)"
            }
        }
    }

    static let shared = EnableBankingClient()

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    private static let logger = Logger(subsystem: "ro.solomon.enablebanking", category: "Client")

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: cfg)
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    var isConfigured: Bool { EnableBankingConfig.isConfigured }

    // MARK: - Endpoints

    /// Listează ASPSP-urile (bănci) suportate pentru România.
    func listBanksRO() async throws -> [EnableBankingModels.ASPSP] {
        var components = URLComponents(url: EnableBankingConfig.baseURL.appendingPathComponent("aspsps"),
                                        resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "country", value: "RO"),
            URLQueryItem(name: "psu_type", value: "personal"),
            URLQueryItem(name: "service", value: "AIS")
        ]
        let response: EnableBankingModels.ASPSPList = try await request(
            url: components.url!,
            method: "GET",
            body: Optional<EmptyBody>.none
        )
        return response.aspsps
    }

    /// Start authorization session pentru o bancă specifică.
    /// Returnează URL-ul la care utilizatorul trebuie redirecționat (în WebView).
    func startAuth(
        for bank: EnableBankingModels.ASPSP,
        validUntil: Date = Calendar.current.date(byAdding: .day, value: 180, to: Date()) ?? Date()
    ) async throws -> EnableBankingModels.AuthResponse {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let validUntilString = iso.string(from: validUntil)

        let body = EnableBankingModels.AuthRequest(
            access: .init(validUntil: validUntilString),
            aspsp: .init(name: bank.name, country: bank.country),
            state: UUID().uuidString,
            redirectUrl: EnableBankingConfig.redirectURL,
            psuType: "personal",
            authMethod: bank.authMethods?.first?.name,
            credentials: nil,
            language: "ro"
        )

        return try await request(
            url: EnableBankingConfig.baseURL.appendingPathComponent("auth"),
            method: "POST",
            body: body
        )
    }

    /// Schimbă codul primit din redirect cu o sesiune permanentă (cu access token AIS).
    func createSession(code: String) async throws -> EnableBankingModels.SessionResponse {
        let body = EnableBankingModels.SessionCreateRequest(code: code)
        return try await request(
            url: EnableBankingConfig.baseURL.appendingPathComponent("sessions"),
            method: "POST",
            body: body
        )
    }

    /// Fetch tranzacții pentru un cont.
    func transactions(
        sessionID: String,
        accountID: String,
        dateFrom: Date? = nil,
        dateTo: Date? = nil,
        continuationKey: String? = nil
    ) async throws -> EnableBankingModels.TransactionsResponse {
        var components = URLComponents(
            url: EnableBankingConfig.baseURL
                .appendingPathComponent("accounts/\(accountID)/transactions"),
            resolvingAgainstBaseURL: false
        )!
        var qs: [URLQueryItem] = []
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        fmt.timeZone = TimeZone(identifier: "UTC")
        if let from = dateFrom { qs.append(.init(name: "date_from", value: fmt.string(from: from))) }
        if let to = dateTo     { qs.append(.init(name: "date_to",   value: fmt.string(from: to))) }
        if let ck = continuationKey { qs.append(.init(name: "continuation_key", value: ck)) }
        // strategy=longest: maxim de zile retroactive disponibile la prima cerere
        if continuationKey == nil { qs.append(.init(name: "strategy", value: "longest")) }
        if !qs.isEmpty { components.queryItems = qs }

        return try await request(
            url: components.url!,
            method: "GET",
            body: Optional<EmptyBody>.none,
            extraHeaders: ["Psu-Id-Type": "session", "Psu-Id": sessionID]
        )
    }

    /// Fetch sold curent pentru un cont.
    func balances(sessionID: String, accountID: String) async throws -> EnableBankingModels.BalancesResponse {
        let url = EnableBankingConfig.baseURL.appendingPathComponent("accounts/\(accountID)/balances")
        return try await request(
            url: url,
            method: "GET",
            body: Optional<EmptyBody>.none,
            extraHeaders: ["Psu-Id-Type": "session", "Psu-Id": sessionID]
        )
    }

    /// Revocă consent-ul utilizatorului (deconectează banca).
    func revokeSession(sessionID: String) async throws {
        let url = EnableBankingConfig.baseURL.appendingPathComponent("sessions/\(sessionID)")
        _ = try await rawRequest(url: url, method: "DELETE", body: nil as Data?, extraHeaders: [:])
    }

    // MARK: - Generic request helpers

    private struct EmptyBody: Encodable {}

    private func request<Body: Encodable, Response: Decodable>(
        url: URL,
        method: String,
        body: Body?,
        extraHeaders: [String: String] = [:]
    ) async throws -> Response {
        let bodyData: Data?
        if let body, !(body is EmptyBody) {
            bodyData = try encoder.encode(body)
        } else {
            bodyData = nil
        }
        let data = try await rawRequest(url: url, method: method, body: bodyData, extraHeaders: extraHeaders)
        do {
            return try decoder.decode(Response.self, from: data)
        } catch {
            let preview = String(data: data, encoding: .utf8)?.prefix(200) ?? "<binary>"
            Self.logger.warning("Decode failed: \(error.localizedDescription, privacy: .public) | body=\(preview, privacy: .public)")
            throw ClientError.decodingError(error.localizedDescription)
        }
    }

    private func rawRequest(
        url: URL,
        method: String,
        body: Data?,
        extraHeaders: [String: String]
    ) async throws -> Data {
        guard EnableBankingConfig.isConfigured else {
            throw ClientError.notConfigured
        }
        let jwt: String
        do {
            jwt = try JWTSigner.generate()
        } catch {
            throw ClientError.networkError(error)
        }

        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(jwt)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let body { req.httpBody = body }

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw ClientError.httpError(0, "Invalid response")
            }
            guard (200..<300).contains(http.statusCode) else {
                let bodyStr = String(data: data, encoding: .utf8) ?? "<no body>"
                Self.logger.warning("HTTP \(http.statusCode, privacy: .public): \(bodyStr, privacy: .public)")
                throw ClientError.httpError(http.statusCode, bodyStr)
            }
            return data
        } catch let err as ClientError {
            throw err
        } catch {
            throw ClientError.networkError(error)
        }
    }
}
