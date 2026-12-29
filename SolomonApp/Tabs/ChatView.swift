import SwiftUI
import UIKit
import PhotosUI
import SolomonStorage

// MARK: - ChatView (Tab 5 — conversație liberă cu Solomon / Gemini Hydrogen E2B multimodal)

struct ChatView: View {

    @State private var vm = ChatViewModel()
    @State private var voice = VoiceInputService()
    @FocusState private var inputFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ambientDrift = false

    // Camera / Photo picker
    @State private var showImageSourceSheet = false
    @State private var showCamera = false
    @State private var showPhotoPicker = false
    @State private var selectedPhotoItem: PhotosPickerItem? = nil

    // TTS — voce Solomon (Supertonic on-device)
    @State private var playingMessageID: UUID? = nil
    @State private var loadingMessageID: UUID? = nil
    @AppStorage("ro.solomon.tts.enabled") private var ttsEnabled: Bool = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                // Ambient background identic cu TodayView
                ambientBackground.ignoresSafeArea()

                VStack(spacing: 0) {
                    headerBar
                    messagesList
                    inputBar
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .alert(item: $vm.pendingAction) { proposal in
            Alert(
                title: Text(proposal.title),
                message: Text(proposal.preview),
                primaryButton: .default(Text("Confirmă")) { Task { await vm.confirm(proposal) } },
                secondaryButton: .cancel(Text("Anulează")) { vm.cancelProposal() }
            )
        }
        .task {
            vm.configure(persistence: SolomonPersistenceController.shared)
        }
        .onAppear {
            if !reduceMotion {
                withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) {
                    ambientDrift.toggle()
                }
            }
        }
    }

    // MARK: - Ambient background

    @ViewBuilder
    private var ambientBackground: some View {
        ZStack {
            Color.solCanvasDark
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color.solMintExact.opacity(0.07), .clear],
                            center: .center, startRadius: 0, endRadius: 200
                        ))
                        .frame(width: 400, height: 400)
                        .blur(radius: 60)
                        .offset(x: ambientDrift ? -150 : -170, y: ambientDrift ? -150 : -170)
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color.solBlueExact.opacity(0.04), .clear],
                            center: .center, startRadius: 0, endRadius: 180
                        ))
                        .frame(width: 380, height: 380)
                        .blur(radius: 55)
                        .offset(x: (ambientDrift ? geo.size.width - 190 : geo.size.width - 210), y: (ambientDrift ? geo.size.height - 240 : geo.size.height - 260))
                }
            }
            .allowsHitTesting(false)
        }
    }

    // MARK: - Header

    @ViewBuilder
    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("SOLOMON · CHAT")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.45))
                    .tracking(1.4)
                Text("Întreabă orice")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.white)
                    .tracking(-0.4)
            }
            .padding(.leading, SolSpacing.xs)

            Spacer()

            // Provider indicator — GEMMA 4 E2B sau TEMPLATE
            HStack(spacing: 5) {
                Circle()
                    .fill(vm.isCloudConfigured ? Color.solMintExact : Color.solAmberExact)
                    .frame(width: 6, height: 6)
                    .scaleEffect(vm.isCloudConfigured && !reduceMotion ? 1.15 : 1.0)
                    .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: vm.isCloudConfigured)
                    .shadow(color: vm.isCloudConfigured ? Color.solMintExact : Color.solAmberExact, radius: 4)
                Text(vm.providerLabel)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(vm.isCloudConfigured ? Color.solMintExact : Color.solAmberExact)
                    .tracking(0.8)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                (vm.isCloudConfigured ? Color.solMintExact : Color.solAmberExact).opacity(0.10)
            )
            .overlay(
                Capsule().stroke(
                    (vm.isCloudConfigured ? Color.solMintExact : Color.solAmberExact).opacity(0.30),
                    lineWidth: 0.5
                )
            )
            .clipShape(Capsule())
        }
        .padding(.horizontal, SolSpacing.base)
        .padding(.top, SolSpacing.sm)
        .padding(.bottom, SolSpacing.sm)
    }

    // MARK: - Messages list

    @ViewBuilder
    private var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    if vm.messages.isEmpty {
                        emptyState
                            .padding(.top, 40)
                    }
                    ForEach(vm.messages) { msg in
                        messageBubble(msg)
                            .id(msg.id)
                            .transition(
                                reduceMotion ? .opacity :
                                    .asymmetric(
                                        insertion: .move(edge: msg.role == .user ? .trailing : .leading).combined(with: .opacity),
                                        removal: .opacity
                                    )
                            )
                    }
                    if vm.isThinking {
                        thinkingBubble
                            .id("thinking")
                            .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
                    }
                    // Spacer pentru input bar
                    Color.clear.frame(height: 80)
                }
                .padding(.horizontal, SolSpacing.base)
                .padding(.top, SolSpacing.sm)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: vm.messages.count)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: vm.isThinking)
            }
            .scrollContentBackground(.hidden)
            .onChange(of: vm.messages.count) { _, _ in
                withAnimation {
                    proxy.scrollTo(vm.messages.last?.id, anchor: .bottom)
                }
            }
            .onChange(of: vm.isThinking) { _, isThinking in
                withAnimation {
                    if isThinking {
                            proxy.scrollTo("thinking", anchor: .bottom)
                        } else {
                            proxy.scrollTo(vm.messages.last?.id, anchor: .bottom)
                        }
                }
            }
        }
    }

    // MARK: - Message bubble

    @ViewBuilder
    private func messageBubble(_ msg: ChatMessage) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if msg.role == .user { Spacer(minLength: 60) }

            if msg.role == .solomon {
                // Avatar Solomon
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.solMintDeep, Color.solMintExact],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Text("S")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color(red: 0x04/255, green: 0x14/255, blue: 0x0E/255))
                }
                .frame(width: 28, height: 28)
                .shadow(color: Color.solMintExact.opacity(0.3), radius: 6)
            }

            VStack(alignment: msg.role == .user ? .trailing : .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 6) {
                    // Indicator imagine (dacă mesajul includea o fotografie)
                    if msg.hasImage {
                        HStack(spacing: 5) {
                            Image(systemName: "photo")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(
                                    msg.role == .user
                                        ? Color(red: 0x04/255, green: 0x14/255, blue: 0x0E/255).opacity(0.7)
                                        : Color.solMintExact.opacity(0.7)
                                )
                            Text("Fotografie")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(
                                    msg.role == .user
                                        ? Color(red: 0x04/255, green: 0x14/255, blue: 0x0E/255).opacity(0.7)
                                        : Color.solMintExact.opacity(0.7)
                                )
                        }
                    }

                    Text(msg.text)
                        .font(.system(size: 15))
                        .foregroundStyle(Color.white)
                        .lineSpacing(2.5)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(bubbleBackground(for: msg.role))
                .clipShape(bubbleShape(for: msg.role))
                .overlay(bubbleOverlay(for: msg.role))

                HStack(spacing: 8) {
                    Text(timeString(msg.timestamp))
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.28))

                    // Buton TTS doar pe mesajele Solomon, doar dacă toggle-ul e ON
                    if msg.role == .solomon && ttsEnabled && !msg.text.isEmpty {
                        speakerButton(for: msg)
                    }
                }
                .padding(.horizontal, 4)
            }

            if msg.role == .solomon { Spacer(minLength: 60) }
        }
    }

    /// Buton play/stop pentru un mesaj Solomon. Folosește SolomonTTS on-device.
    @ViewBuilder
    private func speakerButton(for msg: ChatMessage) -> some View {
        let isPlaying = playingMessageID == msg.id
        let isLoading = loadingMessageID == msg.id

        Button {
            Haptics.light()
            if isPlaying {
                SolomonAudioPlayer.shared.stop()
                playingMessageID = nil
            } else {
                Task { await speak(msg) }
            }
        } label: {
            Group {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Color.solMintExact)
                } else {
                    Image(systemName: isPlaying ? "stop.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isPlaying ? Color.solMintExact : Color.white.opacity(0.45))
                }
            }
            .frame(width: 16, height: 16)
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
    }

    /// Sintetizează și redă audio pentru un mesaj Solomon.
    @MainActor
    private func speak(_ msg: ChatMessage) async {
        // Oprim orice audio anterior
        SolomonAudioPlayer.shared.stop()
        loadingMessageID = msg.id
        do {
            let url = try await SolomonTTS.shared.speak(msg.text, voice: .male, nfe: 8)
            loadingMessageID = nil
            playingMessageID = msg.id
            SolomonAudioPlayer.shared.play(url: url, messageID: msg.id) {
                Task { @MainActor in
                    if playingMessageID == msg.id { playingMessageID = nil }
                }
            }
        } catch {
            loadingMessageID = nil
            playingMessageID = nil
        }
    }

    @ViewBuilder
    private func bubbleBackground(for role: ChatMessage.ChatRole) -> some View {
        if role == .user {
            LinearGradient(
                colors: [Color.solMintDeep, Color.solMintExact],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        } else {
            Color.white.opacity(0.06)
                .background(.ultraThinMaterial.opacity(0.5))
        }
    }

    private func bubbleShape(for role: ChatMessage.ChatRole) -> some Shape {
        UnevenRoundedRectangle(
            topLeadingRadius: 18,
            bottomLeadingRadius: role == .user ? 18 : 4,
            bottomTrailingRadius: role == .user ? 4 : 18,
            topTrailingRadius: 18
        )
    }

    @ViewBuilder
    private func bubbleOverlay(for role: ChatMessage.ChatRole) -> some View {
        if role == .solomon {
            UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 4,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            )
            .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
        }
    }

    // MARK: - Thinking bubble

    @ViewBuilder
    private var thinkingBubble: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ZStack {
                Circle()
                    .fill(LinearGradient(
                        colors: [Color.solMintDeep, Color.solMintExact],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                Text("S")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color(red: 0x04/255, green: 0x14/255, blue: 0x0E/255))
            }
            .frame(width: 28, height: 28)

            Group {
                if vm.isExecutingTool {
                    HStack(spacing: 8) {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .scaleEffect(0.65)
                            .tint(Color.solMintExact)
                        Text(vm.toolStatusLabel)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.white.opacity(0.75))
                            .lineLimit(1)
                    }
                } else {
                    HStack(spacing: 5) {
                        ForEach(0..<3, id: \.self) { i in
                            ThinkingDot(delay: Double(i) * 0.18)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color.white.opacity(0.06))
            .background(.ultraThinMaterial.opacity(0.5))
            .clipShape(UnevenRoundedRectangle(
                topLeadingRadius: 18,
                bottomLeadingRadius: 4,
                bottomTrailingRadius: 18,
                topTrailingRadius: 18
            ))
            .overlay(
                UnevenRoundedRectangle(
                    topLeadingRadius: 18,
                    bottomLeadingRadius: 4,
                    bottomTrailingRadius: 18,
                    topTrailingRadius: 18
                )
                .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
            )

            Spacer(minLength: 60)
        }
    }

    // MARK: - Empty state

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: SolSpacing.lg) {
            ZStack {
                Circle()
                    .fill(Color.solMintExact.opacity(0.10))
                    .frame(width: 72, height: 72)
                Image(systemName: "message.fill")
                    .font(.system(size: 28, weight: .medium))
                    .foregroundStyle(Color.solMintExact)
            }

            VStack(spacing: SolSpacing.xs) {
                Text("Bună ziua! Sunt Solomon.")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.white)

                Text("Întreabă-mă despre buget sau trimite un bon fictiv. Pentru o cheltuială, scrie „importă 38 RON la magazin”.")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }

            // Sugestii rapide
            VStack(spacing: SolSpacing.sm) {
                ForEach(suggestions, id: \.self) { s in
                    Button {
                        Haptics.light()
                        vm.inputText = s
                        Task { await vm.send() }
                    } label: {
                        HStack {
                            Text(s)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.solMintExact)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.solMintExact.opacity(0.6))
                        }
                        .padding(.horizontal, SolSpacing.base)
                        .padding(.vertical, SolSpacing.sm)
                        .background(Color.solMintExact.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color.solMintExact.opacity(0.18), lineWidth: 0.5)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, SolSpacing.xs)
        }
        .padding(.horizontal, SolSpacing.xl)
    }

    /// Sugestii generate dinamic pe baza analytics-ului din ViewModel.
    private var suggestions: [String] {
        var result: [String] = []

        // Întrebare bazată pe pattern detectat
        if vm.isCloudConfigured {
            result.append("Ce pattern ai detectat în cheltuielile mele?")
        }

        // Întrebare specifică bazată pe categoriile cu creștere mare
        result.append("Pe ce categorie cheltuiesc cel mai mult luna asta?")

        // Întrebare despre obiective dacă există
        result.append("Cum merg obiectivele mele financiare?")

        // Proiecție
        result.append("Cum vor arăta finanțele mele în 3 luni?")

        // Fallback clasic dacă lista e scurtă
        if result.count < 4 {
            result.append("Cât am disponibil azi?")
        }

        return Array(result.prefix(4))
    }

    // MARK: - Input bar

    @ViewBuilder
    private var inputBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 0.5)

            // Preview imagine atașată
            if let img = vm.pendingImage {
                HStack(spacing: 10) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.solMintExact.opacity(0.4), lineWidth: 1)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fotografie atașată")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.solMintExact)
                        Text("Import cu Gemini Hydrogen")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.4))
                    }

                    Spacer()

                    Button {
                        Haptics.light()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            vm.pendingImage = nil
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Color.white.opacity(0.4))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, SolSpacing.base)
                .padding(.vertical, SolSpacing.xs)
                .background(Color.solMintExact.opacity(0.06))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            HStack(spacing: 8) {

                // Buton cameră / galerie
                Button {
                    Haptics.light()
                    showImageSourceSheet = true
                } label: {
                    Image(systemName: vm.pendingImage != nil ? "photo.badge.checkmark" : "camera")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(vm.pendingImage != nil ? Color.solMintExact : Color.white.opacity(0.45))
                        .frame(width: 36, height: 36)
                        .background(
                            Circle().fill(
                                vm.pendingImage != nil
                                    ? Color.solMintExact.opacity(0.15)
                                    : Color.white.opacity(0.07)
                            )
                        )
                }
                .buttonStyle(.plain)
                .disabled(vm.isThinking)
                .confirmationDialog("Adaugă fotografie", isPresented: $showImageSourceSheet, titleVisibility: .visible) {
                    Button("Fă o poză") { showCamera = true }
                    Button("Alege din galerie") { showPhotoPicker = true }
                    Button("Anulează", role: .cancel) {}
                }

                // Buton microfon
                Button {
                    Haptics.light()
                    Task {
                        if voice.isRecording {
                            let text = voice.stopRecording()
                            if !text.isEmpty {
                                vm.inputText = text
                            }
                        } else {
                            await voice.startRecording()
                        }
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(voice.isRecording
                                ? Color.solRoseExact.opacity(0.18)
                                : Color.white.opacity(0.07)
                            )

                        Image(systemName: voice.isRecording ? "stop.circle.fill" : "mic")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(voice.isRecording ? Color.solRoseExact : Color.white.opacity(0.45))
                            .scaleEffect(voice.isRecording && !reduceMotion ? 1.1 : 1.0)
                            .animation(
                                voice.isRecording
                                    ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true)
                                    : .default,
                                value: voice.isRecording
                            )
                    }
                    .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(vm.isThinking)
                .onChange(of: voice.transcription) { _, newText in
                    // Actualizăm input în timp real cât vorbim
                    if voice.isRecording, !newText.isEmpty {
                        vm.inputText = newText
                    }
                }

                // TextField
                TextField("", text: $vm.inputText, prompt:
                    Text(voice.isRecording ? "Ascult…" : "Întreabă-mă ceva…")
                        .foregroundStyle(Color.white.opacity(0.30))
                )
                .font(.system(size: 15))
                .foregroundStyle(Color.white)
                .focused($inputFocused)
                .submitLabel(.send)
                .onSubmit {
                    Haptics.medium()
                    if voice.isRecording { voice.stopRecording() }
                    Task { await vm.send() }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(
                            voice.isRecording
                                ? Color.solRoseExact.opacity(0.4)
                                : Color.white.opacity(0.10),
                            lineWidth: voice.isRecording ? 1.0 : 0.5
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                // Send button
                Button {
                    Haptics.medium()
                    inputFocused = false
                    if voice.isRecording { voice.stopRecording() }
                    Task { await vm.send() }
                } label: {
                    ZStack {
                        let canSend = (!vm.inputText.trimmingCharacters(in: .whitespaces).isEmpty
                                       || vm.pendingImage != nil) && !vm.isThinking
                        Circle()
                            .fill(canSend
                                ? AnyShapeStyle(LinearGradient(
                                    colors: [Color.solMintLight, Color.solMintExact],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                  ))
                                : AnyShapeStyle(Color.white.opacity(0.08))
                            )
                        Image(systemName: vm.isThinking ? "ellipsis" : "arrow.up")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(
                                (!vm.inputText.trimmingCharacters(in: .whitespaces).isEmpty || vm.pendingImage != nil)
                                && !vm.isThinking
                                    ? Color(red: 0x04/255, green: 0x14/255, blue: 0x0E/255)
                                    : Color.white.opacity(0.3)
                            )
                    }
                    .frame(width: 44, height: 44)
                    .scaleEffect(vm.isThinking && !reduceMotion ? 0.94 : 1.0)
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: vm.isThinking)
                    .shadow(
                        color: (vm.inputText.isEmpty && vm.pendingImage == nil) ? .clear : Color.solMintExact.opacity(0.35),
                        radius: 8
                    )
                }
                .buttonStyle(.plain)
                .disabled(
                    (vm.inputText.trimmingCharacters(in: .whitespaces).isEmpty && vm.pendingImage == nil)
                    || vm.isThinking
                )
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: vm.inputText.isEmpty)
            }
            .padding(.horizontal, SolSpacing.sm)
            .padding(.vertical, SolSpacing.sm)
            .padding(.bottom, SolSpacing.xs)
            .background(.ultraThinMaterial.opacity(0.85))
        }
        // Photo picker sheet
        .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { _, item in
            Task {
                guard let item else { return }
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        vm.pendingImage = img
                    }
                }
                selectedPhotoItem = nil
            }
        }
        // Camera sheet
        .fullScreenCover(isPresented: $showCamera) {
            CameraPickerView { img in
                if let img {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        vm.pendingImage = img
                    }
                }
                showCamera = false
            }
            .ignoresSafeArea()
        }
    }

    // MARK: - Helpers

    private func timeString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }
}

// MARK: - ThinkingDot

private struct ThinkingDot: View {
    let delay: Double
    @State private var scale: CGFloat = 0.5
    @State private var opacity: Double = 0.3

    var body: some View {
        Circle()
            .fill(Color.solMintExact)
            .frame(width: 7, height: 7)
            .scaleEffect(scale)
            .opacity(opacity)
            .onAppear {
                withAnimation(
                    .easeInOut(duration: 0.55)
                    .repeatForever(autoreverses: true)
                    .delay(delay)
                ) {
                    scale = 1.0
                    opacity = 1.0
                }
            }
    }
}

// MARK: - CameraPickerView

/// Wrapper UIViewControllerRepresentable peste UIImagePickerController (cameră).
struct CameraPickerView: UIViewControllerRepresentable {
    let onCapture: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera)
            ? .camera
            : .photoLibrary   // fallback pe simulator
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onCapture: onCapture) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCapture: (UIImage?) -> Void
        init(onCapture: @escaping (UIImage?) -> Void) { self.onCapture = onCapture }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let img = info[.originalImage] as? UIImage
            onCapture(img)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCapture(nil)
        }
    }
}

// MARK: - Preview

#Preview {
    ChatView()
        .preferredColorScheme(.dark)
}
