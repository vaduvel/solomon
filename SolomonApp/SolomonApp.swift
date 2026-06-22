import SwiftUI
import AppIntents
import SolomonCore
import SolomonStorage
import SolomonLLM

// MARK: - SolomonApp
//
// Entry point al aplicației Solomon iOS.
// Decide între onboarding (first-run) și ContentView principal.
// Setează forced dark mode și configurează NotificationIngestionService.
// Înregistrează BGTaskScheduler handlers pentru momentele auto-declanșate.

@main
struct SolomonApp: App {

    // MARK: - Dependencies

    private let persistence = SolomonPersistenceController.shared

    // MARK: - Scene phase (pentru BGTask scheduling)

    @Environment(\.scenePhase) private var scenePhase

    // MARK: - First-run gate

    @State private var showOnboarding: Bool = !OnboardingState.hasCompletedOnboarding

    // MARK: - Init

    init() {
        // Configurăm NotificationIngestionService cu repository-ul CoreData.
        let repo = CoreDataTransactionRepository(context: persistence.container.viewContext)
        NotificationIngestionService.shared.configure(repository: repo)

        // Înregistrăm BGTask handlers (TREBUIE apelat înainte de prima scenă).
        BackgroundTaskService.shared.registerHandlers()

        // Resetăm cheia Gemini activă la cea primară o dată pe zi (cotele se reîncarcă zilnic).
        GeminiAPIConfig.resetToprimaryIfNewDay()
    }

    // MARK: - Scene

    var body: some Scene {
        WindowGroup {
            Group {
                if showOnboarding {
                    OnboardingContainerView {
                        // Onboarding complet → trigger main app
                        withAnimation(.easeInOut(duration: 0.4)) {
                            showOnboarding = false
                        }
                    }
                    .transition(.opacity)
                } else {
                    ContentView()
                        .preferredColorScheme(.dark)
                        .onOpenURL { url in
                            // Routing URL pe scheme solomon://
                            // - solomon://bankcallback?code=...  → Enable Banking auth callback
                            // - solomon://transaction?raw=...    → Shortcut transaction ingestion
                            if url.host == "bankcallback" {
                                Task { @MainActor in
                                    await BankConnectionService.shared.handleCallback(url)
                                }
                            } else {
                                NotificationIngestionService.shared.ingest(url: url)
                            }
                        }
                        .environment(\.managedObjectContext, persistence.container.viewContext)
                        .transition(.opacity)
                        .task {
                            BankConnectionService.shared.configure(persistence: persistence)
                        }
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    // Planificăm background tasks când app intră în background.
                    Task { @MainActor in
                        BackgroundTaskService.shared.scheduleAll()
                    }
                }
            }
        }
    }
}

// MARK: - Solomon App Intents
//
// Aceste acțiuni apar în Shortcuts/Siri/Spotlight și devin "ușa oficială"
// prin care automatizările iOS pot trimite date către Solomon.

