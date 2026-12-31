import SwiftUI

// Mirrors ui/screens/AiAssistantScreen.kt + MusicTogetherScreen.kt +
// OnboardingPresentation.kt.

struct AiAssistantView: View {
    @StateObject private var assistant = AiAssistant()
    @State private var input = ""

    var body: some View {
        VStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(assistant.messages.enumerated()), id: \.offset) { index, message in
                            HStack {
                                // minLength keeps bubbles off the opposite
                                // edge in landscape instead of full-width.
                                if message.isUser { Spacer(minLength: 48) }
                                Text(message.text)
                                    .padding(10)
                                    .background(message.isUser
                                                ? Color.accentColor.opacity(0.85)
                                                : Color.secondary.opacity(0.15))
                                    .foregroundStyle(message.isUser ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                                    .fixedSize(horizontal: false, vertical: true)
                                if !message.isUser { Spacer(minLength: 48) }
                            }
                            .id(index)
                        }
                    }
                    .padding()
                }
                .onChange(of: assistant.messages.count) { _, count in
                    withAnimation { proxy.scrollTo(count - 1, anchor: .bottom) }
                }
            }
            if assistant.isListening {
                Text(assistant.partialTranscript.isEmpty ? "Listening…" : assistant.partialTranscript)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal)
            }
            HStack(spacing: 10) {
                Button { assistant.toggleListening() } label: {
                    Image(systemName: assistant.isListening ? "mic.fill" : "mic")
                        .font(.title3)
                        .foregroundStyle(assistant.isListening ? .red : Color.accentColor)
                        .frame(width: 44, height: 44) // tap target
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(assistant.isListening ? "Stop listening" : "Voice input")
                TextField("Play kuch bhi…", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .frame(minHeight: 44)
                    .onSubmit { send() }
                Button { send() } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.title2)
                        .frame(width: 44, height: 44) // tap target
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Send")
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
        }
        .navigationTitle("OpenTune AI")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func send() {
        let text = input
        input = ""
        Task { await assistant.handle(text) }
    }
}

struct MusicTogetherView: View {
    @StateObject private var session = TogetherSession()
    @State private var joinLink = ""
    @AppStorage(PrefKey.togetherDisplayName) private var displayName = ""

    var body: some View {
        Form {
            Section {
                Text(session.statusText).foregroundStyle(.secondary)
                TextField("Your display name", text: $displayName)
            }
            if session.isHosting {
                Section("Invite") {
                    Text("Room code: \(session.roomCode)").font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Guests on the same Wi-Fi join with:")
                    Text("opentune://together?host=<your-ip>&port=\(Prefs.int(PrefKey.togetherDefaultPort, 3939))&code=\(session.roomCode)")
                        .font(.caption.monospaced()).textSelection(.enabled)
                        // No spaces to break on: force wrap, don't overflow.
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Sync current song to guests") { session.broadcastState() }
                }
            }
            if !session.peers.isEmpty {
                Section("Connected") {
                    ForEach(session.peers, id: \.self) { Label($0, systemImage: "person") }
                }
            }
            Section {
                if session.isHosting || session.isConnected {
                    Button("Stop session", role: .destructive) { session.stop() }
                } else {
                    Button { session.host() } label: {
                        Label("Host a session", systemImage: "antenna.radiowaves.left.and.right")
                    }
                    TextField("Paste invite link", text: $joinLink)
                        .autocorrectionDisabled()
                    Button("Join session") {
                        if let link = TogetherLink.parse(joinLink) { session.join(link: link) }
                    }
                    .disabled(TogetherLink.parse(joinLink) == nil)
                }
            }
        }
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("Music Together")
    }
}

struct OnboardingView: View {
    @AppStorage(PrefKey.onboardingCompleted) private var completed = false
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 90
    @State private var page = 0

    private let pages: [(icon: String, title: String, text: String)] = [
        ("music.note.circle.fill", "Welcome to OpenTune",
         "YouTube Music, bina ads ke — songs, albums, playlists, radio, sab kuch."),
        ("text.quote", "Synced lyrics",
         "LRCLIB se time-synced lyrics, Devanagari ke liye Hinglish mode bhi."),
        ("arrow.down.circle.fill", "Offline downloads",
         "Gaane download karo aur bina internet suno."),
        ("sparkles", "OpenTune AI",
         "\"Play Arijit Singh\" bolo ya likho — AI assistant sab sambhal lega."),
    ]

    var body: some View {
        VStack {
            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                    // Scrollable so landscape / small height / large
                    // Dynamic Type never clips title or body.
                    GeometryReader { geo in
                    ScrollView {
                        VStack(spacing: 18) {
                            Image(systemName: item.icon)
                                .font(.system(size: verticalSizeClass == .compact
                                              ? min(iconSize, 52) : iconSize))
                                .foregroundStyle(Color.accentColor)
                            Text(item.title).font(.title.bold())
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(item.text).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 560) // readable in landscape
                                .padding(.horizontal, 32)
                        }
                        .padding(.vertical, 24)
                        // Centre when it fits, scroll when it doesn't.
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                    }
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page)
            Button(page == pages.count - 1 ? "Get started" : "Next") {
                if page == pages.count - 1 { completed = true }
                else { withAnimation { page += 1 } }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large) // >= 44pt tap target
            .padding(.bottom, verticalSizeClass == .compact ? 12 : 32)
        }
    }
}
