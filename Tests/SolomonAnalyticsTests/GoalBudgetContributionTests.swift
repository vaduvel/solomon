import Testing
import Foundation
@testable import SolomonAnalytics
import SolomonCore

// MARK: - Helpers

private let cal: Calendar = .gregorianRO

private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
    var c = DateComponents()
    c.year = y; c.month = m; c.day = d
    return cal.date(from: c) ?? Date()
}

private func makeGoal(
    kind: GoalKind = .vacation,
    destination: String? = "Test",
    target: Int,
    saved: Int = 0,
    deadline: Date
) -> Goal {
    Goal(kind: kind, destination: destination,
         amountTarget: Money(target), amountSaved: Money(saved), deadline: deadline)
}

// MARK: - GoalBudgetContributionTests

@Suite struct GoalBudgetContributionTests {

    let contrib = GoalBudgetContribution()

    // MARK: - monthlyRequired — cazuri de bază

    @Test("Goal deja atins returnează 0")
    func reachedGoalReturnsZero() {
        let goal = makeGoal(target: 2000, saved: 2000, deadline: date(2026, 8, 1))
        #expect(contrib.monthlyRequired(for: goal, referenceDate: date(2026, 5, 13)) == 0)
    }

    @Test("Goal cu saved > target returnează 0")
    func overSavedGoalReturnsZero() {
        let goal = makeGoal(target: 2000, saved: 2500, deadline: date(2026, 8, 1))
        #expect(contrib.monthlyRequired(for: goal, referenceDate: date(2026, 5, 13)) == 0)
    }

    @Test("1 lună rămase — monthly = întreaga sumă rămasă")
    func oneMonthRemainingEqualsFullAmount() {
        // 13 mai → 1 iulie = 1 lună (DateComponents.month rotunjește în jos)
        let goal = makeGoal(target: 2000, saved: 0, deadline: date(2026, 7, 1))
        let monthly = contrib.monthlyRequired(for: goal, referenceDate: date(2026, 5, 13))
        #expect(monthly == 2000)
    }

    @Test("2 luni rămase — monthly = jumătate din sumă (ceil)")
    func twoMonthsRemainingHalvesAmount() {
        // 13 mai → 1 iulie = 1 lună... 1 august = 2 luni
        let goal = makeGoal(target: 2000, saved: 0, deadline: date(2026, 8, 1))
        let monthly = contrib.monthlyRequired(for: goal, referenceDate: date(2026, 5, 13))
        #expect(monthly == 1000)  // ceil(2000/2) = 1000
    }

    @Test("4 luni rămase cu sumă impară — ceil rotunjește în sus")
    func ceilRoundsUpForOddAmount() {
        // 1001 RON / 4 luni = 250.25 → ceil = 251
        let goal = makeGoal(target: 1001, saved: 0, deadline: date(2026, 9, 13))
        let monthly = contrib.monthlyRequired(for: goal, referenceDate: date(2026, 5, 13))
        #expect(monthly == 251)  // ceil(1001/4)
    }

    @Test("Partial saved — monthly se calculează pe suma rămasă")
    func partiallySavedUsesRemainingAmount() {
        // 3000 target, 800 saved → 2200 remaining / 4 luni = 550
        let goal = makeGoal(target: 3000, saved: 800, deadline: date(2026, 9, 13))
        let monthly = contrib.monthlyRequired(for: goal, referenceDate: date(2026, 5, 13))
        #expect(monthly == 550)  // ceil(2200/4) = 550
    }

    @Test("Deadline în trecut — clamp la 1 lună (nu divide cu 0 sau negativ)")
    func pastDeadlineClampedToOneMonth() {
        // Deadline trecut → monthsRemaining < 0 → max(1, x) = 1
        let goal = makeGoal(target: 1000, saved: 0, deadline: date(2025, 1, 1))
        let monthly = contrib.monthlyRequired(for: goal, referenceDate: date(2026, 5, 13))
        #expect(monthly == 1000)  // clamp la 1 lună → întreaga sumă
    }

    @Test("Deadline exact azi — clamp la 1 lună")
    func deadlineTodayClampedToOneMonth() {
        let ref = date(2026, 5, 13)
        let goal = makeGoal(target: 600, saved: 0, deadline: ref)
        let monthly = contrib.monthlyRequired(for: goal, referenceDate: ref)
        #expect(monthly == 600)
    }

    // MARK: - totalMonthlySaving

    @Test("Lista goală returnează 0")
    func emptyGoalsReturnZero() {
        #expect(contrib.totalMonthlySaving(for: [], referenceDate: date(2026, 5, 13)) == 0)
    }

    @Test("Goal-urile atinse sunt excluse din total")
    func reachedGoalsExcludedFromTotal() {
        let active = makeGoal(target: 1200, saved: 0, deadline: date(2026, 9, 13))  // 4 luni = 300/lună
        let reached = makeGoal(target: 500, saved: 500, deadline: date(2026, 8, 1))
        let total = contrib.totalMonthlySaving(for: [active, reached], referenceDate: date(2026, 5, 13))
        #expect(total == 300)  // reached contribuie 0
    }

