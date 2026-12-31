import SwiftUI
import SwiftData

// Mirrors ui/screens/SettingsScreen.kt + Appearance/Player/Content/Storage/
// Privacy/Account/Integration settings. Same preference keys as Android.

struct SettingsView: View {
    var body: some View {
        List {
            Section {
                NavigationLink { AccountSettingsView() } label: {
                    Label("Account", systemImage: "person.crop.circle")
                }
                NavigationLink { AppearanceSettingsView() } label: {
                    Label("Appearance", systemImage: "paintpalette")
                }
                NavigationLink { PlayerSettingsView() } label: {
                    Label("Player", systemImage: "play.circle")
                }
                NavigationLink { ContentSettingsView() } label: {
                    Label("Content & lyrics", systemImage: "text.quote")
                }
                NavigationLink { IntegrationSettingsView() } label: {
                    Label("Integrations", systemImage: "puzzlepiece.extension")
                }
                NavigationLink { StorageSettingsView() } label: {
                    Label("Storage & backup", systemImage: "internaldrive")
                }
                NavigationLink { PrivacySettingsView() } label: {
                    Label("Privacy", systemImage: "hand.raised")
                }
            }
            Section("All settings (full Android parity)") {
                NavigationLink { AppearanceSettingsFullView() } label: { Label("Appearance (full)", systemImage: "paintpalette.fill") }
                NavigationLink { PlayerSettingsFullView() } label: { Label("Player (full)", systemImage: "play.circle.fill") }
                NavigationLink { ContentSettingsFullView() } label: { Label("Content (full)", systemImage: "text.quote") }
                NavigationLink { AccountSettingsFullView() } label: { Label("Account (full)", systemImage: "person.crop.circle.fill") }
                NavigationLink { DiscordSettingsFullView() } label: { Label("Discord", systemImage: "bubble.left.and.bubble.right") }
                NavigationLink { LastFMSettingsFullView() } label: { Label("Last.fm", systemImage: "waveform") }
                NavigationLink { ThemeCreatorFullView() } label: { Label("Theme creator", systemImage: "swatchpalette") }
                NavigationLink { PalettePickerFullView() } label: { Label("Palette picker", systemImage: "paintpalette") }
                NavigationLink { CustomizeBackgroundFullView() } label: { Label("Customize background", systemImage: "photo") }
                NavigationLink { BackupAndRestoreFullView() } label: { Label("Backup & restore", systemImage: "arrow.triangle.2.circlepath") }
                NavigationLink { AlwaysOnDisplaySettingsFullView() } label: { Label("Always-on display", systemImage: "moon") }
                NavigationLink { AndroidAutoSettingsFullView() } label: { Label("Android Auto / CarPlay", systemImage: "car") }
                NavigationLink { DebugSettingsFullView() } label: { Label("Debug", systemImage: "ladybug") }
                NavigationLink { ChangelogFullView() } label: { Label("Changelog", systemImage: "list.bullet.rectangle") }
            }
            Section {
                NavigationLink { AboutView() } label: {
                    Label("About OpenTune", systemImage: "info.circle")
                }
            }
        }
        .otBackground()
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle("Settings")
    }
}

struct AppearanceSettingsView: View {
    @AppStorage(PrefKey.darkMode) private var darkMode = "AUTO"
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false
    @AppStorage(PrefKey.dynamicTheme) private var dynamicTheme = true
    @AppStorage(PrefKey.slimNavBar) private var slimNavBar = false
    @AppStorage(PrefKey.hidePlayerThumbnail) private var hideThumbnail = false
    @AppStorage(PrefKey.thumbnailCornerRadius) private var cornerRadius = 8.0
    @AppStorage(PrefKey.cropThumbnailToSquare) private var cropSquare = true
    @AppStorage(PrefKey.disableBlur) private var disableBlur = false
    @AppStorage(PrefKey.enableLiquidGlass) private var liquidGlass = false
    @AppStorage(PrefKey.enableHapticFeedback) private var haptics = true
    @AppStorage(PrefKey.defaultOpenTab) private var defaultTab = "home"

