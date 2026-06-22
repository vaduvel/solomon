import Foundation
import CoreData
import UserNotifications
import SolomonCore
import SolomonStorage
import SolomonAnalytics
import SolomonLLM

// MARK: - Solomon Coach Layer

private struct SolomonCoachSnapshot {
    let days: Int
    let monthlyIncome: Int
    let incomeInWindow: Int
    let spent: Int
    let obligationsMonthly: Int
    let obligationsDue: [String]
    let goals: [Goal]
    let goalsMonthlySaving: Int
    let topCategory: TransactionCategory?
    let topCategoryAmount: Int
    let topCategoryPreviousAmount: Int
    let topMerchant: String?
    let smallExpenseCount: Int
    let smallExpenseTotal: Int
    let categoryLimitPressure: [String]
    let safeMargin: Int
    let pressureRatio: Double
    let dataCoverageLabel: String
    let dataCoverageDetail: String
    let dataSourceBreakdown: String
}

private enum SolomonCoachVulnerability: String {
    case smallRecurring = "small_recurring"
    case heavyObligations = "heavy_obligations"
    case irregularIncome = "irregular_income"
    case goalsWithoutContribution = "goals_without_contribution"
    case cashflowPressure = "cashflow_pressure"

    var title: String {
        switch self {
        case .smallRecurring: return "cheltuieli mici repetate"
        case .heavyObligations: return "obligații prea mari"
        case .irregularIncome: return "venit neregulat sau neclar"
        case .goalsWithoutContribution: return "obiective fără contribuție"
        case .cashflowPressure: return "cashflow tensionat"
        }
    }

    var lesson: String {
        switch self {
        case .smallRecurring:
            return "Vulnerabilitatea nu este achiziția mare, ci frecvența mică. 25 RON repetați des creează presiune fără să pară o decizie importantă."
        case .heavyObligations:
            return "Obligațiile fixe îți mănâncă marja personală înainte să înceapă luna. Când ele trec de zona confortabilă, libertatea zilnică scade."
        case .irregularIncome:
            return "Venitul neregulat cere reguli mai simple, nu mai mult optimism. Ai nevoie de tampon, praguri și decizii luate pe media prudentă."
        case .goalsWithoutContribution:
            return "Un obiectiv fără contribuție lunară rămâne o dorință. Ritmul mic, repetat, bate intenția mare amânată."
        case .cashflowPressure:
            return "Cashflow-ul tensionat nu înseamnă neapărat venit mic. Înseamnă că banii intră și ies într-un ritm care lasă prea puțin spațiu de respirație."
        }
    }

    var action: String {
        switch self {
        case .smallRecurring:
            return "Azi pune o limită de 70 RON pentru cumpărături mici și notează manual orice tranzacție sub 50 RON."
        case .heavyObligations:
            return "Azi listează primele 3 obligații fixe și marchează una pe care o poți renegocia, reduce sau anula luna asta."
        case .irregularIncome:
            return "Azi setează regula de bază: toate deciziile pornesc de la venitul prudent, nu de la luna cea mai bună."
        case .goalsWithoutContribution:
            return "Azi transferă o sumă mică spre obiectiv sau setează un reminder lunar pentru contribuția minimă."
        case .cashflowPressure:
            return "Azi amână 24 de ore orice cumpărătură neesențială și protejează marja personală rămasă."
        }
    }

    var contextualTip: String {
        switch self {
        case .smallRecurring:
            return "Cheltuielile mici sunt cele mai greu de simțit și cele mai ușor de repetat. Claritatea apare când le pui o limită zilnică, nu când promiți vag că vei fi atent."
        case .heavyObligations:
            return "Obligațiile fixe trebuie privite ca presiune lunară înainte de orice buget de dorințe. Marja personală începe după ele, nu înainte."
        case .irregularIncome:
            return "Venitul neregulat se administrează cu un venit prudent de referință. Lunile bune construiesc tamponul; lunile slabe îl folosesc."
        case .goalsWithoutContribution:
            return "Obiectivele au nevoie de ritm, nu doar de intenție. O contribuție mică recurentă creează mai mult progres decât o decizie mare amânată."
        case .cashflowPressure:
            return "Cashflow-ul sănătos înseamnă spațiu de respirație între bani intrați și bani ieșiți. Când spațiul se îngustează, deciziile mici devin importante."
        }
    }

    static func from(raw: String?) -> SolomonCoachVulnerability? {
        guard let raw else { return nil }
        let normalized = raw
            .lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "ro_RO"))
            .replacingOccurrences(of: " ", with: "_")
        return allCases.first { vulnerability in
            normalized == vulnerability.rawValue ||
            normalized.contains(vulnerability.rawValue) ||
            normalized.contains(vulnerability.title.folding(options: .diacriticInsensitive, locale: Locale(identifier: "ro_RO")).replacingOccurrences(of: " ", with: "_"))
        }
    }
}

extension SolomonCoachVulnerability: CaseIterable {}

private enum SolomonCoachMemory {
    private static let vulnerabilityKey = "solomon.coach.vulnerability"
    private static let updatedAtKey = "solomon.coach.vulnerability.updatedAt"

    static var vulnerability: SolomonCoachVulnerability? {
        SolomonCoachVulnerability(rawValue: UserDefaults.standard.string(forKey: vulnerabilityKey) ?? "")
    }

    static var label: String {
        vulnerability?.title ?? "încă neclară"
    }

    static func save(_ vulnerability: SolomonCoachVulnerability) {
        UserDefaults.standard.set(vulnerability.rawValue, forKey: vulnerabilityKey)
        UserDefaults.standard.set(Date(), forKey: updatedAtKey)
    }
}

// MARK: - LLMToolExecutor
//
// Execută tool call-urile generate de LLM contra CoreData.
// Returnează string scurt care intră înapoi în conversație ca context.

@MainActor
final class LLMToolExecutor {

