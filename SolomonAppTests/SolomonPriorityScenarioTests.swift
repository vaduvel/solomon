import XCTest
@testable import SolomonApp

final class SolomonPriorityScenarioTests: XCTestCase {
    func testDanielSafeToSpendUsesProfileNumbersInsteadOfDemoFallback() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 5, day: 25)))

        let result = SolomonFinancialConsistency.safeToSpend(
            input: SolomonSafeToSpendInput(
                monthlyIncomeRON: 7_000,
                spentThisMonthRON: 0,
                obligationsRON: 700,
                subscriptionsRON: 0,
                bufferRON: 100,
                paydayDay: 28,
                today: today
            ),
            calendar: calendar
        )

        XCTAssertEqual(result.safeAmountRON, 6_200)
        XCTAssertEqual(result.daysUntilPayday, 3)
        XCTAssertEqual(result.dailyAmountRON, 2_066)
        XCTAssertEqual(result.risk, .safe)
    }

    func testAnalysisDoesNotInventDemoSpendingWhenNoTransactionsExist() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 5, day: 25)))

        XCTAssertEqual(SolomonFinancialConsistency.analysisSpentAmount(currentMonthSpentRON: 0), 0)
        XCTAssertEqual(SolomonFinancialConsistency.analysisPerDay(currentMonthSpentRON: 0, today: today, calendar: calendar), 0)
    }

    func testAdvisorTextRemovesMarkdownAndFalseExperienceClaim() {
        let cleaned = SolomonFinancialConsistency.cleanAdvisorText(
            "  Ai un **punct forte** clar după 30 de ani de experiență.  "
        )

        XCTAssertFalse(cleaned.contains("**"))
        XCTAssertFalse(cleaned.contains("30 de ani de experiență"))
        XCTAssertEqual(cleaned, "Ai un punct forte clar după experiență financiară solidă.")
    }
}
