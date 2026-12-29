import SwiftUI
import Observation
import SolomonCore
import SolomonStorage

// MARK: - SettingsView (Solomon DS — Claude Design v3)
//
// Redesign Faza 33: aliniat 1:1 cu Solomon DS / screens/settings.html.
// MeshBackground + AppBar + Profile card + 4 secțiuni cu ListCard + #if DEBUG.

struct SettingsView: View {

    private let previewMode: Bool

    @State private var vm = SettingsViewModel()
    @State private var showShortcutSetup = false
    @State private var showProfileEdit = false
    @State private var showGoalsList = false
    @State private var showSpiralAlert = false
    @State private var showEmailParser = false
    @State private var showModelDownload = false
    @State private var showCategoryLimits = false
    @State private var showDebugAlert: DebugAlertKind?
    @State private var showDataSources = false

    // Toggles care nu există încă în VM — local state pentru pilot
    @State private var faceIDEnabled: Bool = true
    @State private var weeklyInsights: Bool = true
    @State private var paymentReminders: Bool = false

    // Solomon Doi (couples mode)
    @State private var showCoupleSetup: Bool = false

    // TTS — voce on-device pentru chat (Supertonic 3)
    @AppStorage("ro.solomon.tts.enabled") private var ttsEnabled: Bool = false

    // Open Banking — conectare banca via Enable Banking
    @State private var showConnectBank: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(previewMode: Bool = false) {
        self.previewMode = previewMode
    }

    private var shouldUsePreviewData: Bool {
        previewMode || ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    }

