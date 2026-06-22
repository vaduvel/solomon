import Foundation
import Observation
import Security
import os
import SolomonCore
import SolomonStorage

// MARK: - BankConnection (persistat în Keychain)

struct BankConnection: Codable, Sendable, Hashable {
    let sessionID: String         // Enable Banking session UUID
    let aspspName: String         // "Banca Transilvania"
    let aspspCountry: String      // "RO"
    let accounts: [BankAccount]
    let connectedAt: Date
    let validUntil: Date          // consent expiry
    var lastSyncAt: Date?

    var isExpired: Bool { Date() > validUntil }
}

struct BankAccount: Codable, Sendable, Hashable {
    let uid: String               // account UID în Enable Banking
    let iban: String?
    let name: String?
    let currency: String
}

// MARK: - BankConnectionService
//
// Singleton care orchestrează:
//   1. Conectarea unei bănci (start auth → redirect → callback → create session)
//   2. Persistarea sesiunilor (Keychain)
//   3. Sync periodic (manual + background)
//   4. Mapping tranzacții Enable → model Solomon `Transaction` + dedup
//
// Privacy: sesiunile sunt stocate în Keychain (criptat hardware pe iPhone).
// Datele financiare ajung în CoreData local — nimic nu pleacă spre cloud propriu.

@Observable @MainActor
final class BankConnectionService {

    static let shared = BankConnectionService()

    // MARK: - Observable state

    private(set) var connections: [BankConnection] = []
    private(set) var isSyncing: Bool = false
    private(set) var lastSyncError: String?
    private(set) var lastIngestedCount: Int = 0

    // MARK: - Pending auth state

    /// Banca pentru care e în curs o autorizare (între startConnect + callback).
    private(set) var pendingAuth: PendingAuth?

    struct PendingAuth: Sendable {
        public let bank: EnableBankingModels.ASPSP
        public let state: String         // CSRF state din authResponse
        public let startedAt: Date
    }

    // MARK: - Internals

    private static let logger = Logger(subsystem: "ro.solomon.enablebanking", category: "Service")
    private static let keychainService = "ro.solomon.enablebanking.connections"
    private static let keychainAccount = "connections.v1"

    private var transactionRepo: (any TransactionRepository)?

    private init() {
        loadFromKeychain()
    }

    func configure(persistence: SolomonPersistenceController) {
        let ctx = persistence.container.viewContext
        self.transactionRepo = CoreDataTransactionRepository(context: ctx)
    }

    // MARK: - Connect flow

    /// Pas 1: utilizatorul alege banca → cerem auth URL.
    func startConnect(to bank: EnableBankingModels.ASPSP) async throws -> URL {
        let auth = try await EnableBankingClient.shared.startAuth(for: bank)
        pendingAuth = PendingAuth(bank: bank, state: auth.authorizationId, startedAt: Date())
        guard let url = URL(string: auth.url) else {
            throw EnableBankingClient.ClientError.decodingError("Invalid auth URL")
        }
        Self.logger.info("Auth start for \(bank.name, privacy: .public) → \(auth.authorizationId, privacy: .public)")
        return url
    }

    /// Pas 2: callback handler — apelat când iOS deschide solomon://bankcallback?code=...
    /// Returnează true dacă URL-ul a fost procesat ca răspuns Enable Banking.
    @discardableResult
    func handleCallback(_ url: URL) async -> Bool {
        guard url.scheme == "solomon", url.host == "bankcallback" else { return false }
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        guard let pending = pendingAuth else {
            Self.logger.warning("Bank auth callback without pending state")
            return false
        }

        let receivedState = comps?.queryItems?.first(where: { $0.name == "state" })?.value
        guard let receivedState, !receivedState.isEmpty else {
            Self.logger.warning("Bank auth callback missing state")
            lastSyncError = "Autorizare invalidă: state lipsă."
            return false
        }

        guard receivedState == pending.state else {
            Self.logger.warning("Bank auth state mismatch. expected=\(pending.state, privacy: .public), got=\(receivedState, privacy: .public)")
            lastSyncError = "Autorizare invalidă: callback nepotrivit."
            pendingAuth = nil
            return true
        }

        guard let code = comps?.queryItems?.first(where: { $0.name == "code" })?.value else {
            // Verifică dacă e o eroare (access_denied etc.)
            if let err = comps?.queryItems?.first(where: { $0.name == "error" })?.value {
                Self.logger.warning("Bank auth canceled/failed: \(err, privacy: .public)")
                lastSyncError = "Autorizare anulată: \(err)"
            }
            pendingAuth = nil
            return true
        }

        do {
            let session = try await EnableBankingClient.shared.createSession(code: code)
            let connection = BankConnection(
                sessionID: session.sessionId,
                aspspName: session.aspsp.name,
                aspspCountry: session.aspsp.country,
                accounts: session.accounts.map { acc in
                    BankAccount(
                        uid: acc.uid,
                        iban: acc.accountId?.iban,
                        name: acc.name,
                        currency: acc.currency ?? "RON"
                    )
                },
                connectedAt: Date(),
                validUntil: Self.parseISO(session.access.validUntil) ?? Date().addingTimeInterval(180 * 86400)
            )
            connections.append(connection)
            saveToKeychain()
            pendingAuth = nil
            Self.logger.info("Bank connected: \(session.aspsp.name, privacy: .public) — \(session.accounts.count, privacy: .public) accounts")

            // Sync imediat după conectare
            Task { await syncConnection(connection) }
            return true
        } catch {
            Self.logger.error("createSession failed: \(error.localizedDescription, privacy: .public)")
            lastSyncError = error.localizedDescription
            pendingAuth = nil
            return true
        }
    }

