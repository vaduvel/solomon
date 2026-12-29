import SwiftUI
@preconcurrency import WebKit
import SolomonCore

// MARK: - ConnectBankView
//
// Flow Enable Banking:
//   1. Listează bănci RO suportate
//   2. User selectează → cerem auth URL
//   3. Afișăm WebView cu URL-ul Enable Banking → redirecționează la banca
//   4. User se autentifică în banca → bank redirecționează la solomon://bankcallback?code=...
//   5. SolomonApp.onOpenURL → BankConnectionService.handleCallback() → session + accounts
//
// Privacy: tot flow-ul rămâne pe device. Solomon nu vede credențialele bancare —
// userul se loghează direct în UI-ul băncii sau în George/BT Pay.

struct ConnectBankView: View {

    @Environment(\.dismiss) private var dismiss
    @State private var service = BankConnectionService.shared
    @State private var banks: [EnableBankingModels.ASPSP] = []
    @State private var loading: Bool = false
    @State private var errorMessage: String?
    @State private var authURL: URL?

    var body: some View {
        NavigationStack {
            ZStack {
                MeshBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        existingConnectionsSection
                        availableBanksSection
                        Spacer(minLength: 80)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                }
            }
            .navigationTitle("Conectează banca")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Închide") { dismiss() }
                        .foregroundStyle(Color.white)
                }
            }
            .task {
                await loadBanks()
            }
            .sheet(item: $authSheetItem) { item in
                AuthWebView(url: item.url) { dismissed in
                    authSheetItem = nil
                    // Callback poate veni înainte de close, sau userul anulează
                    if dismissed && service.pendingAuth != nil {
                        // User a închis manual fără a finaliza
                        // Nu facem nimic — pendingAuth rămâne, expiră singur
                    }
                }
                .ignoresSafeArea()
            }
        }
        .onChange(of: authURL) { _, newValue in
            if let newValue {
                authSheetItem = AuthSheetItem(url: newValue)
                authURL = nil
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "building.columns.fill")
                    .foregroundStyle(Color.solMintExact)
                Text("OPEN BANKING")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.18 * 10)
                    .foregroundStyle(Color.solMintExact)
            }
            Text("Citește tranzacțiile direct din contul tău")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.white)
            Text("Solomon vede tranzacțiile via Enable Banking — un partener european GDPR-compliant care nu stochează datele tale. Tu te autentifici direct în UI-ul băncii, Solomon nu vede credențialele tale.")
                .font(.system(size: 13))
                .foregroundStyle(Color.white.opacity(0.55))
                .lineSpacing(3)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var existingConnectionsSection: some View {
        if !service.connections.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("BĂNCI CONECTATE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.16 * 10)
                    .foregroundStyle(Color.white.opacity(0.45))
                ForEach(service.connections, id: \.sessionID) { connection in
                    connectionRow(connection)
                }
            }
            .padding(.top, 12)
        }
    }

    @ViewBuilder
    private func connectionRow(_ connection: BankConnection) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(connection.isExpired ? Color.orange.opacity(0.2) : Color.solMintExact.opacity(0.15))
                Image(systemName: connection.isExpired ? "clock.badge.exclamationmark" : "checkmark.circle.fill")
                    .foregroundStyle(connection.isExpired ? Color.orange : Color.solMintExact)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(connection.aspspName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                Text("\(connection.accounts.count) cont(uri) · \(connection.isExpired ? "Expirat" : "Activ până \(formatDate(connection.validUntil))")")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
            Spacer()
            Button {
                Task { await service.disconnect(connection) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.red.opacity(0.75))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 0.5))
    }

    @ViewBuilder
    private var availableBanksSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("BĂNCI DISPONIBILE")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.16 * 10)
                .foregroundStyle(Color.white.opacity(0.45))

            if loading && banks.isEmpty {
                ProgressView()
                    .tint(Color.solMintExact)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 30)
            } else if let err = errorMessage {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(Color.orange)
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                    Button("Reîncarcă") {
                        Task { await loadBanks() }
                    }
                    .tint(Color.solMintExact)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            } else {
                ForEach(banks, id: \.name) { bank in
                    bankRow(bank)
                }
            }
        }
        .padding(.top, 12)
    }

    @ViewBuilder
    private func bankRow(_ bank: EnableBankingModels.ASPSP) -> some View {
        Button {
            Task { await connect(bank) }
        } label: {
            HStack(spacing: 12) {
                if let logoStr = bank.logo, let logoURL = URL(string: logoStr) {
                    AsyncImage(url: logoURL) { img in
                        img.resizable().scaledToFit()
                    } placeholder: {
                        Image(systemName: "building.columns")
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.04))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04))
                        Image(systemName: "building.columns")
                            .foregroundStyle(Color.white.opacity(0.5))
                    }
                    .frame(width: 32, height: 32)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(bank.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white)
                    if let bic = bank.bic {
                        Text(bic)
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                }

                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.35))
            }
            .padding(12)
            .background(Color.white.opacity(0.03))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.06), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions

    private func loadBanks() async {
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            banks = try await EnableBankingClient.shared.listBanksRO()
        } catch let err as EnableBankingClient.ClientError {
            errorMessage = err.errorDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func connect(_ bank: EnableBankingModels.ASPSP) async {
        Haptics.medium()
        do {
            let url = try await service.startConnect(to: bank)
            authURL = url
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func formatDate(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "ro_RO")
        fmt.dateFormat = "d MMM yyyy"
        return fmt.string(from: date)
    }

    @State private var authSheetItem: AuthSheetItem?

    private struct AuthSheetItem: Identifiable {
        let id = UUID()
        let url: URL
    }
}

// MARK: - AuthWebView
//
// WKWebView simplu pentru a afișa pagina de autorizare Enable Banking.
// User-ul se loghează în banca sa (BT Pay, George, etc.), apoi banca
// redirecționează la solomon://bankcallback?code=... pe care iOS o livrează
// înapoi la app via onOpenURL.

struct AuthWebView: UIViewRepresentable {
    let url: URL
    var onClose: (Bool) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()    // nu salvăm cookies bancare
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onClose: onClose) }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        let onClose: (Bool) -> Void
        init(onClose: @escaping (Bool) -> Void) { self.onClose = onClose }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            // Interceptăm redirect-ul solomon://bankcallback ca să închidem WebView
            // și să lăsăm SolomonApp.onOpenURL să gestioneze codul.
            if let url = navigationAction.request.url, url.scheme == "solomon" {
                UIApplication.shared.open(url) { _ in }
                decisionHandler(.cancel)
                DispatchQueue.main.async { self.onClose(false) }
                return
            }
            decisionHandler(.allow)
        }
    }
}
