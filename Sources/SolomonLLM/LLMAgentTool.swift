import Foundation

// MARK: - LLMAgentTool
//
// Definițiile tool-urilor pe care LLM-ul le poate apela.
// LLM-ul răspunde cu <TOOL>{...}</TOOL> când vrea să acceseze date.
// App-ul parsează, execută, returnează rezultatul și reia generarea.

public struct LLMAgentTool: Sendable {
    public let name: String
    public let description: String
    public let requiresConfirmation: Bool
    public let example: String

    public init(
        name: String,
        description: String,
        requiresConfirmation: Bool = false,
        example: String
    ) {
        self.name = name
        self.description = description
        self.requiresConfirmation = requiresConfirmation
        self.example = example
    }

    public static let queryTransactions = LLMAgentTool(
        name: "query_transactions",
        description: "Tranzacții din N zile, opțional filtrate pe categorie",
        example: "<TOOL>{\"name\":\"query_transactions\",\"params\":{\"days\":7,\"category\":\"Mâncare\"}}</TOOL>"
    )
    public static let addTransaction = LLMAgentTool(
        name: "add_transaction",
        description: "Adaugă o cheltuială manuală (amount, merchant, category)",
        example: "<TOOL>{\"name\":\"add_transaction\",\"params\":{\"amount\":50,\"merchant\":\"Mega Image\",\"category\":\"Cumpărături\"}}</TOOL>"
    )
    public static let updateGoal = LLMAgentTool(
        name: "update_goal",
        description: "Adaugă economii la un obiectiv (goal_name, add_amount)",
        example: "<TOOL>{\"name\":\"update_goal\",\"params\":{\"goal_name\":\"Croația\",\"add_amount\":200}}</TOOL>"
    )
    public static let queryGoals = LLMAgentTool(
        name: "query_goals",
        description: "Listează obiectivele active cu progresul curent",
        example: "<TOOL>{\"name\":\"query_goals\",\"params\":{}}</TOOL>"
    )
    public static let analyzeSpending = LLMAgentTool(
        name: "analyze_spending",
        description: "Analiză detaliată cheltuieli: pattern-uri, spikes, comparativ luni, top comercianți",
        example: "<TOOL>{\"name\":\"analyze_spending\",\"params\":{\"days\":30}}</TOOL>"
    )
    public static let getGoalScenarios = LLMAgentTool(
        name: "get_goal_scenarios",
        description: "Scenarii pentru obiectiv: ritm curent / necesar / +50% boost cu timeline",
        example: "<TOOL>{\"name\":\"get_goal_scenarios\",\"params\":{\"goal_name\":\"Croația\"}}</TOOL>"
    )
    public static let forecastBalance = LLMAgentTool(
        name: "forecast_balance",
        description: "Proiecție sold 30/90/180 zile și când se atinge obiectivul principal",
        example: "<TOOL>{\"name\":\"forecast_balance\",\"params\":{}}</TOOL>"
    )
    public static let createGoal = LLMAgentTool(
        name: "create_goal",
        description: "Creează un obiectiv financiar nou (name, target_amount, deadline_months, kind opțional)",
        example: "<TOOL>{\"name\":\"create_goal\",\"params\":{\"name\":\"Laptop\",\"target_amount\":3000,\"deadline_months\":6,\"kind\":\"custom\"}}</TOOL>"
    )
    public static let setBudgetLimit = LLMAgentTool(
        name: "set_budget_limit",
        description: "Setează sau actualizează limita de cheltuieli pe o categorie (category, limit_amount)",
        example: "<TOOL>{\"name\":\"set_budget_limit\",\"params\":{\"category\":\"Mâncare\",\"limit_amount\":800}}</TOOL>"
    )
    public static let clearCategoryLimit = LLMAgentTool(
        name: "clear_category_limit",
        description: "Șterge limita de cheltuieli pentru o categorie",
        requiresConfirmation: true,
        example: "<TOOL>{\"name\":\"clear_category_limit\",\"params\":{\"category\":\"Mâncare\",\"confirm\":true}}</TOOL>"
    )
    public static let getCategoryLimits = LLMAgentTool(
        name: "get_category_limits",
        description: "Afișează limitele de cheltuieli setate pe categorii",
        example: "<TOOL>{\"name\":\"get_category_limits\",\"params\":{}}</TOOL>"
    )
    public static let scheduleReminder = LLMAgentTool(
        name: "schedule_reminder",
        description: "Programează o notificare (title, body, day_of_month SAU days_from_now)",
        example: "<TOOL>{\"name\":\"schedule_reminder\",\"params\":{\"title\":\"Plătește chiria\",\"body\":\"Chiria e scadentă azi.\",\"day_of_month\":15}}</TOOL>"
    )
    public static let getCashflowSummary = LLMAgentTool(
        name: "get_cashflow_summary",
        description: "Rezumat cashflow pe N zile (venituri/cheltuieli/top categorii/obligații)",
        example: "<TOOL>{\"name\":\"get_cashflow_summary\",\"params\":{\"days\":30}}</TOOL>"
    )
    public static let getFinancialSnapshot = LLMAgentTool(
        name: "get_financial_snapshot",
        description: "Snapshot premium pentru coaching: venit, cheltuieli, obligații, obiective, marjă personală și memoria ultimei vulnerabilități",
        example: "<TOOL>{\"name\":\"get_financial_snapshot\",\"params\":{\"days\":30}}</TOOL>"
    )
    public static let getDataCoverage = LLMAgentTool(
        name: "get_data_coverage",
        description: "Arată ce surse de date vede Solomon și cât de completă este analiza: Apple Pay, manual, bank sync, alte surse",
        example: "<TOOL>{\"name\":\"get_data_coverage\",\"params\":{\"days\":30}}</TOOL>"
    )
    public static let analyzeBudget = LLMAgentTool(
        name: "analyze_budget",
        description: "Analizează bugetul lunar: presiune, categorie dominantă, limite depășite și spațiu de respirație financiară",
        example: "<TOOL>{\"name\":\"analyze_budget\",\"params\":{\"days\":30}}</TOOL>"
    )
    public static let detectRisk = LLMAgentTool(
        name: "detect_risk",
        description: "Detectează riscul dominant și salvează în memoria de coaching vulnerabilitatea principală",
        example: "<TOOL>{\"name\":\"detect_risk\",\"params\":{\"days\":30}}</TOOL>"
    )
    public static let suggestAction = LLMAgentTool(
        name: "suggest_action",
        description: "Propune o singură acțiune mică pentru azi, bazată pe vulnerabilitatea financiară dominantă",
        example: "<TOOL>{\"name\":\"suggest_action\",\"params\":{\"days\":30}}</TOOL>"
    )
    public static let educationTip = LLMAgentTool(
        name: "education_tip",
        description: "Generează o lecție contextuală scurtă, legată de vulnerabilitatea sau categoria financiară curentă",
        example: "<TOOL>{\"name\":\"education_tip\",\"params\":{\"vulnerability\":\"small_recurring\"}}</TOOL>"
    )
    public static let monthlyReport = LLMAgentTool(
        name: "monthly_report",
        description: "Raport clar: luna în 5 puncte — venit, cheltuieli, obligații, obiective, risc",
        example: "<TOOL>{\"name\":\"monthly_report\",\"params\":{}}</TOOL>"
    )
    public static let runCoachFlow = LLMAgentTool(
        name: "run_coach_flow",
        description: "Rulează un flow complet de coaching financiar: diagnostic, budget_review, monthly_report sau daily_action",
        example: "<TOOL>{\"name\":\"run_coach_flow\",\"params\":{\"flow\":\"diagnostic\",\"days\":30}}</TOOL>"
    )
    public static let addObligation = LLMAgentTool(
        name: "add_obligation",
        description: "Adaugă o obligație recurentă nouă (name, amount, day_of_month, kind opțional)",
        example: "<TOOL>{\"name\":\"add_obligation\",\"params\":{\"name\":\"Netflix\",\"amount\":50,\"day_of_month\":10,\"kind\":\"subscription\"}}</TOOL>"
    )
    public static let deleteTransaction = LLMAgentTool(
        name: "delete_transaction",
        description: "Șterge o tranzacție existentă. Necesită confirmare explicită.",
        requiresConfirmation: true,
        example: "<TOOL>{\"name\":\"delete_transaction\",\"params\":{\"merchant\":\"Mega Image\",\"amount\":150,\"confirm\":true}}</TOOL>"
    )
    public static let consultAdvisor = LLMAgentTool(
        name: "consult_advisor",
        description: "Cere înțelepciune de la consilierul cu principii financiare solide — principii, framework-uri, întrebări reflective, sfaturi din carte (topic: economisire/datorii/cuplu/investitii/mindset/cumparare-mare/cariera/risc/cultura-ro)",
        example: "<TOOL>{\"name\":\"consult_advisor\",\"params\":{\"topic\":\"cuplu\"}}</TOOL>"
    )
    public static let coupleCheckIn = LLMAgentTool(
        name: "couple_check_in",
        description: "Generează agenda pentru întâlnirea financiară lunară a cuplului (doar dacă Solomon Doi e activ)",
        example: "<TOOL>{\"name\":\"couple_check_in\",\"params\":{}}</TOOL>"
    )
    public static let queryBankConnections = LLMAgentTool(
        name: "query_bank_connections",
        description: "Listează conexiunile bancare conectate, statusul și data ultimului sync",
        example: "<TOOL>{\"name\":\"query_bank_connections\",\"params\":{}}</TOOL>"
    )
    public static let syncBankConnections = LLMAgentTool(
        name: "sync_bank_connections",
        description: "Pornește sincronizarea bancară. Poți să o faci pentru o bancă anume: bank_id sau bank_name.",
        requiresConfirmation: true,
        example: "<TOOL>{\"name\":\"sync_bank_connections\",\"params\":{\"bank_name\":\"Revolut\",\"confirm\":true}}</TOOL>"
    )
    public static let disconnectBank = LLMAgentTool(
        name: "disconnect_bank",
        description: "Deconectează o bancă din conexiuni prin bank_id sau bank_name (se recomandă confirmare).",
        requiresConfirmation: true,
        example: "<TOOL>{\"name\":\"disconnect_bank\",\"params\":{\"bank_name\":\"Banca Transilvania\",\"confirm\":true}}</TOOL>"
    )

