import SwiftUI

struct SettingsView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var player = AudioPlayerManager.shared

    @State private var searchText = ""
    @State private var playlistUrl = ""
    @State private var statusBanner = ""
    @State private var showCarMode = false
    @State private var showStats = false
    @State private var showCharts = false
    @State private var showDownloads = false
    @State private var showAi = false
    @State private var showVoice = false
    @State private var showRecognize = false
    @State private var showTogether = false
    @State private var showEq = false

    private let countries = ["IN", "US", "GB", "CA", "AU", "JP", "KR", "DE", "FR", "BR"]
    private let languages = ["en", "hi", "es", "ja", "ko", "de", "fr", "pt"]
    private let seedPresets = [
        ("Coral", "#ED5564"),
        ("Blue", "#3B82F6"),
        ("Purple", "#A855F7"),
        ("Emerald", "#10B981"),
        ("Orange", "#F97316"),
        ("Pink", "#EC4899")
    ]

    private func matches(_ title: String) -> Bool {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        || title.localizedCaseInsensitiveContains(searchText)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !statusBanner.isEmpty {
                    Section {
                        Text(statusBanner)
                            .font(.caption)
                            .foregroundColor(palette.primaryAccent)
                    }
                }

                if matches("Account Sync YouTube Playlist Import Login Sign In") {
                    Section("Account & Sync") {
                        TextField("Display Name", text: $settings.accountName)
                        TextField("YouTube @handle", text: $settings.accountHandle)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField("YouTube Music Cookie (optional)", text: $settings.ytCookie)

                        HStack {
                            Button("Sign In & Verify") {
                                Task {
                                    let res = await OpenTuneAPI.shared.signInAccount(
                                        handle: settings.accountHandle,
                                        cookie: settings.ytCookie
                                    )
                                    if res.ok {
                                        if !res.name.isEmpty { settings.accountName = res.name }
                                        if !res.handle.isEmpty { settings.accountHandle = res.handle }
                                        statusBanner = "Signed in as \(res.name.isEmpty ? res.handle : res.name)"
                                    } else {
                                        statusBanner = res.error ?? "Login failed"
                                    }
                                }
                            }
                            Spacer()
                            if !settings.ytCookie.isEmpty {
                                Button("Sync Library") {
                                    Task {
                                        let synced = await OpenTuneAPI.shared.syncYouTubePlaylists(cookie: settings.ytCookie)
                                        for pl in synced {
                                            player.createPlaylist(name: pl.name, songs: pl.songs)
                                        }
                                        statusBanner = synced.isEmpty ? "No playlists found" : "Synced \(synced.count) playlists"
                                    }
                                }
                            }
                        }

                        if !settings.accountName.isEmpty || !settings.ytCookie.isEmpty {
                            Button("Sign Out", role: .destructive) {
                                settings.accountName = ""
                                settings.accountHandle = ""
                                settings.ytCookie = ""
                                statusBanner = "Signed out"
                            }
                        }

                        HStack {
                            TextField("YouTube Playlist URL", text: $playlistUrl)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            Button("Import") {
                                Task {
                                    guard !playlistUrl.isEmpty else { return }
                                    if let imported = await OpenTuneAPI.shared.importYouTubePlaylist(urlOrId: playlistUrl) {
                                        player.createPlaylist(name: imported.name, songs: imported.songs)
                                        statusBanner = "Imported \"\(imported.name)\" (\(imported.songs.count) songs)"
                                        playlistUrl = ""
                                    } else {
                                        statusBanner = "Could not import playlist URL."
                                    }
                                }
                            }
                        }
                    }
                }

                if matches("Appearance Theme Style Dynamic Monet Color Blur Corner Radius Chips") {
                    Section("Appearance") {
                        Picker("Theme Mode", selection: Binding(
                            get: { settings.themeMode },
                            set: { settings.themeMode = $0 }
                        )) {
                            ForEach(AppThemeMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }

                        Picker("UI Design Style", selection: Binding(
                            get: { settings.designStyle },
                            set: { settings.designStyle = $0 }
                        )) {
                            ForEach(UiDesignStyle.allCases) { style in
                                Text(style.rawValue).tag(style)
                            }
                        }

                        Toggle("Dynamic Theme (Album Art)", isOn: $settings.dynamicTheme)

                        Picker("Seed Accent Color", selection: $settings.customSeedHex) {
                            ForEach(seedPresets, id: \.1) { item in
                                Text(item.0).tag(item.1)
                            }
                        }

                        VStack(alignment: .leading) {
                            Text("Corner Radius: \(Int(settings.cornerRadius)) pt")
                                .font(.subheadline)
                            Slider(value: $settings.cornerRadius, in: 4...28, step: 2)
                        }

                        Toggle("Disable Glass Blur", isOn: $settings.disableBlur)
                        Toggle("Cover Art Animations", isOn: $settings.coverAnim)
                        Toggle("Show Home Mood Chips", isOn: $settings.showHomeChips)
                    }
                }

                if matches("Player Audio Quality Speed Equalizer Skip Silence Queue Seek Codec Slider") {
                    Section("Player & Audio") {
                        Picker("Audio Quality", selection: Binding(
                            get: { settings.audioQuality },
                            set: { settings.audioQuality = $0 }
                        )) {
                            ForEach(AudioQualityOption.allCases) { q in
                                Text(q.label).tag(q)
                            }
                        }

                        VStack(alignment: .leading) {
                            Text(String(format: "Playback Speed: %.2fx", settings.playbackSpeed))
                                .font(.subheadline)
                            Slider(value: $settings.playbackSpeed, in: 0.5...2.0, step: 0.05) { _ in
                                player.applyPlaybackSpeed(settings.playbackSpeed)
                            }
                        }

                        Picker("Equalizer Preset", selection: Binding(
                            get: { settings.eqPreset },
                            set: { settings.eqPreset = $0 }
                        )) {
                            ForEach(EqualizerPreset.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }

                        Picker("Player Style", selection: Binding(
                            get: { settings.playerLayout },
                            set: { settings.playerLayout = $0 }
                        )) {
                            ForEach(PlayerLayoutStyle.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }

                        Picker("Seekbar Style", selection: Binding(
                            get: { settings.sliderStyle },
                            set: { settings.sliderStyle = $0 }
                        )) {
                            ForEach(SliderStyleOption.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }

                        Stepper("Double-Tap Seek: \(Int(settings.seekSeconds))s", value: $settings.seekSeconds, in: 5...30, step: 5)
                        Toggle("Skip Silence", isOn: $settings.skipSilence)
                        Toggle("Persistent Queue", isOn: $settings.persistentQueue)
                        Toggle("Show Codec Badge", isOn: $settings.showCodecBadge)
                    }
                }

                if matches("Lyrics Provider Font Size Hinglish Offset") {
                    Section("Lyrics") {
                        Picker("Lyrics Provider", selection: Binding(
                            get: { settings.lyricsProvider },
                            set: { settings.lyricsProvider = $0 }
                        )) {
                            ForEach(LyricsProviderOption.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }

                        Picker("Lyrics Font", selection: Binding(
                            get: { settings.lyricsFont },
                            set: { settings.lyricsFont = $0 }
                        )) {
                            ForEach(LyricsFontStyle.allCases) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }

                        VStack(alignment: .leading) {
                            Text("Lyrics Size: \(Int(settings.lyricsFontSize)) pt")
                                .font(.subheadline)
                            Slider(value: $settings.lyricsFontSize, in: 14...32, step: 1)
                        }

                        Stepper("Lyrics Offset: \(Int(settings.lyricsOffsetMs)) ms", value: $settings.lyricsOffsetMs, in: -5000...5000, step: 250)
                        Toggle("Hinglish Converter", isOn: $settings.hinglishLyrics)
                    }
                }

                if matches("Content Country Language Explicit Video History Privacy") {
                    Section("Content & Privacy") {
                        Picker("Content Country", selection: $settings.contentCountry) {
                            ForEach(countries, id: \.self) { c in Text(c).tag(c) }
                        }
                        Picker("Content Language", selection: $settings.contentLang) {
                            ForEach(languages, id: \.self) { l in Text(l.uppercased()).tag(l) }
                        }
                        Toggle("Hide Explicit Songs", isOn: $settings.hideExplicit)
                        Toggle("Hide Video Results", isOn: $settings.hideVideoResults)
                        Toggle("Pause Listen History", isOn: $settings.pauseHistory)
                    }
                }

                if matches("Car Mode Stats Charts Downloads AI Assistant Voice Music Recognition Together Equalizer Tools") {
                    Section("Screens & Tools") {
                        Button("Car Mode") { showCarMode = true }
                        Button("Stats & Listening Insights") { showStats = true }
                        Button("Charts & New Releases") { showCharts = true }
                        Button("Download Queue (\(player.downloadedSongs.count))") { showDownloads = true }
                        Button("OpenTune AI Assistant") { showAi = true }
                        Button("Voice Assistant (Mic)") { showVoice = true }
                        Button("Music Recognition") { showRecognize = true }
                        Button("Music Together") { showTogether = true }
                        Button("5-Band Equalizer") { showEq = true }
                    }
                }

                if matches("Storage Cache Downloads Backup Export") {
                    Section("Storage & Backup") {
                        ShareLink(item: settings.exportBackupJSON()) {
                            Label("Export Settings Backup JSON", systemImage: "square.and.arrow.up")
                        }
                        Button("Clear Network & Image Cache") {
                            player.clearCache()
                            statusBanner = "Cache cleared."
                        }
                        Button("Delete All Offline Downloads", role: .destructive) {
                            player.deleteAllDownloads()
                            statusBanner = "All offline downloads removed."
                        }
                    }
                }

                if matches("About Version Bundle") {
                    Section("About") {
                        HStack {
                            Text("App")
                            Spacer()
                            Text("OpenTune iOS")
                                .foregroundColor(.secondary)
                        }
                        HStack {
                            Text("Version")
                            Spacer()
                            Text("3.1.29 (139)")
                                .foregroundColor(.secondary)
                        }
                        HStack {
                            Text("Bundle ID")
                            Spacer()
                            Text("com.throttlekillz.opentune.ios")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search settings...")
            .scrollContentBackground(.hidden)
            .background(palette.background.ignoresSafeArea())
            .tint(palette.primaryAccent)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showCarMode) { CarModeView(palette: palette) }
            .sheet(isPresented: $showStats) { StatsView(palette: palette) }
            .sheet(isPresented: $showCharts) { ChartsView(palette: palette) }
            .sheet(isPresented: $showDownloads) { DownloadQueueView(palette: palette) }
            .sheet(isPresented: $showAi) { AiAssistantView(palette: palette) }
            .sheet(isPresented: $showVoice) { VoiceOverlayView(palette: palette) }
            .sheet(isPresented: $showRecognize) { MusicRecognitionView(palette: palette) }
            .sheet(isPresented: $showTogether) { TogetherView(palette: palette) }
            .sheet(isPresented: $showEq) { EqualizerView(palette: palette) }
        }
    }
}
