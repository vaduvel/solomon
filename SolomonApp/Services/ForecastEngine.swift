import Foundation
import SolomonCore
import SolomonStorage

// MARK: - ForecastEngine
//
// Proiectează soldul financiar pe 6 luni pe baza venitului, obligațiilor și
// ritmului curent de cheltuieli. Funcționează și pentru utilizatorii noi
// (fără tranzacții): folosește venit din profil + obligații declarate ca fallback.

// MARK: - Output types

struct MonthForecast: Identifiable {
    let id = UUID()
    let label: String           // "Iun", "Iul", etc.
    let amount: Double          // sold proiectat sau cheltuit (RON)
    let isProjected: Bool       // false = date reale, true = proiecție
    let isCurrentMonth: Bool
    let goalProgressPercent: Int // progress obiectiv principal (0..100)
    let isRisk: Bool            // sold proiectat < obligații lunare
}

struct ForecastSummary {
    let month1Balance: Int      // sold estimat în 30 zile
    let month3Balance: Int      // sold estimat în 3 luni
    let month6GoalPercent: Int  // % obiectiv principal la 6 luni
    let firstRiskMonth: String? // prima lună cu risc (nil dacă nu există)
    let goalReachDate: String?  // "Aug 2026" sau nil dacă nu e fezabil
}

// MARK: - Engine

@MainActor
final class ForecastEngine {

    // MARK: - Main entry point

    func forecast(
        monthlyIncomeEstimate: Int,
        monthlySpendingAvg: Int,
        obligations: [Obligation],
        goals: [Goal],
        historicalMonths: [(label: String, amount: Double)],   // ultimele 3 luni reale
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> (months: [MonthForecast], summary: ForecastSummary) {

        let monthlyObligations = obligations.reduce(0) { $0 + $1.amount.amount }

        // Spending fallback pentru user nou: 70% din venit
        let spending = monthlySpendingAvg > 0
            ? monthlySpendingAvg
            : Int(Double(monthlyIncomeEstimate) * 0.70)

        // Net lunar după cheltuieli + obligații
        let netMonthly = monthlyIncomeEstimate - spending - monthlyObligations

        // Obiectivul principal (primul activ)
        let primaryGoal = goals.first

        // Economii necesare pentru obiective
        let goalsMonthlySaving = goals.reduce(0) { acc, g in
            let months = max(1, calendar.dateComponents([.month], from: referenceDate, to: g.deadline).month ?? 1)
            let remaining = g.amountTarget.amount - g.amountSaved.amount
            return acc + max(0, remaining / months)
        }

        // Sold curent estimat = venit - cheltuieli din luna curentă
        let dayOfMonth = calendar.component(.day, from: referenceDate)
        let daysInMonth = calendar.range(of: .day, in: .month, for: referenceDate)?.count ?? 30
        let fractionMonthPassed = Double(dayOfMonth) / Double(daysInMonth)
        let currentBalance = Int(Double(netMonthly) * (1 - fractionMonthPassed))

        // Construiește 3 bare istorice + luna curentă + 3 bare proiectate = 7 bare total
        var months: [MonthForecast] = []

        // Bare istorice (reale)
        let hist = historicalMonths.suffix(3)
        for (i, h) in hist.enumerated() {
            let isCurrentMonth = (i == hist.count - 1)
            months.append(MonthForecast(
                label: h.label,
                amount: h.amount,
                isProjected: false,
                isCurrentMonth: isCurrentMonth,
                goalProgressPercent: goalProgressAt(goal: primaryGoal, addedSaving: 0),
                isRisk: false
            ))
        }

        // Bare proiectate (luni 1-4 după luna curentă)
        var projectedBalance = currentBalance
        var firstRiskMonth: String? = nil
        var goalReachDate: String? = nil
        var goalSavingsAccumulated = primaryGoal.map { Double($0.amountSaved.amount) } ?? 0

        for offset in 1...4 {
            guard let futureDate = calendar.date(byAdding: .month, value: offset, to: referenceDate) else { continue }
            let label = monthLabelRO(futureDate, calendar: calendar)

            projectedBalance += netMonthly
            goalSavingsAccumulated += Double(goalsMonthlySaving)

            let isRisk = projectedBalance < monthlyObligations && monthlyObligations > 0
            if isRisk && firstRiskMonth == nil { firstRiskMonth = label }

            // Check dacă obiectivul e atins
            if let goal = primaryGoal, goalReachDate == nil {
                let total = goal.amountTarget.amount
                if Int(goalSavingsAccumulated) >= total {
                    let f = DateFormatter()
                    f.locale = Locale(identifier: "ro_RO")
                    f.dateFormat = "MMM yyyy"
                    goalReachDate = f.string(from: futureDate).capitalized
                }
            }

            let goalPct = primaryGoal.map {
                min(100, Int((goalSavingsAccumulated / Double($0.amountTarget.amount)) * 100))
            } ?? 0

            months.append(MonthForecast(
                label: label,
                amount: Double(max(0, projectedBalance)),
                isProjected: true,
                isCurrentMonth: false,
                goalProgressPercent: goalPct,
                isRisk: isRisk
            ))
        }

        // Normalizăm pentru bare (maxim pe toate)
        let maxAmount = months.map { $0.amount }.max() ?? 1

        // Summary la 1 / 3 / 6 luni
        let m1 = months.first(where: { $0.isProjected })
        let m3 = months.filter { $0.isProjected }.dropFirst().first
        let m6GoalPct = months.filter { $0.isProjected }.last?.goalProgressPercent ?? 0

        let summary = ForecastSummary(
            month1Balance: m1.map { Int($0.amount) } ?? 0,
            month3Balance: m3.map { Int($0.amount) } ?? 0,
            month6GoalPercent: m6GoalPct,
            firstRiskMonth: firstRiskMonth,
            goalReachDate: goalReachDate
        )

        _ = maxAmount // suprima warning
        return (months, summary)
    }

    // MARK: - Helpers

    private func goalProgressAt(goal: Goal?, addedSaving: Double) -> Int {
        guard let g = goal else { return 0 }
        let total = Double(g.amountTarget.amount)
        guard total > 0 else { return 0 }
        return min(100, Int(((Double(g.amountSaved.amount) + addedSaving) / total) * 100))
    }

    private func monthLabelRO(_ date: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "MMM"
        return f.string(from: date).capitalized
    }
}