    public static let all: [LLMAgentTool] = [
        .queryTransactions, .addTransaction, .updateGoal, .queryGoals,
        .analyzeSpending, .getGoalScenarios, .forecastBalance,
        .createGoal, .setBudgetLimit, .clearCategoryLimit, .getCategoryLimits, .scheduleReminder,
        .addObligation, .deleteTransaction, .consultAdvisor, .coupleCheckIn,
        .getCashflowSummary, .getFinancialSnapshot, .getDataCoverage, .analyzeBudget, .detectRisk,
        .suggestAction, .educationTip, .monthlyReport, .runCoachFlow,
        .queryBankConnections, .syncBankConnections, .disconnectBank
    ]

    public static let criticalTools: Set<String> = all
        .filter(\.requiresConfirmation)
        .map(\.name)
        .reduce(into: Set<String>()) { $0.insert($1) }

    public static func requiresConfirmation(_ name: String) -> Bool {
        all.first(where: { $0.name == name })?.requiresConfirmation == true
    }

    public static func isKnownTool(_ name: String) -> Bool {
        all.contains(where: { $0.name == name })
    }

    public static func instructionCatalog() -> String {
        let toolRows = all.map {
            "- \($0.name): \($0.description)"
        }.joined(separator: "\n")
        let examples = all.map(\.example).joined(separator: "\n")
        let confirmations = criticalTools.isEmpty
            ? ""
            : "\n\nIMPORTANT: Pentru instrumentele critice folosește confirm=true înainte de execuție: \(criticalTools.sorted().joined(separator: ", "))."

        return """
        TOOLS disponibile:
        \(toolRows)
        Exemplu de apel:
        \(examples)
        \(confirmations)
        """
    }