    enum DebugAlertKind: Identifiable {
        case demoGenerated, dataCleared, onboardingReset
        case error(String)
        var id: String {
            switch self {
            case .demoGenerated: return "demo"
            case .dataCleared: return "clear"
            case .onboardingReset: return "onboarding"
            case .error(let m): return "error:\(m)"
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                MeshBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SolAppBar(brand: "SOLOMON · PROFIL", greeting: "Setări") {
                            EmptyView()
                        }

                        profileCard
                            .padding(.bottom, 16)

                        SolSectionHeaderRow("Date & Securitate")
                        dataSecurityCard
                            .padding(.bottom, 16)

                        SolSectionHeaderRow("Notificări")
                        notificationsCard
                            .padding(.bottom, 16)

                        SolSectionHeaderRow("Preferințe")
                        preferencesCard
                            .padding(.bottom, 16)

                        SolSectionHeaderRow("Despre")
                        aboutCard
                            .padding(.bottom, 16)

                        #if DEBUG
                        SolSectionHeaderRow("Debug")
                        debugCard
                            .padding(.bottom, 16)
                        #endif
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 100)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showShortcutSetup) { ShortcutSetupView().solStandardSheet() }
            .sheet(isPresented: $showProfileEdit) { ProfileEditView().solStandardSheet() }
            .sheet(isPresented: $showGoalsList) { GoalsListView().solStandardSheet() }
            .sheet(isPresented: $showSpiralAlert) { SpiralAlertView().solStandardSheet() }
            .sheet(isPresented: $showEmailParser) { EmailParserSheet().solStandardSheet() }
            .sheet(isPresented: $showModelDownload) { ModelDownloadView().solStandardSheet() }
            .sheet(isPresented: $showCategoryLimits) { CategoryLimitsView().solStandardSheet() }
            .sheet(isPresented: $showCoupleSetup) {
                CoupleSetupView()
                    .onDisappear { vm.refreshCoupleStatus() }
                    .solStandardSheet()
            }
            .sheet(isPresented: $showConnectBank) {
                ConnectBankView().solStandardSheet()
            }
            .sheet(isPresented: $showDataSources) {
                DataSourcesDashboardView(
                    coverageLabel: vm.dataCoverageLabel,
                    coverageDetail: vm.dataCoverageDetail,
                    sourceRows: vm.dataSourceRows,
                    connectedBanks: vm.connectedBanks,
                    hasActiveBankConnection: !vm.connectedBanks.isEmpty,
                    onSetupApplePay: {
                        showDataSources = false
                        showShortcutSetup = true
                    },
                    onConnectBank: {
                        showDataSources = false
                        showConnectBank = true
                    }
                )
                .solStandardSheet()
            }
            .onAppear {
                if shouldUsePreviewData {
                    vm.configurePreview()
                    return
                }
                vm.configure(persistence: SolomonPersistenceController.shared)
                vm.refreshDataCoverage()
            }
            .onChange(of: showShortcutSetup) { _, isPresented in
                if !isPresented { vm.refreshDataCoverage() }
            }
            .onChange(of: showConnectBank) { _, isPresented in
                if !isPresented { vm.refreshDataCoverage() }
            }
            .alert(item: $showDebugAlert) { kind in
                switch kind {
                case .demoGenerated:
                    return Alert(title: Text("Demo data generat"),
                                 message: Text("6 luni de tranzacții, obligații și abonamente."))
                case .dataCleared:
                    return Alert(title: Text("Date șterse"),
                                 message: Text("Toate datele financiare au fost șterse."))
                case .onboardingReset:
                    return Alert(title: Text("Onboarding resetat"),
                                 message: Text("Repornește app-ul ca să intri în onboarding."))
                case .error(let msg):
                    return Alert(title: Text("Eroare"), message: Text(msg))
                }
            }
        }
    }

    // MARK: - Profile Card

    private var profileCard: some View {
        HStack(spacing: 14) {
            // Avatar 54×54 rounded sq 18, gradient mint
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.solMintExact, .solMintDeep],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color.white.opacity(0.2), lineWidth: 1)
                            .blendMode(.plusLighter)
                    )
                    .shadow(color: Color.solMintExact.opacity(0.4), radius: 10, x: 0, y: 8)
                Text(initials(from: vm.userName))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color(red: 0x05/255, green: 0x2E/255, blue: 0x16/255))
                    .tracking(-0.5)
            }
            .frame(width: 54, height: 54)

            VStack(alignment: .leading, spacing: 0) {
                Text(vm.userName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text(vm.connectedBanksLabel.isEmpty ? "Surse de date: în configurare" : "Surse conectate: \(vm.connectedBanksLabel)")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .padding(.top, 2)
                HStack(spacing: 6) {
                    SolChip("Pro", kind: .mint)
                    SolChip("→ Plan", kind: .muted)
                }
                .padding(.top, 8)
            }
            Spacer()
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color.white.opacity(0.04), Color.white.opacity(0.015)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .background(.ultraThinMaterial.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.07), lineWidth: 1)
        )
        .opacity(vm.userName == "..." ? 0 : 1)
        .offset(y: vm.userName == "..." ? 8 : 0)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: vm.userName)
    }

    // MARK: - Data & Security

    @ViewBuilder private var dataSecurityCard: some View {
        let noMotion = reduceMotion
        SolListCard {
            SettingsRow(
                icon: "faceid",
                accent: .mint,
                title: "Face ID",
                kind: .toggle(isOn: $faceIDEnabled)
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "chart.pie.fill",
                accent: .blue,
                title: "Sursele mele de date",
                kind: .valueChevron(value: vm.dataCoverageLabel),
                onTap: {
                    Haptics.light()
                    vm.refreshDataCoverage()
                    showDataSources = true
                }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "building.columns.fill",
                accent: .mint,
                title: "Open Banking (direct la bancă)",
                kind: .chevron,
                onTap: { Haptics.light(); showConnectBank = true }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "person.text.rectangle.fill",
                accent: .violet,
                title: "Date personale",
                kind: .chevron,
                onTap: { showProfileEdit = true }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "tray.and.arrow.down.fill",
                accent: .blue,
                title: "Importă din email",
                kind: .chevron,
                onTap: { showEmailParser = true }
            )
        }
        .scrollTransition(.animated.threshold(.visible(0.1))) { effect, phase in
            effect
                .opacity(noMotion ? 1 : (phase.isIdentity ? 1 : 0.85))
                .scaleEffect(noMotion ? 1.0 : (phase.isIdentity ? 1.0 : 0.995))
        }
    }

    // MARK: - Notifications

    @ViewBuilder private var notificationsCard: some View {
        let noMotion = reduceMotion
        SolListCard {
            SettingsRow(
                icon: "bell.fill",
                accent: .amber,
                title: "Alerte critice",
                kind: .toggle(isOn: $vm.notificationsEnabled)
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "chart.line.uptrend.xyaxis",
                accent: .mint,
                title: "Insights săptămânale",
                kind: .toggle(isOn: $weeklyInsights)
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "clock.fill",
                accent: .gray,
                title: "Reminder plăți",
                kind: .toggle(isOn: $paymentReminders)
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "shield.lefthalf.filled",
                accent: .amber,
                title: "Verificare spirală",
                kind: .chevron,
                onTap: { showSpiralAlert = true }
            )
        }
        .scrollTransition(.animated.threshold(.visible(0.1))) { effect, phase in
            effect
                .opacity(noMotion ? 1 : (phase.isIdentity ? 1 : 0.85))
                .scaleEffect(noMotion ? 1.0 : (phase.isIdentity ? 1.0 : 0.995))
        }
    }

    // MARK: - Preferences

    @ViewBuilder private var preferencesCard: some View {
        let noMotion = reduceMotion
        SolListCard {
            SettingsRow(
                icon: "dollarsign.circle.fill",
                accent: .gray,
                title: "Monedă",
                kind: .valueChevron(value: "RON"),
                onTap: { Haptics.light() }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "globe",
                accent: .gray,
                title: "Limbă",
                kind: .valueChevron(value: "Română"),
                onTap: { Haptics.light() }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "calendar",
                accent: .gray,
                title: "Început lună salarială",
                kind: .valueChevron(value: "ziua 1"),
                onTap: { Haptics.light() }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "slider.horizontal.3",
                accent: .mint,
                title: "Limite cheltuieli",
                kind: .chevron,
                onTap: { Haptics.light(); showCategoryLimits = true }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "heart.fill",
                accent: .mint,
                title: "Solomon Doi",
                kind: .valueChevron(value: vm.coupleStatusLabel),
                onTap: { Haptics.light(); showCoupleSetup = true }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "speaker.wave.2.fill",
                accent: .mint,
                title: "Solomon vorbește (voce română on-device)",
                kind: .toggle(isOn: $ttsEnabled)
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "brain.head.profile",
                accent: .gray,
                title: "Contribuie la training",
                kind: .toggle(isOn: $vm.trainingOptIn)
            )
        }
        .scrollTransition(.animated.threshold(.visible(0.1))) { effect, phase in
            effect
                .opacity(noMotion ? 1 : (phase.isIdentity ? 1 : 0.85))
                .scaleEffect(noMotion ? 1.0 : (phase.isIdentity ? 1.0 : 0.995))
        }
    }

    // MARK: - About

    @ViewBuilder private var aboutCard: some View {
        let noMotion = reduceMotion
        SolListCard {
            SettingsRow(
                icon: "crown.fill",
                accent: .amber,
                title: vm.userPlan,
                kind: .valueChevron(value: "Gestionează"),
                onTap: { openURL("https://apps.apple.com/account/subscriptions") }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "cpu.fill",
                accent: .blue,
                title: "Gemini Hydrogen",
                kind: .chevron,
                onTap: { showModelDownload = true }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "lock.shield.fill",
                accent: .gray,
                title: "Confidențialitate",
                kind: .chevron,
                onTap: { openURL("https://solomon.ro/privacy") }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "doc.text.fill",
                accent: .gray,
                title: "Termeni de utilizare",
                kind: .chevron,
                onTap: { openURL("https://solomon.ro/terms") }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "info.circle.fill",
                accent: .gray,
                title: "Versiune",
                kind: .value(value: versionString)
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "xmark",
                accent: .rose,
                title: "Deconectare",
                titleColor: .solRoseExact,
                kind: .none,
                onTap: {
                    Haptics.warning()
                    OnboardingState.resetForDebug()
                    showDebugAlert = .onboardingReset
                }
            )
        }
        .scrollTransition(.animated.threshold(.visible(0.1))) { effect, phase in
            effect
                .opacity(noMotion ? 1 : (phase.isIdentity ? 1 : 0.85))
                .scaleEffect(noMotion ? 1.0 : (phase.isIdentity ? 1.0 : 0.995))
        }
    }

    // MARK: - Debug

    #if DEBUG
    @ViewBuilder private var debugCard: some View {
        let noMotion = reduceMotion
        SolListCard {
            SettingsRow(
                icon: "wand.and.stars",
                accent: .violet,
                title: "Generează demo data",
                kind: .chevron,
                onTap: {
                    Haptics.light()
                    runDemoGenerate()
                }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "trash.fill",
                accent: .rose,
                title: "Șterge toate datele",
                titleColor: .solRoseExact,
                kind: .chevron,
                onTap: {
                    Haptics.warning()
                    runClearData()
                }
            )
            SolHairlineDivider()
            SettingsRow(
                icon: "arrow.counterclockwise",
                accent: .amber,
                title: "Reset onboarding",
                kind: .chevron,
                onTap: {
                    Haptics.warning()
                    OnboardingState.resetForDebug()
                    showDebugAlert = .onboardingReset
                }
            )
        }
        .scrollTransition(.animated.threshold(.visible(0.1))) { effect, phase in
            effect
                .opacity(noMotion ? 1 : (phase.isIdentity ? 1 : 0.85))
                .scaleEffect(noMotion ? 1.0 : (phase.isIdentity ? 1.0 : 0.995))
        }
    }
    #endif

    // MARK: - Helpers

    private var versionString: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(v) · build \(b)"
    }

    private func initials(from name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map { String($0) } }.joined()
        let result = letters.uppercased()
        return result.isEmpty ? "S" : result
    }

    private func openURL(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        UIApplication.shared.open(url)
    }

    private func runDemoGenerate() {
        let ctx = SolomonPersistenceController.shared.container.viewContext
        let txRepo = CoreDataTransactionRepository(context: ctx)
        let oblRepo = CoreDataObligationRepository(context: ctx)
        let subRepo = CoreDataSubscriptionRepository(context: ctx)
        let userRepo = CoreDataUserProfileRepository(context: ctx)
        do {
            try DemoDataGenerator.populate(
                transactionRepo: txRepo,
                obligationRepo: oblRepo,
                subscriptionRepo: subRepo,
                userProfileRepo: userRepo
            )
            showDebugAlert = .demoGenerated
            Haptics.success()
        } catch {
            showDebugAlert = .error(error.localizedDescription)
            Haptics.error()
        }
    }

    private func runClearData() {
        let ctx = SolomonPersistenceController.shared.container.viewContext
        let txRepo = CoreDataTransactionRepository(context: ctx)
        let oblRepo = CoreDataObligationRepository(context: ctx)
        let subRepo = CoreDataSubscriptionRepository(context: ctx)
        do {
            try DemoDataGenerator.clearAll(
                transactionRepo: txRepo,
                obligationRepo: oblRepo,
                subscriptionRepo: subRepo
            )
            showDebugAlert = .dataCleared
            Haptics.success()
        } catch {
            showDebugAlert = .error(error.localizedDescription)
            Haptics.error()
        }
    }
}

