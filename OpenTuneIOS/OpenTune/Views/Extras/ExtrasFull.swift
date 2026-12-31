import SwiftUI
import AVKit
import AVFoundation

// Remaining-screens port (Android -> iOS), dark edge-to-edge OTTheme look:
// ui/screens/OnboardingPresentation.kt        -> OnboardingFullView (all 8 pages + setup)
// DebugActivity.kt + settings/DebugSettings   -> DebugFullView (nerd stats / crash info)
// ui/screens/settings/PoTokenScreen.kt        -> PoTokenFullView (manual paste; see caption)
// ui/screens/settings/ChangelogScreen.kt      -> OTChangelogView (ChangelogFullView exists)
// ui/screens/settings/AboutScreen.kt          -> OTAboutView (AboutFullView exists)
// ui/screens/settings/UpdateScreen.kt         -> UpdateFullView (OTUpdater from IntegrationsFull)
// ui/screens/MusicVideoScreen.kt              -> MusicVideoView (audio stream; see caption)
// ui/screens/FloatingVoiceOverlay.kt          -> FloatingVoiceOverlayView (AiAssistant mic)
// ui/screens/AccountScreen.kt/LoginScreen.kt  -> already AccountView/LoginWebView; linked here
// ui/screens/AiAssistantScreen.kt             -> already AiAssistantView + OTAiService; overlay below
// canvas/providers/* (full-src/canvas)        -> CanvasProviders (Apple/Tidal/custom resolvers)

// MARK: - Shared bits

private struct OTExtraCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(OTTheme.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(OTTheme.outline.opacity(0.4), lineWidth: 0.5))
    }
}