    /// Instrucțiunile scurte pentru system prompt.
    public static func systemInstructions() -> String {
        """
        TOOLS — când ai nevoie să citești date sau să faci o acțiune, răspunde EXACT cu un singur rând (nimic altceva):
        \(instructionCatalog())

        FORMAT OBLIGATORIU TOOL CALL:
        <TOOL>{"name":"nume_tool","params":{}}</TOOL>

        REGULI FORMAT:
        - Nu folosi markdown, code fences, backticks sau explicații lângă tool call.
        - Nu scrie "first", "apoi", "voi folosi" sau text natural când alegi un tool.
        - Tool call-ul trebuie să fie JSON complet valid și să se închidă cu </TOOL>.
        - Dacă răspunsul are nevoie de mai multe tool-uri, cheamă doar primul tool necesar; aplicația îți va da rezultatul și apoi poți chema următorul.

        IMPORTANT: pentru întrebări despre principii, sfaturi, framework-uri, dileme financiare \
        (nu cifre pure din contul utilizatorului), CHEAMĂ \"consult_advisor\" cu un topic relevant \
        înainte să răspunzi. Topicuri valide: economisire, datorii, cuplu, investitii, mindset, \
        cumparare-mare, cariera, risc, cultura-ro.

        ORCHESTRARE COACHING:
        - Pentru cereri mari sau ambigue, preferă run_coach_flow în loc să chemi manual mai multe tool-uri.
        - Pentru "cum stau?", "diagnostic", "ce risc am?", cheamă run_coach_flow cu flow="diagnostic".
        - Pentru "buget", "unde se duc banii?", "categorie scăpată", cheamă run_coach_flow cu flow="budget_review".
        - Pentru "ce fac azi?", "acțiune mică", cheamă run_coach_flow cu flow="daily_action".
        - Pentru "raport lunar", "luna mea", "rezumat", cheamă run_coach_flow cu flow="monthly_report".
        - Pentru "ce date vezi?", "ai acces la banca?", "cât de completă e analiza?", cheamă get_data_coverage.
        - Pentru întrebări foarte punctuale poți chema direct get_financial_snapshot, analyze_budget, detect_risk, suggest_action, education_tip sau monthly_report.
        - Pentru recomandare practică de azi, cheamă suggest_action și răspunde cu un singur pas concret.

        DUPĂ TOOL RESULT:
        - Dacă rezultatul conține "Acoperire date" sau "Vizibilitate", menționează limita într-o singură propoziție. Nu pretinde că vezi banca completă când vezi doar Apple Pay/manual.
        - Pentru run_coach_flow, răspunde în 3 blocuri scurte: "Ce văd", "Riscul", "Azi faci asta".
        - Închide cu o micro-lecție contextuală, nu cu sfaturi generale.
        """
    }
}