// MARK: - SettingsRow (custom row 1:1 cu .set-row din settings.html)

private struct SettingsRow: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Accent {
        case mint, blue, violet, amber, rose, gray

        var color: Color {
            switch self {
            case .mint:   return .solMintExact
            case .blue:   return .solBlueExact
            case .violet: return .solVioletExact
            case .amber:  return .solAmberExact
            case .rose:   return .solRoseExact
            case .gray:   return Color.white.opacity(0.7)
            }
        }

        var iconBackground: AnyView {
            switch self {
            case .gray:
                return AnyView(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.white.opacity(0.04))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.white.opacity(0.08), lineWidth: 1)
                        )
                )
            default:
                let c = color
                return AnyView(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [c.opacity(0.18), c.opacity(0.05)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(c.opacity(0.2), lineWidth: 1)
                        )
                )
            }
        }
    }

    enum Kind {
        case toggle(isOn: Binding<Bool>)
        case valueChevron(value: String)
        case chevron
        case value(value: String)
        case none
    }

    let icon: String
    let accent: Accent
    let title: String
    var titleColor: Color = .white
    let kind: Kind
    var onTap: (() -> Void)? = nil

    var body: some View {
        // Toggle rows: nu folosim Button (care ar dezactiva și Toggle-ul intern).
        // Alte rows: Button standard cu onTap.
        if case .toggle(let isOn) = kind {
            rowContent
                .overlay(alignment: .trailing) {
                    Toggle("", isOn: isOn)
                        .labelsHidden()
                        .tint(Color.solMintExact)
                        .scaleEffect(0.9)
                        .padding(.trailing, 16)
                }
        } else {
            Button {
                if let onTap {
                    Haptics.light()
                    onTap()
                }
            } label: {
                rowContent
            }
            .buttonStyle(.plain)
            .disabled(onTap == nil)
        }
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            ZStack {
                accent.iconBackground
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(accent.color)
            }
            .frame(width: 30, height: 30)

            Text(title)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(titleColor)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            // trailing — fără Toggle (cel cu overlay de mai sus)
            nonToggleTrailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private var disableButton: Bool {
        if case .toggle = kind { return true }
        return onTap == nil
    }

    /// Trailing pentru rows care NU sunt toggle (Toggle e în overlay separat).
    @ViewBuilder
    private var nonToggleTrailing: some View {
        switch kind {
        case .toggle: EmptyView()   // gestionat în overlay
        case .valueChevron(let value):
            HStack(spacing: 4) {
                Text(value)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.4))
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.3))
            }
        case .chevron:
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.3))
        case .value(let value):
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.4))
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch kind {
        case .toggle(let isOn):
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Color.solMintExact)
                .scaleEffect(0.9)
        case .valueChevron(let value):
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.4))
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.3))
        case .chevron:
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.3))
        case .value(let value):
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(Color.white.opacity(0.4))
        case .none:
            EmptyView()
        }
    }
}