struct ImportApplePayTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "Importă tranzacție Apple Pay"
    static let description = IntentDescription(
        "Salvează în Solomon o tranzacție capturată din Wallet / Apple Pay prin Shortcuts."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Sumă")
    var amount: Double

    @Parameter(title: "Comerciant")
    var merchant: String

    @Parameter(title: "Card")
    var cardLabel: String?

    @Parameter(title: "Text brut")
    var rawNotificationText: String?

    @Parameter(title: "Dată")
    var date: Date?

    @Parameter(title: "Categorie")
    var categoryHint: String?

    init() {}

    init(
        amount: Double,
        merchant: String,
        cardLabel: String? = nil,
        rawNotificationText: String? = nil,
        date: Date? = nil,
        categoryHint: String? = nil
    ) {
        self.amount = amount
        self.merchant = merchant
        self.cardLabel = cardLabel
        self.rawNotificationText = rawNotificationText
        self.date = date
        self.categoryHint = categoryHint
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let cleanedMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        guard amount > 0, !cleanedMerchant.isEmpty else {
            return .result(dialog: "Solomon nu a importat tranzacția: suma și comerciantul sunt obligatorii.")
        }

        let transactionDate = date ?? Date()
        let repo = CoreDataTransactionRepository(
            context: SolomonPersistenceController.shared.container.viewContext
        )

        if isDuplicate(
            amount: Int(amount.rounded()),
            merchant: cleanedMerchant,
            date: transactionDate,
            repository: repo
        ) {
            return .result(dialog: "Solomon a ignorat tranzacția: pare deja importată.")
        }

        let description = [
            cardLabel.map { "Card: \($0)" },
            rawNotificationText.map { "Raw: \($0)" }
        ]
        .compactMap { $0 }
        .joined(separator: " | ")

        let transaction = Transaction(
            date: transactionDate,
            amount: Money(Int(amount.rounded())),
            direction: .outgoing,
            category: Self.category(for: cleanedMerchant, hint: categoryHint),
            merchant: cleanedMerchant,
            description: description.isEmpty ? nil : description,
            source: .applePayShortcut,
            categorizationConfidence: categoryHint == nil ? 0.72 : 0.9
        )

        try repo.save(transaction)
        let category = transaction.category.displayNameRO
        return .result(dialog: "Solomon a salvat \(Int(amount.rounded())) RON la \(cleanedMerchant), categoria \(category).")
    }

    @MainActor
    private func isDuplicate(
        amount: Int,
        merchant: String,
        date: Date,
        repository: CoreDataTransactionRepository
    ) -> Bool {
        let calendar = Calendar.current
        let from = calendar.date(byAdding: .minute, value: -10, to: date) ?? date
        let to = calendar.date(byAdding: .minute, value: 10, to: date) ?? date
        let normalizedMerchant = Self.normalize(merchant)

        let recent = (try? repository.fetch(from: from, to: to)) ?? []
        return recent.contains { tx in
            guard tx.direction == .outgoing else { return false }
            guard abs(tx.amount.amount - amount) <= 1 else { return false }
            guard Self.normalize(tx.merchant ?? "") == normalizedMerchant else { return false }
            return tx.source == .applePayShortcut || tx.source == .notificationParsed
        }
    }

    private static func category(for merchant: String, hint: String?) -> TransactionCategory {
        let haystack = normalize([merchant, hint].compactMap { $0 }.joined(separator: " "))

        if containsAny(haystack, ["lidl", "kaufland", "profi", "mega", "carrefour", "auchan", "penny", "selgros", "cora"]) {
            return .foodGrocery
        }
        if containsAny(haystack, ["bolt food", "glovo", "tazz", "bringo", "takeaway", "foodpanda"]) {
            return .foodDelivery
        }
        if containsAny(haystack, ["restaurant", "bistro", "cafe", "coffee", "starbucks", "mcdonald", "kfc", "pizza"]) {
            return .foodDining
        }
        if containsAny(haystack, ["bolt", "uber", "stb", "metrorex", "cfr", "omv", "petrom", "mol", "rompetrol", "taxi"]) {
            return .transport
        }
        if containsAny(haystack, ["netflix", "spotify", "youtube", "icloud", "apple.com/bill", "hbo", "disney", "prime"]) {
            return .subscriptions
        }
        if containsAny(haystack, ["emag", "fashion days", "zara", "hm", "h&m", "decathlon", "dedeman", "ikea"]) {
            return .shoppingOnline
        }
        if containsAny(haystack, ["farmacia", "catena", "dr max", "help net", "medlife", "regina maria"]) {
            return .health
        }
        if containsAny(haystack, ["cinema", "movie", "concert", "eventim", "entertainment"]) {
            return .entertainment
        }
        return .unknown
    }

    private static func containsAny(_ value: String, _ needles: [String]) -> Bool {
        needles.contains { value.contains($0) }
    }

    private static func normalize(_ value: String) -> String {
        value
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "ro_RO"))
    }
}