    @Test("Multiple goal-uri active — sumă corectă")
    func multipleActiveGoalsSumCorrectly() {
        let ref = date(2026, 5, 13)
        // Croatia: 2000 RON / 1 lună = 2000
        let croatia = makeGoal(target: 2000, saved: 0, deadline: date(2026, 7, 1))
        // Fond urgenta: 3600 RON / 4 luni = 900
        let fond = makeGoal(kind: .emergencyFund, target: 3600, saved: 0, deadline: date(2026, 9, 13))
        let total = contrib.totalMonthlySaving(for: [croatia, fond], referenceDate: ref)
        #expect(total == 2900)  // 2000 + 900
    }

    @Test("Goal cu 12 luni rămase — monthly corect")
    func twelveMonthGoalDividesEvenly() {
        let ref = date(2026, 5, 1)
        let goal = makeGoal(target: 12000, saved: 0, deadline: date(2027, 5, 1))
        let monthly = contrib.monthlyRequired(for: goal, referenceDate: ref)
        #expect(monthly == 1000)  // 12000 / 12 = 1000
    }

    // MARK: - Integrare cu SafeToSpendCalculator

    @Test("Goal Croatia integrat in SafeToSpend — buget redus corect")
    func croatiaGoalReducesSafeToSpend() {
        let ref = date(2026, 5, 13)
        // Daniel: 4000 RON salariu, 1200 RON cheltuit → balance 2800
        // Obligatii rămase: 700 RON
        // Goal Croatia: 2000 RON / 1 lună = 2000 RON/lună
        let croatia = makeGoal(target: 2000, saved: 0, deadline: date(2026, 7, 1))
        let goalSaving = contrib.totalMonthlySaving(for: [croatia], referenceDate: ref)

        let calc = SafeToSpendCalculator()
        let budget = calc.calculate(
            currentBalance: Money(2800),
            obligationsRemaining: Money(700 + goalSaving),  // 700 + 2000 = 2700
            daysUntilNextPayday: 15,
            monthlyIncomeReference: Money(4000)
        )

        #expect(budget.availableAfterObligations.amount == 100)  // 2800 - 2700
        #expect(budget.isTight == true)  // 6 RON/zi < 40 RON threshold
    }

    @Test("Fara goal — buget mai relaxat")
    func noGoalGivesRelaxedBudget() {
        let calc = SafeToSpendCalculator()
        let budget = calc.calculate(
            currentBalance: Money(2800),
            obligationsRemaining: Money(700),
            daysUntilNextPayday: 15,
            monthlyIncomeReference: Money(4000)
        )

        #expect(budget.availableAfterObligations.amount == 2100)  // 2800 - 700
        #expect(budget.isTight == false)  // 140 RON/zi > 40 RON threshold
    }

    @Test("Secondary income 1500 RON mareste safe-to-spend")
    func secondaryIncomeIncreasesAvailableBudget() {
        let ref = date(2026, 5, 13)
        let croatia = makeGoal(target: 2000, saved: 0, deadline: date(2026, 7, 1))
        let goalSaving = contrib.totalMonthlySaving(for: [croatia], referenceDate: ref)

        // Cu secondary income: totalMonthlyIncome = 4000 + 1500 = 5500
        let totalIncome = 5500
        let spentSince = 1200
        let estimatedBalance = max(0, totalIncome - spentSince)  // 4300

        let calc = SafeToSpendCalculator()
        let budget = calc.calculate(
            currentBalance: Money(estimatedBalance),
            obligationsRemaining: Money(700 + goalSaving),  // 700 + 2000 = 2700
            daysUntilNextPayday: 15,
            monthlyIncomeReference: Money(totalIncome)
        )

        #expect(budget.availableAfterObligations.amount == 1600)  // 4300 - 2700
        // threshold = max(20, 5500/100) = 55; perDay = 1600/15 = 106 → NOT tight
        #expect(budget.isTight == false)
    }

    @Test("Goal atins nu afecteaza safe-to-spend")
    func reachedGoalDoesNotAffectBudget() {
        let ref = date(2026, 5, 13)
        let reached = makeGoal(target: 2000, saved: 2000, deadline: date(2026, 7, 1))
        let goalSaving = contrib.totalMonthlySaving(for: [reached], referenceDate: ref)

        #expect(goalSaving == 0)

        let calc = SafeToSpendCalculator()
        let budget = calc.calculate(
            currentBalance: Money(2800),
            obligationsRemaining: Money(700 + goalSaving),  // 700 + 0 = 700
            daysUntilNextPayday: 15
        )
        #expect(budget.availableAfterObligations.amount == 2100)  // neatins de goal
    }

    @Test("Goal pasat 3 luni la care 900 RON salvati din 3000 — necesar 350 RON/luna")
    func realisticGoalScenarioWithSavings() {
        let ref = date(2026, 5, 13)
        // Masina: 3000 RON target, 900 RON deja strâns, deadline septembrie = 4 luni
        // Remaining: 3000 - 900 = 2100 / 4 = 525 RON/lună
        let masina = makeGoal(kind: .car, target: 3000, saved: 900, deadline: date(2026, 9, 13))
        let monthly = contrib.monthlyRequired(for: masina, referenceDate: ref)
        #expect(monthly == 525)  // ceil(2100/4)
    }
}