private struct DataSourcesDashboardView: View {
    @Environment(\.dismiss) private var dismiss

    let coverageLabel: String
    let coverageDetail: String
    let sourceRows: [(String, Int)]
    let connectedBanks: [String]
    let hasActiveBankConnection: Bool
    let onSetupApplePay: () -> Void
    let onConnectBank: () -> Void

    private var statusColor: Color {
        switch coverageLabel {
        case "ridicată": return .solMintExact
        case "parțială bună": return .solMintDeep
        case "parțială Apple Pay", "parțială":
            return .solAmberExact
        case "manuală":
            return .solBlueExact
        default:
            return .solRoseExact
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                MeshBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Sursele mele de date")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Color.white)

                        statusPill

                        SolListCard {
                            ForEach(Array(sourceRows.enumerated()), id: \.offset) { index, row in
                                sourceRow(title: row.0, count: row.1)
                                if index < sourceRows.count - 1 {
                                    SolHairlineDivider()
                                }
                            }
                        }

                        SolListCard {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: "building.columns.fill")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(Color.solMintExact)
                                    .frame(width: 30, height: 30)
                                    .background(Circle().fill(Color.solMintExact.opacity(0.12)))
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Conexiuni bancare")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Color.white)
                                        .textCase(.uppercase)
                                        .tracking(0.08)
                                    Text(
                                        hasActiveBankConnection
                                        ? connectedBanks.joined(separator: ", ")
                                        : "Nicio conexiune activă"
                                    )
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.white.opacity(0.7))
                                    .lineLimit(2)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }

