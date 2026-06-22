import SwiftUI

// MARK: - ShortcutSetupView
//
// Ghid pas-cu-pas pentru Apple Pay / Wallet via iOS Shortcuts.
// Userul creează o automatizare care cheamă App Intent-ul nativ
// `ImportApplePayTransactionIntent`, fără URL scheme fragil.
//
// Accesibil din: Settings → Conectează Apple Pay
//
// Redesenat 1:1 cu Solomon DS (Claude Design): MeshBackground, SolHeroCard,
// SolInsightCard, SolListCard cu pași numerotați, SolPrimaryButton.

struct ShortcutSetupView: View {

    // MARK: - Environment

    @Environment(\.dismiss) private var dismiss

    // MARK: - Steps Data

    private struct SetupStep: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
        let icon: String
    }

    private let steps: [SetupStep] = [
        SetupStep(
            title: "Deschide Shortcuts",
            detail: "Lansează aplicația Shortcuts (pre-instalată pe iPhone).",
            icon: "app.badge"
        ),
        SetupStep(
            title: "Creează o automatizare",
            detail: "În tab-ul Automation, apasă „+\" și alege Transaction / Wallet. Dacă nu apare, folosește trigger-ul Notification pentru banca ta.",
            icon: "plus.square.on.square"
        ),
        SetupStep(
            title: "Alege acțiunea Solomon",
            detail: "Caută „Solomon” și selectează „Importă notificare bancară”. Asta înlocuiește complet pasul Open URL.",
            icon: "creditcard.and.123"
        ),
        SetupStep(
            title: "Leagă textul extras",
            detail: "În câmpul „Text notificare”, pune rezultatul din „Extract Text from Image”. Solomon extrage singur suma, comerciantul și categoria.",
            icon: "slider.horizontal.3"
        ),
        SetupStep(
            title: "Rulează fără întrebare",
            detail: "Dezactivează „Ask Before Running”, ca plata să intre automat în Solomon după Apple Pay.",
            icon: "bolt.badge.automatic"
        )
    ]

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ZStack {
                MeshBackground(
                    topLeftAccent: .mint,
                    midRightAccent: .blue,
                    bottomLeftAccent: .violet
                )

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: SolSpacing.base) {

                        sheetHandle
                        headerBar
                        heroSection
                        whyInsight
                        stepsHeader
                        stepsList
                        troubleshootingInsight
                        ctaButtons
                    }
                    .padding(.horizontal, SolSpacing.screenHorizontal)
                    .padding(.bottom, SolSpacing.hh)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Sections

    private var sheetHandle: some View {
        HStack {
            Spacer()
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.white.opacity(0.18))
                .frame(width: 36, height: 5)
            Spacer()
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 12) {
            SolBackButton { dismiss() }

            VStack(alignment: .center, spacing: 4) {
                Text("SOLOMON · SHORTCUTS")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.solMintExact)
                    .tracking(1.4)
                    .textCase(.uppercase)
                Text("Conectează Apple Pay Shortcut")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .tracking(-0.4)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)

            // Spacer pentru a echilibra back-ul (lățime 38)
            Color.clear.frame(width: 38, height: 38)
        }
        .padding(.bottom, SolSpacing.sm)
    }

    private var heroSection: some View {
        SolHeroCard(accent: .blue) {
            VStack(alignment: .leading, spacing: 6) {
                SolHeroLabel("AUTOMATIZARE NATIVĂ · IOS")

                Text("Prind plățile")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .tracking(-0.6)
                    .padding(.top, 4)

                Text("Solomon primește plățile Apple Pay printr-o acțiune nativă în Shortcuts — fără să mai introduci totul manual.")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white.opacity(0.7))
                    .lineSpacing(2)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } badge: {
            SolHeroBadge("AUTOMATIZARE", accent: .blue)
        }
    }

    private var whyInsight: some View {
        SolInsightCard(
            icon: "lock.shield",
            label: "DE CE?",
            timestamp: "100% local",
            accent: .blue
        ) {
            whyInsightAttributedText
                .font(.system(size: 14))
                .lineSpacing(2)
        }
    }

    private var stepsHeader: some View {
        SolSectionHeaderRow("PAȘII", meta: "\(steps.count) pași · 2 minute")
            .padding(.top, SolSpacing.sm)
    }

    private var whyInsightAttributedText: Text {
        var attr = AttributedString("Datele tale nu părăsesc telefonul pentru import. iOS Shortcuts cheamă o acțiune nativă Solomon — noi salvăm tranzacția și o procesăm ")
        attr.foregroundColor = .white.opacity(0.85)
        var local = AttributedString("local")
        local.foregroundColor = .solBlueExact
        local.font = .system(size: 14, weight: .medium)
        attr += local
        var rest = AttributedString(", on-device. Nu citim parola băncii și nu vedem soldul real fără bank sync.")
        rest.foregroundColor = .white.opacity(0.85)
        attr += rest
        return Text(attr)
    }

    private var stepsList: some View {
        SolListCard {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                stepRow(number: index + 1, step: step)
                if index < steps.count - 1 {
                    SolHairlineDivider()
                }
            }
        }
    }

    private var troubleshootingInsight: some View {
        SolInsightCard(
            icon: "exclamationmark.triangle",
            label: "DACĂ APARE EROAREA",
            timestamp: "Niciun URL specificat",
            accent: .amber
        ) {
            Text("Shortcut-ul încearcă să deschidă un URL gol. Șterge acțiunile „Encode URL”, „Text” și „Open URL”, apoi adaugă acțiunea nativă Solomon „Importă notificare bancară”.")
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.82))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ctaButtons: some View {
        VStack(spacing: SolSpacing.sm) {
            SolPrimaryButton(
                "Deschide Shortcuts",
                accent: .mint,
                fullWidth: true,
                action: openShortcutsApp
            )
            .overlay(alignment: .trailing) {
                Image(systemName: "arrow.up.right.square")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 0x05/255, green: 0x2E/255, blue: 0x16/255))
                    .padding(.trailing, 18)
                    .allowsHitTesting(false)
            }

            SolSecondaryButton("Mai târziu", fullWidth: true) {
                dismiss()
            }
        }
        .padding(.top, SolSpacing.sm)
    }

    // MARK: - Subviews

    private func stepRow(number: Int, step: SetupStep) -> some View {
        HStack(alignment: .top, spacing: 14) {
            // Număr mare mint (recover-step pattern din spiral.html)
            Text("\(number)")
                .font(.system(size: 28, weight: .semibold, design: .default))
                .foregroundStyle(Color.solMintExact)
                .tracking(-0.8)
                .monospacedDigit()
                .frame(width: 32, alignment: .leading)
                .shadow(color: Color.solMintExact.opacity(0.3), radius: 8)

            VStack(alignment: .leading, spacing: 3) {
                Text(step.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text(step.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Icon ilustrativ pe dreapta
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(SolAccent.mint.iconGradient)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.solMintExact.opacity(0.25), lineWidth: 1)
                    )
                Image(systemName: step.icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.solMintExact)
            }
            .frame(width: 32, height: 32)
            .shadow(color: Color.solMintExact.opacity(0.15), radius: 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: - Actions (business logic preserved)

    private func openShortcutsApp() {
        if let url = URL(string: "shortcuts://") {
            UIApplication.shared.open(url)
        }
    }
}

// MARK: - Preview

#Preview {
    ShortcutSetupView()
        .preferredColorScheme(.dark)
}