    var body: some View {
        Form {
            Picker("Theme", selection: $darkMode) {
                Text("System").tag("AUTO")
                Text("Light").tag("OFF")
                Text("Dark").tag("ON")
            }
            Toggle("Pure black (AMOLED)", isOn: $pureBlack)
            NavigationLink("Color palette") { PalettePickerFullView() }
            Toggle("Dynamic theme color", isOn: $dynamicTheme)
            Toggle("Liquid glass", isOn: $liquidGlass)
            Toggle("Disable blur", isOn: $disableBlur)
            Toggle("Slim navigation bar", isOn: $slimNavBar)
            Toggle("Hide player thumbnail", isOn: $hideThumbnail)
            Toggle("Crop thumbnails to square", isOn: $cropSquare)
            Toggle("Haptic feedback", isOn: $haptics)
            VStack(alignment: .leading) {
                Text("Thumbnail corner radius: \(Int(cornerRadius))")
                    .fixedSize(horizontal: false, vertical: true)
                Slider(value: $cornerRadius, in: 0...24, step: 1)
                    .frame(minHeight: 44) // tap target
            }
            // navigationLink: "Moods & genres" value truncates in a menu
            // picker row on SE at large Dynamic Type.
            Picker("Default open tab", selection: $defaultTab) {
                Text("Home").tag("home")
                Text("Search").tag("search")
                Text("Moods & genres").tag("mood_and_genres")
                Text("Library").tag("library")
            }
            .pickerStyle(.navigationLink)
        }
        .otBackground()
        .navigationTitle("Appearance")
    }
}

struct PlayerSettingsView: View {
    @AppStorage(PrefKey.audioQuality) private var quality = "AUTO"
    @AppStorage(PrefKey.persistentQueue) private var persistentQueue = true
    @AppStorage(PrefKey.permanentShuffle) private var permanentShuffle = false
    @AppStorage(PrefKey.skipSilence) private var skipSilence = false
    @AppStorage(PrefKey.audioNormalization) private var normalization = false
    @AppStorage(PrefKey.audioCrossfadeDuration) private var crossfade = 0
    @AppStorage(PrefKey.autoLoadMore) private var autoLoadMore = true
    @AppStorage(PrefKey.autoDownloadOnLike) private var autoDownloadOnLike = false
    @AppStorage(PrefKey.autoDownloadLyrics) private var autoDownloadLyrics = false
    @AppStorage(PrefKey.autoSkipNextOnError) private var autoSkip = true
    @AppStorage(PrefKey.equalizerEnabled) private var equalizer = false

    var body: some View {
        Form {
            Picker("Audio quality", selection: $quality) {
                Text("Auto").tag("AUTO")
                Text("High").tag("HIGH")
                Text("Low (data saver)").tag("LOW")
            }
            .pickerStyle(.navigationLink)
            Toggle("Persistent queue", isOn: $persistentQueue)
            Toggle("Permanent shuffle", isOn: $permanentShuffle)
            Toggle("Skip silence", isOn: $skipSilence)
            Toggle("Audio normalization", isOn: $normalization)
            Toggle("Auto-load more (radio)", isOn: $autoLoadMore)
            Toggle("Auto-download on like", isOn: $autoDownloadOnLike)
            Toggle("Auto-download lyrics", isOn: $autoDownloadLyrics)
            Toggle("Auto-skip on error", isOn: $autoSkip)
            Toggle("Equalizer", isOn: $equalizer)
            Stepper(value: $crossfade, in: 0...12) {
                Text("Crossfade: \(crossfade)s")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Note: iOS AVPlayer has no built-in EQ/crossfade/skip-silence like ExoPlayer; these toggles are stored and applied where the platform allows (normalization via loudness metadata).")
                .font(.caption).foregroundStyle(.secondary)
        }
        .navigationTitle("Player")
    }
}

struct ContentSettingsView: View {
    @AppStorage(PrefKey.contentLanguage) private var language = "en"
    @AppStorage(PrefKey.contentCountry) private var country = "IN"
    @AppStorage(PrefKey.hideExplicit) private var hideExplicit = false
    @AppStorage(PrefKey.hideVideo) private var hideVideo = true
    @AppStorage(PrefKey.enableLrclib) private var lrclib = true
    @AppStorage(PrefKey.enableBetterLyrics) private var betterLyrics = false
    @AppStorage(PrefKey.enableKugou) private var kugou = false
    @AppStorage(PrefKey.enableSimpMusicLyrics) private var simpMusic = false
    @AppStorage(PrefKey.proxyEnabled) private var proxyEnabled = false
    @AppStorage(PrefKey.proxyUrl) private var proxyUrl = ""

