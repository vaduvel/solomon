import Foundation
import Observation
import SolomonCore
import SolomonStorage

// MARK: - NotificationIngestionService
//
// Primește URL-uri de la iOS Shortcuts și le transformă în Transaction-uri stocate.
//
// Flux complet:
//   Bank push notification →
//   iOS Shortcuts automation →
//   solomon://transaction?raw=Plată%2065,00%20RON%20la%20Glovo →
//   SolomonApp.onOpenURL →
//   NotificationIngestionService.ingest(url) →
//   BankNotificationParser.parse(raw:) →
//   TransactionRepository.upsert(_:) →
//   Publishers.lastTransaction emite →
//   MomentOrchestrator re-evaluează (Faza 12+)
//
// Format URL suportat:
//   solomon://transaction?raw=<notificare URL-encoded>
//
// Exemplu Shortcuts action:
//   Open URL: solomon://transaction?raw=[Conținut notificare]

@Observable @MainActor
public final class NotificationIngestionService {

    // MARK: - Singleton

    public static let shared = NotificationIngestionService()

    // MARK: - Observable state

    /// Ultima tranzacție parsată — UI poate observa pentru feedback instant.
    public private(set) var lastIngested: Transaction?

    /// Dacă ultima ingestie e o tranzacție IFN — UI ridică alertă specifică.
    public private(set) var lastIFNAlert: IFNRecord?

    /// Numărul total de tranzacții ingested în sesiunea curentă.
    public private(set) var sessionCount: Int = 0

    /// Eroarea ultimei ingestii (nil dacă succes).
    public private(set) var lastError: IngestionError?

    private static let notificationTextKeys: [String] = [
        "raw",
        "text",
        "message",
        "body",
        "notification",
        "payload",
        "content",
        "data"
    ]

    private static let notificationDateKeys: [String] = [
        "date",
        "datetime",
        "transaction_date",
        "event_date",
        "created_at",
        "timestamp",
        "ts"
    ]

    private static let bankHintKeys: [String] = [
        "bank",
        "bank_name",
        "aspsp",
        "aspsp_name"
    ]

    // MARK: - Dependencies

    private var repository: (any TransactionRepository)?

    // MARK: - Init

    private init() {}

    /// Injectează repository-ul. Apelat din SolomonApp după init PersistenceController.
    public func configure(repository: any TransactionRepository) {
        self.repository = repository
    }

    /// Șterge ultima ingestie din state — folosit de toast-ul UI după auto-dismiss.
    public func clearLastIngested() {
        lastIngested = nil
    }

    /// Reset eroare după ce UI-ul a afișat-o.
    public func clearError() {
        lastError = nil
    }

    // MARK: - URL Handling

    /// Procesează un URL de tip `solomon://transaction?raw=...`.
    /// - Returns: `true` dacă URL-ul a fost recunoscut și procesat.
    @discardableResult
    public func ingest(url: URL) -> Bool {
        guard url.scheme == "solomon" else { return false }

        switch url.host {
        case "transaction", "bank-notification", "banknotification", "applepay", "apple-pay":
            return handleTransactionURL(url)
        default:
            return false
        }
    }

    // MARK: - Transaction URL

    private func handleTransactionURL(_ url: URL) -> Bool {
        guard
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let rawValue = firstQueryValue(from: components, keys: Self.notificationTextKeys),
            let rawParam = decodeIncomingText(rawValue),
            !rawParam.isEmpty
        else {
            lastError = .missingRawParam
            return false
        }
        let parsedDate = extractTransactionDate(from: components) ?? Date()
        let bankHint = firstQueryValue(from: components, keys: Self.bankHintKeys)
        let decimalHint = BankNotificationParser.decimalHint(for: bankHint)

        // Verificare: arată ca o notificare bancară?
        guard BankNotificationParser.looksLikeBankNotification(rawParam) else {
            lastError = .notRecognizedAsBankNotification(rawParam)
            return false
        }

        guard let transaction = BankNotificationParser.parse(
            raw: rawParam,
            date: parsedDate,
            decimalHint: decimalHint,
            bankName: bankHint
        ) else {
            lastError = .parseFailed(rawParam)
            return false
        }

        guard let repository else {
            lastError = .storageNotConfigured
            return false
        }

        do {
            try repository.upsert(transaction)
            lastIngested = transaction
            sessionCount += 1
            lastError = nil

            // Flag IFN incoming alert dacă merchant matches
            lastIFNAlert = BankNotificationParser.detectIFNRecord(in: rawParam)

            return true
        } catch {
            lastError = .storageFailed(error.localizedDescription)
            return false
        }
    }

