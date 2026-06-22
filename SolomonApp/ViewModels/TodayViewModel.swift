import SwiftUI
import os
import Observation
import SolomonCore
import SolomonStorage
import SolomonAnalytics
import SolomonMoments

// MARK: - Solomon Diagnostic

struct SolomonDiagnostic {
    let statusLabel: String
    let accent: DiagnosticAccent
    let headline: String
    let summary: String
    let dataCoverageLabel: String
    let dataCoverageDetail: String
    let dataSourceBreakdown: String
    let dataCoverageNextStep: String
    let moneyDestination: DiagnosticSignal
    let monthlyRisk: DiagnosticSignal
    let runawayCategory: DiagnosticSignal
    let goalRisk: DiagnosticSignal
    let vulnerability: DiagnosticSignal
    let actionToday: String
    let monthlyReport: [DiagnosticReportPoint]
}

struct DiagnosticSignal: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let caption: String
    let systemIcon: String
    let accent: DiagnosticAccent
}

struct DiagnosticReportPoint: Identifiable {
    let id = UUID()
    let label: String
    let value: String
}

enum DiagnosticAccent {
    case mint, blue, amber, rose, violet
}

// MARK: - TodayViewModel
//
// Orchestrează state-ul pentru TodayView:
//   - Safe-to-Spend real (SafeToSpendCalculator + CashFlowAnalyzer)
//   - Moment curent (MomentEngine cu TemplateLLMProvider fallback)
//   - Greeting personalizat din UserProfile

@Observable @MainActor
final class TodayViewModel {

    // MARK: - State

    var currentMoment: DisplayMoment?
    var recentMoments: [DisplayMoment] = []
    var safeToSpendFormatted: String = "..."
    var perDayFormatted: String?
    var greetingText: String = ""
    var userName: String = ""
    var hasUnreadAlert: Bool = false

    var isBudgetTight: Bool = false
    var isLoadingMoment: Bool = false

    /// Categorii care au depășit 80% din limita setată în luna curentă.
    var categoryLimitWarnings: [CategoryLimitWarning] = []

    /// Diagnostic financiar lunar: unde se duc banii, risc, vulnerabilitate și pasul de azi.
    var diagnostic: SolomonDiagnostic?

    // MARK: - Hero card display properties (v4 design)

    var safeToSpendRON: Int = 0
    var perDayRON: Int = 0
    var spentThisMonthRON: Int = 0
    var paydayDateFormatted: String = "—"
    var daysUntilPayday: Int = 0
    var safeToSpendStatus: String = "SIGUR"

    // MARK: - Killer features (v2)

    /// "Zile Solomon" — câte zile de siguranță financiară acoperă rezerva curentă.
    /// Echivalentul "Age of Money" din YNAB — metrica de retenție #1.
    var financialSafetyDays: Int = 0

    /// Label tier pentru badge-ul "Zile Solomon".
    var safetyDaysTier: SafetyTier = .danger

    enum SafetyTier {
        case danger     // < 7 zile  — roșu
        case caution    // 7–14 zile — portocaliu
        case stable     // 15–29 zile — galben
        case free       // 30+ zile  — mint ⭐ WOW moment

        var label: String {
            switch self {
            case .danger:  return "Zonă de risc"
            case .caution: return "Te descurci"
            case .stable:  return "Stabil"
            case .free:    return "Liber de salariu ⭐"
            }
        }
        var color: String {   // nume token DS
            switch self {
            case .danger:  return "red"
            case .caution: return "orange"
            case .stable:  return "yellow"
            case .free:    return "mint"
            }
        }
    }

    /// "Când rămân fără bani" — o singură propoziție acționabilă.
    var zeroBalanceSentence: String = ""

    /// Sfatul financiar al zilei (se schimbă zilnic, determinist).
    var dailyTip: DailyTip = DailyTip.today

    struct DailyTip: Sendable {
        let emoji: String
        let category: String
        let text: String

        static var today: DailyTip {
            let idx = ((Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 1) - 1) % pool.count
            return pool[idx]
        }

