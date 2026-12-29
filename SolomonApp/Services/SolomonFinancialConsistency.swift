import Foundation

struct SolomonSafeToSpendInput: Equatable {
    var monthlyIncomeRON: Int
    var spentThisMonthRON: Int
    var obligationsRON: Int
    var subscriptionsRON: Int
    var bufferRON: Int
    var paydayDay: Int
    var today: Date
}

struct SolomonSafeToSpendResult: Equatable {
    enum Risk: Equatable {
        case safe
        case tight
    }

    var safeAmountRON: Int
    var daysUntilPayday: Int
    var dailyAmountRON: Int
    var payday: Date
    var risk: Risk
}

enum SolomonFinancialConsistency {
    static func safeToSpend(
        input: SolomonSafeToSpendInput,
        calendar: Calendar = .current
    ) -> SolomonSafeToSpendResult {
        let payday = nextPayday(dayOfMonth: input.paydayDay, after: input.today, calendar: calendar)
        let days = max(1, calendar.dateComponents([.day], from: input.today, to: payday).day ?? 1)
        let safe = max(
            0,
            input.monthlyIncomeRON
                - input.spentThisMonthRON
                - input.obligationsRON
                - input.subscriptionsRON
                - input.bufferRON
        )

        return SolomonSafeToSpendResult(
            safeAmountRON: safe,
            daysUntilPayday: days,
            dailyAmountRON: safe / days,
            payday: payday,
            risk: safe < 500 ? .tight : .safe
        )
    }

    static func nextPayday(dayOfMonth rawDay: Int, after date: Date, calendar: Calendar = .current) -> Date {
        let day = min(max(rawDay, 1), 31)
        let startOfDay = calendar.startOfDay(for: date)
        let currentMonth = paydayDate(dayOfMonth: day, matchingMonthOf: startOfDay, monthOffset: 0, calendar: calendar)
        if currentMonth > startOfDay {
            return currentMonth
        }
        return paydayDate(dayOfMonth: day, matchingMonthOf: startOfDay, monthOffset: 1, calendar: calendar)
    }

    static func analysisSpentAmount(currentMonthSpentRON: Int) -> Int {
        max(0, currentMonthSpentRON)
    }

    static func analysisPerDay(currentMonthSpentRON: Int, today: Date = Date(), calendar: Calendar = .current) -> Int {
        let spent = analysisSpentAmount(currentMonthSpentRON: currentMonthSpentRON)
        guard spent > 0 else { return 0 }
        let day = max(calendar.component(.day, from: today), 1)
        return spent / day
    }

    static func cleanAdvisorText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "30 de ani de experiență", with: "experiență financiară solidă")
            .replacingOccurrences(of: "30 ani experiență", with: "principii financiare solide")
            .replacingOccurrences(of: "30 ani", with: "principii financiare solide")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func paydayDate(
        dayOfMonth rawDay: Int,
        matchingMonthOf date: Date,
        monthOffset: Int,
        calendar: Calendar
    ) -> Date {
        var monthStartComponents = calendar.dateComponents([.year, .month], from: date)
        monthStartComponents.day = 1
        let monthStart = calendar.date(from: monthStartComponents) ?? date
        let targetMonth = calendar.date(byAdding: .month, value: monthOffset, to: monthStart) ?? monthStart
        let range = calendar.range(of: .day, in: .month, for: targetMonth)
        let maxDay = range?.count ?? 31
        var components = calendar.dateComponents([.year, .month], from: targetMonth)
        components.day = min(rawDay, maxDay)
        return calendar.date(from: components) ?? targetMonth
    }
}