    private let ctx: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.ctx = context
    }

    func execute(_ call: AgentToolCall) async -> String {
        if LLMAgentTool.requiresConfirmation(call.name), !isToolCallConfirmed(call.params) {
            return "[Eroare] Acțiunea \"\(call.name)\" este critică și necesită confirmare explicită. Reîncearc-o cu \"confirm\": true."
        }
        switch call.name {
        case "query_transactions": return queryTransactions(call.params)
        case "add_transaction":    return addTransaction(call.params)
        case "update_goal":        return updateGoal(call.params)
        case "query_goals":        return queryGoals()
        case "analyze_spending":   return analyzeSpending(call.params)
        case "get_goal_scenarios": return getGoalScenarios(call.params)
        case "forecast_balance":   return forecastBalance()
        case "create_goal":        return createGoal(call.params)
        case "set_budget_limit":   return setBudgetLimit(call.params)
        case "get_category_limits": return getCategoryLimits()
        case "clear_category_limit": return clearCategoryLimit(call.params)
        case "get_cashflow_summary": return getCashflowSummary(call.params)
        case "get_financial_snapshot": return getFinancialSnapshot(call.params)
        case "get_data_coverage": return getDataCoverage(call.params)
        case "analyze_budget": return analyzeBudget(call.params)
        case "detect_risk": return detectRisk(call.params)
        case "suggest_action": return suggestAction(call.params)
        case "education_tip": return educationTip(call.params)
        case "monthly_report": return monthlyReport(call.params)
        case "run_coach_flow": return runCoachFlow(call.params)
        case "query_bank_connections": return queryBankConnections()
        case "sync_bank_connections": return await syncBankConnections(call.params)
        case "disconnect_bank": return await disconnectBank(call.params)
        case "schedule_reminder":  return scheduleReminder(call.params)
        case "add_obligation":     return addObligation(call.params)
        case "delete_transaction": return deleteTransactionSafe(call.params)
        case "consult_advisor":    return consultAdvisor(call.params)
        case "couple_check_in":    return coupleCheckIn(call.params)
        default:                   return "Tool necunoscut: \(call.name)"
        }
    }

    private func isToolCallConfirmed(_ params: [String: Any]) -> Bool {
        if let value = params["confirm"] as? Bool { return value }
        if let value = params["confirmed"] as? Bool { return value }
        if let raw = params["confirm"] as? String {
            let lower = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            return lower == "true" || lower == "da" || lower == "yes" || lower == "confirm"
        }
        if let raw = params["confirmed"] as? String {
            let lower = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            return lower == "true" || lower == "da" || lower == "yes" || lower == "confirm"
        }
        return false
    }

    // MARK: - query_transactions

    private func queryTransactions(_ params: [String: Any]) -> String {
        let days     = params["days"] as? Int ?? 30
        let catQuery = (params["category"] as? String)?.lowercased()

        let repo  = CoreDataTransactionRepository(context: ctx)
        let from  = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let all   = (try? repo.fetch(from: from, to: Date())) ?? []

        let txs: [Transaction]
        if let cat = catQuery, !cat.isEmpty {
            txs = all.filter {
                $0.direction == .outgoing &&
                (matches(category: $0.category.displayNameRO, query: cat) ||
                 matches(category: $0.merchant, query: cat))
            }
        } else {
            txs = all.filter { $0.direction == .outgoing }
        }

        let total = txs.reduce(0) { $0 + $1.amount.amount }

        // Top 5 merchants după sumă
        let byMerchant = Dictionary(grouping: txs) { $0.merchant ?? $0.category.displayNameRO }
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
            .sorted { $0.value > $1.value }
            .prefix(5)
            .map { "\($0.key): \($0.value) RON" }
            .joined(separator: ", ")

        return """
        [Rezultat query_transactions]
        Perioadă: \(days) zile
        Total cheltuieli: \(total) RON
        Număr tranzacții: \(txs.count)
        Top: \(byMerchant.isEmpty ? "niciuna" : byMerchant)
        """
    }

    // MARK: - add_transaction

    private func addTransaction(_ params: [String: Any]) -> String {
        guard let amountRaw = (params["amount"] as? Double) ?? (params["amount"] as? Int).map(Double.init),
              let merchant  = params["merchant"] as? String,
              amountRaw > 0 else {
            return "[Eroare add_transaction] Parametri lipsă: amount și merchant sunt obligatorii."
        }

        let amount   = Int(amountRaw)
        let catStr   = (params["category"] as? String) ?? ""
        let category = TransactionCategory.allCases.first {
            $0.displayNameRO.lowercased().contains(catStr.lowercased())
        } ?? .unknown

        let tx = Transaction(
            date: Date(),
            amount: Money(amount),
            direction: .outgoing,
            category: category,
            merchant: merchant,
            source: .manualEntry
        )

        let repo = CoreDataTransactionRepository(context: ctx)
        do {
            try repo.save(tx)
            return "[Rezultat add_transaction] Adăugat: \(amount) RON la \(merchant) (\(category.displayNameRO))."
        } catch {
            return "[Eroare add_transaction] Nu am putut salva: \(error.localizedDescription)"
        }
    }

    // MARK: - update_goal

    private func updateGoal(_ params: [String: Any]) -> String {
        guard let goalName = params["goal_name"] as? String,
              let addAmountRaw = (params["add_amount"] as? Double)
                              ?? (params["add_amount"] as? Int).map(Double.init) else {
            return "[Eroare update_goal] Parametri lipsă: goal_name și add_amount."
        }

        let addAmount = Int(addAmountRaw)
        let repo  = CoreDataGoalRepository(context: ctx)
        let goals = (try? repo.fetchAll()) ?? []

        guard var goal = goals.first(where: {
            ($0.destination?.lowercased().contains(goalName.lowercased()) ?? false)
            || $0.kind.displayNameRO.lowercased().contains(goalName.lowercased())
        }) else {
            let names = goals.compactMap { $0.destination ?? $0.kind.displayNameRO }.joined(separator: ", ")
            return "[Eroare update_goal] Obiectivul '\(goalName)' nu există. Disponibile: \(names)"
        }

        let newSaved = goal.amountSaved.amount + addAmount
        goal.amountSaved = Money(newSaved)

        do {
            try repo.save(goal)
            let pct = Int(goal.progressFraction * 100)
            return """
            [Rezultat update_goal] \(goal.destination ?? goal.kind.displayNameRO): \
            +\(addAmount) RON adăugați. Total salvat: \(newSaved) RON / \
            \(goal.amountTarget.amount) RON (\(pct)%).
            """
        } catch {
            return "[Eroare update_goal] \(error.localizedDescription)"
        }
    }

    // MARK: - analyze_spending

    private func analyzeSpending(_ params: [String: Any]) -> String {
        let days = params["days"] as? Int ?? 30
        let repo = CoreDataTransactionRepository(context: ctx)
        let from = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let txs  = (try? repo.fetch(from: from, to: Date())) ?? []

        let report = PatternDetector().detect(transactions: txs, windowDays: days)

        var lines: [String] = ["[Analiză cheltuieli \(days) zile]"]

        // Top categorii
        let topCats = report.topCategories.prefix(5).map {
            "\($0.category.displayNameRO): \($0.totalAmount.amount) RON (\(Int($0.fractionOfTotal * 100))%)" +
            ($0.dominantMerchant.map { " — top: \($0)" } ?? "")
        }
        lines.append("Top categorii: " + topCats.joined(separator: " | "))

        // Frequency spikes
        if !report.frequencySpikes.isEmpty {
            let spikes = report.frequencySpikes.map {
                "\($0.countLast7Days)x \($0.category.displayNameRO)/7 zile → ~\($0.monthlyProjection.amount) RON/lună"
            }.joined(separator: "; ")
            lines.append("Spikes: \(spikes)")
        }

        // Weekend spike
        if report.weekendSpike.isSignificant {
            lines.append(String(format: "Weekend: %.1fx mai mult decât weekday ⚠️", report.weekendSpike.ratio))
        }

        // Temporal clusters
        for cluster in report.temporalClusters.filter({ $0.isStrong }).prefix(2) {
            lines.append("Pattern: \(cluster.description)")
        }

        // ── True Cost Comparator ──────────────────────────────────────
        // Cea mai impactantă categorie comparată cu un echivalent real din viață.
        if let topCat = report.topCategories.first {
            let annual = topCat.totalAmount.amount * 12
            let trueCost = TrueCostComparator.compare(annualRON: annual, category: topCat.category)
            if let tc = trueCost {
                lines.append("Cost anual estimat: \(annual) RON ≈ \(tc)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - get_goal_scenarios

    private func getGoalScenarios(_ params: [String: Any]) -> String {
        let goalName = params["goal_name"] as? String ?? ""
        let repo   = CoreDataGoalRepository(context: ctx)
        let goals  = (try? repo.fetchAll()) ?? []

        guard let goal = goals.first(where: {
            ($0.destination?.lowercased().contains(goalName.lowercased()) ?? false)
            || $0.kind.displayNameRO.lowercased().contains(goalName.lowercased())
            || goalName.isEmpty
        }) else {
            let names = goals.compactMap { $0.destination ?? $0.kind.displayNameRO }.joined(separator: ", ")
            return "[Eroare] Obiectivul '\(goalName)' nu există. Disponibile: \(names)"
        }

        let dest      = goal.destination ?? goal.kind.displayNameRO
        let target    = goal.amountTarget.amount
        let saved     = goal.amountSaved.amount
        let remaining = target - saved
        let cal       = Calendar.current
        let months    = max(1, cal.dateComponents([.month], from: Date(), to: goal.deadline).month ?? 1)
        let required  = max(1, remaining / months)

        // Fetch spending mediu lunar (ultima lună) — heuristic: economii ≈ 10% din cheltuieli
        let txRepo     = CoreDataTransactionRepository(context: ctx)
        let from30     = cal.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        let recent     = (try? txRepo.fetch(from: from30, to: Date()))?.filter { $0.isOutgoing } ?? []
        let spending30 = recent.reduce(0) { $0 + $1.amount.amount }
        let currentPace = spending30 > 0 ? max(0, spending30 / 10) : required / 2

        let monthsAtCurrent = currentPace > 0 ? remaining / currentPace : 999
        let boostedPace     = currentPace * 150 / 100
        let monthsWithBoost = boostedPace > 0 ? remaining / boostedPace : 999

        return """
        [Scenarii obiectiv: \(dest)]
        Țintă: \(target) RON | Strâns: \(saved) RON | Rămân: \(remaining) RON
        Deadline: \(months) luni
        — Ritm necesar: \(required) RON/lună → atingi în \(months) luni
        — Ritm curent estimat: \(currentPace) RON/lună → atingi în ~\(monthsAtCurrent) luni
        — Cu +50% economii: \(boostedPace) RON/lună → atingi în ~\(monthsWithBoost) luni
        """
    }

    // MARK: - forecast_balance

    private func forecastBalance() -> String {
        let txRepo   = CoreDataTransactionRepository(context: ctx)
        let oblRepo  = CoreDataObligationRepository(context: ctx)
        let goalRepo = CoreDataGoalRepository(context: ctx)

        let obligations = (try? oblRepo.fetchAll()) ?? []
        let activeGoals = (try? goalRepo.fetchAll())?.filter { $0.amountSaved.amount < $0.amountTarget.amount } ?? []
        let monthlyObl  = obligations.reduce(0) { $0 + $1.amount.amount }

        // Spending mediu lunar (ultimele 2 luni)
        let cal    = Calendar.current
        let from60 = cal.date(byAdding: .day, value: -60, to: Date()) ?? Date()
        let txs60  = (try? txRepo.fetch(from: from60, to: Date()))?.filter { $0.isOutgoing } ?? []
        let avgMonthly = txs60.isEmpty ? 0 : txs60.reduce(0) { $0 + $1.amount.amount } / 2

        let net = avgMonthly - monthlyObl

        var lines = ["[Proiecție sold]"]
        lines.append("Cheltuieli medii: \(avgMonthly) RON/lună | Obligații: \(monthlyObl) RON/lună")

        for m in [1, 3, 6] {
            let projBalance = net * m
            let riskFlag = projBalance <= 0 ? " ⚠️ risc major" : projBalance < monthlyObl * m ? " ⚠️ risc" : ""
            lines.append("Luna +\(m): sold estimat ~\(projBalance) RON\(riskFlag)")
        }

        // Goal principal
        if let goal = activeGoals.first {
            let dest      = goal.destination ?? goal.kind.displayNameRO
            let remaining = goal.amountTarget.amount - goal.amountSaved.amount
            let goalSaving = max(1, remaining / max(1, cal.dateComponents([.month], from: Date(), to: goal.deadline).month ?? 1))
            let monthsNeeded = goalSaving > 0 ? remaining / goalSaving : 0
            lines.append("Obiectiv '\(dest)': ~\(monthsNeeded) luni la ritmul necesar de \(goalSaving) RON/lună")
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - create_goal

    private func createGoal(_ params: [String: Any]) -> String {
        guard let name = params["name"] as? String, !name.isEmpty,
              let targetRaw = (params["target_amount"] as? Int) ?? (params["target_amount"] as? Double).map(Int.init),
              targetRaw > 0 else {
            return "[Eroare create_goal] Parametri lipsă: name și target_amount sunt obligatorii."
        }
        let deadlineMonths = (params["deadline_months"] as? Int) ?? 12
        let kindStr = (params["kind"] as? String ?? "custom").lowercased()
        let kind = GoalKind.allCases.first {
            $0.rawValue.lowercased() == kindStr || $0.displayNameRO.lowercased().contains(kindStr)
        } ?? .custom
        let deadline = Calendar.current.date(byAdding: .month, value: deadlineMonths, to: Date()) ?? Date()
        let goal = Goal(kind: kind, destination: name, amountTarget: Money(targetRaw), deadline: deadline)
        let repo = CoreDataGoalRepository(context: ctx)
        do {
            try repo.save(goal)
            let required = deadlineMonths > 0 ? targetRaw / deadlineMonths : targetRaw
            return "[Rezultat create_goal] Obiectiv creat: \"\(name)\" — țintă \(targetRaw) RON în \(deadlineMonths) luni (~\(required) RON/lună)."
        } catch {
            return "[Eroare create_goal] Nu am putut crea obiectivul: \(error.localizedDescription)"
        }
    }

    // MARK: - set_budget_limit

    private func setBudgetLimit(_ params: [String: Any]) -> String {
        guard let catStr = params["category"] as? String, !catStr.isEmpty,
              let limitRaw = (params["limit_amount"] as? Int) ?? (params["limit_amount"] as? Double).map(Int.init),
              limitRaw > 0 else {
            return "[Eroare set_budget_limit] Parametri lipsă: category și limit_amount sunt obligatorii."
        }
        let category = resolveCategory(catStr)
        guard let category else {
            let available = TransactionCategory.allCases.map { $0.displayNameRO }.joined(separator: ", ")
            return "[Eroare set_budget_limit] Categorie necunoscută: \"\(catStr)\". Disponibile: \(available)"
        }
        CategoryLimitsStore.shared.set(limit: limitRaw, for: category)
        return "[Rezultat set_budget_limit] Limită setată: \(category.displayNameRO) → \(limitRaw) RON/lună. Vei fi alertat la 80% (\(limitRaw * 80 / 100) RON)."
    }

    // MARK: - category_limits

    private func getCategoryLimits() -> String {
        let limits = CategoryLimitsStore.shared.limits
            .map { "\($0.key.displayNameRO): \($0.value) RON/lună" }
            .sorted()
        guard !limits.isEmpty else {
            return "[Rezultat get_category_limits] Nu ai setate limite pe categorii."
        }
        return "[Rezultat get_category_limits]\n" + limits.joined(separator: "\n")
    }

    private func clearCategoryLimit(_ params: [String: Any]) -> String {
        guard let catStr = params["category"] as? String, !catStr.isEmpty else {
            return "[Eroare clear_category_limit] Parametrul category este obligatoriu."
        }
        guard let category = resolveCategory(catStr) else {
            let available = CategoryLimitsStore.shared.limits.keys
                .map { $0.displayNameRO }
                .sorted()
                .joined(separator: ", ")
            return "[Eroare clear_category_limit] Categorie necunoscută: \"\(catStr)\". Setate: \(available.isEmpty ? "niciuna" : available)"
        }
        CategoryLimitsStore.shared.remove(for: category)
        return "[Rezultat clear_category_limit] Limita pentru \(category.displayNameRO) a fost ștearsă."
    }

    // MARK: - get_cashflow_summary

    private func getCashflowSummary(_ params: [String: Any]) -> String {
        let days = max(1, params["days"] as? Int ?? 30)
        let repo = CoreDataTransactionRepository(context: ctx)
        let from = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let txs = (try? repo.fetch(from: from, to: Date())) ?? []

        let incoming = txs.filter { $0.direction == .incoming }
        let outgoing = txs.filter { $0.direction == .outgoing }

        let totalIncome = incoming.reduce(0) { $0 + $1.amount.amount }
        let totalExpense = outgoing.reduce(0) { $0 + $1.amount.amount }
        let net = totalIncome - totalExpense

        let byCategory = Dictionary(grouping: outgoing) { $0.category }
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
            .sorted { $0.value > $1.value }

        let topCats = byCategory
            .prefix(5)
            .map { "\($0.key.displayNameRO): \($0.value) RON" }
            .joined(separator: ", ")

        let topMerchants = Dictionary(grouping: outgoing) { $0.merchant ?? $0.category.displayNameRO }
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
            .sorted { $0.value > $1.value }
            .prefix(3)
            .map { "\($0.key): \($0.value) RON" }
            .joined(separator: ", ")

        let obligationsRepo = CoreDataObligationRepository(context: ctx)
        let obligations = (try? obligationsRepo.fetchAll()) ?? []
        let windowObligations = obligationsDueWithinNextDays(days, from: Date(), obligations: obligations)

        let lines = [
            "[Rezumat cashflow pe \(days) zile]",
            "Venituri: \(totalIncome) RON",
            "Cheltuieli: \(totalExpense) RON",
            "Net: \(net) RON",
            "Top categorii: \(topCats.isEmpty ? "niciuna" : topCats)",
            "Top comercianți: \(topMerchants.isEmpty ? "niciunul" : topMerchants)",
            "Obligații în această perioadă: \(windowObligations.isEmpty ? "niciuna" : windowObligations.joined(separator: ", "))"
        ]

        return lines.joined(separator: "\n")
    }

    // MARK: - coach_tools

    private func getFinancialSnapshot(_ params: [String: Any]) -> String {
        let snapshot = coachSnapshot(days: params["days"] as? Int ?? 30)
        let topCategory = snapshot.topCategory.map { "\($0.displayNameRO): \(snapshot.topCategoryAmount) RON" } ?? "neclară"
        let topMerchant = snapshot.topMerchant ?? "neclar"
        let goalsLine = snapshot.goals.isEmpty
            ? "niciun obiectiv activ"
            : "\(snapshot.goals.count) active · \(snapshot.goalsMonthlySaving) RON/lună ritm necesar"

        return """
        [Snapshot financiar Solomon]
        Perioadă: ultimele \(snapshot.days) zile
        Venit estimat lunar: \(snapshot.monthlyIncome) RON
        Venit intrat în perioadă: \(snapshot.incomeInWindow) RON
        Cheltuieli: \(snapshot.spent) RON
        Obligații lunare: \(snapshot.obligationsMonthly) RON
        Obiective: \(goalsLine)
        Categorie dominantă: \(topCategory)
        Comerciant dominant: \(topMerchant)
        Marjă personală estimată: \(snapshot.safeMargin) RON
        Presiune lunară: \(Int(snapshot.pressureRatio * 100))%
        Memorie coaching: vulnerabilitatea dominantă anterioară este \(SolomonCoachMemory.label)
        Acoperire date: \(snapshot.dataCoverageLabel)
        Surse incluse: \(snapshot.dataSourceBreakdown)
        Limitare onestă: \(snapshot.dataCoverageDetail)
        """
    }

    private func getDataCoverage(_ params: [String: Any]) -> String {
        let snapshot = coachSnapshot(days: params["days"] as? Int ?? 30)

        return """
        [Acoperire date Solomon]
        Nivel: \(snapshot.dataCoverageLabel)
        Surse văzute în ultimele \(snapshot.days) zile: \(snapshot.dataSourceBreakdown)
        Ce înseamnă: \(snapshot.dataCoverageDetail)
        Regula de răspuns: fii onest; dacă nu există bank sync, spune clar că Solomon nu vede soldul real sau toate transferurile.
        """
    }

    private func analyzeBudget(_ params: [String: Any]) -> String {
        let snapshot = coachSnapshot(days: params["days"] as? Int ?? 30)
        let categoryLine: String
        if let category = snapshot.topCategory {
            let delta = snapshot.topCategoryAmount - snapshot.topCategoryPreviousAmount
            let trend = delta > 0 ? "+\(delta) RON față de perioada anterioară" : "\(delta) RON față de perioada anterioară"
            categoryLine = "\(category.displayNameRO): \(snapshot.topCategoryAmount) RON (\(trend))"
        } else {
            categoryLine = "Nu există destule tranzacții pentru categorie dominantă."
        }

        let limitLine = snapshot.categoryLimitPressure.isEmpty
            ? "Limitele setate sunt în ritm sănătos sau lipsesc limite relevante."
            : snapshot.categoryLimitPressure.joined(separator: " | ")

        let verdict: String
        if snapshot.pressureRatio >= 1 {
            verdict = "Presiune critică: luna consumă mai mult decât venitul estimat."
        } else if snapshot.pressureRatio >= 0.85 {
            verdict = "Presiune ridicată: spațiul de respirație financiară e îngust."
        } else if snapshot.pressureRatio >= 0.65 {
            verdict = "Ritm controlabil: există marjă, dar trebuie protejată."
        } else {
            verdict = "Ritm bun: luna are spațiu de respirație financiară."
        }

        return """
        [Analiză buget Solomon]
        Verdict: \(verdict)
        Unde se duc banii: \(categoryLine)
        Limite/categorii sub presiune: \(limitLine)
        Marjă personală estimată: \(snapshot.safeMargin) RON
        Presiune lunară: \(Int(snapshot.pressureRatio * 100))%
        Acoperire date: \(snapshot.dataCoverageLabel) — \(snapshot.dataCoverageDetail)
        """
    }

    private func detectRisk(_ params: [String: Any]) -> String {
        let snapshot = coachSnapshot(days: params["days"] as? Int ?? 30)
        let vulnerability = dominantVulnerability(from: snapshot)
        SolomonCoachMemory.save(vulnerability)

        let obligationsSignal = snapshot.monthlyIncome > 0
            ? "\(Int(Double(snapshot.obligationsMonthly) / Double(snapshot.monthlyIncome) * 100))% din venit în obligații"
            : "venit lunar neclar"

        return """
        [Risc Solomon]
        Vulnerabilitate dominantă: \(vulnerability.title)
        Lecție: \(vulnerability.lesson)
        Semnale: presiune \(Int(snapshot.pressureRatio * 100))%, \(obligationsSignal), cheltuieli mici \(snapshot.smallExpenseCount)x / \(snapshot.smallExpenseTotal) RON.
        Memorie actualizată: Solomon va ține minte că vulnerabilitatea dominantă este \(vulnerability.title).
        """
    }

    private func suggestAction(_ params: [String: Any]) -> String {
        let snapshot = coachSnapshot(days: params["days"] as? Int ?? 30)
        let vulnerability = SolomonCoachMemory.vulnerability ?? dominantVulnerability(from: snapshot)
        let topCategory = snapshot.topCategory?.displayNameRO ?? "categoria dominantă"

        let action: String
        switch vulnerability {
        case .smallRecurring:
            action = "Azi setează o limită mică pentru \(topCategory): \(max(50, min(120, snapshot.topCategoryAmount / 6))) RON până mâine."
        case .heavyObligations:
            action = vulnerability.action
        case .irregularIncome:
            action = vulnerability.action
        case .goalsWithoutContribution:
            action = vulnerability.action
        case .cashflowPressure:
            action = vulnerability.action
        }

        return """
        [Acțiunea de azi Solomon]
        Fă doar asta: \(action)
        De ce: protejează marja personală și reduce presiunea lunară fără o schimbare mare.
        """
    }

    private func educationTip(_ params: [String: Any]) -> String {
        let requested = SolomonCoachVulnerability.from(raw: params["vulnerability"] as? String)
        let snapshot = coachSnapshot(days: params["days"] as? Int ?? 30)
        let vulnerability = requested ?? SolomonCoachMemory.vulnerability ?? dominantVulnerability(from: snapshot)

        return """
        [Educație contextuală Solomon]
        Tema: \(vulnerability.title)
        Lecția de azi: \(vulnerability.lesson)
        Aplicare: \(vulnerability.action)
        Notă educațională: \(vulnerability.contextualTip)
        """
    }

    private func monthlyReport(_ params: [String: Any]) -> String {
        let snapshot = coachSnapshot(days: params["days"] as? Int ?? 30)
        let vulnerability = dominantVulnerability(from: snapshot)
        let goalsLine = snapshot.goals.isEmpty
            ? "niciun obiectiv activ"
            : "\(snapshot.goals.count) active · \(snapshot.goalsMonthlySaving) RON/lună necesari"

        return """
        [Raport lunar Solomon — luna ta în 5 puncte]
        Acoperire date: \(snapshot.dataCoverageLabel) — \(snapshot.dataCoverageDetail)

        1. Venit: \(snapshot.monthlyIncome > 0 ? "\(snapshot.monthlyIncome) RON estimat" : "neclar")
        2. Cheltuieli: \(snapshot.spent) RON în ultimele \(snapshot.days) zile
        3. Obligații: \(snapshot.obligationsMonthly) RON/lună
        4. Obiective: \(goalsLine)
        5. Risc: \(vulnerability.title) — \(Int(snapshot.pressureRatio * 100))% presiune lunară
        """
    }

    private func runCoachFlow(_ params: [String: Any]) -> String {
        let rawFlow = params["flow"] as? String ?? "diagnostic"
        let flow = normalize(rawFlow)
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        let days = params["days"] as? Int ?? 30
        let flowParams: [String: Any] = ["days": days]

        switch flow {
        case "diagnostic", "diagnostic_financiar", "financial_diagnostic", "cum_stau", "risc":
            return [
                "[Flow Solomon Coach: diagnostic]",
                getFinancialSnapshot(flowParams),
                detectRisk(flowParams),
                suggestAction(flowParams),
                educationTip(flowParams),
                coachResponseGuidance(flow: "diagnostic")
            ].joined(separator: "\n\n")

        case "budget_review", "buget", "analiza_buget", "unde_se_duc_banii":
            return [
                "[Flow Solomon Coach: budget_review]",
                analyzeBudget(flowParams),
                detectRisk(flowParams),
                suggestAction(flowParams),
                educationTip(flowParams),
                coachResponseGuidance(flow: "budget_review")
            ].joined(separator: "\n\n")

        case "monthly_report", "raport_lunar", "luna_mea", "rezumat_lunar":
            return [
                "[Flow Solomon Coach: monthly_report]",
                monthlyReport(flowParams),
                detectRisk(flowParams),
                educationTip(flowParams),
                suggestAction(flowParams),
                coachResponseGuidance(flow: "monthly_report")
            ].joined(separator: "\n\n")

        case "daily_action", "actiune", "actiunea_de_azi", "ce_fac_azi":
            return [
                "[Flow Solomon Coach: daily_action]",
                detectRisk(flowParams),
                suggestAction(flowParams),
                educationTip(flowParams),
                coachResponseGuidance(flow: "daily_action")
            ].joined(separator: "\n\n")

        default:
            return "[Eroare run_coach_flow] Flow necunoscut: \(rawFlow). Folosește diagnostic, budget_review, monthly_report sau daily_action."
        }
    }

    private func coachResponseGuidance(flow: String) -> String {
        """
        [Instrucțiune răspuns Solomon]
        Răspunde matur, scurt și personal.
        Structură recomandată: Ce văd → Riscul → Azi faci asta.
        Menționează acoperirea datelor dacă este parțială.
        Nu da listă lungă. Nu moraliza. Nu inventa solduri sau tranzacții lipsă.
        Flow curent: \(flow).
        """
    }

    private func coachSnapshot(days requestedDays: Int) -> SolomonCoachSnapshot {
        let days = min(max(7, requestedDays), 90)
        let cal = Calendar.current
        let now = Date()
        let from = cal.date(byAdding: .day, value: -days, to: now) ?? now
        let previousFrom = cal.date(byAdding: .day, value: -(days * 2), to: now) ?? from

        let txRepo = CoreDataTransactionRepository(context: ctx)
        let txs = (try? txRepo.fetch(from: from, to: now)) ?? []
        let previousTxs = (try? txRepo.fetch(from: previousFrom, to: from)) ?? []
        let outgoing = txs.filter { $0.direction == .outgoing }
        let incoming = txs.filter { $0.direction == .incoming }
        let previousOutgoing = previousTxs.filter { $0.direction == .outgoing }
        let applePayCount = txs.filter { $0.source == .applePayShortcut || $0.source == .notificationParsed }.count
        let bankCount = txs.filter { $0.source == .bankConnection }.count
        let manualCount = txs.filter { $0.source == .manualEntry }.count
        let otherSourceCount = max(0, txs.count - applePayCount - bankCount - manualCount)
        let hasActiveBankConnection = BankConnectionService.shared.connections.contains { !$0.isExpired }

        let dataSourceBreakdown = [
            "Apple Pay/Shortcut: \(applePayCount)",
            "manual: \(manualCount)",
            "bank sync: \(bankCount)",
            "alte surse: \(otherSourceCount)"
        ].joined(separator: ", ")

        let dataCoverage: (String, String) = {
            if bankCount > 0 || hasActiveBankConnection {
                return (
                    "ridicată",
                    "Solomon are semnale din bancă/Open Banking sau o conexiune activă; analiza poate include solduri și tranzacții mai complete."
                )
            }
            if applePayCount > 0 && manualCount > 0 {
                return (
                    "parțială bună",
                    "Analiza se bazează pe Apple Pay/Shortcut și intrări manuale; nu include sigur cash, transferuri, sold real sau plăți recurente în afara Apple Pay."
                )
            }
            if applePayCount > 0 {
                return (
                    "parțială Apple Pay",
                    "Solomon vede mai ales tranzacțiile capturate prin Apple Pay/Shortcut; nu vede soldul real, cash, transferuri sau plăți care nu trec prin Wallet."
                )
            }
            if manualCount > 0 {
                return (
                    "manuală",
                    "Analiza se bazează pe ce ai introdus manual; poate rata tranzacții recurente, cash, venituri și soldul real."
                )
            }
            return (
                "insuficientă",
                "Nu există încă destule tranzacții recente. Conectează Apple Pay Shortcut, adaugă manual câteva plăți sau conectează banca pentru un diagnostic mai precis."
            )
        }()

        let spent = outgoing.reduce(0) { $0 + $1.amount.amount }
        let incomeInWindow = incoming.reduce(0) { $0 + $1.amount.amount }

        let byCategory = Dictionary(grouping: outgoing) { $0.category }
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
        let previousByCategory = Dictionary(grouping: previousOutgoing) { $0.category }
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
        let topCategoryPair = byCategory.sorted { $0.value > $1.value }.first

        let topMerchant = Dictionary(grouping: outgoing) { $0.merchant ?? $0.category.displayNameRO }
            .mapValues { $0.reduce(0) { $0 + $1.amount.amount } }
            .sorted { $0.value > $1.value }
            .first?.key

        let smallExpenses = outgoing.filter { $0.amount.amount <= 50 }
        let smallExpenseTotal = smallExpenses.reduce(0) { $0 + $1.amount.amount }

        let profile = try? CoreDataUserProfileRepository(context: ctx).fetchProfile()
        let declaredIncome = (profile?.financials.salaryRange.midpointRON ?? 0)
            + ((profile?.financials.hasSecondaryIncome == true) ? Int(profile?.financials.secondaryIncomeAvg?.amount ?? 0) : 0)
        let monthlyIncome = declaredIncome > 0 ? declaredIncome : incomeInWindow

        let obligations = (try? CoreDataObligationRepository(context: ctx).fetchAll()) ?? []
        let obligationsMonthly = obligations.reduce(0) { $0 + $1.amount.amount }
        let obligationsDue = obligationsDueWithinNextDays(14, from: now, obligations: obligations)

        let goals = (try? CoreDataGoalRepository(context: ctx).fetchActive()) ?? []
        let goalsMonthlySaving = GoalBudgetContribution().totalMonthlySaving(for: goals)

        let categoryLimitPressure = CategoryLimitsStore.shared.limits.compactMap { category, limit -> String? in
            let current = byCategory[category] ?? 0
            guard limit > 0 else { return nil }
            let pct = Int(Double(current) / Double(limit) * 100)
            guard pct >= 75 else { return nil }
            let label = pct >= 100 ? "DEPĂȘIT" : "aproape de limită"
            return "\(category.displayNameRO): \(current)/\(limit) RON (\(pct)%, \(label))"
        }.sorted()

        let safeMargin = monthlyIncome - spent - obligationsMonthly - goalsMonthlySaving
        let pressureBase = spent + obligationsMonthly + goalsMonthlySaving
        let pressureRatio = monthlyIncome > 0 ? Double(pressureBase) / Double(monthlyIncome) : 1

        return SolomonCoachSnapshot(
            days: days,
            monthlyIncome: monthlyIncome,
            incomeInWindow: incomeInWindow,
            spent: spent,
            obligationsMonthly: obligationsMonthly,
            obligationsDue: obligationsDue,
            goals: goals,
            goalsMonthlySaving: goalsMonthlySaving,
            topCategory: topCategoryPair?.key,
            topCategoryAmount: topCategoryPair?.value ?? 0,
            topCategoryPreviousAmount: topCategoryPair.map { previousByCategory[$0.key] ?? 0 } ?? 0,
            topMerchant: topMerchant,
            smallExpenseCount: smallExpenses.count,
            smallExpenseTotal: smallExpenseTotal,
            categoryLimitPressure: categoryLimitPressure,
            safeMargin: safeMargin,
            pressureRatio: pressureRatio,
            dataCoverageLabel: dataCoverage.0,
            dataCoverageDetail: dataCoverage.1,
            dataSourceBreakdown: dataSourceBreakdown
        )
    }

    private func dominantVulnerability(from snapshot: SolomonCoachSnapshot) -> SolomonCoachVulnerability {
        if snapshot.monthlyIncome <= 0 || (snapshot.incomeInWindow > 0 && snapshot.monthlyIncome > 0 && snapshot.incomeInWindow < snapshot.monthlyIncome / 2) {
            return .irregularIncome
        }

        if snapshot.monthlyIncome > 0 && Double(snapshot.obligationsMonthly) / Double(snapshot.monthlyIncome) >= 0.40 {
            return .heavyObligations
        }

        let totalGoalSaved = snapshot.goals.reduce(0) { $0 + $1.amountSaved.amount }
        if !snapshot.goals.isEmpty && (totalGoalSaved == 0 || snapshot.goalsMonthlySaving > max(0, snapshot.safeMargin)) {
            return .goalsWithoutContribution
        }

        if snapshot.smallExpenseCount >= 8 && snapshot.smallExpenseTotal >= max(250, snapshot.spent / 5) {
            return .smallRecurring
        }

        if snapshot.pressureRatio >= 0.85 || snapshot.safeMargin < max(150, snapshot.monthlyIncome / 10) {
            return .cashflowPressure
        }

        return .smallRecurring
    }

    // MARK: - bank_tools

    private func queryBankConnections() -> String {
        let connections = BankConnectionService.shared.connections

        guard !connections.isEmpty else {
            return "[Rezultat query_bank_connections] Nu ai nicio conexiune bancară."
        }

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "ro_RO")
        dateFmt.dateStyle = .short
        dateFmt.timeStyle = .short

        let rows = connections.map { connection in
            let state = connection.isExpired ? "Expirată" : "Activă"
            let lastSync = connection.lastSyncAt.map { dateFmt.string(from: $0) } ?? "Nesincronizat"
            let id = String(connection.sessionID.prefix(8))
            return "\(connection.aspspName) | id:\(id) | \(state) | conturi:\(connection.accounts.count) | sync:\(lastSync)"
        }

        return "[Rezultat query_bank_connections] " + rows.joined(separator: " | ")
    }

    private func syncBankConnections(_ params: [String: Any]) async -> String {
        let service = BankConnectionService.shared

        guard !service.connections.isEmpty else {
            return "[Eroare sync_bank_connections] Nu ai conexiuni bancare. Conectează mai întâi o bancă."
        }

        let bankId = params["bank_id"] as? String
        let bankName = params["bank_name"] as? String
        let targets = resolveBankConnections(
            in: service.connections,
            bankId: bankId,
            bankName: bankName
        )

        guard !targets.isEmpty else {
            return "[Eroare sync_bank_connections] Nu am găsit nicio conexiune cu criteriile date. Conexiuni disponibile: \(formatBankSelection(service.connections))."
        }

        let activeTargets = targets.filter { !$0.isExpired }
        if activeTargets.isEmpty {
            return "[Eroare sync_bank_connections] Conexiunile selectate sunt expirate. Reconectează banca."
        }

        var syncedCount = 0
        var ingestedCount = 0
        for connection in activeTargets {
            let added = await service.syncConnection(connection)
            ingestedCount += added
            syncedCount += 1
        }

        if let err = service.lastSyncError {
            return "[Eroare sync_bank_connections] Sincronizare parțială: \(err)"
        }

        let targetNames = activeTargets.map { $0.aspspName }.joined(separator: ", ")
        return "[Rezultat sync_bank_connections] Sincronizate \(syncedCount) conexiuni: \(targetNames). Tranzacții noi ingestate: \(ingestedCount)."
    }

    private func disconnectBank(_ params: [String: Any]) async -> String {
        let service = BankConnectionService.shared
        let bankId = params["bank_id"] as? String
        let bankName = params["bank_name"] as? String

        let targets = resolveBankConnections(
            in: service.connections,
            bankId: bankId,
            bankName: bankName
        )

        if targets.isEmpty {
            return "[Eroare disconnect_bank] Nu există potrivire. Conexiuni: \(formatBankSelection(service.connections))."
        }
        if targets.count > 1 {
            let names = targets.map { "\($0.aspspName) (\($0.sessionID.prefix(10)))" }.joined(separator: ", ")
            return "[Eroare disconnect_bank] Prea multe potriviri: \(names). Folosește bank_id mai precis sau bank_name exact."
        }

        let connection = targets[0]
        await service.disconnect(connection)
        return "[Rezultat disconnect_bank] Conexiune deconectată: \(connection.aspspName)."
    }

    private func resolveBankConnections(
        in connections: [BankConnection],
        bankId: String?,
        bankName: String?
    ) -> [BankConnection] {
        let normalizedId = bankId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if let exactById = connections.first(where: { $0.sessionID == normalizedId }), !normalizedId.isEmpty {
            return [exactById]
        }
        if !normalizedId.isEmpty {
            let prefixMatches = connections.filter { $0.sessionID.hasPrefix(normalizedId) }
            if !prefixMatches.isEmpty { return prefixMatches }
        }

        guard let rawBankName = bankName?.trimmingCharacters(in: .whitespacesAndNewlines), !rawBankName.isEmpty else {
            return normalizedId.isEmpty ? connections : []
        }

        let normalizedName = normalize(rawBankName)
        let byName = connections.filter { normalize($0.aspspName).contains(normalizedName) || normalizedName.contains(normalize($0.aspspName)) }
        return byName
    }

    private func formatBankSelection(_ connections: [BankConnection]) -> String {
        guard !connections.isEmpty else { return "niciuna" }
        return connections.map {
            "\($0.aspspName) (id: \($0.sessionID.prefix(10)), active: \(!$0.isExpired))"
        }.joined(separator: ", ")
    }

    // MARK: - schedule_reminder

    private func scheduleReminder(_ params: [String: Any]) -> String {
        guard let title = params["title"] as? String, !title.isEmpty else {
            return "[Eroare schedule_reminder] Parametru lipsă: title este obligatoriu."
        }
        let body = params["body"] as? String ?? ""
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = .timeSensitive

        let identifier = "solomon_reminder_\(UUID().uuidString)"
        let trigger: UNNotificationTrigger

        if let dayOfMonth = params["day_of_month"] as? Int, (1...31).contains(dayOfMonth) {
            // Notificare recurentă lunară în ziua specificată, ora 9:00
            var comps = DateComponents()
            comps.day  = dayOfMonth
            comps.hour = 9
            comps.minute = 0
            trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        } else if let daysFromNow = params["days_from_now"] as? Int, daysFromNow > 0 {
            // Notificare one-shot peste N zile
            trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: TimeInterval(daysFromNow * 86_400),
                repeats: false
            )
        } else {
            return "[Eroare schedule_reminder] Specifică day_of_month (1-31) sau days_from_now (>0)."
        }

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request) { _ in }

        if let day = params["day_of_month"] as? Int {
            return "[Rezultat schedule_reminder] Reminder setat: \"\(title)\" — în fiecare lună pe data de \(day), ora 9:00."
        } else {
            let days = params["days_from_now"] as? Int ?? 1
            return "[Rezultat schedule_reminder] Reminder setat: \"\(title)\" — peste \(days) \(days == 1 ? "zi" : "zile")."
        }
    }

    // MARK: - add_obligation

    private func addObligation(_ params: [String: Any]) -> String {
        guard let name = params["name"] as? String, !name.isEmpty,
              let amountRaw = (params["amount"] as? Int) ?? (params["amount"] as? Double).map(Int.init),
              amountRaw > 0,
              let dayRaw = params["day_of_month"] as? Int,
              (1...31).contains(dayRaw) else {
            return "[Eroare add_obligation] Parametri lipsă: name, amount și day_of_month (1-31) sunt obligatorii."
        }
        let kindStr = (params["kind"] as? String ?? "other").lowercased()
        let kind = ObligationKind.allCases.first {
            $0.rawValue.lowercased() == kindStr || $0.displayNameRO.lowercased().contains(kindStr)
        } ?? .other
        let obligation = Obligation(
            name: name,
            amount: Money(amountRaw),
            dayOfMonth: dayRaw,
            kind: kind,
            confidence: .declared,
            since: Date()
        )
        let repo = CoreDataObligationRepository(context: ctx)
        do {
            try repo.save(obligation)
            return "[Rezultat add_obligation] Obligație adăugată: \"\(name)\" — \(amountRaw) RON în fiecare lună pe data de \(dayRaw) (\(kind.displayNameRO))."
        } catch {
            return "[Eroare add_obligation] Nu am putut salva: \(error.localizedDescription)"
        }
    }

    // MARK: - delete_transaction

    private func deleteTransactionSafe(_ params: [String: Any]) -> String {
        let merchantQuery = (params["merchant"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let amountQuery   = (params["amount"] as? Int) ?? (params["amount"] as? Double).map(Int.init)
        let txIdString = params["transaction_id"] as? String
        let dateString = params["date"] as? String

        if let txIdString, let txID = UUID(uuidString: txIdString) {
            let repo = CoreDataTransactionRepository(context: ctx)
            do {
                try repo.delete(id: txID)
                return "[Rezultat delete_transaction] Tranzacție ștearsă prin ID."
            } catch {
                return "[Eroare delete_transaction] ID invalid sau ștergere eșuată: \(error.localizedDescription)"
            }
        }

        guard merchantQuery != nil || amountQuery != nil || dateString != nil else {
            return "[Eroare delete_transaction] Specifică merchant, amount sau date pentru identificarea sigură a tranzacției."
        }

        let parsedDate = dateString.flatMap(parseToolDate(_:))
        if let dateString, parsedDate == nil {
            return "[Eroare delete_transaction] Format dată invalid: \(dateString). Folosește YYYY-MM-DD sau DD/MM/YYYY."
        }
        let repo = CoreDataTransactionRepository(context: ctx)

        // Căutăm în ultimele 14 zile, fără fuzzy larg.
        let from = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date()
        let outgoing = (try? repo.fetch(from: from, to: Date()))?.filter { $0.direction == .outgoing } ?? []

        if let parsedDate, merchantQuery == nil && amountQuery == nil {
            let sameDay = outgoing.filter { Calendar.current.isDate($0.date, inSameDayAs: parsedDate) }
            guard !sameDay.isEmpty else {
                return "[Eroare delete_transaction] Nicio tranzacție potrivită în data de \(parsedDate.formatted(date: .numeric, time: .omitted))."
            }
            let preview = sameDay.prefix(3).map {
                "\($0.merchant ?? $0.category.displayNameRO) — \($0.amount.amount) RON (\($0.date.formatted(date: .numeric, time: .omitted)))"
            }.joined(separator: ", ")
            return "[Eroare delete_transaction] Am găsit \(sameDay.count) tranzacții în acea zi. Specifică merchant și/sau amount pentru ștergere sigură: \(preview)"
        }

        let candidates = outgoing.filter { tx in
            if let date = parsedDate {
                guard Calendar.current.isDate(tx.date, inSameDayAs: date) else { return false }
            }
            let merchantOK = merchantQuery == nil ? true : matches(category: tx.merchant, query: merchantQuery!)
            let amountOK = amountQuery == nil ? true : abs((amountQuery ?? 0) - tx.amount.amount) <= 5
            return merchantOK && amountOK
        }

        switch candidates.count {
        case 0:
            return "[Eroare delete_transaction] Nicio tranzacție potrivită în ultimele 14 zile."
        case 1:
            do {
                guard let tx = candidates.first else { return "[Eroare delete_transaction] Nicio tranzacție potrivită." }
                try repo.delete(id: tx.id)
                let m = tx.merchant ?? tx.category.displayNameRO
                return "[Rezultat delete_transaction] Ștearsă: \(tx.amount.amount) RON la \(m) (\(tx.date.formatted(date: .abbreviated, time: .omitted)))."
            } catch {
                return "[Eroare delete_transaction] \(error.localizedDescription)"
            }
        default:
            let preview = candidates.prefix(3).map {
                "\($0.merchant ?? $0.category.displayNameRO) — \($0.amount.amount) RON (\($0.date.formatted(date: .numeric, time: .omitted)))"
            }.joined(separator: ", ")
            return "[Eroare delete_transaction] Sunt prea multe potriviri: \(candidates.count). Specifică data + merchant + amount, ex.: data: \"2026-05-20\", merchant: \"...\", amount: \"...\". Potriviri: \(preview)"
        }
    }

    private func resolveCategory(_ raw: String) -> TransactionCategory? {
        let query = normalize(raw)
        let candidates = TransactionCategory.allCases.filter { category in
            matches(category: category.displayNameRO, query: query) ||
            matches(category: category.rawValue, query: query) ||
            matches(category: category.displayNameRO, query: query)
        }
        if candidates.count == 1 { return candidates.first }
        return candidates.first(where: { matches(category: $0.displayNameRO, query: query) })
    }

    private func obligationsDueWithinNextDays(
        _ days: Int,
        from startDate: Date,
        obligations: [Obligation]
    ) -> [String] {
        guard days > 0 else { return [] }

        let cal = Calendar.current
        let clampedDays = min(max(1, days), 180)
        var due: [String] = []
        var seen: Set<String> = []

        for offset in 0..<clampedDays {
            guard let date = cal.date(byAdding: .day, value: offset, to: startDate) else { continue }
            let day = cal.component(.day, from: date)
            for obl in obligations where obl.dayOfMonth == day {
                let key = "\(obl.dayOfMonth)-\(obl.name.lowercased())"
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                due.append("\(obl.name) [ziua \(obl.dayOfMonth): \(obl.amount.amount) RON]")
            }
        }

        return due
    }

    private func matches(category: String?, query: String) -> Bool {
        guard let value = category else { return false }
        let source = normalize(value)
        return source == query ||
            source.contains(query) ||
            query.contains(source)
    }

    private func normalize(_ value: String) -> String {
        return value
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "ro_RO"))
    }

    private func parseToolDate(_ raw: String) -> Date? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ro_RO")
        fmt.timeZone = .current
        fmt.dateFormat = "yyyy-MM-dd"
        if let date = fmt.date(from: cleaned) {
            return date
        }
        fmt.dateFormat = "dd/MM/yyyy"
        return fmt.date(from: cleaned)
    }

    // MARK: - query_goals

    private func queryGoals() -> String {
        let repo  = CoreDataGoalRepository(context: ctx)
        let goals = (try? repo.fetchActive()) ?? []

        if goals.isEmpty {
            return "[Rezultat query_goals] Nu ai obiective active."
        }

        let lines = goals.map { g -> String in
            let name      = g.destination ?? g.kind.displayNameRO
            let saved     = g.amountSaved.amount
            let target    = g.amountTarget.amount
            let pct       = Int(g.progressFraction * 100)
            let remaining = target - saved
            return "\(name): \(saved)/\(target) RON (\(pct)%) — mai lipsesc \(remaining) RON"
        }.joined(separator: "\n")

        return "[Rezultat query_goals]\n\(lines)"
    }

    // MARK: - consult_advisor

    private func consultAdvisor(_ params: [String: Any]) -> String {
        let topic = (params["topic"] as? String ?? "").lowercased()
        return SolomonAdvisor.wisdom(for: topic)
    }

    // MARK: - couple_check_in

    private func coupleCheckIn(_ params: [String: Any]) -> String {
        // Citește profilul + partener
        let profileRepo = CoreDataUserProfileRepository(context: ctx)
        guard let profile = try? profileRepo.fetchProfile(),
              let partner = profile.partner else {
            return "[Eroare couple_check_in] Solomon Doi nu e activat. User-ul trebuie să-l activeze din Setări → Solomon Doi."
        }

        let userName = profile.demographics.name
        let userType = profile.financialPersonality?.displayNameRO ?? "necunoscut"
        let partnerType = partner.financialPersonality.displayNameRO

        // Calculează cheltuieli ultima lună
        let cal = Calendar.current
        let from30 = cal.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        let txRepo = CoreDataTransactionRepository(context: ctx)
        let txs = (try? txRepo.fetch(from: from30, to: Date()))?.filter { $0.isOutgoing } ?? []
        let totalSpent = txs.reduce(0) { $0 + $1.amount.amount }

        // Cheltuieli peste pragul comun (achiziții care ar fi trebuit discutate)
        let aboveThreshold = txs.filter { $0.amount.amount >= partner.sharedThresholdRON }
        let aboveThresholdCount = aboveThreshold.count
        let aboveThresholdTotal = aboveThreshold.reduce(0) { $0 + $1.amount.amount }

        // Goals
        let goalRepo = CoreDataGoalRepository(context: ctx)
        let activeGoals = (try? goalRepo.fetchActive()) ?? []
        let goalLines = activeGoals.prefix(2).map { g in
            let dest = g.destination ?? g.kind.displayNameRO
            let pct = Int(g.progressFraction * 100)
            return "• \(dest): \(pct)% (\(g.amountSaved.amount)/\(g.amountTarget.amount) RON)"
        }.joined(separator: "\n")

        // Întrebări specifice combinației de tipuri
        let pairQuestions = SolomonAdvisor.coupleQuestions(
            userType: profile.financialPersonality ?? .saver,
            partnerType: partner.financialPersonality
        )

        return """
        [Agenda întâlnirii financiare Solomon Doi — \(userName) & \(partner.name)]

        REVIEW LUNA ANTERIOARĂ (30 zile):
        - Total cheltuit: \(totalSpent) RON
        - Achiziții peste prag (\(partner.sharedThresholdRON) RON): \(aboveThresholdCount) tranzacții (\(aboveThresholdTotal) RON)
        \(aboveThresholdCount > 0 ? "  → De discutat: au fost acestea decizii comune?" : "  → Toate cheltuielile mari au fost sub prag. 👍")

        OBIECTIVE COMUNE:
        \(goalLines.isEmpty ? "• Nicio țintă comună setată — moment bun să stabiliți una." : goalLines)

        DINAMICA VOASTRĂ:
        - \(userName) e \(userType.uppercased()), \(partner.name) e \(partnerType.uppercased())
        - Combinația voastră are puncte forte și capcane specifice.

        ÎNTREBĂRI CHEIE PENTRU CONVERSAȚIE (alegeți 1-2):
        \(pairQuestions)

        ANGAJAMENT PENTRU LUNA URMĂTOARE:
        - Pe ce vă concentrați împreună următoarele 30 de zile?
        - Există o cheltuială pe care o tăiați împreună?
        - Cum vă cunoașteți voi reciproc tipul financiar mai bine?

        REGULA DE AUR (Asoltanie): Conversațiile despre bani sunt despre VIITORUL VOSTRU COMUN, nu despre vinovății trecute.
        """
    }
}

// MARK: - SolomonAdvisor (inline — principii financiare solide, sinteză "Draga unde-s banii?" + cultură financiară RO)
//
// Returnează 3-5 paragrafe cu principii, framework-uri și întrebări reflective relevante
// topicului. LLM-ul (Gemini) primește aceste insight-uri și le țese natural în răspuns.

private enum SolomonAdvisor {

    /// Întrebări specifice combinației de tipuri financiare în cuplu (Asoltanie framework).
    /// Fără judecată — fiecare combinație are puncte forte și capcane reale.
    static func coupleQuestions(
        userType: FinancialPersonality,
        partnerType: FinancialPersonality
    ) -> String {
        // Sortez pereția să avem mereu același key (Spender-Saver vs Saver-Spender)
        let pair = [userType, partnerType].sorted { $0.rawValue < $1.rawValue }
        let key = "\(pair[0].rawValue)-\(pair[1].rawValue)"

        switch key {
        case "saver-spender":
            return """
            • "Ce simți când vezi că celălalt cheltuie diferit decât tine? De unde vine senzația aceea?"
            • "Spender-ul aduce bucurie de azi; Saver-ul aduce siguranță de mâine. Cum balansăm cele două?"
            • "Putem fi de acord pe un buget «liber» lunar pentru fiecare, fără justificare?"
            """
        case "saver-saver":
            return """
            • "Riscul nostru e să trăim prea precaut — ce ne-am dori să facem împreună dar evităm pentru că «e scump»?"
            • "Avem 6+ luni fond urgență? Atunci poate ar trebui să investim mai mult, nu să economisim mai mult."
            • "Care e o «cheltuială pe bucurie» pe care ne-am da voie săptămâna asta?"
            """
        case "spender-spender":
            return """
            • "Care e cea mai importantă cheltuială pe care AM AMÂNA-O o lună ca să strângem împreună?"
            • "Avem fond de urgență? Dacă nu, putem începe cu 100 RON/lună automat?"
            • "Dacă nu am avea card și BNPL, cum ar arăta luna noastră?"
            """
        case "avoider-saver", "avoider-spender", "avoider-monk", "avoider-avoider":
            return """
            • "Ce te face anxios când deschidem subiectul banilor? Putem începe foarte mic?"
            • "Ai vrea ca eu (sau Solomon) să gestionez vizibilitatea, iar tu doar să confirmi lunar?"
            • "Ce-ai vrut să afli de ani de zile despre banii noștri și nu ai întrebat?"
            """
        case "monk-saver", "monk-spender", "monk-monk":
            return """
            • "Ce ne-ar ajuta să ne uităm la cont măcar o dată pe săptămână, fără presiune?"
            • "Dacă mâine am avea o problemă financiară, am ști unde și ce avem?"
            • "Care e cel mai mic pas săptămânal pe care l-am putea face împreună?"
            """
        default:
            return """
            • "Cum vorbeau părinții tăi despre bani când erai copil? Ce ai moștenit?"
            • "Dacă ai 10.000 EUR mâine, ce ai face cu primii 1.000?"
            • "Ce înseamnă pentru tine să fii bine financiar în 5 ani?"
            """
        }
    }

    static func wisdom(for rawTopic: String) -> String {
        let topic = rawTopic
            .replacingOccurrences(of: "ț", with: "t")
            .replacingOccurrences(of: "ș", with: "s")
            .replacingOccurrences(of: "ă", with: "a")
            .replacingOccurrences(of: "â", with: "a")
            .replacingOccurrences(of: "î", with: "i")

        switch topic {
        case let t where t.contains("cupl") || t.contains("famil") || t.contains("partener"):
            return cupluWisdom
        case let t where t.contains("econom") || t.contains("strang") || t.contains("pun de-o parte"):
            return economisireWisdom
        case let t where t.contains("dator") || t.contains("credit") || t.contains("imprum") || t.contains("rat"):
            return datoriiWisdom
        case let t where t.contains("invest") || t.contains("etf") || t.contains("actiun") || t.contains("crypto"):
            return investitiiWisdom
        case let t where t.contains("mindset") || t.contains("psiholog") || t.contains("frica") || t.contains("vinov"):
            return mindsetWisdom
        case let t where t.contains("cumpa") || t.contains("achizitie") || t.contains("masina") || t.contains("apartament"):
            return cumparareWisdom
        case let t where t.contains("cari") || t.contains("salari") || t.contains("freelance") || t.contains("majorare"):
            return cariera
        case let t where t.contains("risc") || t.contains("asigur") || t.contains("urgent") || t.contains("forta major"):
            return riscWisdom
        case let t where t.contains("ro") || t.contains("anaf") || t.contains("revolut") || t.contains("ifn") || t.contains("bnpl"):
            return culturaROWisdom
        default:
            return generalWisdom
        }
    }

    // MARK: - Topic bodies (toate referențiază "Draga, unde-s banii?" sau alte surse RO unde e relevant)

    private static let cupluWisdom = """
    [Consilier — principii financiare solide — topic: bani în cuplu — sinteză "Dragă, unde-s banii?" de Adrian Asoltanie]

    Banii sunt prima cauză de conflict în cuplurile române. Adrian Asoltanie a scris "Dragă, unde-s banii?" \
    (Curtea Veche, 2021) — prima carte de educație financiară pentru cupluri scrisă de un român. \
    Teza centrală: educația financiară e despre VIAȚĂ, nu despre bani. Banii sunt cristalizarea timpului tău.

    CELE 4 TIPURI FINANCIARE (Asoltanie):
    - SPENDER (cheltuitorul): trăiește pentru azi, cheltuie ușor
    - SAVER (economul): pune deoparte, planifică, uneori prea precaut
    - AVOIDER (evitantul): refuză să discute despre bani, anxietate
    - MONK (călugărul): indiferent, nu se uită niciodată în cont
    Recunoaște-ți tipologia și pe cea a partenerului — fără judecată. Un cuplu Saver-Spender funcționează \
    DACĂ există respect: "pentru o limonadă delicioasă trebuie zeamă de lămâie ȘI miere".

    STRUCTURA RECOMANDATĂ (Asoltanie + Iancu Guda):
    1. CONT COMUN pentru cheltuielile familiei + 2 carduri legate
    2. CONT PERSONAL "fără justificare" pentru fiecare — sumă X/lună, libertate totală
    3. PRAGUL DE ACHIZIȚIE COMUNĂ: peste 300-500 RON, decizie comună; sub prag, libertate
    4. ÎNTÂLNIRE FINANCIARĂ LUNARĂ: loc neutru (cafenea, nu pat), max 1 oră, 3 secțiuni: \
       (a) ce s-a întâmplat luna trecută, (b) ce vine luna asta, (c) un obiectiv pe 3 luni
    5. PARTENERUL CUNOAȘTE TOATE conturile, PIN-urile, parolele — în caz de incapacitate/deces

    ÎNTREBĂRI PUTERNICE PENTRU PARTENER:
    - "Cum vorbeau părinții tăi despre bani când erai copil — cu certuri, în șoaptă, relaxat?"
    - "Care e prima ta amintire despre bani?"
    - "Ce ar însemna libertatea financiară pentru tine concret? La 65 ani, ce vei fi mândru că ai făcut?"
    - "Dacă am avea brusc 10.000 EUR în plus mâine, ce ai face cu primii — și de ce?"
    - "Cum vor crește copiii noștri vorbind despre bani?"

    GREȘELI FRECVENTE ÎN CUPLU (RO):
    - Unul gestionează tot, celălalt nu știe nici parolele
    - "Banii mei vs banii tăi" fără categorie "ai noștri" definită → resentimente
    - Cadouri/ajutor către familia extinsă (părinți, frați) nediscutate — sursă #1 tensiune ascunsă
    - Discuții despre bani doar când izbucnește criza, niciodată preventiv
    - MIT: NU e adevărat că femeile cheltuie mai mult. Depinde de profil, nu de gen. (Asoltanie citează cercetări)

    CITAT-STINDARD ASOLTANIE: "Banii vin când oferi valoare altcuiva. Banii au grijă de cei care au grijă de ei."
    """

    private static let economisireWisdom = """
    [Consilier — principii financiare solide — topic: economisire — sinteză Asoltanie + Iancu Guda]

    PRINCIPIUL #1 (Asoltanie, citat-stindard): "Plătește-te pe tine primul. Imediat ce ai luat salariul, \
    pune deoparte 10-15%, apoi plătește facturile și datoriile." Banii rămași la sfârșit sunt cei pe \
    care îi DECIDEM la început, nu cei care "rămân" (nu rămâne nimic).

    REALITATEA RO (statistici verificate):
    - 76% din români NU rămân cu bani de la o lună la alta, indiferent de venit
    - Doar 0,4% din veniturile românilor merg către investiții
    - România locul 128 mondial la înțelegerea principiilor banilor
    Dacă tu ai economii reale, ești deja în top 24%.

    FORMULA 20/50/30 (Asoltanie + Guda):
    - 20% ECONOMII & INVESTIȚII (în ordine strictă)
    - 50% NEVOI vitale (chirie/rată MAX 25%, alimentație, utilități, transport, asigurare)
    - 30% DORINȚE (restaurante, vacanțe, abonamente, hobby, haine)

    SISTEMUL PLICURILOR (Asoltanie — 10 categorii):
    1. Economii (10-15%)
    2. Cumpărături vitale (20-25%)
    3. Locuință (max 20-25%)
    4. Transport (3-5%)
    5. Datorii
    6. Fond urgență (țintă: 1.000-2.000 RON cash în casă pentru început)
    7. Cheltuieli diverse
    8. Donații (5-10%)
    9. Bani risipiți acceptați (1-3%)  ← Asoltanie: e SĂNĂTOS să ai această rubrică
    10. Alte cheltuieli

    PIRAMIDA ECONOMIILOR (ordine strictă, Asoltanie + practică RO):
    Nivel 0: 1.000-2.000 RON CASH în casă (primul pas absolut)
    Nivel 1: Fond URGENȚĂ 3-6 luni cheltuieli (cont lichid separat, NU depozit blocat)
    Nivel 2: Fond SIGURANȚĂ 9-12 luni (boală, divorț, criză sectorială) — pentru antreprenori e prioritar
    Nivel 3: Obiective pe 1-5 ani (cont separat per scop: casă, vacanță, copii)
    Nivel 4: Pilonul III pensii — 400 EUR/an deducere fiscală pe care nimeni nu o accesează
    Nivel 5: ETF-uri globale DCA lunar (XTB, eToro, IBKR)
    Nivel 6: Generozitate & moștenire

    REGULA DE 24h: pentru orice cumpărătură peste 500 RON neplanificată, dormi o noapte. \
    Pentru cea peste 2.000 RON, așteaptă o săptămână. Impulsul moare; nevoia reală rămâne.

    CITAT ASOLTANIE: "Trimite-ți banii în viitor pentru a-i găsi când îți sunt necesari."
    """

    private static let datoriiWisdom = """
    [Consilier — principii financiare solide — topic: datorii]

    CITAT-STINDARD ASOLTANIE: "Cea mai bună metodă de a scăpa de datorii este să nu le faci."

    PRINCIPIUL ABSOLUT: Singurul număr care contează când compari credite e DAE (Dobânda Anuală \
    Efectivă), nu rata lunară. Rata mică = perioadă mai lungă = mai multă dobândă totală.

    IERARHIA DATORIILOR DUPĂ TOXICITATE (în RO 2026):
    1. CREDIT IFN (Provident, IuteCredit): DAE 100-3000%. Drogul financiar. Plătit primul, mereu.
    2. CARD DE CREDIT cu rata minimă: 20-30% DAE. La rata minimă datoria nu scade aproape niciodată.
    3. BNPL STACKING (Pago, TBI Pay, Klarna, Revolut Pay Later, eMAG rate): "0% dobândă" maschează \
       comisioane reale + lipsă de tracking + nu apar la Biroul de Credit → cumulare periculoasă.
    4. Credit nevoi personale bancar: 8-15% DAE. Negociabil cu istoric bun.
    5. Credit ipotecar: 4-8% DAE. SINGURA datorie "sănătoasă" — sub 25% din venit pe rată. (Asoltanie)

    METODA AVALANȘĂ (matematic optimă): plătești agresiv datoria cu DAE-ul cel mai mare; restul, minim.
    METODA BULGĂRE (psihologic motivantă): plătești agresiv datoria cu soldul cel mai MIC; victorii \
    rapide care țin motivația. În practică, bulgărele bate avalanșa pentru majoritatea oamenilor.

    REGULI DE AUR:
    - Datoria totală (fără ipotecă) max 15% din venit net.
    - Cu ipotecă inclusă, max 30-40% (limita BNR). Ideal sub 25%.
    - "Am ținut-o din IFN în IFN" e semnal de spirală — STOP imediat și mergi la CSALB.

    PLATA ANTICIPATĂ la ipotecă: când ai cash în plus, calculează economia totală. Recenzii reale \
    citează economii de 1.842 EUR și 15 luni reducere la o ipotecă mediu-mare. E LEGAL și foarte avantajos în RO.

    CSALB (Centrul de Soluționare Alternativă a Litigiilor Bancare): mediază GRATUIT renegocierea cu \
    băncile și IFN-urile. csalb.ro. E un DREPT, nu o favoare. Folosit prea puțin în RO.

    CITAT IANCU GUDA: "Românii care au cumpărat un telefon nou pe rate 0% nu au înțeles că au plătit, \
    de fapt, comisioane mascate prin BNPL."
    """

    private static let investitiiWisdom = """
    [Consilier — principii financiare solide — topic: investiții]

    ADEVĂRURI INCONFORTABILE:
    1. Investițiile nu sunt pentru cei bogați. Sunt pentru oricine poate pune 100 RON/lună deoparte CONSTANT 10+ ani.
    2. Nimeni nu poate prezice piața pe termen scurt. "Time in the market" bate "timing the market" — dovedit empiric.
    3. ETF-urile (fonduri indexate globale) câștigă pe termen lung de față orice strategie activă. Comisioane 0.1-0.3%/an vs 1-2% la fonduri active.
    4. Cumperi LUNAR aceeași sumă, în aceeași zi, indiferent de piață. Asta se numește DCA — Dollar Cost Averaging.

    ORDINEA SĂNĂTOASĂ:
    1. Fond urgență COMPLET înainte de orice investiție.
    2. Datoriile cu DAE > 8% — plătite înainte de investit (orice ai investi, dobânda datoriei te bate).
    3. Pilonul III pensii — deductibil fiscal până la 400 EUR/an. Bani "gratis" din impozit.
    4. ETF-uri prin broker european (XTB, eToro, Interactive Brokers) — VUAA, VWCE pentru indexare globală.

    BVB (Bursa de Valori București) are dividende medii 6-8% — printre cele mai mari din Europa. \
    Companii ca BRD, Romgaz, Transelectrica plătesc dividende solide. Aproape necunoscut publicului RO.

    PERICOLE SPECIFICE RO:
    - "Investiții" în cripto promovate de influenceri RO — 99% sunt scheme.
    - "Investiții" imobiliare cu randament 8% promis în 6 luni — schemă piramidală clasică.
    - Forex / opțiuni binare — toate sunt jocuri de noroc deghizate. Brokerii câștigă pe pierderile clienților.

    Nu investi în ce nu înțelegi. Dacă cineva îți promite garantat peste 7%/an — minte sau înșeală.
    """

    private static let mindsetWisdom = """
    [Consilier — principii financiare solide — topic: mindset financiar]

    "Finanțele personale sunt 80% psihologie și 20% matematică." Adrian Asoltanie spune-o încă mai direct: \
    "Educația financiară e despre VIAȚĂ, nu despre bani." Banii sunt cristalizarea timpului tău de muncă.

    MOȘTENIREA INVIZIBILĂ (contextul românesc):
    - 45-50 ani de comunism au ucis spiritul antreprenorial și gândirea pe termen lung
    - Anii '90 au adăugat traume: Caritas (35-50% din gospodării au pierdut!), FNI (300.000 victime), \
      SAFI, BankCoop, Bancorex, Albina — toate falimentate
    - Rezultat: mentalitate de victimă ("dă-mi", "guvernul e de vină"), neîncredere în bănci, \
      gratificare imediată, refuzul planificării pe termen lung
    Conștientizarea acestor moșteniri e PRIMUL PAS.

    CELE 4 TIPURI FINANCIARE (Asoltanie — fără judecată, doar conștientizare):
    - SPENDER: cheltuie ușor, trăiește pentru azi → are nevoie de structuri automate
    - SAVER: economisește instinctiv → uneori prea precaut, ratează oportunități
    - AVOIDER: evită subiectul, anxietate → are nevoie de baby steps
    - MONK: indiferent, nu se uită → are nevoie de provocare blândă să-și înțeleagă viața

    BIAS-URI COMUNE:
    1. AVERSIUNEA LA PIERDERE: durerea de a pierde 100 RON e dublă față de plăcerea de a câștiga 100 RON
    2. LIFESTYLE INFLATION: când câștigi mai mult, cheltui mai mult — mărirea evaporează în 2-3 luni
    3. ANCORARE: prețul "vechi" tăiat cu roșu te face să crezi că reducerea e reală
    4. NORMALIZAREA DATORIEI: "toți au rate, e normal" — nu, doar pare normal
    5. CONFUNDAREA NEVOII CU DORINȚA: "avem nevoie de 4 camere" — de fapt vrem liniște, nu camere (Asoltanie)

    ÎNTREBĂRI REFLECTIVE PUTERNICE:
    - "Cum vorbeau părinții tăi despre bani când erai copil — cu certuri, în șoaptă, relaxat?"
    - "Care e prima ta amintire despre bani?"
    - "Ce credință despre bani ai moștenit pe care încă o crezi astăzi?"
    - "Banii sunt pentru tine sursă de libertate sau de stres? De ce?"
    - "Cum te face să te simți să te uiți în cont la final de lună?"
    - "Dacă te-ai întâlni cu tine de la 25 ani, ce sfat financiar ți-ai da?"
    - "Care e cumpărătura care te face cel mai fericit retroactiv? Dar cea cea mai regretată?"

    REGULA DE 24 DE ORE: pentru orice cumpărătură peste 500 RON neplanificată, dormi o noapte. \
    Pentru cea peste 2000 RON, așteaptă o săptămână. Impulsul moare; nevoia reală rămâne.

    CITATE ASOLTANIE:
    - "Oamenii săraci gândesc zilnic; bogații gândesc pe zeci de ani."
    - "Banii, ca alcoolul, sunt plăcuți să-i consumi dar dureroși să-i recuperezi."
    - "Banii nu rezolvă problemele emoționale — confundarea celor două duce la cheltuieli compulsive."
    """

    private static let cumparareWisdom = """
    [Consilier — principii financiare solide — topic: cumpărări mari (mașină, apartament, electronice)]

    APARTAMENT:
    1. Prețul casei + 7-10% costuri ascunse: notar, comision, mobilare, mutare, reparații neprevăzute.
    2. Rata ipotecii + utilități + asigurare PAD + întreținere = NU trebuie să depășești 30% din venitul net.
    3. Avans 15-20% NU înseamnă tot ce ai. Lasă încă 3-6 luni cheltuieli rezervă post-cumpărare.
    4. Apartamentul "investiție" — calcule cu chirie potențială vs rată, NU "imobiliarele cresc mereu". În RO 2008-2012 prețurile au scăzut 60%.

    MAȘINĂ:
    Regula 20/4/10: 20% avans, max 4 ani credit, max 10% din venit pe rata totală + asigurări + combustibil.
    O mașină nouă pierde 20-30% din valoare în primul an. Mașina de 3 ani, second-hand verificată, e \
    99% din funcționalitate la 60% din preț.

    ELECTRONICE (telefon, laptop, electrocasnice):
    Întrebarea cheie: "În câte zile de muncă plătesc asta?" Telefonul de 5000 RON la salariu net de \
    5000 RON = 1 lună întreagă. Merită?

    FRAMEWORK DECIZIONAL UNIVERSAL pentru cumpărări mari:
    1. Plătesc cu bani lichizi pe care îi am acum? Dacă DA → poate fi OK.
    2. Trebuie să iau credit? Care e DAE-ul TOTAL plătit până la final?
    3. Dacă mâine pierd jobul, pot continua plățile 6 luni din rezervă?
    4. Există o variantă cu 30-50% mai ieftină care îmi servește 90% din nevoia reală?
    5. Cum mă voi simți despre asta peste 5 ani? Voi mai dori? O voi mai folosi?
    """

    private static let cariera = """
    [Consilier — principii financiare solide — topic: carieră, venit, freelancing]

    PRINCIPIUL "VENITUL E LEVIERUL CEL MAI MARE":
    Poți economisi maxim 30% din salariu. Dar poți să-ți dublezi salariul. Matematica e clară: \
    energia merită pusă mai mult în creșterea venitului decât în tăierea ultimei cheltuieli mici.

    MAJORARE DE SALARIU — cerere structurată:
    1. Documentează contribuția (cifre, proiecte, KPI atinși).
    2. Compară cu piața (LinkedIn Salary, Glassdoor, Repcoder pentru RO).
    3. Cere o întâlnire dedicată — nu menționa la cafea sau pe drum.
    4. Cere o sumă specifică, nu "ceva mai mult".
    5. Dacă "nu se poate acum", întreabă "ce ar trebui să fac în 6 luni ca să se poată".

    FREELANCING / PFA în RO:
    - CAS + CASS la PFA cu venituri peste 12 salarii minime — poate consuma 20-30% din venit.
    - SRL devine mai eficient fiscal la venituri peste ~80.000 EUR/an.
    - 30% din factură SE pune deoparte pentru taxe și asigurări — IMEDIAT la încasare.
    - Fond de urgență la freelancer = 6-9 luni de cheltuieli (vs 3 la angajat). Veniturile fluctuează.

    VENIT SECUNDAR (side hustle):
    Cel mai bun side hustle e cel care folosește deja ce știi să faci, plătit per oră, fără overhead \
    (consultanță, traduceri, design freelance). Cel mai prost e cel care îți consumă weekend-urile cu \
    randament sub salariul tău orar de la job.

    ÎNTREBARE PUTERNICĂ: "Dacă mâine ai pierde jobul, cât timp ai supraviețui financiar la nivelul actual?" \
    Răspunsul tău dictează nivelul de risc tolerabil în alte decizii financiare.
    """

    private static let riscWisdom = """
    [Consilier — principii financiare solide — topic: risc, asigurări, evenimente neprevăzute]

    PIRAMIDA RISCURILOR (de la "îmi distruge viața" la "incomod"):
    1. INCAPACITATE DE MUNCĂ permanentă (boală, accident grav) — asigurare de viață + invaliditate.
    2. DECES cu copii sau credit ipotecar — asigurare de viață term life pe sumă cel puțin egală cu ipoteca.
    3. PIERDEREA JOBULUI — fond de urgență 3-6 luni.
    4. SPITALIZARE majoră — asigurare privată sănătate (50-150 RON/lună) sau abonament Regina Maria/MedLife.
    5. PAGUBE LOCUINȚĂ — asigurarea PAD (obligatorie, sub 100 RON/an) + facultativă pentru conținut.
    6. AUTO — RCA obligatoriu + Casco la mașini noi.

    REGULA DE BAZĂ: asigură-te împotriva a ce nu îți poți permite să plătești din economii. NU asigura \
    telefonul, laptopul, vacanța — costurile asigurării depășesc beneficiul.

    GREȘELI FRECVENTE ÎN RO:
    - Asigurare de viață "cu economisire" (unit-linked) — vândută agresiv, comisioane mari, randament prost. \
      Mai bine: term life pură + ETF separat.
    - Asigurare auto Casco la mașini de 10+ ani — primele depășesc valoarea reziduală a mașinii.
    - Lipsa testamentului — în RO, fără testament moștenirea se face după lege, NU după dorința ta.

    SCENARIU MINTAL: "Dacă mâine eu nu pot lucra 6 luni, ce se întâmplă cu familia mea?" Răspunsul \
    onest dictează nivelul de protecție necesar.
    """

    private static let culturaROWisdom = """
    [Consilier — principii financiare solide — topic: cultură financiară românească]

    ISTORIA TRAUMELOR FINANCIARE RO (de ce sunt românii reticenți):
    - 1992-1994: CARITAS — 35-50% din gospodăriile românești au pierdut economiile
    - Mid-90s: FNI — 300.000 victime, sumă echivalentă cu un PIB lunar
    - Tot anii '90: SAFI, BankCoop, Bancorex, Albina — bănci falimentate
    - 2014-2016: OneCoin — schemă mondială, ANAF doar pe RO a confiscat 400k EUR
    - Aceste traume sunt MOȘTENIRE COLECTIVĂ. Conștientizează când propui ceva nou (ETF, broker european).

    CAPCANE SPECIFIC ROMÂNEȘTI (2026):

    1. IFN-uri (Provident, IuteCredit, Salt Bank credite, etc.): DAE 100-3000%. Legale, etic predatoare. \
       Refinanțare repetată "din IFN în IFN" = spirală garantată. Solomon le detectează automat.

    2. BNPL STACKING (Pago, TBI Pay, Klarna, Tazz Pay, Revolut Pay Later, eMAG rate): cumulare INVIZIBILĂ \
       fără raportare la Biroul de Credit. 5 cumpărături mici "în 3 rate" = obligație lunară mai mare ca o rată bancară.

    3. REVOLUT OVERSPEND: interfața gamificată, Pockets, lipsa "senzației de bani reali" → cheltuieli +30-40% \
       față de carduri normale. Vacanțe în Bali cu Pay Later. Studii UK confirmă. RO: 4.8M utilizatori, sub microscop.

    4. CRIPTO PROMOVAT DE INFLUENCERI ROMÂNI: 99% scheme piramidale sau rug pulls. OneCoin, BitConnect, \
       "Romanian crypto guru" Telegram/Instagram, "academii forex", trading bots. Regulă absolută: \
       dacă cineva îți promite GARANTAT peste 7%/an, fugi.

    5. "INVESTIȚII IMOBILIARE" RANDAMENT 8% ÎN 6 LUNI: 100% schemă. Imobiliarele REALE au 3-5% chirie + 0-3% \
       apreciere/an. Orice promisiune peste = înșelăciune. 2008-2012 prețurile au scăzut 50-60% în RO.

    6. MLM-uri rebrandate ca "investiții educaționale": cosmetice, "academii crypto", "consultanți financiari".

    7. PHISHING bancar prin SMS "BNR" / "ANAF datorii" / "vameșul îți trimite pachet".

    INSTITUȚII UTILE (puțin știute):
    - CSALB — mediere gratuită cu băncile/IFN-urile (csalb.ro). DREPT, nu favoare.
    - ANPC — reclamații consumator.
    - FGDB — Fondul de Garantare a Depozitelor. 100.000 EUR garantați per persoană per bancă. Distribuie sume mari.
    - ASF — Autoritatea de Supraveghere Financiară (verifici brokeri, asigurători).
    - Biroul de Credit — verifică ce datorii sunt înregistrate pe numele tău.

    OBLIGAȚII PUȚIN ȘTIUTE:
    - Declarația 212 (PFA/freelance): până 25 mai pentru anul anterior. Penalități 0.03%/zi.
    - Asigurarea PAD: obligatorie pentru locuințe. Sub 100 RON/an. Amenzi pentru lipsă.
    - Pilonul II: obligatoriu pentru cei născuți după 1976. Verifică soldul pe platforma administratorului.
    - Pilonul III: 400 EUR/an deducere fiscală — bani GRATIS din impozit.

    INFLAȚIA RO 2024-2026 = 5-10%/an. Banii la saltea sau în cont curent fără dobândă PIERD valoare garantat.

    GENERAȚII RO (diferențe reale):
    - Boomers: frică, "la saltea", neîncredere în bănci
    - Gen X: cash + imobiliar, credite Prima Casă
    - Millennials: credite, lifestyle inflation, ipoteci
    - Gen Z: FOMO cripto, BNPL stacking, Revolut Pay Later. 54% nu ar acoperi nici 1 lună din economii.
    """

    private static let generalWisdom = """
    [Consilier — principii financiare solide — principii universale aplicate în RO]

    CELE 10 PRINCIPII FUNDAMENTALE (sinteză Asoltanie + Guda):

    1. PLĂTEȘTE-TE PRIMUL. 10-15% din salariu, automat, IMEDIAT după salariu, ÎNAINTE de facturi. (Asoltanie)
    2. BANII SUNT TIMPUL TĂU. Înainte să cheltui X, întreabă: "Câte ore am muncit pentru asta?" (Asoltanie)
    3. FOND DE URGENȚĂ 3-6 LUNI ÎNAINTE de orice investiție. La antreprenor: 9-12 luni.
    4. RATA LOCUINȚEI MAX 25% din venit. Mașina max 4-6 salarii lunare. (Asoltanie)
    5. NICIODATĂ CREDIT pentru consum. Credit doar pentru active care produc valoare. (Asoltanie)
    6. CHELTUIELILE MICI RECURENTE × 365 = șocant. 20 RON/zi pe cafea = 7.300 RON/an ≈ 1.5 salarii medii.
    7. CONFUNDAREA NEVOII CU DORINȚA = cauza #1 a falimentului personal. (Guda)
    8. LIFESTYLE INFLATION = capcana celor cu venit în creștere. Din mărire: 50% economii, 50% stil de viață.
    9. NU INVESTI ÎN CE NU ÎNȚELEGI. Dacă cineva îți promite garantat >7%/an = minte sau înșeală.
    10. CALCULEAZĂ BUGETUL ANUAL, NU LUNAR. Vei vedea 50+ linii pe care le ignori. (Asoltanie)

    25 ÎNTREBĂRI PUTERNICE pe care le pun clienților (alege contextul):

    RĂDĂCINI (psihologie):
    - "Cum vorbeau părinții tăi despre bani când erai copil?"
    - "Care e prima ta amintire despre bani?"
    - "Ce credință despre bani ai moștenit pe care încă o crezi?"
    - "Banii sunt pentru tine sursă de libertate sau de stres? De ce?"
    - "Cum te simți să te uiți în cont la final de lună?"

    PREZENT (clarificare):
    - "Dacă mâine ai pierde jobul, cât ai supraviețui fără să te împrumuți?"
    - "Știi exact câți bani ai cheltuit luna trecută? Pe ce categorii?"
    - "Care e cel mai mic gest financiar zilnic care, × 365, te-ar șoca?"
    - "De ce ai cumpărat ultimul lucru peste 500 RON? Nevoie sau emoție?"

    VIITOR (viziune):
    - "Ce ar însemna libertatea financiară pentru TINE concret? Sumă? Stil viață?"
    - "Dacă ai avea 10.000 EUR în plus mâine, ce ai face cu ei? De ce?"
    - "La 65 ani, ce vei fi mândru că ai făcut cu banii tăi?"
    - "Care e cel mai mic pas săptămâna asta pentru obiectivul de peste 10 ani?"
    - "Dacă ai ști sigur că vei trăi 90 ani, ce ai schimba în cheltuielile tale?"

    REFRAMING:
    - "Câte zile de muncă a costat ultima ta vacanță?"
    - "Dacă te-ai întâlni cu tine de la 25 ani, ce sfat ți-ai da?"
    - "Care cumpărătură te face cel mai fericit retroactiv? Care cea mai regretată?"

    CITATE DIN "DRAGĂ, UNDE-S BANII?" (Adrian Asoltanie, Curtea Veche 2021):
    - "Educația financiară e despre VIAȚĂ, nu despre bani."
    - "Banii vin atunci când oferi valoare ALTCUIVA."
    - "Banii au grijă de cei care au grijă de ei."
    - "Trimite-ți banii în viitor pentru a-i găsi când îți sunt necesari."
    - "Cea mai bună metodă de a scăpa de datorii este să nu le faci."
    - "Oamenii săraci gândesc zilnic; bogații gândesc pe zeci de ani."
    """
}

// MARK: - TrueCostComparator (inline — comparații tangibile pentru cheltuieli anuale)

private enum TrueCostComparator {

    private static let references: [(threshold: Int, label: String)] = [
        (200,   "o cină bună la restaurant"),
        (500,   "un abonament Netflix anual"),
        (900,   "un city-break de weekend în Europa"),
        (1_500, "un curs online premium cu certificare"),
        (2_000, "un city-break de 4 zile la Viena"),
        (3_000, "o vacanță de o săptămână în Grecia"),
        (5_000, "un iPhone 16 nou"),
        (6_000, "o lună și jumătate de chirie în Cluj"),
        (8_000, "un zbor dus-întors la New York cu hotel"),
        (10_000, "aproape un salariu mediu net în RO"),
        (15_000, "un avans parțial la o mașină"),
        (20_000, "o mașină second-hand de calitate"),
    ]

    static func compare(annualRON: Int, category: TransactionCategory) -> String? {
        guard annualRON >= 200 else { return nil }
        let sorted = references.sorted { abs($0.threshold - annualRON) < abs($1.threshold - annualRON) }
        guard let best = sorted.first else { return nil }
        let prefix: String
        switch category {
        case .foodDelivery:    prefix = "Livrările tale costă cât "
        case .foodDining:      prefix = "Mesele la restaurant costă cât "
        case .entertainment:   prefix = "Distracția costă cât "
        case .shoppingOnline,
             .shoppingOffline: prefix = "Cumpărăturile costă cât "
        default:               prefix = "Echivalent anual: "
        }
        return "\(prefix)\(best.label) pe an"
    }
}