                        detailCard

                        VStack(spacing: 10) {
                            Button {
                                dismiss()
                                onSetupApplePay()
                            } label: {
                                Text("Configurează Apple Pay Shortcut")
                                    .font(.system(size: 14, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .foregroundStyle(Color.black)
                                    .background(
                                        LinearGradient(
                                            colors: [Color.solMintExact, Color.solMintDeep],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            Button {
                                dismiss()
                                onConnectBank()
                            } label: {
                                Text("Conectează banca")
                                    .font(.system(size: 14, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .foregroundStyle(Color.white)
                                    .background(Color.white.opacity(0.06))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.solMintExact.opacity(0.4), lineWidth: 0.8)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }

                        Spacer(minLength: 8)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 60)
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Închide") { dismiss() }
                        .foregroundStyle(Color.solMintExact)
                }
            }
        }
    }

    private var statusPill: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            Text("Acoperire: \(coverageLabel.uppercased())")
                .font(.system(size: 12, weight: .bold))
                .tracking(0.12)
                .foregroundStyle(statusColor)
                .textCase(.uppercase)
            Spacer()
        }
        .padding(12)
        .background(statusColor.opacity(0.14))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(statusColor.opacity(0.32), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var detailCard: some View {
        SolListCard {
            sourceDetailRow(title: "Ce înseamnă asta", text: coverageDetail)
        }
    }

    @ViewBuilder
    private func sourceRow(title: String, count: Int) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.8))
            Spacer()
            Text("\(count)")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(count > 0 ? .white : .white.opacity(0.4))
                .monospacedDigit()
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func sourceDetailRow(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.4))
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.8))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - SettingsViewModel

@Observable @MainActor
final class SettingsViewModel {
    var userName: String = "..."
    var userPlan: String = "Solomon Plus · Activ"
    var dataCoverageLast30Days: Int = 0
    var dataCoverageBank: Int = 0
    var dataCoverageApplePay: Int = 0
    var dataCoverageNotification: Int = 0
    var dataCoverageManual: Int = 0
    var dataCoverageDerived: Int = 0
    var dataCoverageOther: Int = 0
    var isGmailConnected: Bool = false {
        didSet { persistConsent() }
    }
    var notificationsEnabled: Bool = false {
        didSet { persistConsent() }
    }
    var trainingOptIn: Bool = false {
        didSet { persistConsent() }
    }
    var connectedBanks: [String] = []
    var dataSourceRows: [(String, Int)] = []

    // Solomon Doi
    var coupleStatusLabel: String = "Setup"

    private var userProfileRepo: (any UserProfileRepository)?
    private var transactionRepo: (any TransactionRepository)?
    private var isLoading: Bool = false

