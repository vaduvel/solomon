import Foundation
import SolomonCore

/// Calculează contribuția lunară necesară pentru atingerea unui obiectiv financiar.
///
/// Formula: `ceil(amountRemaining / max(1, monthsRemaining))`
///
/// - Conservatoriu: `DateComponents.month` rotunjește în jos, deci `monthsRemaining`
///   poate fi 1 chiar dacă mai sunt 1.9 luni → `monthlyRequired` este supraestimat,
///   ceea ce e preferabil (te avertizează mai repede).
/// - Clamp la minim 1 lună pentru a evita împărțirea la zero.
/// - Goal-urile atinse (`isReached`) contribuie 0.
public struct GoalBudgetContribution: Sendable {

    public init() {}

    /// Contribuția lunară necesară pentru un singur goal.
    public func monthlyRequired(
        for goal: Goal,
        referenceDate: Date = Date(),
        calendar: Calendar = .gregorianRO
    ) -> Int {
        guard !goal.isReached else { return 0 }
        let amountRemaining = max(0, goal.amountTarget.amount - goal.amountSaved.amount)
        guard amountRemaining > 0 else { return 0 }
        let monthsRemaining = max(
            1,
            calendar.dateComponents([.month], from: referenceDate, to: goal.deadline).month ?? 1
        )
        return Int(ceil(Double(amountRemaining) / Double(monthsRemaining)))
    }

    /// Suma contribuțiilor lunare pentru toate goal-urile active (neatinse).
    public func totalMonthlySaving(
        for goals: [Goal],
        referenceDate: Date = Date(),
        calendar: Calendar = .gregorianRO
    ) -> Int {
        goals.reduce(0) { total, goal in
            total + monthlyRequired(for: goal, referenceDate: referenceDate, calendar: calendar)
        }
    }
}
