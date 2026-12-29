import SwiftUI
import Observation
import SolomonCore
import SolomonStorage
import SolomonAnalytics

// MARK: - AnalysisView (Tab 2 — Analiză)
//
// Design 1:1 cu Solomon DS / screens/analysis.html.
// MeshBackground (blue top-left) + AppBar + filtre pills + Hero blue (cu bars chart) +
// InsightCard rose + StatGrid 2x2 + lista categorii cu progress.

struct AnalysisView: View {

    @State private var vm = AnalysisViewModel()
    @State private var selectedRange: String = "Lună"

    private let ranges: [String] = ["Săpt.", "Lună", "3 luni", "An"]

    var body: some View {
        NavigationStack {
            ZStack {
                MeshBackground(
                    topLeftAccent: .blue,
                    midRightAccent: .blue,
                    bottomLeftAccent: .violet
                )

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // App bar
                        SolAppBar(
                            brand: "SOLOMON · ANALIZĂ",
                            greeting: vm.currentMonthLabel.isEmpty ? "Aprilie" : vm.currentMonthLabel
                        ) {
                            SolIconButton(systemName: "line.3.horizontal.decrease") { }
                            SolIconButton(systemName: "arrow.up") { }
                        }

                        // Pills row
                        rangePills

                        // Hero — total cheltuit
                        heroSpentCard
                            .padding(.top, 4)

                        // Insight rose — detecție pattern
                        insightDetectionCard

                        // Stats 2x2 (Venit + Rate ECON.)
                        statsGrid

                        // Section header CATEGORII
                        SolSectionHeaderRow(
                            "CATEGORII · \(currentMonthUpper)",
                            meta: "\(vm.categories.count) din 12"
                        )
                        .padding(.top, 4)

                        // Categories list
                        categoriesList

                        Spacer(minLength: 32)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, SolSpacing.base)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .task {
            vm.configure(persistence: SolomonPersistenceController.shared)
            await vm.load()
        }
    }

    // MARK: - Sub-views

    private var currentMonthUpper: String {
        vm.currentMonthLabel.isEmpty ? "APRILIE" : vm.currentMonthLabel.uppercased()
    }

    @ViewBuilder
    private var rangePills: some View {
        HStack(spacing: 8) {
            ForEach(ranges, id: \.self) { r in
                SolPill(r, isActive: selectedRange == r) {
                    selectedRange = r
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var heroSpentCard: some View {
        SolHeroCard(accent: .blue) {
            VStack(alignment: .leading, spacing: 10) {
                SolHeroLabel("TOTAL \(currentMonthUpper) · 22 ZILE")

                SolHeroAmount(
                    amount: heroBigAmount,
                    decimals: heroDecimals,
                    currency: "RON",
                    accent: .blue
                )

                // Meta row (delta + per-day)
                HStack(spacing: 8) {
                    Text(deltaWithArrow)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(vm.deltaIsWarning ? Color.solRoseExact : Color.solMintExact)
                    Rectangle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 1, height: 9)
                    Text("\(perDayRON)/zi")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.45))
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)

                // Bars chart
                barsChart
                    .padding(.top, 6)

                // Bar labels — reale + proiectate (cu →)
                let displayMonths = vm.forecastMonths.isEmpty ? fallbackBars : vm.forecastMonths
                HStack {
                    ForEach(displayMonths) { m in
                        Text(m.isProjected ? "\(m.label)→" : m.label)
                            .font(.system(size: 9))
                            .foregroundStyle(m.isProjected
                                ? Color.solBlueExact.opacity(0.50)
                                : Color.white.opacity(0.35))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        } badge: {
            SolHeroBadge("CHELTUIT", accent: .blue)
        }
    }

    /// Bars din forecastMonths — 3 reale + 1 curentă + 3 proiectate (punctate).
    @ViewBuilder
    private var barsChart: some View {
        let months = vm.forecastMonths.isEmpty ? fallbackBars : vm.forecastMonths
        let maxAmt = months.map { $0.amount }.max() ?? 1

        HStack(alignment: .bottom, spacing: 6) {
            ForEach(months) { m in
                let pct = max(0.15, min(1.0, m.amount / maxAmt))
                barView(month: m, heightFraction: pct)
            }
        }
        .frame(height: 120)

        // Rândul cu summary proiecții
        if vm.forecastSummary != nil {
            forecastSummaryRow
        }
    }

    @ViewBuilder
    private func barView(month: MonthForecast, heightFraction: Double) -> some View {
        let color: Color = month.isRisk ? Color.solRoseExact
            : month.isCurrentMonth ? Color.solBlueExact
            : month.isProjected ? Color.solBlueExact.opacity(0.35)
            : Color.solBlueExact.opacity(0.55)

        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [color, color.opacity(0.15)],
                    startPoint: .top, endPoint: .bottom
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        month.isProjected
                            ? (month.isRisk ? Color.solRoseExact.opacity(0.5) : Color.solBlueExact.opacity(0.25))
                            : Color.clear,
                        style: StrokeStyle(lineWidth: 1, dash: month.isProjected ? [4, 3] : [])
                    )
            )
            .shadow(color: month.isCurrentMonth ? Color.solBlueExact.opacity(0.4) : .clear, radius: 10)
            .frame(maxWidth: .infinity)
            .frame(height: max(20, 120 * heightFraction))
            .opacity(month.isProjected && !month.isCurrentMonth ? 0.75 : 1.0)
    }

    @ViewBuilder
    private var forecastSummaryRow: some View {
        if let s = vm.forecastSummary {
            HStack(spacing: 0) {
                forecastPill(label: "30 zile", value: s.month1Balance > 0 ? "+\(s.month1Balance) RON" : "—")
                Spacer(minLength: 4)
                forecastPill(label: "3 luni", value: s.month3Balance > 0 ? "\(s.month3Balance) RON" : "—")
                Spacer(minLength: 4)
                forecastPill(label: "6 luni", value: s.month6GoalPercent > 0 ? "obiectiv \(s.month6GoalPercent)%" : "—")
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder
    private func forecastPill(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.85))
                .monospacedDigit()
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.35))
                .tracking(0.5)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var fallbackBars: [MonthForecast] {
        let vals: [Double] = [0.42, 0.58, 0.88, 0.64, 0.72, 0.38, 0.54]
        return vals.enumerated().map { i, v in
            MonthForecast(label: "—", amount: v, isProjected: i >= 3,
                          isCurrentMonth: i == 2, goalProgressPercent: 0, isRisk: false)
        }
    }

    private var heroBigAmount: String {
        let v = vm.currentMonthSpentRON
        if v == 0 { return "4.187" }
        // Format RO cu separator de mii „."
        return formatThousands(v)
    }

    private var heroDecimals: String? { vm.currentMonthSpentRON == 0 ? ",40" : nil }

    private var deltaWithArrow: String {
        guard !vm.deltaPercentText.isEmpty, vm.deltaPercentText != "—" else {
            return "fără reper luna trecută"
        }
        let arrow = vm.deltaIsWarning ? "↑" : "↓"
        return "\(arrow) \(vm.deltaPercentText) vs luna trecută"
    }

    private var perDayRON: String {
        let v = vm.currentMonthSpentRON > 0 ? vm.currentMonthSpentRON / 22 : 190
        return "\(v)"
    }

    private func formatThousands(_ v: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }

    @ViewBuilder
    private var insightDetectionCard: some View {
        if vm.hasDetection {
            SolInsightCard(
                icon: "exclamationmark.triangle.fill",
                label: "SOLOMON · DETECȚIE",
                timestamp: vm.detectionPeriodLabel,
                accent: .rose
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    (Text("Cheltuieli pe ")
                        + Text(vm.detectionCategoryName).bold()
                        + Text(": ")
                        + Text(vm.detectionAmountText).foregroundColor(.solRoseExact)
                        + Text(" — \(vm.detectionBodyText)"))
                        .font(.system(size: 13))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .lineSpacing(2)

                    HStack(spacing: 8) {
                        SolPrimaryButton("Setează limită", accent: .rose) { }
                        SolSecondaryButton("Vezi tranzacții") { }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var statsGrid: some View {
        HStack(spacing: 10) {
            SolStatCard(
                label: "VENIT",
                name: vm.incomeSourceText,
                value: vm.estimatedIncome > 0
                    ? "\(formatThousands(vm.estimatedIncome)) RON"
                    : "—",
                meta: vm.deltaPercentText == "—" || vm.deltaPercentText.isEmpty
                    ? "din profil"
                    : "cheltuit \(vm.deltaPercentText) față de luna trecută",
                metaAccent: vm.deltaIsWarning ? .rose : .mint,
                icon: "chart.line.uptrend.xyaxis",
                iconAccent: .mint
            )
            SolStatCard(
                label: "RATE ECON.",
                name: "din venit",
                value: vm.savingsRatePercent > 0
                    ? "\(vm.savingsRatePercent)%"
                    : "—",
                meta: "țintă \(vm.savingsRateTarget)%",
                metaAccent: vm.savingsRatePercent >= vm.savingsRateTarget ? .mint : nil,
                icon: "plus",
                iconAccent: .violet
            )
        }
    }

    @ViewBuilder
    private var categoriesList: some View {
        if vm.categories.isEmpty {
            SolListCard {
                VStack(spacing: 6) {
                    Image(systemName: "chart.pie")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.white.opacity(0.4))
                    Text("Nicio cheltuială")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.7))
                    Text("Adaugă tranzacții ca Solomon să vadă pattern-uri.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .padding(.horizontal, 16)
            }
        } else {
            SolListCard {
                ForEach(Array(vm.categories.enumerated()), id: \.element.id) { idx, cat in
                    categoryRow(cat)
                    if idx < vm.categories.count - 1 {
                        SolHairlineDivider()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func categoryRow(_ cat: CategoryBreakdown) -> some View {
        let accent = accentForCategory(cat)
        let chipInfo = chipForCategory(cat)
        let amountColor: Color = (cat.fraction > 1.0) ? Color.solRoseExact : Color.white
        let limitText = limitTextForCategory(cat)

        HStack(alignment: .center, spacing: 12) {
            // Icon
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(accent.iconGradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(accent.color.opacity(0.25), lineWidth: 1)
                    )
                Image(systemName: cat.iconName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(accent.color)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(cat.name)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.white)
                    Spacer()
                    Text(cat.amountFormatted)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(amountColor)
                        .monospacedDigit()
                }

                HStack {
                    Text(limitText)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.4))
                    Spacer()
                    SolChip(chipInfo.label, kind: chipInfo.kind)
                }

                SolLinearProgress(
                    progress: CGFloat(min(cat.fraction, 1.0)),
                    accent: accent,
                    height: 4
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    // MARK: - Category accent / chip helpers

    private func accentForCategory(_ cat: CategoryBreakdown) -> SolAccent {
        if cat.fraction > 1.0 { return .rose }
        if cat.fraction > 0.85 { return .amber }
        // Mapare grosieră pe baza color-ului din VM (care vine de la grupul de categorie)
        // Fallback la blue.
        return .blue
    }

    private struct ChipInfo {
        let label: String
        let kind: SolChip.Kind
    }

    private func chipForCategory(_ cat: CategoryBreakdown) -> ChipInfo {
        let limit = cat.totalAmount
        let amount = cat.amount
        if cat.fraction > 1.0 {
            let over = Int((amount - limit).rounded())
            return ChipInfo(label: "+\(over)", kind: .rose)
        }
        if cat.fraction > 0.85 {
            let pct = Int((cat.fraction * 100).rounded())
            return ChipInfo(label: "\(pct)%", kind: .warn)
        }
        let diff = Int((limit - amount).rounded())
        return ChipInfo(label: "-\(diff)", kind: .mint)
    }

    private func limitTextForCategory(_ cat: CategoryBreakdown) -> String {
        if cat.fraction > 1.0 {
            return "peste limită \(Int(cat.totalAmount))"
        }
        return "limită \(Int(cat.totalAmount))"
    }
}

// MARK: - Supporting models

struct CategoryBreakdown: Identifiable {
    let id = UUID()
    let name: String
    let amount: Double
    let totalAmount: Double
    let iconName: String
    let color: Color

    var fraction: Double { min(amount / totalAmount, 1.0) }
    var amountFormatted: String { "\(Int(amount)) RON" }
}

struct MonthTrend: Identifiable {
    let id = UUID()
    let label: String
    let amount: Double
    let maxAmount: Double
    let isCurrentMonth: Bool

    var barHeight: CGFloat { CGFloat(80 * (amount / maxAmount)) }
}

// MARK: - AnalysisViewModel

@Observable @MainActor
final class AnalysisViewModel {

    var categories: [CategoryBreakdown] = []
    var monthlyTrend: [MonthTrend] = []
    var currentMonthSpentRON: Int = 0
    var lastMonthSpentRON: Int = 0
    var currentMonthLabel: String = ""
    var deltaPercentText: String = ""
    var savingsText: String = ""
    var deltaIsWarning: Bool = false

    // Venit & rată economisire (reale din profil)
    var estimatedIncome: Int = 0
    var incomeSourceText: String = "Salariu estimat"
    var savingsRatePercent: Int = 0
    var savingsRateTarget: Int = 20

    // Detecție pattern reală
    var hasDetection: Bool = false
    var detectionCategoryName: String = ""
    var detectionAmountText: String = ""
    var detectionPeriodLabel: String = ""
    var detectionBodyText: String = ""

    // Forecast 6 luni
    var forecastMonths: [MonthForecast] = []
    var forecastSummary: ForecastSummary? = nil

    /// Guard împotriva fetch-urilor concurente (NU împotriva re-fetch — în-flight only).
    private var isLoading: Bool = false
    /// Cache key bazat pe (count, latest date) — invalidează când userul adaugă/șterge tranzacții.
    private var lastSnapshotKey: String = ""

    private var transactionRepo: (any TransactionRepository)?
    private var profileRepo: CoreDataUserProfileRepository?
    private var goalRepo: CoreDataGoalRepository?
    private var oblRepo: CoreDataObligationRepository?
    private let patternDetector = PatternDetector()
    private let cashFlowAnalyzer = CashFlowAnalyzer()
    private let forecastEngine = ForecastEngine()

    func configure(persistence: SolomonPersistenceController) {
        let ctx = persistence.container.viewContext
        self.transactionRepo = CoreDataTransactionRepository(context: ctx)
        self.profileRepo = CoreDataUserProfileRepository(context: ctx)
        self.goalRepo = CoreDataGoalRepository(context: ctx)
        self.oblRepo = CoreDataObligationRepository(context: ctx)
    }

    func load() async {
        // FIX 3: invalidăm cache-ul când nr de tranzacții sau data ultimei tranzacții
        // s-au schimbat (user a adăugat/șters din alt tab) → datele rămân fresh,
        // dar nu refacem fetch dacă nimic nu s-a schimbat.
        guard !isLoading, let repo = transactionRepo else { return }
        isLoading = true
        defer { isLoading = false }

        let now = Date()
        let cal = Calendar.current

        // Fetch ultimele 90 zile pentru pattern detection
        guard let from90 = cal.date(byAdding: .day, value: -90, to: now) else { return }
        let txs = (try? repo.fetch(from: from90, to: now)) ?? []

        // Cache key — invalidare automată la modificări
        let latestDate = txs.first?.date.timeIntervalSince1970 ?? 0
        let snapshotKey = "\(txs.count)|\(Int(latestDate))"
        if snapshotKey == lastSnapshotKey { return }
        lastSnapshotKey = snapshotKey

        // Pattern detection
        let report = patternDetector.detect(transactions: txs, windowDays: 90, referenceDate: now)

        // Top categorii (max 6 pentru afișare)
        let totalSpent = txs.filter { $0.isOutgoing }.reduce(0) { $0 + $1.amount.amount }
        let totalDouble = max(1.0, Double(totalSpent))

        categories = report.topCategories.prefix(6).map { c in
            CategoryBreakdown(
                name: c.category.displayNameRO,
                amount: Double(c.totalAmount.amount),
                totalAmount: totalDouble,
                iconName: iconForCategory(c.category),
                color: colorForCategory(c.category)
            )
        }

        // Trend lunar (3 luni)
        var trend: [MonthTrend] = []
        var maxMonth = 0
        for offset in stride(from: 2, through: 0, by: -1) {
            guard let monthDate = cal.date(byAdding: .month, value: -offset, to: now) else { continue }
            let comps = cal.dateComponents([.year, .month], from: monthDate)
            guard let monthStart = cal.date(from: comps),
                  let nextMonth = cal.date(byAdding: .month, value: 1, to: monthStart),
                  let monthEnd = cal.date(byAdding: .day, value: -1, to: nextMonth) else { continue }

            let monthTxs = (try? repo.fetch(from: monthStart, to: monthEnd)) ?? []
            let spent = monthTxs.filter { $0.isOutgoing }.reduce(0) { $0 + $1.amount.amount }
            maxMonth = max(maxMonth, spent)

            let label = monthLabel(monthDate)
            trend.append(MonthTrend(
                label: label,
                amount: Double(spent),
                maxAmount: Double(maxMonth),
                isCurrentMonth: offset == 0
            ))
        }
        // Recalculează maxAmount pe toate
        let trueMax = trend.map { $0.amount }.max() ?? 1
        monthlyTrend = trend.map { m in
            MonthTrend(label: m.label, amount: m.amount, maxAmount: max(trueMax, 1), isCurrentMonth: m.isCurrentMonth)
        }

        // KPI summary
        currentMonthSpentRON = Int(monthlyTrend.last?.amount ?? 0)
        lastMonthSpentRON = monthlyTrend.count >= 2 ? Int(monthlyTrend[monthlyTrend.count - 2].amount) : 0
        currentMonthLabel = monthlyTrend.last?.label ?? ""

        if lastMonthSpentRON > 0 && currentMonthSpentRON > 0 {
            let delta = ((Double(currentMonthSpentRON) - Double(lastMonthSpentRON)) / Double(lastMonthSpentRON)) * 100
            let prefix = delta > 0 ? "+" : ""
            deltaPercentText = "\(prefix)\(Int(delta.rounded()))%"
            deltaIsWarning = delta > 5
        } else {
            deltaPercentText = "—"
            deltaIsWarning = false
        }

        // Savings (positive = economisit prin reducere cheltuieli)
        if lastMonthSpentRON > currentMonthSpentRON {
            savingsText = "+\(lastMonthSpentRON - currentMonthSpentRON) RON"
        } else if currentMonthSpentRON > lastMonthSpentRON {
            savingsText = "−\(currentMonthSpentRON - lastMonthSpentRON) RON"
        } else {
            savingsText = "0 RON"
        }

        // Venit real din profil
        if let profile = try? profileRepo?.fetchProfile() {
            let salaryMid = profile.financials.salaryRange.midpointRON
            let secondary = profile.financials.hasSecondaryIncome
                ? Int(profile.financials.secondaryIncomeAvg?.amount ?? 0)
                : 0
            estimatedIncome = salaryMid + secondary
            incomeSourceText = secondary > 0 ? "Salariu + freelance" : "Salariu estimat"
        }

        // Rată economisire reală
        if estimatedIncome > 0 {
            let spent = min(currentMonthSpentRON, estimatedIncome)
            savingsRatePercent = max(0, Int(((Double(estimatedIncome) - Double(spent)) / Double(estimatedIncome)) * 100))
        }

        // Detecție pattern reală — primul frequency spike sau weekend spike
        if let spike = report.frequencySpikes.first {
            hasDetection = true
            detectionCategoryName = spike.category.displayNameRO
            detectionAmountText = "+\(spike.amountLast7Days.amount) RON"
            detectionPeriodLabel = "7 zile"
            let merchant = spike.merchantDominant.map { " (\($0))" } ?? ""
            detectionBodyText = "\(spike.countLast7Days) tranzacții\(merchant) în ultimele 7 zile. Proiecție lunară: ~\(spike.monthlyProjection.amount) RON."
        } else if report.weekendSpike.isSignificant {
            hasDetection = true
            let r = String(format: "%.1f", report.weekendSpike.ratio)
            detectionCategoryName = "Weekend"
            detectionAmountText = "\(r)x"
            detectionPeriodLabel = "weekend vs weekday"
            detectionBodyText = "Cheltuiești \(r)x mai mult în weekend față de zilele de lucru. Weekend avg: \(report.weekendSpike.weekendAvgPerDay.amount) RON/zi vs \(report.weekendSpike.weekdayAvgPerDay.amount) RON/zi în săptămână."
        } else {
            hasDetection = false
        }

        // Forecast 6 luni
        let activeGoals = (try? goalRepo?.fetchAll())?.filter { $0.amountSaved.amount < $0.amountTarget.amount } ?? []
        let obligations = (try? oblRepo?.fetchAll()) ?? []
        let historicalData = monthlyTrend.map { (label: $0.label, amount: $0.amount) }

        // Spending mediu lunar din ultimele 3 luni
        let avgMonthlySpending = monthlyTrend.isEmpty ? 0
            : Int(monthlyTrend.map { $0.amount }.reduce(0, +) / Double(monthlyTrend.count))

        let (months, summary) = forecastEngine.forecast(
            monthlyIncomeEstimate: estimatedIncome,
            monthlySpendingAvg: avgMonthlySpending,
            obligations: obligations,
            goals: activeGoals,
            historicalMonths: historicalData
        )
        forecastMonths = months
        forecastSummary = summary
    }

    // MARK: - Helpers

    private func monthLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ro_RO")
        f.dateFormat = "MMM"
        return f.string(from: date).capitalized
    }

    private func iconForCategory(_ c: TransactionCategory) -> String {
        switch c {
        case .foodDelivery:    return "bag.fill"
        case .foodDining:      return "fork.knife"
        case .foodGrocery:     return "cart.fill"
        case .transport:       return "car.fill"
        case .utilities:       return "bolt.fill"
        case .rentMortgage:    return "house.fill"
        case .subscriptions:   return "play.circle.fill"
        case .shoppingOnline:  return "shippingbox.fill"
        case .shoppingOffline: return "bag.fill"
        case .entertainment:   return "ticket.fill"
        case .health:          return "cross.fill"
        case .loansBank, .loansIFN, .bnpl: return "creditcard.fill"
        case .travel:          return "airplane"
        case .savings:         return "banknote.fill"
        case .unknown:         return "questionmark.circle.fill"
        }
    }

    private func colorForCategory(_ c: TransactionCategory) -> Color {
        switch c.group {
        case .essentials: return .solInfo
        case .lifestyle:  return .solWarning
        case .debt:       return .solDestructive
        case .savings:    return .solPrimary
        case .other:      return .solMuted
        }
    }
}

// MARK: - Preview

#Preview {
    AnalysisView()
}