    // MARK: - Disconnect

    func disconnect(_ connection: BankConnection) async {
        try? await EnableBankingClient.shared.revokeSession(sessionID: connection.sessionID)
        connections.removeAll { $0.sessionID == connection.sessionID }
        saveToKeychain()
    }

    // MARK: - Sync

    /// Sync tranzacții pentru toate conexiunile active.
    func syncAll() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        var ingestedTotal = 0
        for c in connections where !c.isExpired {
            ingestedTotal += await syncConnection(c)
        }
        lastIngestedCount = ingestedTotal
    }

    /// Sync o conexiune specifică.
    func syncConnection(_ connection: BankConnection) async -> Int {
        guard let repo = transactionRepo else { return 0 }
        lastSyncError = nil
        var totalIngested = 0
        let since = connection.lastSyncAt ?? Calendar.current.date(byAdding: .day, value: -90, to: Date())

        for account in connection.accounts {
            do {
                let response = try await EnableBankingClient.shared.transactions(
                    sessionID: connection.sessionID,
                    accountID: account.uid,
                    dateFrom: since,
                    dateTo: Date()
                )
                let mapped = response.transactions.compactMap { bt -> Transaction? in
                    Self.mapToSolomon(
                        bt,
                        accountIban: account.iban,
                        bankName: connection.aspspName,
                        accountCurrency: account.currency
                    )
                }
                // Dedup: folosim upsert pe ID determinist (transaction_id sau hash)
                for tx in mapped {
                    do {
                        try repo.upsert(tx)
                        totalIngested += 1
                    } catch {
                        Self.logger.warning("upsert tx failed: \(tx.id.uuidString, privacy: .public) -> \(error.localizedDescription, privacy: .public)")
                    }
                }
            } catch {
                Self.logger.warning("Sync \(account.name ?? "?", privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                lastSyncError = error.localizedDescription
            }
        }
        lastIngestedCount = totalIngested
        if let idx = connections.firstIndex(where: { $0.sessionID == connection.sessionID }) {
            connections[idx].lastSyncAt = Date()
            saveToKeychain()
        }
        return totalIngested
    }

    // MARK: - Mapping Enable → Solomon Transaction

    static func mapToSolomon(
        _ bt: EnableBankingModels.BankTransaction,
        accountIban: String?,
        bankName: String,
        accountCurrency: String
    ) -> Transaction? {
        guard let amountDecimal = Decimal(string: bt.transactionAmount.amount) else { return nil }

        // ID determinist pentru deduplicare: hash din transaction_id + booking_date + amount
        let idSeed = "enablebanking|\(bt.transactionId ?? bt.entryReference ?? "")|\(bt.bookingDate ?? "")|\(bt.transactionAmount.amount)|\(accountIban ?? "")"
        let id = UUID.deterministic(from: idSeed)

        let amount = NSDecimalNumber(decimal: amountDecimal).int64Value
        let absAmount = Int(abs(amount))
        let direction: FlowDirection = amount < 0 ? .outgoing : .incoming

        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "yyyy-MM-dd"
        dateFmt.timeZone = TimeZone(identifier: "UTC")
        let date = (bt.bookingDate.flatMap(dateFmt.date(from:)))
                  ?? (bt.valueDate.flatMap(dateFmt.date(from:)))
                  ?? (bt.transactionDate.flatMap(dateFmt.date(from:)))
                  ?? Date()

        let merchant: String? = {
            if direction == .outgoing { return bt.creditor?.name }
            return bt.debtor?.name
        }()

        // Categorisare cu MerchantCategoryMatcher dacă merchant există
        let category: TransactionCategory = {
            if let m = merchant, !m.isEmpty {
                return MerchantCategoryMatcher.category(for: m)
            }
            return .unknown
        }()

        let description = bt.remittanceInformation?.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)

        return Transaction(
            id: id,
            date: date,
            amount: Money(absAmount),
            direction: direction,
            category: category,
            merchant: merchant,
            description: description?.isEmpty == false ? description : nil,
            source: .bankConnection
        )
    }

    // MARK: - Keychain persistence

    private func saveToKeychain() {
        guard let data = try? JSONEncoder().encode(connections) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
        var attrs = query
        attrs[kSecValueData as String] = data
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attrs as CFDictionary, nil)
    }

    private func loadFromKeychain() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.keychainService,
            kSecAttrAccount as String: Self.keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let decoded = try? JSONDecoder().decode([BankConnection].self, from: data) else {
            return
        }
        connections = decoded
    }

    // MARK: - Helpers

    private static func parseISO(_ s: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return iso.date(from: s)
    }
}