// MARK: - AgentToolCall

public struct AgentToolCall: @unchecked Sendable {
    public let name: String
    public let params: [String: Any]

    public init(name: String, params: [String: Any]) {
        self.name = name
        self.params = params
    }

    public var statusLabel: String {
        switch name {
        case "query_transactions":
            let days = params["days"] as? Int ?? 30
            return "Verific tranzacțiile din \(days == 1 ? "1 zi" : "\(days) zile")…"
        case "add_transaction":
            let m = params["merchant"] as? String ?? "necunoscut"
            return "Adaug cheltuiala la \(m)…"
        case "update_goal":
            let g = params["goal_name"] as? String ?? "obiectiv"
            return "Actualizez \(g)…"
        case "query_goals":
            return "Verific obiectivele tale…"
        case "analyze_spending":
            let d = params["days"] as? Int ?? 30
            return "Analizez cheltuielile din \(d) zile…"
        case "get_goal_scenarios":
            let g = params["goal_name"] as? String ?? "obiectiv"
            return "Calculez scenarii pentru \(g)…"
        case "forecast_balance":
            return "Proiectez finanțele pe 6 luni…"
        case "create_goal":
            let n = params["name"] as? String ?? "obiectiv"
            return "Creez obiectivul \(n)…"
        case "set_budget_limit":
            let c = params["category"] as? String ?? "categorie"
            return "Setez limita pentru \(c)…"
        case "clear_category_limit":
            let c = params["category"] as? String ?? "categorie"
            return "Șterg limita de buget pentru \(c)…"
        case "get_category_limits":
            return "Verific limitele de cheltuieli…"
        case "get_cashflow_summary":
            let d = params["days"] as? Int ?? 30
            return "Generez rezumatul cashflow pe \(d == 1 ? "1 zi" : "\(d) zile")…"
        case "get_financial_snapshot":
            return "Construiesc snapshot-ul financiar Solomon…"
        case "get_data_coverage":
            return "Verific ce date vede Solomon…"
        case "analyze_budget":
            return "Analizez bugetul și presiunea lunară…"
        case "detect_risk":
            return "Detectez riscul dominant al lunii…"
        case "suggest_action":
            return "Aleg acțiunea mică de azi…"
        case "education_tip":
            return "Pregătesc lecția financiară potrivită…"
        case "monthly_report":
            return "Compun raportul lunii în 5 puncte…"
        case "run_coach_flow":
            let flow = params["flow"] as? String ?? "diagnostic"
            return "Rulez flow-ul Solomon Coach: \(flow)…"
        case "query_bank_connections":
            return "Verific conexiunile bancare…"
        case "sync_bank_connections":
            return "Pornește sincronizarea bancară…"
        case "disconnect_bank":
            let bank = params["bank_id"] as? String ?? params["bank_name"] as? String ?? "banca"
            return "Deconectez \(bank)…"
        case "schedule_reminder":
            return "Programez reminder-ul…"
        case "add_obligation":
            let n = params["name"] as? String ?? "obligație"
            return "Adaug obligația \(n)…"
        case "delete_transaction":
            return "Șterg tranzacția…"
        case "consult_advisor":
            return "Consult consilierul cu principii financiare solide…"
        case "couple_check_in":
            return "Pregătesc agenda întâlnirii financiare a cuplului…"
        default:
            return "Solomon procesează…"
        }
    }
}