struct ImportBankNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "Importă notificare bancară"
    static let description = IntentDescription(
        "Salvează în Solomon o tranzacție extrasă din textul unei notificări bancare."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Text notificare")
    var rawNotificationText: String

    @Parameter(title: "Dată")
    var date: Date?

    init() {
        self.rawNotificationText = ""
        self.date = nil
    }

    init(rawNotificationText: String, date: Date? = nil) {
        self.rawNotificationText = rawNotificationText
        self.date = date
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let raw = rawNotificationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            return .result(dialog: "Solomon nu a importat nimic: textul notificării este gol.")
        }

        guard BankNotificationParser.looksLikeBankNotification(raw) else {
            return .result(dialog: "Solomon nu a importat nimic: textul nu pare notificare bancară.")
        }

        guard let transaction = BankNotificationParser.parse(raw: raw, date: date ?? Date()) else {
            return .result(dialog: "Solomon a văzut notificarea, dar nu a putut extrage suma și comerciantul.")
        }

        let repo = CoreDataTransactionRepository(
            context: SolomonPersistenceController.shared.container.viewContext
        )
        try repo.upsert(transaction)

        let amount = transaction.amount.amount
        let merchant = transaction.merchant ?? "comerciant necunoscut"
        let category = transaction.category.displayNameRO
        return .result(dialog: "Solomon a salvat \(amount) RON la \(merchant), categoria \(category).")
    }
}

struct RunSolomonCoachFlowIntent: AppIntent {
    static let title: LocalizedStringResource = "Rulează Solomon Coach"
    static let description = IntentDescription(
        "Rulează un flow de coaching financiar: diagnostic, buget, acțiunea de azi sau raport lunar."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Flow")
    var flow: String

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.flow = "diagnostic"
        self.days = 30
    }

    init(flow: String, days: Int = 30) {
        self.flow = flow
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeCoachFlow(flow: flow, days: days)
        let shortResult = result
            .replacingOccurrences(of: "\n\n", with: "\n")
            .prefix(260)
        return .result(dialog: IntentDialog(stringLiteral: String(shortResult)))
    }
}

struct RunSolomonDiagnosticIntent: AppIntent {
    static let title: LocalizedStringResource = "Diagnostic Solomon"
    static let description = IntentDescription(
        "Rulează un diagnostic clar: venit, cheltuieli, obligații, obiectiv, risc."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.days = 30
    }

    init(days: Int = 30) {
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeCoachFlow(flow: "diagnostic", days: days)
        let shortResult = result
            .replacingOccurrences(of: "\n\n", with: "\n")
            .prefix(280)
        return .result(dialog: IntentDialog(stringLiteral: String(shortResult)))
    }
}

struct RunSolomonBudgetReviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Revizuiește bugetul"
    static let description = IntentDescription(
        "Rulează analiza bugetară: presiune lunară, categorie dominantă, limite."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.days = 30
    }

    init(days: Int = 30) {
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(name: "analyze_budget", days: days)
        return .result(dialog: String(result.prefix(340)))
    }
}

struct RunSolomonMonthlyReportIntent: AppIntent {
    static let title: LocalizedStringResource = "Raport lunar"
    static let description = IntentDescription(
        "Generează raportul lunar în 5 puncte: venit, cheltuieli, obligații, obiective, risc."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.days = 30
    }

    init(days: Int = 30) {
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(name: "monthly_report", days: days)
        return .result(dialog: String(result.prefix(360)))
    }
}

struct RunSolomonFinancialSnapshotIntent: AppIntent {
    static let title: LocalizedStringResource = "Snapshot financiar"
    static let description = IntentDescription(
        "Arată poza de ansamblu: venit estimat, cheltuieli, obligații, obiective, vulnerabilitate."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.days = 30
    }

    init(days: Int = 30) {
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(name: "get_financial_snapshot", days: days)
        return .result(dialog: String(result.prefix(320)))
    }
}

struct RunSolomonDetectRiskIntent: AppIntent {
    static let title: LocalizedStringResource = "Detectează riscul"
    static let description = IntentDescription(
        "Detectează riscul dominant al lunii și salvează memoria de coaching."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.days = 30
    }

    init(days: Int = 30) {
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(name: "detect_risk", days: days)
        return .result(dialog: String(result.prefix(280)))
    }
}

struct RunSolomonSuggestActionIntent: AppIntent {
    static let title: LocalizedStringResource = "Propune acțiunea de azi"
    static let description = IntentDescription(
        "Găsește o acțiune mică și aplicabilă astăzi bazată pe vulnerabilitatea dominantă."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.days = 30
    }

    init(days: Int = 30) {
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(name: "suggest_action", days: days)
        return .result(dialog: String(result.prefix(220)))
    }
}

struct RunSolomonEducationTipIntent: AppIntent {
    static let title: LocalizedStringResource = "Lecție contextuală"
    static let description = IntentDescription(
        "Generează o lecție scurtă adaptată vulnerabilității curente."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Vulnerabilitate")
    var vulnerability: String?

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.vulnerability = nil
        self.days = 30
    }