    /// Detalii abonament — la lansare afișăm prețul standard; când StoreKit e integrat
    /// se va actualiza dinamic din Product.subscription.status.
    var subscriptionStatusLabel: String {
        let cal = Calendar.current
        let now = Date()
        let day = cal.component(.day, from: now)
        let renewMonth: Date
        if day <= 15 {
            renewMonth = cal.safeDate(dayOfMonth: 15, in: now)
        } else {
            let nextMonth = cal.date(byAdding: .month, value: 1, to: now) ?? now
            renewMonth = cal.safeDate(dayOfMonth: 15, in: nextMonth)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ro_RO")
        formatter.dateFormat = "d MMMM"
        return "39 RON/lună · Reînnoire pe \(formatter.string(from: renewMonth))"
    }

    var connectedBanksLabel: String {
        if connectedBanks.isEmpty { return "Setup" }
        if connectedBanks.count == 1 { return connectedBanks[0] }
        return "\(connectedBanks.count) bănci"
    }

    var dataCoverageLabel: String {
        if dataCoverageBank > 0 || !connectedBanks.isEmpty {
            return "ridicată"
        }
        if dataCoverageLast30Days >= 8 {
            return "parțială bună"
        }
        if dataCoverageApplePay > 0 || dataCoverageNotification > 0 {
            if dataCoverageManual > 0 {
                return "parțială"
            }
            return "parțială Apple Pay"
        }
        if dataCoverageManual > 0 {
            return "manuală"
        }
        return "insuficientă"
    }

    var dataCoverageDetail: String {
        if dataCoverageLast30Days == 0 {
            if !connectedBanks.isEmpty {
                return "Ai conexiune bancară activă, dar fără tranzacții noi în ultimele 30 de zile."
            }
            return "Nu există încă suficient input. Pornește Apple Pay Shortcut sau adaugă manual câteva plăți."
        }
        if dataCoverageBank > 0 || !connectedBanks.isEmpty {
            return "Ai sursă bancară + tranzacții mixte. Diagnosticul este mai apropiat de realitate."
        }
        if dataCoverageManual > 0 && (dataCoverageApplePay > 0 || dataCoverageNotification > 0) {
            return "Ai date mixte (manual + notificări), dar încă fără flux complet de cont."
        }
        if dataCoverageApplePay > 0 || dataCoverageNotification > 0 {
            return "Ai doar semnale din plăți curente. Vezi bine tendințele, dar lipsesc unele ieșiri repetitive."
        }
        if dataCoverageManual > 0 {
            return "Urmezi doar ce introduci manual. Recomandat pentru primele pași, dar incomplet."
        }
        return "Acoperire limitată, recomandăm conectare bancară sau Apple Pay Shortcut."
    }

    func configure(persistence: SolomonPersistenceController) {
        guard userProfileRepo == nil else { return }
        let ctx = persistence.container.viewContext
        self.userProfileRepo = CoreDataUserProfileRepository(context: ctx)
        self.transactionRepo = CoreDataTransactionRepository(context: ctx)
        load()
        refreshDataCoverage()
    }

    func configurePreview() {
        userName = "George"
        coupleStatusLabel = "Setup"
        connectedBanks = ["ING"]
        dataCoverageLast30Days = 18
        dataCoverageBank = 0
        dataCoverageApplePay = 12
        dataCoverageNotification = 0
        dataCoverageManual = 6
        dataCoverageDerived = 0
        dataCoverageOther = 0
        dataSourceRows = [
            ("Apple Pay", dataCoverageApplePay),
            ("Manual", dataCoverageManual)
        ]
    }

    func load() {
        isLoading = true
        defer { isLoading = false }
        guard let repo = userProfileRepo else { return }
        if let profile = try? repo.fetchProfile() {
            userName = profile.demographics.name
            connectedBanks = [profile.financials.primaryBank.displayNameRO]
            coupleStatusLabel = profile.financials.primaryBank.displayNameRO
        }
        if let consent = try? repo.fetchConsent() {
            isGmailConnected = consent.emailAccessGranted
            notificationsEnabled = consent.notificationsGranted
            trainingOptIn = consent.datasetOptIn
        }
    }

    /// Re-citește status-ul Solomon Doi după ce sheet-ul s-a închis.
    func refreshCoupleStatus() {
        guard let repo = userProfileRepo else { return }
        if let profile = try? repo.fetchProfile() {
            coupleStatusLabel = profile.partner?.name ?? "Setup"
        }
    }

    func refreshDataCoverage() {
        guard let repo = transactionRepo else { return }
        let now = Date()
        let start = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
        let txs = (try? repo.fetch(from: start, to: now)) ?? []

        dataCoverageLast30Days = txs.count
        dataCoverageBank = 0
        dataCoverageApplePay = 0
        dataCoverageNotification = 0
        dataCoverageManual = 0
        dataCoverageDerived = 0
        dataCoverageOther = 0

        for tx in txs {
            switch tx.source {
            case .bankConnection:
                dataCoverageBank += 1
            case .applePayShortcut:
                dataCoverageApplePay += 1
            case .notificationParsed:
                dataCoverageNotification += 1
            case .manualEntry:
                dataCoverageManual += 1
            case .derivedFromObligation:
                dataCoverageDerived += 1
            case .emailParsed, .csvImport:
                dataCoverageOther += 1
            }
        }

        connectedBanks = BankConnectionService.shared.connections
            .filter { !$0.isExpired }
            .map(\.aspspName)

        dataSourceRows = [
            ("Bancă (Open Banking)", dataCoverageBank),
            ("Apple Pay Shortcut", dataCoverageApplePay),
            ("Notificări bancare", dataCoverageNotification),
            ("Manual", dataCoverageManual),
            ("Altele", dataCoverageDerived + dataCoverageOther)
        ]
    }

    private func persistConsent() {
        guard !isLoading, let repo = userProfileRepo else { return }
        let consent = UserConsent(
            emailAccessGranted: isGmailConnected,
            notificationsGranted: notificationsEnabled,
            datasetOptIn: trainingOptIn,
            onboardingComplete: OnboardingState.hasCompletedOnboarding
        )
        try? repo.saveConsent(consent)
    }
}

// MARK: - CoupleSetupView (Solomon Doi)
//
// Sheet pentru activarea/configurarea "Solomon Doi" — modul cuplu.
// Bazat pe framework-ul Asoltanie din "Dragă, unde-s banii?":
//   - 4 tipuri financiare (Spender, Saver, Avoider, Monk)
//   - Pragul de achiziție comună
//   - Ziua întâlnirii financiare lunare
// Persistă în UserProfile.partner — opțional, backward-compat.

struct CoupleSetupView: View {