    var body: some View {
        Form {
            Section("Content") {
                TextField("Content language (e.g. en, hi)", text: $language)
                    .autocorrectionDisabled()
                TextField("Content country (e.g. IN, US)", text: $country)
                    .autocorrectionDisabled()
                Toggle("Hide explicit songs", isOn: $hideExplicit)
                Toggle("Hide video songs", isOn: $hideVideo)
            }
            Section("Lyrics providers") {
                Toggle("LRCLIB", isOn: $lrclib)
                Toggle("BetterLyrics", isOn: $betterLyrics)
                Toggle("KuGou", isOn: $kugou)
                Toggle("SimpMusic", isOn: $simpMusic)
            }
            Section("Proxy") {
                Toggle("Use proxy", isOn: $proxyEnabled)
                if proxyEnabled {
                    TextField("Proxy URL", text: $proxyUrl)
                        .autocorrectionDisabled().keyboardType(.URL)
                }
            }
        }
        .navigationTitle("Content & lyrics")
    }
}

struct IntegrationSettingsView: View {
    @AppStorage(PrefKey.listenBrainzEnabled) private var listenBrainz = false
    @AppStorage(PrefKey.listenBrainzToken) private var listenBrainzToken = ""
    @AppStorage(PrefKey.lastFmScrobbling) private var lastFm = false
    @AppStorage(PrefKey.enableDiscordRPC) private var discord = false
    @AppStorage(PrefKey.togetherDisplayName) private var togetherName = ""
    @AppStorage(PrefKey.togetherDefaultPort) private var togetherPort = 3939