    init(vulnerability: String?, days: Int = 30) {
        self.vulnerability = vulnerability
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(
            name: "education_tip",
            days: days,
            vulnerability: vulnerability
        )
        return .result(dialog: String(result.prefix(280)))
    }
}

struct RunSolomonDataCoverageIntent: AppIntent {
    static let title: LocalizedStringResource = "Acoperire date"
    static let description = IntentDescription(
        "Vezi ce surse are Solomon în ultimele zile și ce nu poate vedea."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Zile")
    var days: Int

    init() {
        self.days = 30
    }

    init(days: Int = 30) {
        self.days = days
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(name: "get_data_coverage", days: days)
        return .result(dialog: String(result.prefix(260)))
    }
}

struct QueryBankConnectionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Conexiuni bancare"
    static let description = IntentDescription(
        "Vezi ce bănci sunt conectate în Solomon, cu stare și data ultimului sync."
    )
    static let openAppWhenRun: Bool = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        let result = await SolomonIntentToolRunner.executeTool(name: "query_bank_connections")
        return .result(dialog: String(result.prefix(340)))
    }
}

struct SyncBankConnectionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Sincronizează bănci"
    static let description = IntentDescription(
        "Pornește sincronizarea tranzacțiilor din conectările bancare. Poți filtra după ID sau nume."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "ID bancă")
    var bankId: String?

    @Parameter(title: "Nume bancă")
    var bankName: String?

    init() {
        self.bankId = nil
        self.bankName = nil
    }

    init(bankId: String? = nil, bankName: String? = nil) {
        self.bankId = bankId
        self.bankName = bankName
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        var params: [String: Any] = ["confirm": true]
        if let bankId, !bankId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            params["bank_id"] = bankId
        }
        if let bankName, !bankName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            params["bank_name"] = bankName
        }

        let result = await SolomonIntentToolRunner.executeTool(name: "sync_bank_connections", params: params)
        return .result(dialog: String(result.prefix(320)))
    }
}

struct DisconnectBankConnectionIntent: AppIntent {
    static let title: LocalizedStringResource = "Deconectează bancă"
    static let description = IntentDescription(
        "Deconectează o bancă din lista de conexiuni Solomon, după ID sau nume."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "ID bancă")
    var bankId: String?

    @Parameter(title: "Nume bancă")
    var bankName: String?

    @Parameter(title: "Confirmare")
    var confirm: Bool = true

    init() {
        self.bankId = nil
        self.bankName = nil
        self.confirm = true
    }

    init(bankId: String? = nil, bankName: String? = nil, confirm: Bool = true) {
        self.bankId = bankId
        self.bankName = bankName
        self.confirm = confirm
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard confirm else {
            return .result(dialog: "Confirmă acțiunea ca să poți deconecta banca.")
        }

        var params: [String: Any] = ["confirm": true]
        if let bankId, !bankId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            params["bank_id"] = bankId
        }
        if let bankName, !bankName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            params["bank_name"] = bankName
        }

        let result = await SolomonIntentToolRunner.executeTool(name: "disconnect_bank", params: params)
        return .result(dialog: String(result.prefix(260)))
    }
}

enum SolomonIntentToolRunner {
    @MainActor
    static func executeTool(
        name: String,
        days: Int = 30,
        vulnerability: String? = nil
    ) async -> String {
        var params: [String: Any] = ["days": days]
        if let vulnerability, !vulnerability.isEmpty {
            params["vulnerability"] = vulnerability
        }
        return await executeToolCall(name: name, params: params)
    }

    @MainActor
    static func executeTool(
        name: String,
        params: [String: Any]
    ) async -> String {
        await executeToolCall(name: name, params: params)
    }

    @MainActor
    static func executeCoachFlow(flow: String, days: Int = 30) async -> String {
        return await executeToolCall(
            name: "run_coach_flow",
            params: ["flow": flow, "days": days]
        )
    }

    @MainActor
    private static func executeToolCall(name: String, params: [String: Any]) async -> String {
        let executor = LLMToolExecutor(
            context: SolomonPersistenceController.shared.container.viewContext
        )
        let result = await executor.execute(
            AgentToolCall(
                name: name,
                params: params
            )
        )
        return result
    }
}