    @Environment(\.dismiss) private var dismiss
    @State private var partnerName: String = ""
    @State private var partnerAddressing: Addressing = .tu
    @State private var partnerPersonality: FinancialPersonality = .saver
    @State private var sharedThreshold: Double = 500
    @State private var meetingDay: Int = 5
    @State private var partnerIncome: String = ""
    @State private var existingProfile: UserProfile?
    @State private var saved: Bool = false

    private let repo: any UserProfileRepository = {
        let ctx = SolomonPersistenceController.shared.container.viewContext
        return CoreDataUserProfileRepository(context: ctx)
    }()

    var body: some View {
        NavigationStack {
            ZStack {
                MeshBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {

                        // Header — explicație
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 8) {
                                Image(systemName: "heart.fill")
                                    .foregroundStyle(Color.solMintExact)
                                Text("SOLOMON DOI")
                                    .font(.system(size: 11, weight: .bold))
                                    .tracking(0.18 * 11)
                                    .foregroundStyle(Color.solMintExact)
                            }
                            Text("Banii pentru cuplu")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(Color.white)
                            Text("Bazat pe \"Dragă, unde-s banii?\" de Adrian Asoltanie. Solomon învață tipul tău și al partenerului ca să vorbească despre bani fără tensiune.")
                                .font(.system(size: 13))
                                .foregroundStyle(Color.white.opacity(0.6))
                                .lineSpacing(3)
                        }
                        .padding(.top, 8)

                        // Existing partner indicator
                        if let p = existingProfile?.partner {
                            HStack {
                                Text(p.financialPersonality.emoji)
                                    .font(.system(size: 24))
                                Text("Activ pentru \(p.name) (\(p.financialPersonality.displayNameRO))")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.white)
                                Spacer()
                            }
                            .padding(12)
                            .background(Color.solMintExact.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.solMintExact.opacity(0.4), lineWidth: 0.5))
                        }