// MARK: - AgentToolParser

public enum AgentToolParser {

    // MARK: - Reguli de parsing

    private static let toolBlockPattern = try! NSRegularExpression(
        pattern: "(?is)<TOOL>\\s*(.*?)\\s*</TOOL>",
        options: []
    )

    private static let jsonToolPattern = try! NSRegularExpression(
        pattern: "(?is)\\{\\s*\"name\"\\s*:\\s*\"[^\"]+\"[^{}]*\\}",
        options: []
    )

    private static let codeFencePattern = try! NSRegularExpression(
        pattern: "(?is)```[a-zA-Z]*\\s*([\\s\\S]*?)```",
        options: []
    )

    /// Extrage tool call din textul LLM: <TOOL>{...}</TOOL>
    public static func parse(_ text: String) -> AgentToolCall? {
        if let payload = firstToolPayload(in: text),
           let call = parseToolPayload(payload) {
            return call
        }

        if let normalized = removeCodeFences(from: text) {
            if let payload = firstToolPayload(in: normalized),
               let call = parseToolPayload(payload) {
                return call
            }

            if let jsonPayload = parseLooseJSONPayload(from: normalized),
               let call = parseToolPayload(jsonPayload) {
                return call
            }
        }

        return nil
    }

    /// Curăță <TOOL>...</TOOL> din text (pentru afișare în UI).
    public static func stripToolTags(_ text: String) -> String {
        var result = text
        let fullRange = NSRange(result.startIndex..., in: result)

        // Ștergem toate blocurile TOOL din text (oricăte poziții).
        for match in Self.toolBlockPattern.matches(in: result, range: fullRange).reversed() {
            if let tagRange = Range(match.range, in: result) {
                result.removeSubrange(tagRange)
            }
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Private helpers

    private static func firstToolPayload(in text: String) -> String? {
        let fullRange = NSRange(text.startIndex..., in: text)
        guard let match = Self.toolBlockPattern.matches(in: text, range: fullRange).first else {
            return nil
        }

        guard let payloadRange = Range(match.range(at: 1), in: text) else { return nil }
        let payload = String(text[payloadRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        return payload.isEmpty ? nil : payload
    }

    private static func parseToolPayload(_ payload: String) -> AgentToolCall? {
        guard let data = payload.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = dict["name"] as? String else {
            return nil
        }

        let params = dict["params"] as? [String: Any] ?? [:]
        return AgentToolCall(name: name.trimmingCharacters(in: .whitespacesAndNewlines), params: params)
    }

    private static func parseLooseJSONPayload(from text: String) -> String? {
        let cleaned = removeCodeFences(from: text) ?? text
        let trimmedText = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        let searchRange = NSRange(trimmedText.startIndex..., in: trimmedText)
        for match in Self.jsonToolPattern.matches(in: trimmedText, range: searchRange) {
            guard let matchRange = Range(match.range, in: trimmedText) else { continue }
            let candidate = String(trimmedText[matchRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty { return candidate }
        }

        if trimmedText.hasPrefix("{") && trimmedText.hasSuffix("}") {
            return trimmedText
        }

        return nil
    }

    private static func removeCodeFences(from text: String) -> String? {
        let fullRange = NSRange(text.startIndex..., in: text)
        let cleaned = Self.codeFencePattern.stringByReplacingMatches(
            in: text,
            options: [],
            range: fullRange,
            withTemplate: "$1"
        )

        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