struct SolomonAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ImportApplePayTransactionIntent(),
            phrases: [
                "Importă Apple Pay în \(.applicationName)",
                "Adaugă tranzacția în \(.applicationName)"
            ],
            shortTitle: "Importă Apple Pay",
            systemImageName: "creditcard"
        )

        AppShortcut(
            intent: ImportBankNotificationIntent(),
            phrases: [
                "Importă notificarea bancară în \(.applicationName)",
                "Trimite notificarea băncii în \(.applicationName)"
            ],
            shortTitle: "Importă notificare",
            systemImageName: "text.viewfinder"
        )

        AppShortcut(
            intent: RunSolomonCoachFlowIntent(),
            phrases: [
                "Rulează diagnostic în \(.applicationName)",
                "Fă raport lunar în \(.applicationName)"
            ],
            shortTitle: "Solomon Coach",
            systemImageName: "brain.head.profile"
        )

        AppShortcut(
            intent: RunSolomonDiagnosticIntent(),
            phrases: [
                "Diagnostic financiar în \(.applicationName)",
                "Caută riscul în \(.applicationName)"
            ],
            shortTitle: "Diagnostic",
            systemImageName: "chart.pie"
        )

        AppShortcut(
            intent: RunSolomonBudgetReviewIntent(),
            phrases: [
                "Unde se duc banii în \(.applicationName)",
                "Analiză buget în \(.applicationName)"
            ],
            shortTitle: "Buget",
            systemImageName: "chart.bar.xaxis"
        )

        AppShortcut(
            intent: RunSolomonMonthlyReportIntent(),
            phrases: [
                "Raport lunar Solomon",
                "Luna mea în 5 puncte în \(.applicationName)"
            ],
            shortTitle: "Raport lunar",
            systemImageName: "list.number"
        )

        AppShortcut(
            intent: RunSolomonFinancialSnapshotIntent(),
            phrases: [
                "Snapshot financiar în \(.applicationName)",
                "Cum arată banii mei în \(.applicationName)"
            ],
            shortTitle: "Snapshot",
            systemImageName: "gauge.badge.plus"
        )

        AppShortcut(
            intent: RunSolomonDetectRiskIntent(),
            phrases: [
                "Ce risc am în \(.applicationName)",
                "Detectează riscul din luna asta în \(.applicationName)"
            ],
            shortTitle: "Risc",
            systemImageName: "exclamationmark.triangle"
        )

        AppShortcut(
            intent: RunSolomonSuggestActionIntent(),
            phrases: [
                "Ce fac azi în \(.applicationName)",
                "Acțiunea de azi în \(.applicationName)"
            ],
            shortTitle: "Acțiune de azi",
            systemImageName: "target"
        )

        AppShortcut(
            intent: RunSolomonEducationTipIntent(),
            phrases: [
                "Lecție financiară în \(.applicationName)",
                "Explică-mi contextul financiar în \(.applicationName)"
            ],
            shortTitle: "Lecție",
            systemImageName: "lightbulb.min"
        )

        AppShortcut(
            intent: RunSolomonDataCoverageIntent(),
            phrases: [
                "Arată acoperirea datelor din \(.applicationName)",
                "Ce vede Solomon de fapt în \(.applicationName)"
            ],
            shortTitle: "Acoperire date",
            systemImageName: "scope"
        )

        AppShortcut(
            intent: QueryBankConnectionsIntent(),
            phrases: [
                "Vezi băncile conectate din \(.applicationName)",
                "Care bănci sunt conectate în \(.applicationName)"
            ],
            shortTitle: "Conexiuni bancare",
            systemImageName: "building.columns"
        )

        AppShortcut(
            intent: SyncBankConnectionsIntent(),
            phrases: [
                "Sincronizează banii din \(.applicationName)",
                "Actualizează tranzacțiile din bănci în \(.applicationName)"
            ],
            shortTitle: "Sync bancar",
            systemImageName: "arrow.clockwise"
        )

        AppShortcut(
            intent: DisconnectBankConnectionIntent(),
            phrases: [
                "Deconectează banca din \(.applicationName)",
                "Oprește banca din \(.applicationName)"
            ],
            shortTitle: "Deconectează banca",
            systemImageName: "link"
        )
    }
}