private struct OTExtraRow: View {
    var label: String
    var value: String
    var body: some View {
        // Side-by-side when it fits; stacked (label over value) when a long
        // value / large Dynamic Type would squeeze either side on 375pt.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 12) {
                Text(label).font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(value).font(.poppins(13, weight: .medium))
                    .foregroundStyle(.white).multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                Text(value).font(.poppins(13, weight: .medium))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private func otBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

private func otDirectorySize(_ url: URL) -> Int64 {
    guard let enumerator = FileManager.default.enumerator(
        at: url, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
    var total: Int64 = 0
    for case let file as URL in enumerator {
        total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
    return total
}

// MARK: - Onboarding (OnboardingPresentation.kt — 8 pages + setup)

struct OnboardingFullView: View {
    @AppStorage(PrefKey.onboardingCompleted) private var completed = false
    @AppStorage(PrefKey.darkMode) private var darkMode = "AUTO"
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var page = 0

    // Compact height = landscape phone: shrink hero + chrome so the page
    // (incl. last-page setup controls) fits / scrolls instead of clipping.
    private var isCompactHeight: Bool { verticalSizeClass == .compact }
    private var heroSize: CGFloat { isCompactHeight ? 104 : 148 }

    // Same order/titles/bodies as strings.xml onboarding_page_*.
    private let pages: [(icon: String, title: String, body: String)] = [
        ("safari", "Discover",
         "Explore charts, moods and new releases tuned to your taste."),
        ("text.quote", "Lyrics",
         "Follow time-synced lyrics, translations, and share them as beautiful cards."),
        ("photo.artframe", "Canvas",
         "Turn every song into artwork with animated covers and visuals."),
        ("waveform", "Crossfade",
         "Blend tracks seamlessly with custom crossfade curves and gapless playback."),
        ("waveform.badge.magnifyingglass", "Recognition",
         "Identify the music playing around you with a single tap."),
        ("arrow.down.circle", "Offline",
         "Download songs and playlists to keep the music with you everywhere."),
        ("chart.bar", "Your stats",
         "See your top songs, artists and listening habits over time."),
        ("paintpalette", "Make it yours",
         "Pick a look that fits you — you can change this anytime in settings."),
    ]

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            // Mesh-gradient blobs like the Android presentation backdrop.
            Circle().fill(OTTheme.accent.opacity(0.28))
                .frame(width: 340, height: 340).blur(radius: 90)
                .offset(x: -120, y: -260)
                .accessibilityHidden(true)
            Circle().fill(Color.purple.opacity(0.22))
                .frame(width: 300, height: 300).blur(radius: 90)
                .offset(x: 140, y: 280)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("OpenTune").font(.poppins(22, weight: .bold)).foregroundStyle(.white)
                        Text("Your music, beautifully yours.")
                            .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    if page < pages.count - 1 {
                        Button("Skip") { completed = true }
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .frame(minWidth: 44, minHeight: 44) // tap target
                            .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 24).padding(.top, isCompactHeight ? 4 : 16)

                TabView(selection: $page) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                        // Scrollable page: landscape / small height / large
                        // Dynamic Type (esp. last page + setup controls)
                        // scrolls instead of clipping. Centred when it fits.
                        GeometryReader { geo in
                        ScrollView {
                        VStack(spacing: isCompactHeight ? 12 : 20) {
                            ZStack {
                                Circle().fill(OTTheme.surfaceContainerHigh)
                                    .frame(width: heroSize, height: heroSize)
                                Circle().stroke(OTTheme.accent.opacity(0.5), lineWidth: 1)
                                    .frame(width: heroSize, height: heroSize)
                                Image(systemName: item.icon)
                                    .font(.system(size: isCompactHeight ? 40 : 58))
                                    .foregroundStyle(OTTheme.accent)
                            }
                            Text(item.title).font(.poppins(30, weight: .bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 24)
                            Text(item.body).font(.poppins(15))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 560) // readable in landscape
                                .padding(.horizontal, 36)
                            if index == pages.count - 1 { setupControls }
                        }
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                        }
                        }
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                HStack(spacing: 7) {
                    ForEach(0..<pages.count, id: \.self) { i in
                        Capsule()
                            .fill(i == page ? OTTheme.accent : Color.white.opacity(0.25))
                            .frame(width: i == page ? 22 : 7, height: 7)
                            .animation(.spring(response: 0.35), value: page)
                    }
                }
                .padding(.bottom, isCompactHeight ? 10 : 20)
                .accessibilityHidden(true)

                Button {
                    if page == pages.count - 1 { completed = true }
                    else { withAnimation { page += 1 } }
                } label: {
                    Text(page == pages.count - 1 ? "Start listening" : "Continue")
                        .font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(minHeight: 54)
                        .background(OTTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .padding(.horizontal, 24).padding(.bottom, isCompactHeight ? 12 : 28)
            }
        }
    }

    private var setupControls: some View {
        VStack(spacing: 12) {
            Picker("Appearance", selection: $darkMode) {
                Text("System").tag("AUTO")
                Text("Light").tag("OFF")
                Text("Dark").tag("ON")
            }
            .pickerStyle(.segmented)
            Toggle("Pure black (AMOLED)", isOn: $pureBlack)
                .font(.poppins(14)).foregroundStyle(.white).tint(OTTheme.accent)
            HStack(spacing: 10) {
                Text("Accent color").font(.poppins(14)).foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Circle().fill(OTTheme.accent).frame(width: 26, height: 26)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                Text("#ED5564").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .padding(16)
        .frame(maxWidth: 560) // readable measure in landscape
        .background(OTTheme.surfaceContainer.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 24)
    }
}

// MARK: - Debug (DebugActivity.kt crash screen + DebugSettings nerd stats)

struct DebugFullView: View {
    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var downloads = DownloadManager.shared
    @AppStorage("dev_show_nerd_stats") private var nerdStats = false
    @AppStorage("show_codec_on_player") private var showCodec = false
    @State private var streamInfo = "—"
    @State private var refreshing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                OTExtraCard {
                    Text("Playback").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    OTExtraRow(label: "Now playing",
                               value: player.currentSong.map { "\($0.title) — \($0.artistNames)" } ?? "Nothing")
                    OTExtraRow(label: "Video ID", value: player.currentSong?.id ?? "—")
                    OTExtraRow(label: "State", value: player.isPlaying ? "Playing" : "Paused")
                    OTExtraRow(label: "Position",
                               value: "\(Int(player.currentTime))s / \(Int(player.duration))s")
                    OTExtraRow(label: "Queue",
                               value: "\(player.queue.count) songs, index \(player.currentIndex)")
                    OTExtraRow(label: "Shuffle / Repeat",
                               value: "\(player.shuffleEnabled ? "on" : "off") / \(player.repeatMode)")
                    OTExtraRow(label: "Stream format", value: streamInfo)
                    if let error = player.errorMessage {
                        OTExtraRow(label: "Last error", value: error)
                    }
                    Button {
                        Task { await refreshStreamInfo() }
                    } label: {
                        Label(refreshing ? "Checking…" : "Resolve stream format",
                              systemImage: "waveform")
                            .font(.poppins(14, weight: .medium))
                    }
                    .disabled(player.currentSong == nil || refreshing)
                }

                OTExtraCard {
                    Text("Storage").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    OTExtraRow(label: "Downloads",
                               value: "\(downloads.downloadedIds.count) songs, \(otBytes(downloads.totalSizeBytes))")
                    OTExtraRow(label: "Downloading", value: "\(downloads.downloading.count)")
                    OTExtraRow(label: "Image cache (URLCache)",
                               value: otBytes(Int64(URLCache.shared.currentDiskUsage)))
                    OTExtraRow(label: "Documents",
                               value: otBytes(otDirectorySize(
                                   FileManager.default.urls(for: .documentDirectory,
                                                            in: .userDomainMask)[0])))
                    OTExtraRow(label: "Caches",
                               value: otBytes(otDirectorySize(
                                   FileManager.default.urls(for: .cachesDirectory,
                                                            in: .userDomainMask)[0])))
                }

                OTExtraCard {
                    Text("Account / network").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    OTExtraRow(label: "Signed in",
                               value: Prefs.string(PrefKey.innertubeCookie).isEmpty ? "No" : "Yes (cookie stored)")
                    OTExtraRow(label: "Account", value: Prefs.string(PrefKey.accountName, "—"))
                    OTExtraRow(label: "visitorData",
                               value: Prefs.string(PrefKey.visitorData).isEmpty ? "—" : "present")
                    OTExtraRow(label: "dataSyncId",
                               value: Prefs.string("dataSyncId").isEmpty ? "—" : "present")
                    OTExtraRow(label: "Content",
                               value: "\(Prefs.string(PrefKey.contentLanguage, "en")) / \(Prefs.string(PrefKey.contentCountry, "IN"))")
                    OTExtraRow(label: "Audio quality", value: Prefs.string(PrefKey.audioQuality, "AUTO"))
                }

                OTExtraCard {
                    Text("Device").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    OTExtraRow(label: "App",
                               value: "OpenTune PC \(OTUpdater.currentVersion)")
                    OTExtraRow(label: "iOS", value: UIDevice.current.systemVersion)
                    OTExtraRow(label: "Device", value: UIDevice.current.model)
                    Toggle("Show nerd stats", isOn: $nerdStats)
                        .font(.poppins(14)).foregroundStyle(.white).tint(OTTheme.accent)
                    Toggle("Show codec on player", isOn: $showCodec)
                        .font(.poppins(14)).foregroundStyle(.white).tint(OTTheme.accent)
                }

                OTExtraCard {
                    Text("Logs").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    Text("Android keeps an in-app log buffer (GlobalLog) shown in DebugActivity after a crash. iOS has no equivalent crash-activity; use Xcode Console / Console.app filtered by \"OpenTune\", or Settings → Privacy → Analytics Data for crash reports.")
                        .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
            .padding(16)
            .frame(maxWidth: 700) // readable measure in landscape
            .frame(maxWidth: .infinity)
        }
        .otBackground()
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("Debug")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func refreshStreamInfo() async {
        guard let song = player.currentSong else { return }
        refreshing = true
        if let stream = try? await InnerTube.shared.playerStream(videoId: song.id) {
            streamInfo = "itag \(stream.itag), \(stream.mimeType), \(stream.bitrate / 1000) kbps"
        } else {
            streamInfo = "resolve failed (JossRed fallback in player)"
        }
        refreshing = false
    }
}

// MARK: - PoToken (settings/PoTokenScreen.kt)

struct PoTokenFullView: View {
    @AppStorage("poToken") private var poToken = ""
    @AppStorage("poTokenGvs") private var poTokenGvs = ""
    @AppStorage("poTokenPlayer") private var poTokenPlayer = ""
    @AppStorage("poTokenSourceUrl") private var sourceUrl = ""
    @AppStorage("webClientPoTokenEnabled") private var webClientEnabled = false
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                Text("Android generates PO tokens inside a hidden WebView running YouTube's BotGuard JS (PoTokenExtractionActivity). iOS cannot run that extraction reliably — WKWebView blocks the required attestation flow — so tokens here are paste-only, stored under the same preference keys (poToken / poTokenGvs / poTokenPlayer). Playback normally works without them via the ANDROID_VR / iOS stream clients + JossRed fallback.")
                    .font(.poppins(13)).foregroundStyle(.secondary)
            }
            Section("Web client PO token") {
                Toggle("Enable web client PO token", isOn: $webClientEnabled)
                TextField("Source URL", text: $sourceUrl)
                    .autocorrectionDisabled().keyboardType(.URL)
            }
            Section("Generated tokens (paste manually)") {
                SecureField("PO token", text: $poToken)
                SecureField("GVS PO token", text: $poTokenGvs)
                SecureField("Player PO token", text: $poTokenPlayer)
            }
            Section {
                Button("Save tokens") { saved = true }
                if saved {
                    Label("Tokens saved", systemImage: "checkmark.circle")
                        .foregroundStyle(.green).font(.poppins(13))
                }
                Button("Clear tokens", role: .destructive) {
                    poToken = ""; poTokenGvs = ""; poTokenPlayer = ""; saved = false
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(OTTheme.background)
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("PO Token")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Changelog (settings/ChangelogScreen.kt -> OTChangelogView)

struct OTChangelogView: View {
    @State private var releases: [OTReleaseInfo] = []
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if loading {
                    ProgressView().padding(.top, 60)
                } else if let error, releases.isEmpty {
                    EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load changelog",
                                     message: error)
                    Button("Retry") { Task { await load() } }
                } else {
                    ForEach(releases) { release in
                        OTExtraCard {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(release.name).font(.poppins(16, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .layoutPriority(1)
                                if release.isPrerelease {
                                    Text("PRE").font(.poppins(10, weight: .bold))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(OTTheme.accent.opacity(0.25))
                                        .foregroundStyle(OTTheme.accent)
                                        .clipShape(Capsule())
                                }
                                Spacer(minLength: 8)
                                if let date = release.publishedAt {
                                    Text(date, style: .date).font(.poppins(12))
                                        .foregroundStyle(OTTheme.onSurfaceVariant)
                                        .lineLimit(1).fixedSize()
                                }
                            }
                            if release.notes.isEmpty {
                                Text("No release notes.").font(.poppins(13))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                            } else if let attributed = try? AttributedString(
                                markdown: release.notes,
                                options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
                                Text(attributed).font(.poppins(13)).foregroundStyle(.white)
                            } else {
                                Text(release.notes).font(.poppins(13)).foregroundStyle(.white)
                            }
                            if let url = release.htmlURL {
                                Link("Open on GitHub", destination: url)
                                    .font(.poppins(13, weight: .medium))
                                    .frame(minHeight: 44) // tap target
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 700) // readable measure in landscape
            .frame(maxWidth: .infinity)
        }
        .otBackground()
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("Changelog")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        loading = true
        do { releases = try await OTUpdater.fetchReleases(); error = nil }
        catch { self.error = error.localizedDescription }
        loading = false
    }
}

// MARK: - About (settings/AboutScreen.kt -> OTAboutView)

struct OTAboutView: View {
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 76

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 10) {
                    Image(systemName: "music.note.circle.fill")
                        .font(.system(size: verticalSizeClass == .compact
                                      ? min(iconSize, 52) : iconSize))
                        .foregroundStyle(OTTheme.accent)
                    Text("OpenTune PC").font(.poppins(26, weight: .bold)).foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Version \(OTUpdater.currentVersion) (iOS port)")
                        .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Text("Your music, beautifully yours.")
                        .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12)

                OTExtraCard {
                    Text("About").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    Text("A YouTube Music client with synced lyrics, canvas artwork, downloads, Music Together and an AI assistant. iOS port of the Android app (com.throttlekillz.opentune.pc), same features and look, edge to edge.")
                        .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                }

                OTExtraCard {
                    Text("Links").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    Link("Source code (GitHub)", destination: URL(string: OTUpdater.repoURL)!)
                        .frame(minHeight: 44) // tap target
                    Link("Upstream OpenTune", destination: URL(string: "https://github.com/Arturo254/OpenTune")!)
                        .frame(minHeight: 44) // tap target
                    Link("YouTube Music", destination: URL(string: "https://music.youtube.com")!)
                        .frame(minHeight: 44) // tap target
                }

                OTExtraCard {
                    Text("Contributors").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    Text("Arturo254 and the OpenTune contributors; ArchiveTune / Chartreux Westia (canvas); InnerTune lineage. Full list in the Android repo history.")
                        .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                }

                OTExtraCard {
                    Text("Licenses").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    Text("GPL-3.0. This app is free software: you can redistribute and modify it under the GNU General Public License v3. It comes with absolutely no warranty. Bundled Poppins font is under the SIL Open Font License 1.1. Not affiliated with YouTube or Google.")
                        .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Link("GPL-3.0 license", destination: URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!)
                        .frame(minHeight: 44) // tap target
                }

                NavigationLink { OTChangelogView() } label: {
                    HStack {
                        Label("Changelog", systemImage: "list.bullet.rectangle")
                            .font(.poppins(15, weight: .medium)).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    .padding(16).background(OTTheme.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            .padding(16)
            .frame(maxWidth: 700) // readable measure in landscape
            .frame(maxWidth: .infinity)
        }
        .otBackground()
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Update (settings/UpdateScreen.kt, OTUpdater logic)

struct UpdateFullView: View {
    @AppStorage("enableUpdateNotification") private var notifications = true
    @AppStorage("updateChannel") private var channel = "stable"
    @State private var info: OTUpdateInfo?
    @State private var error: String?
    @State private var checking = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                OTExtraCard {
                    Text("Updates").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
                    OTExtraRow(label: "Current version", value: OTUpdater.currentVersion)
                    if let info {
                        OTExtraRow(label: "Latest version", value: info.latestVersion)
                        OTExtraRow(label: "Status",
                                   value: info.isUpdateAvailable ? "Update available" : "Up to date")
                    }
                    if let error {
                        Text(error).font(.poppins(13)).foregroundStyle(.red)
                    }
                    Button {
                        Task { await check() }
                    } label: {
                        Label(checking ? "Checking…" : "Check for updates",
                              systemImage: "arrow.triangle.2.circlepath")
                            .font(.poppins(15, weight: .semibold)).foregroundStyle(.white)
                            .frame(maxWidth: .infinity).frame(minHeight: 48)
                            .background(OTTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(checking)
                    if let info, info.isUpdateAvailable, let url = info.release?.htmlURL {
                        Link("Open release page", destination: url)
                            .font(.poppins(14, weight: .medium))
                            .frame(minHeight: 44) // tap target
                    }
                    Text("Android downloads and installs the APK in-app. iOS cannot install IPAs from inside an app — update via AltStore/Sideloadly, TestFlight, or the App Store, then come back here to verify the version.")
                        .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                }

                OTExtraCard {
                    Text("Notification settings").font(.poppins(16, weight: .semibold))
                        .foregroundStyle(.white)
                    Toggle("Enable update notifications", isOn: $notifications)
                        .font(.poppins(14)).foregroundStyle(.white).tint(OTTheme.accent)
                    Picker("Update channel", selection: $channel) {
                        Text("Stable").tag("stable")
                        Text("Nightly").tag("nightly")
                    }
                    .pickerStyle(.segmented)
                    if channel == "nightly" {
                        Text("Nightly builds come from the R2 update.json feed on Android; on iOS they still need a signed IPA build.")
                            .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }

                NavigationLink { OTChangelogView() } label: {
                    HStack {
                        Label("What's new", systemImage: "sparkles")
                            .font(.poppins(15, weight: .medium)).foregroundStyle(.white)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    .padding(16).background(OTTheme.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            .padding(16)
            .frame(maxWidth: 700) // readable measure in landscape
            .frame(maxWidth: .infinity)
        }
        .otBackground()
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("Updates")
        .navigationBarTitleDisplayMode(.inline)
        .task { await check() }
    }

    private func check() async {
        checking = true; error = nil
        switch await OTUpdater.checkForUpdate() {
        case .success(let result): info = result
        case .failure(let failure): error = failure.localizedDescription
        }
        checking = false
    }
}

// MARK: - Music video (MusicVideoScreen.kt)

/// Android searches "<title> <artist> official music video" and plays the
/// video in ExoPlayer. iOS stream resolution (InnerTube.playerStream) only
/// returns audio/mp4 formats — AVPlayer cannot play YouTube's opus/webm or
/// signature-ciphered video formats — so this plays the audio stream over
/// the artwork with a caption, and links out to the real video.
struct MusicVideoView: View {
    @ObservedObject private var player = PlayerEngine.shared
    @State private var query = ""
    @State private var results: [SongItem] = []
    @State private var selected: SongItem?
    @State private var avPlayer: AVPlayer?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    TextField("Search another music video…", text: $query)
                        .font(.poppins(15)).foregroundStyle(.white)
                        .autocorrectionDisabled()
                        .frame(minHeight: 44) // tap target
                        .onSubmit { Task { await search() } }
                    if loading { ProgressView() }
                }
                .padding(14)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 14))

                if let selected {
                    VStack(spacing: 10) {
                        GeometryReader { geo in
                            let side = min(geo.size.width, 340)
                            ZStack {
                                ArtworkView(url: selected.thumbnailURL, size: side,
                                            cornerRadius: 16)
                                if let avPlayer {
                                    VideoPlayer(player: avPlayer)
                                        .frame(width: side, height: side * 9 / 16)
                                        .clipShape(RoundedRectangle(cornerRadius: 16))
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 340)
                        Text(selected.title).font(.poppins(17, weight: .semibold))
                            .foregroundStyle(.white).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(selected.artistNames).font(.poppins(14))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Audio-only stream on iOS: YouTube video formats are signature-ciphered / VP9-webm, which AVPlayer cannot play. The official video opens in YouTube below.")
                            .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) { videoActions(selected, fullWidth: false) }
                            VStack(spacing: 10) { videoActions(selected, fullWidth: true) }
                        }
                    }
                    .padding(16)
                    .background(OTTheme.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }

                if let error {
                    EmptyPlaceholder(icon: "wifi.slash", title: "No matching video found",
                                     message: error)
                }

                ForEach(results) { song in
                    Button {
                        selected = song
                        Task { await playAudio(song) }
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(url: song.thumbnailURL, size: 64,
                                        cornerRadius: OTTheme.thumbnailCornerRadius)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(song.title).font(.poppins(14, weight: .medium))
                                    .foregroundStyle(.white).lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(song.artistNames).font(.poppins(12))
                                    .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if !song.durationText.isEmpty {
                                Text(song.durationText).font(.poppins(12))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                    .lineLimit(1).fixedSize()
                            }
                        }
                        .padding(10)
                        .background(OTTheme.surfaceContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .frame(maxWidth: 700) // readable measure in landscape
            .frame(maxWidth: .infinity)
        }
        .otBackground()
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("Official Music Video")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if query.isEmpty {
                if let song = player.currentSong {
                    query = "\(song.title) \(song.artistNames) official music video"
                } else {
                    query = "trending official music videos"
                }
            }
            await search()
        }
        .onDisappear { avPlayer?.pause() }
    }

    @ViewBuilder
    private func videoActions(_ selected: SongItem, fullWidth: Bool) -> some View {
        Button {
            Task { await playAudio(selected) }
        } label: {
            Label("Play audio", systemImage: "play.fill")
                .font(.poppins(14, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 44) // tap target
                .background(OTTheme.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        Link(destination: URL(string: "https://www.youtube.com/watch?v=\(selected.id)")!) {
            Label("Watch on YouTube", systemImage: "play.rectangle")
                .font(.poppins(14, weight: .medium))
                .padding(.horizontal, 18)
                .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 44)
                .background(OTTheme.surfaceContainerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        loading = true; error = nil
        do {
            let sections = try await InnerTube.shared.search(query: q, filter: .all)
            results = sections.flatMap(\.items).compactMap {
                if case .song(let song) = $0 { return song }
                return nil
            }
            if selected == nil { selected = results.first }
            if results.isEmpty { error = "Try another search." }
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func playAudio(_ song: SongItem) async {
        selected = song
        do {
            let stream = try await InnerTube.shared.playerStream(videoId: song.id)
            let item = AVPlayerItem(url: stream.url)
            if let avPlayer {
                avPlayer.replaceCurrentItem(with: item)
                avPlayer.play()
            } else {
                let newPlayer = AVPlayer(playerItem: item)
                avPlayer = newPlayer
                newPlayer.play()
            }
        } catch {
            // Fall back to the main engine (JossRed chain lives there).
            await player.playRadio(from: song)
        }
    }
}

// MARK: - Floating voice overlay (FloatingVoiceOverlay.kt + AiAssistantScreen)

/// Android shows a floating mic bubble over other apps (SYSTEM_ALERT_WINDOW)
/// with always-on wake word. iOS forbids both: this is the in-app equivalent
/// — a floating mic button + listening card, tap-to-talk via AiAssistant
/// (Speech framework), commands executed by OTAiService/MiniIntentClassifier.
struct FloatingVoiceOverlayView: View {
    @StateObject private var assistant = AiAssistant()
    @State private var expanded = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear
            VStack(alignment: .trailing, spacing: 12) {
                if expanded || assistant.isListening {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles").foregroundStyle(OTTheme.accent)
                            Text("OpenTune AI").font(.poppins(15, weight: .semibold))
                                .foregroundStyle(.white)
                            Spacer()
                            Button { expanded = false } label: {
                                Image(systemName: "xmark")
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                    .frame(width: 44, height: 44) // tap target
                                    .contentShape(Rectangle())
                            }
                            .accessibilityLabel("Close")
                        }
                        if assistant.isListening {
                            Text(assistant.partialTranscript.isEmpty
                                 ? "Listening… bolo, \"play Arijit Singh\""
                                 : assistant.partialTranscript)
                                .font(.poppins(14)).foregroundStyle(.white)
                        } else if let last = assistant.messages.last {
                            Text(last.text).font(.poppins(14)).foregroundStyle(.white)
                                .lineLimit(4)
                        }
                        Text("Wake word always-on iOS me allowed nahi hai — mic dabao aur bolo.")
                            .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    .padding(16)
                    // Capped, not fixed: shrinks on SE instead of
                    // running to the leading edge.
                    .frame(maxWidth: 340, alignment: .leading)
                    .background(.ultraThinMaterial)
                    .background(OTTheme.surfaceContainer.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20)
                        .stroke(OTTheme.outline.opacity(0.5), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.45), radius: 18, y: 6)
                }

                Button {
                    expanded = true
                    assistant.toggleListening()
                } label: {
                    ZStack {
                        Circle().fill(assistant.isListening ? Color.red : OTTheme.accent)
                            .frame(width: 62, height: 62)
                        if assistant.isListening {
                            Circle().stroke(Color.red.opacity(0.5), lineWidth: 8)
                                .frame(width: 76, height: 76)
                        }
                        Image(systemName: assistant.isListening ? "mic.fill" : "mic")
                            .font(.system(size: 24)).foregroundStyle(.white)
                    }
                }
                .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
                .accessibilityLabel("Voice assistant")
            }
            .padding(.horizontal, 18)
            // 168 = root inset with mini player (64) + toolbar (72) +
            // spacing; 110 overlapped the mini player when a song played.
            .padding(.bottom, 176)
        }
    }
}

// MARK: - Canvas providers (full-src/canvas providers/*)

struct OTCanvasResult: Equatable {
    var staticURL: URL?
    var animatedURL: URL?          // mp4 / m3u8 where the provider allows
    var provider: String
}

/// Resolvers mirroring :canvas providers. Animated URLs are returned only
/// where the public API actually exposes them; otherwise nil + static art.
/// No embedded tokens are copied from the Android source — Tidal/Apple
/// animated artwork needs a user-supplied token (stored in UserDefaults).
enum CanvasProviders {

    /// Try providers in Android's order: custom catalog, Apple, Tidal.
    static func resolve(title: String, artist: String, album: String? = nil) async -> OTCanvasResult? {
        if let custom = await customCanvas(title: title, artist: artist) {
            return custom
        }
        if let apple = await appleMusicCanvas(title: title, artist: artist, album: album) {
            return apple
        }
        return await tidalCanvas(title: title, artist: artist, album: album)
    }

    // CustomCanvasProvider: opentune-canvas-api catalog (action=list).
    static func customCanvas(title: String, artist: String) async -> OTCanvasResult? {
        var comps = URLComponents(
            string: "https://opentune-canvas-api.cervantesarturo777.workers.dev")!
        comps.queryItems = [.init(name: "action", value: "list")]
        guard let url = comps.url,
              let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        let wrapper = (json["data"] as? [String: Any]) ?? json
        let canvases = (wrapper["canvases"] as? [Any]) ?? []
        let wantedTitle = title.lowercased()
        let wantedArtist = artist.lowercased()
        for entry in canvases {
            guard let item = entry as? [String: Any] else { continue }
            let name = (item["name"] as? String ?? item["title"] as? String ?? "").lowercased()
            let itemArtist = (item["artist"] as? String ?? "").lowercased()
            guard name.contains(wantedTitle) || wantedTitle.contains(name),
                  itemArtist.isEmpty || itemArtist.contains(wantedArtist)
                    || wantedArtist.contains(itemArtist) else { continue }
            let animated = (item["animated"] as? String)
                ?? (item["videoUrl"] as? String)
                ?? (item["animatedVertical"] as? String)
            let staticArt = item["static"] as? String
            if animated != nil || staticArt != nil {
                return OTCanvasResult(staticURL: staticArt.flatMap(URL.init(string:)),
                                      animatedURL: animated.flatMap(URL.init(string:)),
                                      provider: "custom")
            }
        }
        return nil
    }

    // AppleMusicCanvasProvider / AppleMusicArtworkProvider: iTunes Search
    // gives static art publicly; editorial motion (amp-api.music.apple.com)
    // needs an Apple Music developer/user token, so animated stays nil
    // unless the user stored one under "appleMusicToken".
    static func appleMusicCanvas(title: String, artist: String,
                                 album: String? = nil) async -> OTCanvasResult? {
        if let art = await CanvasArtwork.artworkURL(title: title, artist: artist) {
            return OTCanvasResult(staticURL: art, animatedURL: nil, provider: "apple")
        }
        return nil
    }

    // TidalCanvasProvider: api.tidal.com/v1/search + resources.tidal.com
    // video URL. Android embeds a public embed token; we do not copy
    // embedded credentials — set UserDefaults "tidalToken" to enable.
    static func tidalCanvas(title: String, artist: String,
                            album: String? = nil) async -> OTCanvasResult? {
        let token = Prefs.string("tidalToken")
        guard !token.isEmpty else { return nil }
        var comps = URLComponents(string: "https://api.tidal.com/v1/search")!
        comps.queryItems = [
            .init(name: "query", value: "\(artist) \(title)"),
            .init(name: "limit", value: "10"),
            .init(name: "types", value: "TRACKS"),
            .init(name: "countryCode", value: Prefs.string(PrefKey.contentCountry, "IN")),
        ]
        var req = URLRequest(url: comps.url!)
        req.setValue(token, forHTTPHeaderField: "X-Tidal-Token")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tracks = json["tracks"] as? [String: Any],
              let items = tracks["items"] as? [Any]
        else { return nil }
        for entry in items {
            guard let track = entry as? [String: Any],
                  let albumDict = track["album"] as? [String: Any] else { continue }
            if let videoCover = albumDict["videoCover"] as? String,
               let animated = tidalVideoURL(id: videoCover) {
                return OTCanvasResult(staticURL: nil, animatedURL: animated, provider: "tidal")
            }
            if let cover = albumDict["cover"] as? String {
                let path = cover.replacingOccurrences(of: "-", with: "/")
                return OTCanvasResult(
                    staticURL: URL(string: "https://resources.tidal.com/images/\(path)/1280x1280.jpg"),
                    animatedURL: nil, provider: "tidal")
            }
        }
        return nil
    }

    /// TidalCanvasProvider.formatVideoUrl: uuid parts -> resources.tidal.com mp4.
    static func tidalVideoURL(id: String) -> URL? {
        let parts = id.split(separator: "-").map(String.init)
        guard parts.count == 5 else { return nil }
        return URL(string: "https://resources.tidal.com/videos/\(parts[0])/\(parts[1])/\(parts[2])/\(parts[3])/\(parts[4])/1280x1280.mp4")
    }
}