                        // Field: name
                        VStack(alignment: .leading, spacing: 6) {
                            Text("NUMELE PARTENERULUI")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.16 * 10)
                                .foregroundStyle(Color.white.opacity(0.5))
                            TextField("Ana", text: $partnerName)
                                .textFieldStyle(.plain)
                                .padding(14)
                                .background(Color.white.opacity(0.05))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.10), lineWidth: 0.5))
                                .foregroundStyle(Color.white)
                        }

                        // Field: addressing
                        VStack(alignment: .leading, spacing: 6) {
                            Text("CUM VORBEȘTI CU EL/EA")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.16 * 10)
                                .foregroundStyle(Color.white.opacity(0.5))
                            Picker("", selection: $partnerAddressing) {
                                Text("Tu").tag(Addressing.tu)
                                Text("Dumneavoastră").tag(Addressing.dumneavoastra)
                            }
                            .pickerStyle(.segmented)
                        }

                        // Field: financial personality
                        VStack(alignment: .leading, spacing: 8) {
                            Text("TIPUL FINANCIAR AL PARTENERULUI")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.16 * 10)
                                .foregroundStyle(Color.white.opacity(0.5))
                            Text("Cele 4 tipuri din \"Dragă, unde-s banii?\" — alege ce ți se potrivește cel mai bine. Nu există tip prost.")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.45))
                            VStack(spacing: 8) {
                                ForEach(FinancialPersonality.allCases, id: \.self) { type in
                                    personalityRow(type: type, isSelected: partnerPersonality == type) {
                                        Haptics.light()
                                        partnerPersonality = type
                                    }
                                }
                            }
                        }

                        // Field: shared threshold
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("PRAGUL DE ACHIZIȚIE COMUNĂ")
                                    .font(.system(size: 10, weight: .bold))
                                    .tracking(0.16 * 10)
                                    .foregroundStyle(Color.white.opacity(0.5))
                                Spacer()
                                Text("\(Int(sharedThreshold)) RON")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Color.solMintExact)
                                    .monospacedDigit()
                            }
                            Slider(value: $sharedThreshold, in: 100...2000, step: 50)
                                .tint(Color.solMintExact)
                            Text("Sub prag: libertate individuală. Peste prag: decizie comună (Asoltanie).")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }

                        // Field: meeting day
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("ZIUA ÎNTÂLNIRII FINANCIARE LUNARE")
                                    .font(.system(size: 10, weight: .bold))
                                    .tracking(0.16 * 10)
                                    .foregroundStyle(Color.white.opacity(0.5))
                                Spacer()
                                Text("ziua \(meetingDay)")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.white)
                            }
                            Stepper("", value: $meetingDay, in: 1...28)
                                .labelsHidden()
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text("Solomon îți reamintește în această zi să faci audit-ul financiar împreună.")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }

                        // Field: optional income
                        VStack(alignment: .leading, spacing: 6) {
                            Text("VENIT LUNAR PARTENER (opțional)")
                                .font(.system(size: 10, weight: .bold))
                                .tracking(0.16 * 10)
                                .foregroundStyle(Color.white.opacity(0.5))
                            TextField("ex. 5000", text: $partnerIncome)
                                .textFieldStyle(.plain)
                                .keyboardType(.numberPad)
                                .padding(14)
                                .background(Color.white.opacity(0.05))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.10), lineWidth: 0.5))
                                .foregroundStyle(Color.white)
                            Text("Doar pentru calcule mai precise. Partenerul nu trebuie să se simtă obligat.")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }

                        // Save button
                        Button {
                            Haptics.medium()
                            save()
                        } label: {
                            Text(saved ? "✓ Salvat" : (existingProfile?.partner == nil ? "Activează Solomon Doi" : "Actualizează"))
                                .font(.system(size: 16, weight: .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    LinearGradient(
                                        colors: [Color.solMintExact, Color.solMintDeep],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .foregroundStyle(Color.black)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .disabled(partnerName.isEmpty || saved)
                        .opacity(partnerName.isEmpty ? 0.5 : 1)
                        .padding(.top, 8)

                        // Disable option
                        if existingProfile?.partner != nil {
                            Button(role: .destructive) {
                                Haptics.medium()
                                disable()
                            } label: {
                                Text("Dezactivează Solomon Doi")
                                    .font(.system(size: 14, weight: .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .foregroundStyle(Color.red.opacity(0.8))
                            }
                        }

                        Spacer(minLength: 60)
                    }
                    .padding(.horizontal, 24)
                }
            }
            .navigationTitle("Solomon Doi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Închide") { dismiss() }
                        .foregroundStyle(Color.white)
                }
            }
        }
        .onAppear {
            if let profile = try? repo.fetchProfile() {
                existingProfile = profile
                if let p = profile.partner {
                    partnerName = p.name
                    partnerAddressing = p.addressing
                    partnerPersonality = p.financialPersonality
                    sharedThreshold = Double(p.sharedThresholdRON)
                    meetingDay = p.meetingDayOfMonth
                    if let income = p.monthlyIncomeRON {
                        partnerIncome = String(income)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func personalityRow(type: FinancialPersonality, isSelected: Bool, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text(type.emoji)
                    .font(.system(size: 22))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(type.displayNameRO)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white)
                    Text(type.descriptionRO)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.solMintExact)
                }
            }
            .padding(12)
            .background(isSelected ? Color.solMintExact.opacity(0.10) : Color.white.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.solMintExact.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func save() {
        guard !partnerName.isEmpty,
              var profile = try? repo.fetchProfile() else { return }

        let income = Int(partnerIncome.trimmingCharacters(in: .whitespaces))
        let partner = Partner(
            name: partnerName.trimmingCharacters(in: .whitespaces),
            addressing: partnerAddressing,
            financialPersonality: partnerPersonality,
            monthlyIncomeRON: income,
            sharedThresholdRON: Int(sharedThreshold),
            meetingDayOfMonth: meetingDay
        )
        profile.partner = partner
        try? repo.saveProfile(profile)
        saved = true
        // Auto-close after 1.2s
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            dismiss()
        }
    }

    private func disable() {
        guard var profile = try? repo.fetchProfile() else { return }
        profile.partner = nil
        try? repo.saveProfile(profile)
        dismiss()
    }
}

// MARK: - Preview

#Preview {
    SettingsView(previewMode: true)
}