        static let pool: [DailyTip] = [
            .init(emoji: "🧠", category: "Mindset", text: "Banii nu sunt scopul — sunt instrumentul. Scopul e liniștea, nu avuția."),
            .init(emoji: "📅", category: "Mindset", text: "Oamenii care bugetează nu sunt zgârciți. Știu exact unde pot cheltui fără vinovăție."),
            .init(emoji: "🏦", category: "Economisire", text: "Plătește-te primul. Înainte de orice altceva, pune 10% din salariu deoparte în ziua în care intră."),
            .init(emoji: "⚡", category: "Economisire", text: "Un fond de urgență de 3 luni de cheltuieli transformă o criză în simplu inconvenient."),
            .init(emoji: "☕", category: "Cheltuieli", text: "Regula de 24 de ore: pentru orice cumpărătură > 200 RON, dormi o noapte înainte."),
            .init(emoji: "📈", category: "Economisire", text: "100 RON economisiți azi la 7% dobândă = 400 RON în 20 ani. Timpul e cel mai bun investitor."),
            .init(emoji: "🔁", category: "Economisire", text: "Automatizează economiile. Dacă nu trebuie să decizi, nu poți greși."),
            .init(emoji: "❄️", category: "Datorii", text: "Metoda avalanșă: plătești mai întâi datoria cu dobânda cea mai mare. Matematic optimă."),
            .init(emoji: "⚠️", category: "Datorii", text: "DAE e singurul număr care contează când compari credite. Nu rata lunară."),
            .init(emoji: "🚨", category: "Datorii", text: "IFN-urile practică DAE de 100-3000%. Un credit de 1.000 RON poate deveni 5.000 RON în 2 ani."),
            .init(emoji: "🔍", category: "Cheltuieli", text: "Cheltuielile mici sunt cele mai periculoase. 20 RON/zi pe cafea = 7.200 RON/an."),
            .init(emoji: "📱", category: "Cheltuieli", text: "Abonamentele se adună silențios. Câte plătești? Câte folosești cu adevărat?"),
            .init(emoji: "🛒", category: "Cheltuieli", text: "Cumpărăturile cu lista fac economii reale. Impulsul de la raft costă în medie 30% extra."),
            .init(emoji: "🗺️", category: "Obiective", text: "Un obiectiv fără termen limită e un vis. Cu dată și sumă exactă, devine un plan."),
            .init(emoji: "🛡️", category: "Protecție", text: "Asigurarea PAD (locuință) e sub 100 RON/an. Fără ea, un cutremur îți lasă rate fără casă."),
            .init(emoji: "📊", category: "Context RO", text: "Pilonul II de pensii e banii tăi. Verifică soldul pe platforma administratorului."),
            .init(emoji: "🏛️", category: "Context RO", text: "Depozitele bancare RO sunt garantate până la 100.000 EUR prin FGDB."),
            .init(emoji: "🌱", category: "Investiții", text: "Investițiile nu sunt pentru bogați — sunt pentru oricine poate pune deoparte 100 RON/lună."),
            .init(emoji: "⏳", category: "Investiții", text: "Timing-ul pieței e imposibil pe termen scurt. Timp în piață bate timing-ul de fiecare dată."),
            .init(emoji: "⚖️", category: "Mindset", text: "Finanțele personale sunt 80% psihologie și 20% matematică. Cifrele sunt ușoare — emoțiile nu."),
            .init(emoji: "🌊", category: "Mindset", text: "Un buget urmat 70% din timp e infinit mai bun decât niciunul. Perfecțiunea nu e scopul."),
            .init(emoji: "🎯", category: "Mindset", text: "Cel mai periculos moment: când câștigi mai mult fără să cheltuiești mai mult. Asta e avuție."),
            .init(emoji: "📋", category: "Datorii", text: "BNPL nu e gratuit. Stacking-ul de 'cumpără acum, plătești mai târziu' e cauza nr.1 a spiralei."),
            .init(emoji: "🤝", category: "Datorii", text: "CSALB mediază gratuit între tine și bancă dacă ai dificultăți. E un drept, nu o favoare."),
            .init(emoji: "📉", category: "Investiții", text: "Volatilitatea e normală. Panica în scădere e cauza principală a pierderilor reale."),
            .init(emoji: "💳", category: "Context RO", text: "Cardul de credit cu cashback folosit inteligent = 1-3% randament pe cheltuieli normale. Dar zero dacă nu plătești tot lunar."),
            .init(emoji: "🔄", category: "Investiții", text: "DCA: investești o sumă fixă lunar, indiferent de piață. Elimini stresul și îmbunătățești prețul mediu."),
            .init(emoji: "🪣", category: "Economisire", text: "3 conturi: curent (cheltuieli), economii (urgențe), obiective (vacanță/casă). Separă mental banii."),
            .init(emoji: "🎭", category: "Cheltuieli", text: "Cheltuielile de imagine (haine, gadgeturi pentru impresionat) sunt cele mai puțin satisfăcătoare pe termen lung."),
            .init(emoji: "🔔", category: "Cheltuieli", text: "Dezactivează notificările de la shopuri. Fiecare notificare e un trigger de cumpărătură impulsivă."),
        ]
    }

    // MARK: - Editorial v3 — section 01 SOLOMON SPUNE / 02 OBIECTIV / 03 ISTORIC

    /// Toate abonamentele user-ului — folosit în moment-card "Audit abonamente"
    /// pentru a afișa sub-rows cu fiecare subscription (Netflix/HBO/Spotify, etc.).
    var subscriptions: [Subscription] = []
    /// Goal-ul activ cu cea mai recentă activitate (pentru section 02 OBIECTIV ACTIV)
    var activeGoal: Goal?