    /// Resetează alerta IFN după ce UI-ul a afișat-o.
    public func clearIFNAlert() {
        lastIFNAlert = nil
    }

    // MARK: - Errors

    public enum IngestionError: LocalizedError, Equatable {
        case missingRawParam
        case notRecognizedAsBankNotification(String)
        case parseFailed(String)
        case storageFailed(String)
        case storageNotConfigured

        public var errorDescription: String? {
            switch self {
            case .missingRawParam:
                return "URL-ul nu conține parametrul 'raw'."
            case .notRecognizedAsBankNotification(let raw):
                return "Textul nu pare o notificare bancară: \(raw.prefix(60))"
            case .parseFailed(let raw):
                return "Nu am putut parsa suma din: \(raw.prefix(60))"
            case .storageFailed(let msg):
                return "Eroare stocare: \(msg)"
            case .storageNotConfigured:
                return "Ingestia nu e configurată: tranzacțiile nu pot fi salvate momentan."
            }
        }

        public static func == (lhs: IngestionError, rhs: IngestionError) -> Bool {
            switch (lhs, rhs) {
            case (.missingRawParam, .missingRawParam): return true
            case (.notRecognizedAsBankNotification(let a), .notRecognizedAsBankNotification(let b)):
                return a == b
            case (.parseFailed(let a), .parseFailed(let b)): return a == b
            case (.storageFailed(let a), .storageFailed(let b)): return a == b
            case (.storageNotConfigured, .storageNotConfigured): return true
            default: return false
            }
        }
    }

    private func firstQueryValue(from components: URLComponents, keys: [String]) -> String? {
        guard let items = components.queryItems else { return nil }
        for key in keys where !key.isEmpty {
            let target = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let value = items.first(where: {
                $0.name
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased() == target
            })?.value, let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }

    private func decodeIncomingText(_ value: String) -> String? {
        let plusAsSpace = value.replacingOccurrences(of: "+", with: " ")
        var decoded = plusAsSpace
        for _ in 0..<3 {
            if let next = decoded.removingPercentEncoding, !next.isEmpty {
                if next == decoded { break }
                decoded = next
            } else {
                break
            }
        }

        decoded = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !decoded.isEmpty else { return nil }

        return extractNotificationText(from: decoded) ?? decoded
    }

    /// Primește un payload text/sau JSON serializat și încearcă să scoată textul notificării.
    private func extractNotificationText(from value: String) -> String? {
        guard let data = value.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        return findNotificationText(in: json)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Citește recursiv JSON-ul pentru câmpuri de tip notificare.
    private func findNotificationText(in payload: Any) -> String? {
        if let text = payload as? String {
            return text
        }

        if let array = payload as? [Any] {
            for item in array {
                if let found = findNotificationText(in: item) {
                    return found
                }
            }
        }

        if let dict = payload as? [String: Any] {
            let preferredKeys: [String] = [
                "raw",
                "text",
                "message",
                "body",
                "notification",
                "payload",
                "content",
                "aps",
                "alert"
            ]

            for key in preferredKeys {
                if let directValue = dict[key], let found = findNotificationText(in: directValue) {
                    return found
                }
            }

            // fallback generic: prima variantă textuală găsită în obiect
            for (_, value) in dict {
                if let found = findNotificationText(in: value) {
                    return found
                }
            }
        }

        return nil
    }

    private func extractTransactionDate(from components: URLComponents) -> Date? {
        guard let dateValue = firstQueryValue(from: components, keys: Self.notificationDateKeys) else {
            return nil
        }

        guard let decoded = decodeIncomingText(dateValue), !decoded.isEmpty else { return nil }
        return parseDate(decoded)
    }

    private func parseDate(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let unix = Double(trimmed) {
            // unix in secunde sau milisecunde
            let normalized = unix > 1_000_000_000_000 ? unix / 1000 : unix
            return Date(timeIntervalSince1970: normalized)
        }

        let iso = ISO8601DateFormatter()
        if let exact = iso.date(from: trimmed) { return exact }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let exact = iso.date(from: trimmed) { return exact }

        let dateFormats: [String] = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd",
            "dd/MM/yyyy",
            "dd-MM-yyyy",
            "dd.MM.yyyy"
        ]

        for fmt in dateFormats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ro_RO")
            formatter.timeZone = .current
            formatter.dateFormat = fmt
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }

        return nil
    }
}
