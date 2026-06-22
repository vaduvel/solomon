import SwiftUI
import SolomonCore
import SolomonStorage

// MARK: - TodayView (iOS 26 Liquid Glass — Faza 29)
//
// Redesign complet cu accent pe materiale translucide, mesh gradient ambient,
// hero "Safe to Spend" pe .ultraThinMaterial cu ring conic, SF Symbols 6 cu
// symbolEffect, și animații de tranziție subtile.
//
// Constraints respectate:
//   - Niciun hex / pixel hardcoded — totul prin SolSpacing.* / SolRadius.* / Color.sol*
//   - Interfața ViewModel rămâne neschimbată (@Observable)
//   - Text în română, accent mint cu hilight albastru/cyan
//   - Compatibil iOS 26 (.glassEffect / .ultraThinMaterial fallback grațios)

struct TodayView: View {

    @State private var vm = TodayViewModel()
    @State private var ingestion = NotificationIngestionService.shared
    @State private var showManualEntry = false
    @State private var showCanIAfford = false
    @State private var showAlerts = false

    /// Animație de intrare a hero-ului
    @State private var heroAppeared = false
    /// Tick pentru pulse-ul ring-ului conic din spatele hero-ului
    @State private var ambientPulse = false
    @State private var safeToSpendBump = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ZStack {
                ambientBackdrop
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: SolSpacing.xl) {

                        greetingHeader
                            .padding(.top, SolSpacing.sm)

                        heroCard
                            .opacity(heroAppeared ? 1 : 0)
                            .offset(y: heroAppeared ? 0 : SolSpacing.lg)

                        canIAffordCTA

                        if vm.isBudgetTight {
                            tightBudgetBanner
                                .transition(.move(edge: .top).combined(with: .opacity))
                        }

                        // Solomon AI insight
                        Group {
                            if vm.isLoadingMoment {
                                momentLoadingPlaceholder
                            } else if let moment = vm.currentMoment {
                                solomonInsightSection(moment: moment)
                            }
                        }

                        if vm.recentMoments.count > 1 {
                            recentMomentsSection
                        }

                        Spacer(minLength: SolSpacing.hh)
                    }
                    .padding(.top, SolSpacing.base)
                    .animation(.snappy(duration: 0.35), value: vm.isBudgetTight)
                }
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("Solomon")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbarContent }
            .ingestionToast(transaction: ingestionBinding)
            .sheet(isPresented: $showManualEntry) {
                ManualTransactionView().solStandardSheet()
            }
            .sheet(isPresented: $showCanIAfford) {
                CanIAffordSheet().solStandardSheet()
            }
            .sheet(isPresented: $showAlerts) {
                AlertsSheet(moments: vm.recentMoments, currentMoment: vm.currentMoment)
                    .solStandardSheet()
            }
        }
        .task {
            vm.configure(persistence: SolomonPersistenceController.shared)
            await vm.load()
            withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) {
                heroAppeared = true
            }
        }
        .onAppear {
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                    ambientPulse.toggle()
                }
            }
        }
        .animation(.snappy(duration: 0.35), value: vm.isBudgetTight)
        .animation(.snappy(duration: 0.35), value: vm.isLoadingMoment)
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                Haptics.light()
                showManualEntry = true
            } label: {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.solForeground)
                    .symbolEffect(.bounce, value: showManualEntry)
            }
            .solTapTarget()
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                Haptics.light()
                showAlerts = true
                vm.hasUnreadAlert = false
            } label: {
                Image(systemName: vm.hasUnreadAlert ? "bell.badge.fill" : "bell")
                    .font(.body)
                    .foregroundStyle(vm.hasUnreadAlert ? Color.solPrimary : Color.solForeground)
                    .symbolRenderingMode(.hierarchical)
                    .symbolEffect(.pulse, options: .repeating, isActive: vm.hasUnreadAlert)
            }
            .solTapTarget()
        }
    }

    // MARK: - Ambient backdrop (mesh gradient)
    //
    // Ambient mesh gradient cu mint+cyan în colțuri, attenuat. Pe iOS 18+ folosim
    // MeshGradient nativ; altfel fallback la LinearGradient stratificat.

    @ViewBuilder
    private var ambientBackdrop: some View {
        ZStack {
            Color.solCanvas

            if #available(iOS 18.0, *) {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0, 0],   [0.5, 0],   [1, 0],
                        [0, 0.5], [0.5, 0.5], [1, 0.5],
                        [0, 1],   [0.5, 1],   [1, 1]
                    ],
                    colors: [
                        Color.solPrimary.opacity(ambientPulse ? 0.18 : 0.12),
                        Color.solCanvas.opacity(0),
                        Color.solCyan.opacity(ambientPulse ? 0.14 : 0.08),
                        Color.solCanvas.opacity(0),
                        Color.solCanvas.opacity(0),
                        Color.solCanvas.opacity(0),
                        Color.solCyan.opacity(ambientPulse ? 0.10 : 0.06),
                        Color.solCanvas.opacity(0),
                        Color.solPrimary.opacity(ambientPulse ? 0.14 : 0.08)
                    ]
                )
                .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [
                        Color.solPrimary.opacity(0.12),
                        Color.solCanvas.opacity(0),
                        Color.solCyan.opacity(0.08)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }
        }
    }

    // MARK: - Greeting

    @ViewBuilder
    private var greetingHeader: some View {
        VStack(alignment: .leading, spacing: SolSpacing.xs) {
            Text(vm.greetingText)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if !vm.userName.isEmpty {
                Text(vm.userName)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Color.solForeground)
                    .contentTransition(.opacity)
            }
        }
        .opacity(heroAppeared ? 1 : 0)
        .offset(y: heroAppeared ? 0 : SolSpacing.sm)
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: heroAppeared)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SolSpacing.lg)
    }

    // MARK: - Hero Safe-to-Spend (Liquid Glass + ring conic)

    @ViewBuilder
    private var heroCard: some View {
        ZStack {
            // Ring conic ambient — vibe visionOS, foarte subtil
            heroAmbientRing

            VStack(spacing: SolSpacing.md) {
                HStack(spacing: SolSpacing.xs) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.footnote)
                        .foregroundStyle(Color.solPrimary)
                        .symbolEffect(.pulse, options: .repeating)
                    Text("Safe to Spend")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .tracking(0.8)
                }

                Text(vm.safeToSpendFormatted)
                    .font(.solHeroBig)
                    .foregroundStyle(LinearGradient.solHero)
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: false))
                    .scaleEffect(safeToSpendBump && !reduceMotion ? 1.02 : 1.0)
                    .animation(.spring(response: 0.25, dampingFraction: 0.8), value: safeToSpendBump)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, SolSpacing.lg)
                    .onChange(of: vm.safeToSpendFormatted) { _, _ in
                        guard !reduceMotion else { return }
                        safeToSpendBump = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            safeToSpendBump = false
                        }
                    }

                if let perDay = vm.perDayFormatted {
                    Text(perDay)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, SolSpacing.lg)
                }
            }
            .padding(.vertical, SolSpacing.xxl)
            .frame(maxWidth: .infinity)
        }
        .background(.ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: SolRadius.xxl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SolRadius.xxl, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.solPrimary.opacity(0.35),
                            Color.solCyan.opacity(0.20),
                            Color.solBorder.opacity(0.15)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .solSubtleShadow()
        .padding(.horizontal, SolSpacing.lg)
    }

    /// Halo conic subtil în spatele hero-ului — nu glow agresiv, doar atmosferă.
    @ViewBuilder
    private var heroAmbientRing: some View {
        Circle()
            .fill(
                AngularGradient(
                    colors: [
                        Color.solPrimary.opacity(0.18),
                        Color.solCyan.opacity(0.12),
                        Color.solPrimary.opacity(0.06),
                        Color.solCyan.opacity(0.18)
                    ],
                    center: .center
                )
            )
            .frame(width: SolSpacing.hh * 4, height: SolSpacing.hh * 4)
            .blur(radius: SolSpacing.xxl)
            .opacity(ambientPulse ? 0.85 : 0.55)
            .scaleEffect(ambientPulse ? 1.05 : 0.95)
    }

    // MARK: - CanIAfford CTA (gradient + glass interplay)

    @ViewBuilder
    private var canIAffordCTA: some View {
        Button {
            Haptics.medium()
            showCanIAfford = true
        } label: {
            HStack(spacing: SolSpacing.md) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.18))
                        .frame(width: SolSpacing.h, height: SolSpacing.h)
                    Image(systemName: "sparkle.magnifyingglass")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.solCanvas)
                        .symbolRenderingMode(.hierarchical)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Pot să-mi permit?")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.solCanvas)
                    Text("Întreabă Solomon înainte să cumperi")
                        .font(.footnote)
                        .foregroundStyle(Color.solCanvas.opacity(0.75))
                }
                Spacer(minLength: SolSpacing.sm)
                Image(systemName: "arrow.up.right")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Color.solCanvas)
            }
            .padding(.horizontal, SolSpacing.base)
            .padding(.vertical, SolSpacing.base)
            .frame(minHeight: SolSpacing.hh)
            .background(LinearGradient.solPrimaryCTA)
            .clipShape(RoundedRectangle(cornerRadius: SolRadius.xl, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SolRadius.xl, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
            )
            .solSubtleShadow()
            .scaleEffect(showCanIAfford && !reduceMotion ? 0.98 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showCanIAfford)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .medium), trigger: showCanIAfford)
        .padding(.horizontal, SolSpacing.lg)
    }

    // MARK: - Budget tight banner

    @ViewBuilder
    private var tightBudgetBanner: some View {
        HStack(spacing: SolSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(Color.solWarning)
                .symbolEffect(.pulse, options: .repeating)
            Text("Buget strâns — atenție la cheltuielile mici")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.solWarning)
            Spacer(minLength: SolSpacing.xs)
        }
        .padding(.horizontal, SolSpacing.base)
        .padding(.vertical, SolSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: SolRadius.lg, style: .continuous)
                .fill(Color.solWarning.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SolRadius.lg, style: .continuous)
                .strokeBorder(Color.solWarning.opacity(0.30), lineWidth: 1)
        )
        .padding(.horizontal, SolSpacing.lg)
    }

    // MARK: - Solomon insight section

    @ViewBuilder
    private func solomonInsightSection(moment: DisplayMoment) -> some View {
        VStack(alignment: .leading, spacing: SolSpacing.sm) {
            HStack(spacing: SolSpacing.xs) {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.solPrimary)
                    .symbolEffect(.pulse, options: .repeating)
                Text("Solomon spune")
                    .solSectionHeader()
            }
            .padding(.horizontal, SolSpacing.lg)

            MomentCard(moment: moment)
                .padding(.horizontal, SolSpacing.lg)
                .transition(.scale(scale: 0.96).combined(with: .opacity))
        }
    }

    // MARK: - Moment loading placeholder

    @ViewBuilder
    private var momentLoadingPlaceholder: some View {
        VStack(alignment: .leading, spacing: SolSpacing.sm) {
            HStack(spacing: SolSpacing.xs) {
                Image(systemName: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.solPrimary)
                    .symbolEffect(.variableColor.iterative, options: .repeating)
                Text("Solomon spune")
                    .solSectionHeader()
            }
            .padding(.horizontal, SolSpacing.lg)

            HStack(spacing: SolSpacing.md) {
                ProgressView()
                    .tint(Color.solPrimary)
                VStack(alignment: .leading, spacing: SolSpacing.xs) {
                    Text("Analizez datele tale…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.solForeground)
                    Text("Caut tipare, alerte și oportunități")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(SolSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial,
                        in: RoundedRectangle(cornerRadius: SolRadius.xl, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: SolRadius.xl, style: .continuous)
                    .strokeBorder(Color.solBorder.opacity(0.5), lineWidth: 1)
            )
            .padding(.horizontal, SolSpacing.lg)
        }
    }

    // MARK: - Recent moments (carousel)

    @ViewBuilder
    private var recentMomentsSection: some View {
        VStack(alignment: .leading, spacing: SolSpacing.sm) {
            HStack(spacing: SolSpacing.xs) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text("Istoric")
                    .solSectionHeader()
            }
            .padding(.horizontal, SolSpacing.lg)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: SolSpacing.md) {
                    ForEach(vm.recentMoments.dropFirst()) { moment in
                        recentMomentCard(moment: moment)
                    }
                }
                .padding(.horizontal, SolSpacing.lg)
                .padding(.vertical, SolSpacing.xs)
            }
        }
    }

    @ViewBuilder
    private func recentMomentCard(moment: DisplayMoment) -> some View {
        VStack(alignment: .leading, spacing: SolSpacing.sm) {
            HStack(spacing: SolSpacing.sm) {
                ZStack {
                    Circle()
                        .fill(moment.accentColor.opacity(0.18))
                        .frame(width: SolSpacing.xl, height: SolSpacing.xl)
                    Image(systemName: moment.systemIconName)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(moment.accentColor)
                }
                Text(moment.timeAgoString)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.5)
                Spacer(minLength: 0)
            }

            Text(moment.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.solForeground)
                .lineLimit(1)

            Text(moment.llmResponse)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)
        }
        .padding(SolSpacing.base)
        .frame(width: SolSpacing.hh * 3.5, height: SolSpacing.hh * 2.5, alignment: .topLeading)
        .background(.regularMaterial,
                    in: RoundedRectangle(cornerRadius: SolRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SolRadius.lg, style: .continuous)
                .strokeBorder(moment.accentColor.opacity(0.18), lineWidth: 1)
        )
        .scrollTransition(.animated.threshold(.visible(0.2)), axis: .horizontal) { content, phase in
            if reduceMotion { content }
            else {
                content
                    .opacity(phase.isIdentity ? 1 : 0.6)
                    .scaleEffect(phase.isIdentity ? 1.0 : 0.96)
            }
        }
    }

    // MARK: - Ingestion binding

    private var ingestionBinding: Binding<SolomonCore.Transaction?> {
        Binding(
            get: { ingestion.lastIngested },
            set: { newValue in
                if newValue == nil { ingestion.clearLastIngested() }
            }
        )
    }
}

// MARK: - Preview

#Preview {
    TodayView()
        .preferredColorScheme(.dark)
}