    /// Numărul formatat cu separator de mii românesc: "2.847"
    var safeToSpendAmountFormatted: String {
        guard safeToSpendRON > 0 else { return "..." }
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: safeToSpendRON)) ?? "\(safeToSpendRON)"
    }

    /// Formatare sumă RON cu separator de mii: "1.353 RON"
    func formatRON(_ amount: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.usesGroupingSeparator = true
        f.maximumFractionDigits = 0
        return (f.string(from: NSNumber(value: amount)) ?? "\(amount)") + " RON"
    }

    // MARK: - Dependencies

    private var transactionRepo: (any TransactionRepository)?
    private var obligationRepo: (any ObligationRepository)?
    private var subscriptionRepo: (any SubscriptionRepository)?
    private var goalRepo: (any GoalRepository)?
    private var userProfileRepo: (any UserProfileRepository)?

    private let safeToSpendCalc = SafeToSpendCalculator()
    private var momentEngine = MomentEngine()    // recreat cu provider real în configure()
    private let momentTransactionLookbackDays = 180

    // MARK: - Moment history (UserDefaults)

    private static let recentMomentsKey = "ro.solomon.recentMoments.v1"
    private static let maxRecentMoments = 5

    // MARK: - Configuration

    func configure(persistence: SolomonPersistenceController) {
        let ctx = persistence.container.viewContext
        self.transactionRepo  = CoreDataTransactionRepository(context: ctx)
        self.obligationRepo   = CoreDataObligationRepository(context: ctx)
        self.subscriptionRepo = CoreDataSubscriptionRepository(context: ctx)
        self.goalRepo         = CoreDataGoalRepository(context: ctx)
        self.userProfileRepo  = CoreDataUserProfileRepository(context: ctx)

        // Injectăm provider-ul real (MLX dacă e descărcat, Template fallback)
        let llm = ModelDownloadService.shared.makeLLMProvider()
        momentEngine = MomentEngine(llm: llm)

        // Restaurăm istoricul de momente din UserDefaults
        loadRecentMomentsCache()
    }

    // MARK: - Load

    func load() async {
        let profile = try? userProfileRepo?.fetchProfile()
        userName = profile?.demographics.name ?? "prietene"
        greetingText = greetingForCurrentHour()
        hasUnreadAlert = false

        // Lansăm budget și moment concurent:
        // refreshBudget e rapid (CoreData sync), refreshMoment suspendă pe LLM inference.
        // Cu async let, bugetul apare în UI fără să aștepte inferența LLM.
        // Load subscriptions + active goal pentru editorial v3 layout
        subscriptions = (try? subscriptionRepo?.fetchAll()) ?? []
        activeGoal = (try? goalRepo?.fetchAll())?.first

        async let budget: Void = refreshBudget(profile: profile)
        async let moment: Void = refreshMoment(profile: profile)
        await budget
        await moment

        // Limite depășite contribuie și ele la unread badge
        if !categoryLimitWarnings.isEmpty {
            hasUnreadAlert = true
        }
    }

    // MARK: - Budget calculation

    private func refreshBudget(profile: UserProfile?) async {
        guard let txRepo = transactionRepo else {
            safeToSpendFormatted = "—"
            diagnostic = nil
            return
        }

        guard let profile else {
            safeToSpendFormatted = "Adaugă date"
            perDayFormatted = "Setează profilul în Setări"
            safeToSpendStatus = "—"
            paydayDateFormatted = "—"
            diagnostic = nil
            return
        }

        let paydayDay: Int
        switch profile.financials.salaryFrequency {
        case .monthly(let day): paydayDay = day
        case .bimonthly(_, let secondDay): paydayDay = secondDay
        case .variable: paydayDay = 28
        }
        let daysUntilNext = daysUntilDayOfMonth(paydayDay)

        // Venit lunar: salariu + venit secundar dacă există
        let salaryMid = profile.financials.salaryRange.midpointRON
        let secondaryIncome = profile.financials.hasSecondaryIncome
            ? Int(profile.financials.secondaryIncomeAvg?.amount ?? 0)
            : 0
        let totalMonthlyIncome = salaryMid + secondaryIncome

        let lastPaydayDate = lastPaydayDate(payDay: paydayDay)
        let spentSincePayday = (try? txRepo.fetch(from: lastPaydayDate, to: Date()))?
            .filter { $0.isOutgoing }
            .reduce(0) { $0 + $1.amount.amount } ?? 0
        let estimatedBalance = max(0, totalMonthlyIncome - spentSincePayday)

        let obligations = (try? obligationRepo?.fetchAll()) ?? []
        let obligationsRemaining = obligations.filter { o in
            let today = Calendar.current.component(.day, from: Date())
            if paydayDay > today {
                return o.dayOfMonth > today && o.dayOfMonth <= paydayDay
            } else {
                return o.dayOfMonth > today || o.dayOfMonth <= paydayDay
            }
        }.reduce(0) { $0 + $1.amount.amount }

        // Goals: contribuție lunară necesară dedusă din safe-to-spend
        let goals = (try? goalRepo?.fetchAll()) ?? []
        let goalsMonthlySaving = GoalBudgetContribution().totalMonthlySaving(for: goals)

        let cal = Calendar.current
        let from30 = cal.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        let last30 = (try? txRepo.fetch(from: from30, to: Date()))?
            .filter { $0.isOutgoing } ?? []
        let velocity = last30.isEmpty ? 0 : last30.reduce(0) { $0 + $1.amount.amount } / 30

        // FAZA C5: pasăm venitul declarat ca referință → isTight devine relativ
        // Goals sunt tratate ca obligații soft (contribuție lunară necesară)
        let budget = safeToSpendCalc.calculate(
            currentBalance: Money(estimatedBalance),
            obligationsRemaining: Money(obligationsRemaining + goalsMonthlySaving),
            daysUntilNextPayday: daysUntilNext,
            velocityRONPerDay: Money(velocity),
            monthlyIncomeReference: Money(totalMonthlyIncome)
        )

        safeToSpendFormatted = RomanianMoneyFormatter.format(budget.availableAfterObligations)
        perDayFormatted = "≈ \(budget.availablePerDay.amount) RON/zi · \(daysUntilNext) zile rămase"
        isBudgetTight = budget.isTight

        // v4 hero card properties
        safeToSpendRON      = max(0, Int(budget.availableAfterObligations.amount))
        perDayRON           = max(0, Int(budget.availablePerDay.amount))
        spentThisMonthRON   = Int(spentSincePayday)
        daysUntilPayday     = daysUntilNext
        paydayDateFormatted = formatPaydayDate(paydayDay: paydayDay)
        safeToSpendStatus   = budget.isTight ? "ATENȚIE" : "SIGUR"

        // ── Zile Solomon (Age of Money equivalent) ──────────────────────
        if perDayRON > 0 {
            financialSafetyDays = safeToSpendRON / perDayRON
        } else {
            financialSafetyDays = daysUntilNext
        }
        safetyDaysTier = {
            switch financialSafetyDays {
            case ..<7:  return .danger
            case 7..<15: return .caution
            case 15..<30: return .stable
            default:    return .free
            }
        }()

        // ── "Când rămân fără bani" ────────────────────────────────────
        let daysUntilZero = perDayRON > 0 ? safeToSpendRON / perDayRON : daysUntilNext
        if daysUntilZero <= 0 {
            zeroBalanceSentence = "Rezerva disponibilă e aproape de zero."
        } else if daysUntilZero < daysUntilNext {
            // Calculăm data exactă
            let cal = Calendar.current
            let zeroDate = cal.date(byAdding: .day, value: daysUntilZero, to: Date()) ?? Date()
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "ro_RO")
            fmt.dateFormat = "d MMMM"
            let dateStr = fmt.string(from: zeroDate)
            zeroBalanceSentence = "La ritmul curent, rezerva ajunge la 0 pe \(dateStr)."
        } else {
            zeroBalanceSentence = "Rezerva acoperă până la salariul următor. 👍"
        }

        // Sfatul zilei e determinist — se schimbă zilnic
        dailyTip = DailyTip.today

        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        let previousMonthDate = cal.date(byAdding: .month, value: -1, to: monthStart) ?? Date()
        let previousMonthStart = cal.date(from: cal.dateComponents([.year, .month], from: previousMonthDate)) ?? previousMonthDate
        let previousMonthEnd = cal.date(byAdding: .second, value: -1, to: monthStart) ?? monthStart

        let monthlyTxs = (try? txRepo.fetch(from: monthStart, to: Date()))?.filter { $0.isOutgoing } ?? []
        let previousMonthTxs = (try? txRepo.fetch(from: previousMonthStart, to: previousMonthEnd))?.filter { $0.isOutgoing } ?? []

        let spentByCategory: [TransactionCategory: Int] = monthlyTxs.reduce(into: [:]) { acc, tx in
            acc[tx.category, default: 0] += Int(tx.amount.amount)
        }

        let limitsStore = CategoryLimitsStore.shared
        if limitsStore.limits.isEmpty {
            categoryLimitWarnings = []
        } else {
            categoryLimitWarnings = limitsStore.limits.compactMap { (cat, limit) in
                let spent = spentByCategory[cat] ?? 0
                let warning = CategoryLimitWarning(category: cat, spentRON: spent, limitRON: limit)
                return warning.isNear ? warning : nil
            }.sorted { $0.spentPercent > $1.spentPercent }
        }

        diagnostic = buildDiagnostic(
            monthlyIncome: totalMonthlyIncome,
            currentMonthTxs: monthlyTxs,
            previousMonthTxs: previousMonthTxs,
            obligations: obligations,
            goals: goals,
            goalsMonthlySaving: goalsMonthlySaving,
            obligationsRemaining: obligationsRemaining,
            safeToSpend: safeToSpendRON,
            perDay: perDayRON,
            daysUntilPayday: daysUntilNext,
            categoryWarnings: categoryLimitWarnings
        )
    }

    private func buildDiagnostic(
        monthlyIncome: Int,
        currentMonthTxs: [SolomonCore.Transaction],
        previousMonthTxs: [SolomonCore.Transaction],
        obligations: [Obligation],
        goals: [Goal],
        goalsMonthlySaving: Int,
        obligationsRemaining: Int,
        safeToSpend: Int,
        perDay: Int,
        daysUntilPayday: Int,
        categoryWarnings: [CategoryLimitWarning]
    ) -> SolomonDiagnostic {
        let currentSpent = currentMonthTxs.reduce(0) { $0 + $1.amount.amount }
        let previousSpent = previousMonthTxs.reduce(0) { $0 + $1.amount.amount }
        let obligationsMonthly = obligations.reduce(0) { $0 + $1.amount.amount }
        let previousByCategory = Dictionary(grouping: previousMonthTxs, by: { $0.category })
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
        let currentByCategory = Dictionary(grouping: currentMonthTxs, by: { $0.category })
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
        let topCategory = currentByCategory.sorted { $0.value > $1.value }.first
        let applePayCount = currentMonthTxs.filter { $0.source == .applePayShortcut || $0.source == .notificationParsed }.count
        let bankCount = currentMonthTxs.filter { $0.source == .bankConnection }.count
        let manualCount = currentMonthTxs.filter { $0.source == .manualEntry }.count
        let otherSourceCount = max(0, currentMonthTxs.count - applePayCount - bankCount - manualCount)
        let dataSourceBreakdown = [
            "Apple Pay \(applePayCount)",
            "Manual \(manualCount)",
            "Bancă \(bankCount)",
            "Altele \(otherSourceCount)"
        ].joined(separator: " · ")
        let dataCoverage: (label: String, detail: String, nextStep: String) = {
            if bankCount > 0 {
                return (
                    "ridicată",
                    "Ai sursă bancară activă. Diagnosticul e apropiat de realitate.",
                    "Continuă cu obiceiul actual; dacă vrei mai multă claritate, completează și intrările manuale."
                )
            }
            if applePayCount > 0 && manualCount > 0 {
                return (
                    "parțială bună",
                    "Am combinație de Apple Pay + manual. Văd ce contează, dar nu toate fluxurile.",
                    "Activează bank sync sau menține intrarea manuală constantă pentru a acoperi cheltuielile recurente."
                )
            }
            if applePayCount > 0 {
                return (
                    "parțială Apple Pay",
                    "Văd plățile principale din Apple Pay, util pentru impulsuri curente.",
                    "Adaugă manual plata facturilor, transferurile și orice cash-out."
                )
            }
            if manualCount > 0 {
                return (
                    "manuală",
                    "Mă bazez pe ce introduci manual. Cu cât notezi mai constant, cu atât devine mai relevant.",
                    "Ține intrările la zi cel puțin 5 zile pe săptămână."
                )
            }
            return (
                "insuficientă",
                "Nu există suficient context pe ultimele luni. Predicțiile sunt orientative.",
                "Pornește întâi Apple Pay Shortcut, apoi sincronizează o bancă."
            )
        }()
        let pattern = PatternDetector().detect(transactions: currentMonthTxs, windowDays: 30)

        let moneyDestination: DiagnosticSignal = {
            guard let (category, amount) = topCategory, currentSpent > 0 else {
                return DiagnosticSignal(
                    title: "Unde se duc banii",
                    value: "Date insuficiente",
                    caption: "Mai am nevoie de câteva tranzacții ca să citesc ritmul lunii.",
                    systemIcon: "chart.pie.fill",
                    accent: .blue
                )
            }
            let pct = Int(Double(amount) / Double(currentSpent) * 100)
            return DiagnosticSignal(
                title: "Unde se duc banii",
                value: "\(category.displayNameRO)",
                caption: "\(formatRON(amount)) · \(pct)% din cheltuielile lunii.",
                systemIcon: "chart.pie.fill",
                accent: .blue
            )
        }()

        let monthlyRisk: DiagnosticSignal = {
            if safeToSpend <= 0 {
                return DiagnosticSignal(
                    title: "Risc luna asta",
                    value: "Presiune mare",
                    caption: "Marja personală e consumată. Prioritatea este cashflow-ul până la salariu.",
                    systemIcon: "exclamationmark.triangle.fill",
                    accent: .rose
                )
            }
            if perDay < 50 || safeToSpend < obligationsRemaining {
                return DiagnosticSignal(
                    title: "Risc luna asta",
                    value: "Marjă strânsă",
                    caption: "\(formatRON(safeToSpend)) spațiu de respirație pentru \(daysUntilPayday) zile.",
                    systemIcon: "speedometer",
                    accent: .amber
                )
            }
            return DiagnosticSignal(
                title: "Risc luna asta",
                value: "Sub control",
                caption: "Ritmul curent lasă \(formatRON(safeToSpend)) după obligații.",
                systemIcon: "checkmark.seal.fill",
                accent: .mint
            )
        }()

        let runawayCategory: DiagnosticSignal = {
            if let warning = categoryWarnings.first {
                return DiagnosticSignal(
                    title: "Categorie sub presiune",
                    value: warning.category.displayNameRO,
                    caption: "\(warning.spentRON)/\(warning.limitRON) RON · \(warning.spentPercent)% din limită.",
                    systemIcon: warning.isExceeded ? "flame.fill" : "gauge.with.dots.needle.67percent",
                    accent: warning.isExceeded ? .rose : .amber
                )
            }
            if let (category, amount) = topCategory,
               let previous = previousByCategory[category],
               previous > 0,
               amount > Int(Double(previous) * 1.25) {
                let growth = Int((Double(amount - previous) / Double(previous)) * 100)
                return DiagnosticSignal(
                    title: "Categorie sub presiune",
                    value: category.displayNameRO,
                    caption: "Urcă cu \(growth)% față de luna trecută. Aici se rupe disciplina.",
                    systemIcon: "arrow.up.right.circle.fill",
                    accent: .amber
                )
            }
            if let spike = pattern.frequencySpikes.first {
                return DiagnosticSignal(
                    title: "Categorie sub presiune",
                    value: spike.category.displayNameRO,
                    caption: "\(spike.countLast7Days) tranzacții în 7 zile · proiecție \(formatRON(spike.monthlyProjection.amount))/lună.",
                    systemIcon: "repeat.circle.fill",
                    accent: .amber
                )
            }
            return DiagnosticSignal(
                title: "Categorie sub presiune",
                value: "Nicio alarmă",
                caption: "Nu văd încă o categorie care scapă clar de sub control.",
                systemIcon: "circle.grid.2x2.fill",
                accent: .mint
            )
        }()

        let goalRisk: DiagnosticSignal = {
            let activeGoals = goals.filter { !$0.isReached }
            guard !activeGoals.isEmpty else {
                return DiagnosticSignal(
                    title: "Obiectiv vulnerabil",
                    value: "Niciun obiectiv activ",
                    caption: "Fără țintă, banii tind să curgă către impulsuri mici.",
                    systemIcon: "target",
                    accent: .violet
                )
            }
            let calculator = GoalBudgetContribution()
            let ranked = activeGoals
                .map { goal in (goal, calculator.monthlyRequired(for: goal)) }
                .sorted { $0.1 > $1.1 }
            guard let (goal, required) = ranked.first else {
                return DiagnosticSignal(
                    title: "Obiectiv vulnerabil",
                    value: "Pe ritm",
                    caption: "Obiectivele active nu pun presiune mare luna asta.",
                    systemIcon: "target",
                    accent: .mint
                )
            }
            let name = goal.destination ?? goal.kind.displayNameRO
            let incomeShare = monthlyIncome > 0 ? Double(required) / Double(monthlyIncome) : 0
            let accent: DiagnosticAccent = required > safeToSpend || incomeShare > 0.25 ? .rose : .amber
            let caption = required > safeToSpend
                ? "Cere \(formatRON(required))/lună, peste marja disponibilă de azi."
                : "Cere \(formatRON(required))/lună ca să rămână realist."
            return DiagnosticSignal(
                title: "Obiectiv vulnerabil",
                value: name,
                caption: caption,
                systemIcon: "flag.checkered",
                accent: accent
            )
        }()

        let vulnerability: DiagnosticSignal = {
            let smallTxs = currentMonthTxs.filter { $0.amount.amount <= 50 }
            let smallTotal = smallTxs.reduce(0) { $0 + $1.amount.amount }
            if smallTxs.count >= 12 && smallTotal >= max(250, currentSpent / 5) {
                return DiagnosticSignal(
                    title: "Vulnerabilitate personală",
                    value: "Cheltuiala repetată mică",
                    caption: "\(smallTxs.count) tranzacții mici au strâns \(formatRON(smallTotal)). Nu achizițiile mari te apasă, ci ritmul mărunt.",
                    systemIcon: "smallcircle.filled.circle.fill",
                    accent: .amber
                )
            }
            if pattern.weekendSpike.isSignificant {
                let ratio = String(format: "%.1f", pattern.weekendSpike.ratio)
                return DiagnosticSignal(
                    title: "Vulnerabilitate personală",
                    value: "Weekendul scumpește luna",
                    caption: "Cheltuiești \(ratio)x mai mult în weekend. Acolo se comprimă spațiul de respirație.",
                    systemIcon: "calendar.badge.clock",
                    accent: .amber
                )
            }
            if let top = pattern.topCategories.first, top.fractionOfTotal >= 0.40 {
                return DiagnosticSignal(
                    title: "Vulnerabilitate personală",
                    value: "Concentrare pe \(top.category.displayNameRO)",
                    caption: "O singură categorie ia \(Int(top.fractionOfTotal * 100))% din lună. Merită controlată înainte să devină reflex.",
                    systemIcon: "scope",
                    accent: .blue
                )
            }
            return DiagnosticSignal(
                title: "Vulnerabilitate personală",
                value: "Ritm echilibrat",
                caption: "Nu văd o vulnerabilitate dominantă. Continuă să păstrezi claritatea pe cheltuielile mici.",
                systemIcon: "waveform.path.ecg",
                accent: .mint
            )
        }()

        let actionToday: String = {
            if monthlyRisk.accent == .rose {
                return "Azi oprește orice cheltuială non-esențială peste 100 RON și păstrează marja pentru obligații."
            }
            if runawayCategory.accent == .rose || runawayCategory.accent == .amber {
                return "Azi pune un plafon mental pe \(runawayCategory.value) și amână următoarea cumpărătură din categoria asta."
            }
            if goalRisk.accent == .rose {
                return "Azi ajustează obiectivul vulnerabil: ori reduci ținta, ori muți o sumă mică automat."
            }
            if vulnerability.accent == .amber {
                return "Azi taie o tranzacție mică repetată. Nu pentru sumă, ci pentru controlul ritmului."
            }
            return "Azi păstrează ritmul: verifică soldul disponibil înainte de prima cumpărătură impulsivă."
        }()

        let spentDelta: String = {
            guard previousSpent > 0 else { return "fără reper luna trecută" }
            let diff = currentSpent - previousSpent
            let pct = Int((Double(abs(diff)) / Double(previousSpent)) * 100)
            if diff > 0 { return "cu \(pct)% peste luna trecută" }
            if diff < 0 { return "cu \(pct)% sub luna trecută" }
            return "egal cu luna trecută"
        }()

        let status: (String, DiagnosticAccent, String, String) = {
            if monthlyRisk.accent == .rose || goalRisk.accent == .rose {
                return (
                    "ATENȚIE",
                    .rose,
                    "Claritate cu presiune",
                    "Luna are bani, dar marja personală e fragilă. Solomon ar reduce impulsurile și ar proteja obligațiile."
                )
            }
            if runawayCategory.accent == .amber || vulnerability.accent == .amber {
                return (
                    "DE URMĂRIT",
                    .amber,
                    "Ritmul cere disciplină",
                    "Nu e criză, dar există o scurgere clară. Câștigi spațiu de respirație dacă intervii azi."
                )
            }
            return (
                "STABIL",
                .mint,
                "Luna e sub control",
                "Ai claritate bună, ritm sănătos și destulă marjă pentru decizii calme."
            )
        }()

        let report = [
            DiagnosticReportPoint(label: "Venit", value: monthlyIncome > 0 ? formatRON(monthlyIncome) : "neclar"),
            DiagnosticReportPoint(label: "Cheltuieli", value: "\(formatRON(currentSpent)) · \(spentDelta)"),
            DiagnosticReportPoint(label: "Obligații", value: "\(formatRON(obligationsMonthly))/lună · \(formatRON(obligationsRemaining)) rămase"),
            DiagnosticReportPoint(label: "Obiective", value: goals.isEmpty ? "niciun obiectiv activ" : "\(goals.count) active · \(formatRON(goalsMonthlySaving))/lună"),
            DiagnosticReportPoint(label: "Risc", value: monthlyRisk.value)
        ]

        return SolomonDiagnostic(
            statusLabel: status.0,
            accent: status.1,
            headline: status.2,
            summary: status.3,
            dataCoverageLabel: dataCoverage.label,
            dataCoverageDetail: dataCoverage.detail,
            dataSourceBreakdown: dataSourceBreakdown,
            dataCoverageNextStep: dataCoverage.nextStep,
            moneyDestination: moneyDestination,
            monthlyRisk: monthlyRisk,
            runawayCategory: runawayCategory,
            goalRisk: goalRisk,
            vulnerability: vulnerability,
            actionToday: actionToday,
            monthlyReport: report
        )
    }

    // MARK: - Moment generation

    private func refreshMoment(profile: UserProfile?) async {
        guard let txRepo = transactionRepo else { return }
        isLoadingMoment = true
        defer { isLoadingMoment = false }

        // Construim snapshot
        let lookbackStart = Calendar.current.date(
            byAdding: .day,
            value: -momentTransactionLookbackDays,
            to: Date()
        ) ?? Date()
        let transactions = (try? txRepo.fetch(from: lookbackStart, to: Date())) ?? []
        let obligations = (try? obligationRepo?.fetchAll()) ?? []
        let subscriptions = (try? subscriptionRepo?.fetchAll()) ?? []
        let goals = (try? goalRepo?.fetchAll()) ?? []

        let snapshot = MomentEngine.Snapshot(
            userProfile: profile,
            transactions: transactions,
            obligations: obligations,
            subscriptions: subscriptions,
            goals: goals
        )

        // Verifică ce moment ar fi selectat (pentru unread badge + push critic)
        let selectedType = momentEngine.selectedType(snapshot: snapshot)

        // Cooldown check — evităm generarea aceluiași tip de moment la fiecare deschidere
        let cooldown = MomentCooldownManager.shared
        if let type = selectedType, cooldown.isOnCooldown(type) {
            // Tipul e pe cooldown: nu regenerăm, nu setăm badge
            hasUnreadAlert = false
            return
        }

        hasUnreadAlert = selectedType == .spiralAlert || selectedType == .upcomingObligation || selectedType == .payday

        do {
            if let output = try await momentEngine.generateBestMoment(snapshot: snapshot) {
                let dm = DisplayMoment.from(output)
                currentMoment = dm
                // Înregistrăm afișarea → pornește cooldown-ul
                if let type = selectedType {
                    cooldown.record(type)
                }
                // Bridge → ChatViewModel știe ce a detectat Solomon azi
                TodayContextBridge.shared.detectedToday = TodayContextBridge.DetectedMoment(
                    typeRaw: dm.momentTypeRaw,
                    title: dm.title,
                    detectedAt: .now
                )
                // Push critic dacă app e în foreground și momentul e urgency-high
                if let type = selectedType, isCriticalMomentType(type) {
                    await BackgroundTaskService.shared.sendPushNotification(for: type)
                }
                // Salvăm în history
                appendToRecentMoments(dm)
            } else {
                currentMoment = nil
            }
        } catch {
            // Fallback: arătăm un moment static minim cu greeting-ul
            currentMoment = nil
            Logger.moments.error("Moment generation failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Helpers

    private func formatPaydayDate(paydayDay: Int) -> String {
        let cal = Calendar.current
        let today = cal.component(.day, from: Date())
        // FAZA A2: safeDate clamp-uiește dacă paydayDay > zilele lunii
        let referenceDate: Date = paydayDay <= today
            ? (cal.date(byAdding: .month, value: 1, to: Date()) ?? Date())
            : Date()
        let date = cal.safeDate(dayOfMonth: paydayDay, in: referenceDate)
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ro_RO")
        fmt.dateFormat = "d MMM"
        return fmt.string(from: date)
    }

    private func daysUntilDayOfMonth(_ targetDay: Int) -> Int {
        let cal = Calendar.current
        let today = cal.component(.day, from: Date())
        let daysInThisMonth = cal.range(of: .day, in: .month, for: Date())?.count ?? 30
        // FAZA A2: clamp targetDay la zilele disponibile (29/30/31 → 28/30 după lună)
        let clampedTarget = min(targetDay, daysInThisMonth)
        if clampedTarget > today {
            return clampedTarget - today
        } else {
            return daysInThisMonth - today + clampedTarget
        }
    }

    private func lastPaydayDate(payDay: Int) -> Date {
        let cal = Calendar.current
        let today = cal.component(.day, from: Date())
        let now = Date()
        // FAZA A2: safeDate clamp-uiește la ultima zi a lunii dacă payDay > daysInMonth
        if today >= payDay {
            return cal.safeDate(dayOfMonth: payDay, in: now)
        } else {
            let lastMonth = cal.date(byAdding: .month, value: -1, to: now) ?? now
            return cal.safeDate(dayOfMonth: payDay, in: lastMonth)
        }
    }

    private func greetingForCurrentHour() -> String {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 5..<12:  return "Bună dimineața"
        case 12..<18: return "Bună ziua"
        case 18..<22: return "Bună seara"
        default:      return "Salut"
        }
    }

    /// True pentru momentele care justifică o notificare push chiar dacă app-ul e foreground.
    private func isCriticalMomentType(_ type: MomentType) -> Bool {
        switch type {
        case .spiralAlert, .upcomingObligation: return true
        default: return false
        }
    }

    // MARK: - Moment history cache

    /// Struct minimal Codable pentru persistare în UserDefaults.
    /// (DisplayMoment conține Color care nu e Codable direct.)
    private struct CachedMoment: Codable {
        let id: UUID
        let momentTypeRaw: String
        let title: String
        let subtitle: String
        let llmResponse: String
        let generatedAt: Date
        let systemIconName: String
        let badge: String?
    }

    private func appendToRecentMoments(_ moment: DisplayMoment) {
        var history = recentMoments
        // Evităm duplicate consecutive (același titlu + aceeași zi)
        if let last = history.first, last.title == moment.title { return }
        history.insert(moment, at: 0)
        if history.count > Self.maxRecentMoments {
            history = Array(history.prefix(Self.maxRecentMoments))
        }
        recentMoments = history
        saveRecentMomentsCache(history)
    }

    private func loadRecentMomentsCache() {
        guard let data = UserDefaults.standard.data(forKey: Self.recentMomentsKey),
              let cached = try? JSONDecoder().decode([CachedMoment].self, from: data)
        else { return }
        recentMoments = cached.map { c in
            DisplayMoment(
                id: c.id,
                momentTypeRaw: c.momentTypeRaw,
                title: c.title,
                subtitle: c.subtitle,
                llmResponse: c.llmResponse,
                generatedAt: c.generatedAt,
                systemIconName: c.systemIconName,
                badge: c.badge
            )
        }
    }

    private func saveRecentMomentsCache(_ moments: [DisplayMoment]) {
        let cached = moments.map { m in
            CachedMoment(
                id: m.id,
                momentTypeRaw: m.momentTypeRaw,
                title: m.title,
                subtitle: m.subtitle,
                llmResponse: m.llmResponse,
                generatedAt: m.generatedAt,
                systemIconName: m.systemIconName,
                badge: m.badge
            )
        }
        guard let data = try? JSONEncoder().encode(cached) else { return }
        UserDefaults.standard.set(data, forKey: Self.recentMomentsKey)
    }
}
