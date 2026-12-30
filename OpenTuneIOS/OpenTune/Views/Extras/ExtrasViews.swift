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
                                if message.isUser { Spacer() }
                                Text(message.text)
                                    .padding(10)
                                    .background(message.isUser
                                                ? Color.accentColor.opacity(0.85)
                                                : Color.secondary.opacity(0.15))
                                    .foregroundStyle(message.isUser ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                                if !message.isUser { Spacer() }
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
            }
            HStack(spacing: 10) {
                Button { assistant.toggleListening() } label: {
                    Image(systemName: assistant.isListening ? "mic.fill" : "mic")
                        .font(.title3)
                        .foregroundStyle(assistant.isListening ? .red : Color.accentColor)
                }
                TextField("Play kuch bhi…", text: $input)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { send() }
                Button { send() } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.title2)
                }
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
                    Text("Guests on the same Wi-Fi join with:")
                    Text("opentune://together?host=<your-ip>&port=\(Prefs.int(PrefKey.togetherDefaultPort, 3939))&code=\(session.roomCode)")
                        .font(.caption.monospaced()).textSelection(.enabled)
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
        .navigationTitle("Music Together")
    }
}

struct OnboardingView: View {
    @AppStorage(PrefKey.onboardingCompleted) private var completed = false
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
                    VStack(spacing: 18) {
                        Image(systemName: item.icon)
                            .font(.system(size: 90)).foregroundStyle(Color.accentColor)
                        Text(item.title).font(.title.bold())
                        Text(item.text).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).padding(.horizontal, 32)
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
            .padding(.bottom, 32)
        }
    }
}