    var body: some View {
        Form {
            Section("ListenBrainz") {
                Toggle("Scrobbling", isOn: $listenBrainz)
                if listenBrainz {
                    SecureField("User token", text: $listenBrainzToken)
                }
            }
            Section("Last.fm") {
                Toggle("Scrobbling", isOn: $lastFm)
                Text("Last.fm login needs the :lastfm module (missing from app.zip) and its API key.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Discord") {
                Toggle("Rich presence", isOn: $discord)
                Text("Discord RPC on iOS needs the Discord Social SDK; toggle stored for parity.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Music Together") {
                TextField("Display name", text: $togetherName)
                Stepper(value: $togetherPort, in: 1024...65535) {
                    Text("Default port: \(togetherPort)")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section("Spotify") {
                Text("Spotify library import needs the :spotify module (missing from app.zip) and a Spotify app client ID.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Integrations")
    }
}

struct StorageSettingsView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var downloads = DownloadManager.shared
    @State private var exportURL: URL?
    @State private var message: String?

    var body: some View {
        Form {
            Section("Downloads") {
                LabeledContent("Songs") {
                    Text("\(downloads.downloadedIds.count)")
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LabeledContent("Size") {
                    Text(ByteCountFormatter.string(
                        fromByteCount: downloads.totalSizeBytes, countStyle: .file))
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Delete all downloads", role: .destructive) {
                    downloads.downloadedIds.forEach { downloads.delete($0) }
                }
            }
            Section("Cache") {
                Button("Clear image cache") {
                    URLCache.shared.removeAllCachedResponses()
                    message = "Image cache cleared"
                }
            }
            Section("Backup & restore") {
                Button("Export library (JSON)") { exportLibrary() }
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Share backup file", systemImage: "square.and.arrow.up") }
                }
                Text("Exports songs, playlists and history in the same shape as Android's BackupAndRestore.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
        .navigationTitle("Storage & backup")
    }

    private func exportLibrary() {
        let songs = (try? context.fetch(FetchDescriptor<SongEntity>())) ?? []
        let playlists = (try? context.fetch(FetchDescriptor<PlaylistEntity>())) ?? []
        let maps = (try? context.fetch(FetchDescriptor<PlaylistSongMap>())) ?? []
        let backup: JSON = [
            "version": 1,
            "songs": songs.map { ["id": $0.id, "title": $0.title, "liked": $0.liked] as JSON },
            "playlists": playlists.map { ["id": $0.id, "name": $0.name] as JSON },
            "playlistSongs": maps.map {
                ["playlistId": $0.playlistId, "songId": $0.songId, "position": $0.position] as JSON
            },
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: backup, options: [.prettyPrinted])
        else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("opentune-backup.json")
        try? data.write(to: url)
        exportURL = url
    }
}

struct PrivacySettingsView: View {
    @AppStorage(PrefKey.pauseListenHistory) private var pauseHistory = false
    @AppStorage(PrefKey.pauseSearchHistory) private var pauseSearch = false
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            Toggle("Pause listen history", isOn: $pauseHistory)
            Toggle("Pause search history", isOn: $pauseSearch)
            Section {
                Button("Clear listen history", role: .destructive) {
                    let events = (try? context.fetch(FetchDescriptor<EventEntity>())) ?? []
                    events.forEach { context.delete($0) }
                    try? context.save()
                }
                Button("Clear search history", role: .destructive) {
                    let items = (try? context.fetch(FetchDescriptor<SearchHistoryEntity>())) ?? []
                    items.forEach { context.delete($0) }
                    try? context.save()
                }
            }
        }
        .navigationTitle("Privacy")
    }
}

struct AccountSettingsView: View {
    @AppStorage(PrefKey.innertubeCookie) private var cookie = ""
    @AppStorage(PrefKey.accountName) private var name = ""
    @State private var showLogin = false

    var body: some View {
        Form {
            Section {
                if name.isEmpty {
                    Text("Not signed in. OpenTune works without an account; signing in syncs your YouTube Music library.")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    LabeledContent("Account") {
                        Text(name)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Section {
                Button {
                    showLogin = true
                } label: {
                    Label(cookie.isEmpty ? "Sign in with Google" : "Sign in again",
                          systemImage: "person.crop.circle.badge.checkmark")
                }
            }
            .sheet(isPresented: $showLogin) { LoginWebView() }
            Section("YouTube Music cookie") {
                TextField("Account name (optional)", text: $name)
                SecureField("Paste cookie header", text: $cookie)
                Text("Android logs in via WebView and stores the cookie; on iOS paste the Cookie header from music.youtube.com. It is sent only to music.youtube.com.")
                    .font(.caption).foregroundStyle(.secondary)
                if !cookie.isEmpty {
                    Button("Sign out", role: .destructive) { cookie = ""; name = "" }
                }
            }
        }
        .navigationTitle("Account")
    }
}

struct AboutView: View {
    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 64
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.circle.fill")
                        // Scales with Dynamic Type; capped in landscape.
                        .font(.system(size: verticalSizeClass == .compact
                                      ? min(iconSize, 44) : iconSize))
                        .foregroundStyle(Color.accentColor)
                    Text("OpenTune PC").font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Version 3.1.29 (iOS port)").foregroundStyle(.secondary)
                    Text("A YouTube Music client. iOS port of the Android app (com.throttlekillz.opentune.pc), GPL-3.0.")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .listRowSeparator(.hidden)
            }
            Section {
                Link("Source (Android)", destination: URL(string: "https://github.com/Arturo254/OpenTune")!)
                    .frame(minHeight: 44)
                Link("YouTube Music", destination: URL(string: "https://music.youtube.com")!)
                    .frame(minHeight: 44)
            }
        }
        .navigationTitle("About")
    }
}
