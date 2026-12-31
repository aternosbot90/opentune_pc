import SwiftUI

// Line-by-line settings parity port.
// Kotlin: ui/screens/settings/{AppearanceSettings,PlayerSettings,ContentSettings,
//   AccountSettings,IntegrationScreen,StorageSettings,PrivacySettings,
//   AlwaysOnDisplaySettings,AndroidAutoSettings,DiscordSettings,LastFMSettings,
//   DebugSettings,ThemeCreatorScreen,PalettePickerScreen,CustomizeBackground,
//   BackupAndRestore,ChangelogScreen,AboutScreen,UpdateScreen}.kt
//   + constants/PreferenceKeys.kt + constants/AndroidAutoConstants.kt
// Swift: one *FullView per Android screen; every toggle/picker/slider/text row
//   with the SAME preference key string and SAME option values as Android.
// iOS-impossible rows are shown disabled with an explanation, never dropped:
//   Android Auto (CarPlay entitlement), Always-On Display, screenshot blocking,
//   in-app updater install, wakelock/task-clear, audio offload, widget settings,
//   PO-token WebView generation, external downloader by package name.
// Missing PrefKey constants live in SettingsFullKey below (Preferences.swift untouched).

enum SettingsFullKey {
    // Keys not present in PrefKey (Preferences.swift), same strings as Android.
    static let randomThemeOnStartup = "randomThemeOnStartup"
    static let useSystemFont = "useSystemFont"
    static let swipeToSong = "SwipeToSong"
    static let useNewLibraryDesign = "useNewLibraryDesign"
    static let useNewMiniPlayerDesign = "useNewMiniPlayerDesign"
    static let openTuneCanvas = "OpenTuneCanvas"
    static let canvasSource = "canvasSource"
    static let seekExtraSeconds = "seekExtraSeconds"
    static let playerFullscreen = "player_fullscreen"
    static let proxyType = "proxyType"
    static let streamBypassProxy = "streamBypassProxy"
    static let audioCrossfadeGapless = "audio_crossfade_gapless"
    static let audioAutomix = "audio_automix_enabled"
    static let disableScreenshot = "disableScreenshot"
    static let updateChannel = "updateChannel"
    static let enableUpdateNotification = "enableUpdateNotification"
}

// MARK: - Shared rows

struct SettingsPickerRow: View {
    var title: String
    @Binding var selection: String
    var options: [(String, String)]
    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(options, id: \.0) { option in
                Text(option.1).tag(option.0)
            }
        }
        // Responsive: menu-style rows truncate long title/value pairs on
        // iPhone SE at large Dynamic Type; navigationLink wraps/pushes.
        .pickerStyle(.navigationLink)
    }
}

struct SettingsSliderRow: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var unit: String = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text("\(value, specifier: value == value.rounded() ? "%.0f" : "%.2f")\(unit)")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            Slider(value: $value, in: range, step: step)
                .frame(minHeight: 44) // tap target
        }
    }
}

struct SettingsTextRow: View {
    var title: String
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            TextField(title, text: $text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .frame(minHeight: 44) // tap target
        }
    }
}

struct SettingsDisabledRow: View {
    var title: String
    var caption: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(caption).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(true)
    }
}


// MARK: - AppearanceSettingsFullView

struct AppearanceSettingsFullView: View {
    @AppStorage("dynamicTheme") private var dynamicTheme: Bool = true
    @AppStorage("randomThemeOnStartup") private var randomTheme: Bool = false
    @AppStorage("darkMode") private var darkMode: String = "AUTO"
    @AppStorage("pureBlack") private var pureBlack: Bool = false
    @AppStorage("customThemeColor") private var customThemeColor: String = ""
    @AppStorage("uiDesignStyle") private var uiDesignStyle: String = "DEFAULT"
    @AppStorage("enableLiquidGlass") private var liquidGlass: Bool = false
    @AppStorage("liquid_glass_nav_bar") private var liquidGlassNav: Bool = false
    @AppStorage("disableBlur") private var disableBlur: Bool = true
    @AppStorage("blurRadius") private var blurRadius: Double = 20.0
    @AppStorage("useSystemFont") private var useSystemFont: Bool = false
    @AppStorage("playerDesignStyle") private var playerDesign: String = "V1"
    @AppStorage("playerBackgroundStyle") private var playerBg: String = "DEFAULT"
    @AppStorage("player_buttons_style") private var playerButtons: String = "DEFAULT"
    @AppStorage("sliderStyle") private var sliderStyle: String = "STANDARD"
    @AppStorage("hidePlayerThumbnail") private var hideThumbnail: Bool = false
    @AppStorage("player_fullscreen") private var playerFullscreen: Bool = false
    @AppStorage("OpenTuneCanvas") private var canvas: Bool = false
    @AppStorage("canvasSource") private var canvasSource: String = "AUTO"
    @AppStorage("swipeThumbnail") private var swipeThumbnail: Bool = true
    @AppStorage("swipeSensitivity") private var swipeSensitivity: Double = 0.5
    @AppStorage("useLyricsV2") private var useLyricsV2: Bool = false
    @AppStorage("lyricsAnimationStyle") private var lyricsAnim: String = "APPLE"
    @AppStorage("lyricsFont") private var lyricsFont: String = "DEFAULT"
    @AppStorage("lyricsTextPosition") private var lyricsPosition: String = "LEFT"
    @AppStorage("lyricsTextSize") private var lyricsTextSize: Double = 26.0
    @AppStorage("lyricsLineSpacing") private var lyricsLineSpacing: Double = 1.3
    @AppStorage("lyricsClick") private var lyricsClick: Bool = true
    @AppStorage("lyricsScrollKey") private var lyricsScroll: Bool = true
    @AppStorage("lyricsLineBlur") private var lyricsLineBlur: Bool = false
    @AppStorage("defaultOpenTab") private var defaultTab: String = "HOME"
    @AppStorage("chipSortType") private var chipSort: String = "LIBRARY"
    @AppStorage("gridItemSize") private var gridSize: String = "BIG"
    @AppStorage("slimNavBar") private var slimNav: Bool = false
    @AppStorage("useNewLibraryDesign") private var newLibrary: Bool = false
    @AppStorage("useNewMiniPlayerDesign") private var newMiniPlayer: Bool = false
    @AppStorage("SwipeToSong") private var swipeToSong: Bool = false
    @AppStorage("show_liked_playlist") private var showLiked: Bool = true
    @AppStorage("show_downloaded_playlist") private var showDownloaded: Bool = true
    @AppStorage("show_top_playlist") private var showTop: Bool = true
    @AppStorage("show_cached_playlist") private var showCached: Bool = true
    @AppStorage("show_local_playlist") private var showLocal: Bool = true
    @AppStorage("showTagsInLibrary") private var showTags: Bool = true
    @AppStorage("showHomeCategoryChips") private var showHomeChips: Bool = true
    @AppStorage("thumbnailCornerRadius") private var cornerRadius: Double = 8.0
    @AppStorage("cropThumbnailToSquare") private var cropSquare: Bool = true
    @AppStorage("enableHapticFeedback") private var haptics: Bool = true
    var body: some View {
        Form {
            Section("Theme") {
                Group {
                Toggle("Enable dynamic theme", isOn: $dynamicTheme)
                Toggle("Random theme on startup", isOn: $randomTheme)
                SettingsPickerRow(title: "Dark theme", selection: $darkMode, options: [("AUTO", "Follow system"), ("ON", "On"), ("OFF", "Off")])
                Toggle("Pure black", isOn: $pureBlack)
                SettingsTextRow(title: "Custom theme color (hex)", text: $customThemeColor)
                SettingsPickerRow(title: "UI design style", selection: $uiDesignStyle, options: [("DEFAULT", "Default"), ("LIQUID_GLASS", "Liquid Glass"), ("HAIRLINE", "Hairline"), ("SPECTRAL", "Spectral"), ("IMPECCABLE", "Impeccable"), ("BITCHORD", "Bitchord"), ("STUDIO", "Studio")])
                }
                Group {
                Toggle("Liquid frosted glass", isOn: $liquidGlass)
                Toggle("Liquid glass navigation bar", isOn: $liquidGlassNav)
                Toggle("Disable blur effects", isOn: $disableBlur)
                SettingsSliderRow(title: "Blur radius", value: $blurRadius, range: 0.0...50.0, step: 1.0, unit: "")
                Toggle("Use system font", isOn: $useSystemFont)
                }
            }
            Section("Player") {
                SettingsPickerRow(title: "Player design & aesthetic", selection: $playerDesign, options: [("V1", "Classic Studio"), ("V2", "Modern Flow"), ("V3", "Pure Minimal"), ("V4", "Cinematic Immersion"), ("V5", "Compact Essential"), ("V6", "Expressive Dynamic"), ("V7", "Immersive"), ("V8", "V8"), ("SPOTIFY", "Spotify Aesthetic")])
                SettingsPickerRow(title: "Player background & atmosphere", selection: $playerBg, options: [("DEFAULT", "Default"), ("GRADIENT", "Vibrant Gradient"), ("CUSTOM", "Custom"), ("BLUR", "Atmospheric Blur"), ("COLORING", "Artwork Chroma"), ("BLUR_GRADIENT", "Aurora Blur Gradient"), ("GLOW", "Luminous Glow"), ("GLOW_ANIMATED", "Dynamic Ambient Glow"), ("SPOTIFY", "Spotify Atmosphere")])
                SettingsPickerRow(title: "Player button colors", selection: $playerButtons, options: [("DEFAULT", "Default"), ("SECONDARY", "Secondary")])
                SettingsPickerRow(title: "Player slider style", selection: $sliderStyle, options: [("STANDARD", "Standard"), ("SIMPLE", "Simple"), ("CIRCULAR", "Circular"), ("THICK", "Thick"), ("WAVY", "Wavy")])
                Toggle("Hide player thumbnail", isOn: $hideThumbnail)
                Toggle("Player fullscreen", isOn: $playerFullscreen)
                Toggle("OpenTune Canvas", isOn: $canvas)
                SettingsPickerRow(title: "Canvas source", selection: $canvasSource, options: [("AUTO", "Auto"), ("APPLE_MUSIC", "Apple Music"), ("TIDAL", "Tidal"), ("CUSTOM", "Custom by OpenTune")])
                Toggle("Enable swipe to change song", isOn: $swipeThumbnail)
                SettingsSliderRow(title: "Mini player swipe sensitivity", value: $swipeSensitivity, range: 0.0...1.0, step: 0.05, unit: "")
            }
            Section("Lyrics") {
                Toggle("Lyrics V2 (Experimental)", isOn: $useLyricsV2)
                SettingsPickerRow(title: "Lyrics animation style", selection: $lyricsAnim, options: [("NONE", "None"), ("FADE", "Fade"), ("GLOW", "Glow"), ("SLIDE", "Slide"), ("KARAOKE", "Karaoke"), ("APPLE", "Apple")])
                SettingsPickerRow(title: "Lyrics font", selection: $lyricsFont, options: [("DEFAULT", "Default"), ("SANS_SERIF", "Sans Serif"), ("SERIF", "Serif"), ("MONOSPACE", "Monospace"), ("CURSIVE", "Cursive")])
                SettingsPickerRow(title: "Lyrics text position", selection: $lyricsPosition, options: [("LEFT", "Left"), ("CENTER", "Center"), ("RIGHT", "Right")])
                SettingsSliderRow(title: "Lyrics text size", value: $lyricsTextSize, range: 14.0...40.0, step: 1.0, unit: "")
                SettingsSliderRow(title: "Lyrics line spacing", value: $lyricsLineSpacing, range: 1.0...2.0, step: 0.1, unit: "")
                Toggle("Change lyrics on click", isOn: $lyricsClick)
                Toggle("Auto scroll lyrics", isOn: $lyricsScroll)
                Toggle("Lyrics line blur", isOn: $lyricsLineBlur)
            }
            Section("Library & navigation") {
                Group {
                SettingsPickerRow(title: "Default open tab", selection: $defaultTab, options: [("HOME", "Home"), ("SEARCH", "Search"), ("MOOD_AND_GENRES", "Moods & genres"), ("LIBRARY", "Library")])
                SettingsPickerRow(title: "Default library chip", selection: $chipSort, options: [("LIBRARY", "Library"), ("SONGS", "Songs"), ("ALBUMS", "Albums"), ("ARTISTS", "Artists"), ("PLAYLISTS", "Playlists")])
                SettingsPickerRow(title: "Grid cell size", selection: $gridSize, options: [("BIG", "Big"), ("SMALL", "Small")])
                Toggle("Slim bottom navigation bar", isOn: $slimNav)
                Toggle("New library design", isOn: $newLibrary)
                Toggle("New mini player design", isOn: $newMiniPlayer)
                Toggle("Swipe song to add to queue", isOn: $swipeToSong)
                }
                Group {
                Toggle("Show \"Liked\" playlist", isOn: $showLiked)
                Toggle("Show \"Downloaded\" playlist", isOn: $showDownloaded)
                Toggle("Show \"Top\" playlist", isOn: $showTop)
                Toggle("Show \"Cached\" playlist", isOn: $showCached)
                Toggle("Show local playlist", isOn: $showLocal)
                Toggle("Show tags in library", isOn: $showTags)
                Toggle("Show home category chips", isOn: $showHomeChips)
                SettingsSliderRow(title: "Thumbnail corner radius", value: $cornerRadius, range: 0.0...24.0, step: 1.0, unit: "")
                Toggle("Crop thumbnails to 1:1", isOn: $cropSquare)
                }
            }
            Section("Misc") {
                Toggle("Haptic feedback", isOn: $haptics)
                SettingsDisabledRow(title: "Widget settings", caption: "iOS home-screen widgets need a WidgetKit extension target (not in this build).")
                SettingsDisabledRow(title: "Always On Display", caption: "iOS has no app-controlled always-on display; see AOD settings (disabled).")
            }
        }
        .navigationTitle("Appearance")
    }
}

// MARK: - PlayerSettingsFullView

struct PlayerSettingsFullView: View {
    @AppStorage("audioQuality") private var quality: String = "AUTO"
    @AppStorage("playerStreamClient") private var streamClient: String = "ANDROID_VR"
    @AppStorage("networkMetered") private var metered: Bool = false
    @AppStorage("persistentQueue") private var persistentQueue: Bool = true
    @AppStorage("permanentShuffle") private var permanentShuffle: Bool = false
    @AppStorage("skipSilence") private var skipSilence: Bool = false
    @AppStorage("audioNormalization") private var normalization: Bool = false
    @AppStorage("audioLoudnessEnhancer") private var loudness: Bool = false
    @AppStorage("autoLoadMore") private var autoLoadMore: Bool = true
    @AppStorage("autoSkipNextOnError") private var autoSkip: Bool = true
    @AppStorage("fastSeekDuration") private var fastSeek: Double = 10.0
    @AppStorage("seekExtraSeconds") private var seekExtra: Bool = false
    @AppStorage("artistSeparators") private var artistSeparators: String = ",;/&"
    @AppStorage("audioCrossfadeDuration") private var crossfade: Double = 0.0
    @AppStorage("audio_crossfade_gapless") private var gapless: Bool = true
    @AppStorage("audio_automix_enabled") private var automix: Bool = false
    @AppStorage("autoResumeOnHeadset") private var autoResumeHeadset: Bool = false
    @AppStorage("autoStartOnBluetooth") private var autoStartBluetooth: Bool = false
    @AppStorage("pauseOnDeviceMute") private var pauseOnMute: Bool = false
    @AppStorage("autoDownloadOnLike") private var autoDownloadOnLike: Bool = false
    @AppStorage("externalDownloaderEnabled") private var extDownloader: Bool = false
    @AppStorage("externalDownloaderPackage") private var extDownloaderPkg: String = ""
    var body: some View {
        Form {
            Section("Playback") {
                Group {
                SettingsPickerRow(title: "Audio quality", selection: $quality, options: [("AUTO", "Auto"), ("LOW", "Low"), ("HIGH", "High"), ("HIGHEST", "Max (beta)")])
                SettingsPickerRow(title: "Playback client", selection: $streamClient, options: [("ANDROID_VR", "Android VR"), ("WEB_REMIX", "Web Remix"), ("IOS", "iOS"), ("TVHTML5", "TV HTML5"), ("ANDROID_MUSIC", "Android Music")])
                Toggle("Treat network as metered", isOn: $metered)
                Toggle("Persistent queue", isOn: $persistentQueue)
                Toggle("Permanent shuffle mode", isOn: $permanentShuffle)
                Toggle("Skip silence", isOn: $skipSilence)
                Toggle("Audio normalization", isOn: $normalization)
                Toggle("Loudness & clarity booster", isOn: $loudness)
                }
                Group {
                SettingsDisabledRow(title: "Audio offload", caption: "Android hardware audio offload has no iOS equivalent; AVPlayer handles low-power playback itself.")
                Toggle("Auto-load more (radio)", isOn: $autoLoadMore)
                Toggle("Auto skip to next song when error occurs", isOn: $autoSkip)
                SettingsSliderRow(title: "Fast seek jump duration", value: $fastSeek, range: 5.0...60.0, step: 5.0, unit: "s")
                Toggle("Progressive seek", isOn: $seekExtra)
                SettingsTextRow(title: "Symbols to split artists", text: $artistSeparators)
                }
            }
            Section("Mixing & transitions") {
                SettingsSliderRow(title: "Crossfade duration", value: $crossfade, range: 0.0...12.0, step: 1.0, unit: "s")
                Toggle("Album gapless playback", isOn: $gapless)
                Toggle("Smart Automix", isOn: $automix)
                Text("Crossfade/automix need an AVAudioEngine graph on iOS (Android uses ExoPlayer + C++ analysis); values are stored.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Device") {
                Toggle("Auto resume on headphones", isOn: $autoResumeHeadset)
                Toggle("Auto-start on Bluetooth connect", isOn: $autoStartBluetooth)
                Toggle("Pause when device volume is 0", isOn: $pauseOnMute)
                Toggle("Auto download on like", isOn: $autoDownloadOnLike)
                SettingsDisabledRow(title: "Stop music on task clear", caption: "iOS does not let apps detect task-clear; background audio stops when the system kills the app.")
                SettingsDisabledRow(title: "Keep CPU awake (wakelock)", caption: "iOS background audio mode replaces wakelocks.")
            }
            Section("External downloader") {
                Toggle("External downloader", isOn: $extDownloader)
                SettingsTextRow(title: "Downloader app package", text: $extDownloaderPkg)
                Text("iOS cannot launch another app's downloader by package name; stored for parity.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Player and audio")
    }
}

// MARK: - ContentSettingsFullView

struct ContentSettingsFullView: View {
    @AppStorage("appLanguage") private var appLanguage: String = "system"
    @AppStorage("contentLanguage") private var contentLanguage: String = "system"
    @AppStorage("contentCountry") private var contentCountry: String = "system"
    @AppStorage("hideExplicit") private var hideExplicit: Bool = false
    @AppStorage("hideVideo") private var hideVideo: Bool = false
    @AppStorage("discover") private var quickPicks: String = "QUICK_PICKS"
    @AppStorage("lyricsProvider") private var preferredProvider: String = "LRCLIB"
    @AppStorage("lyrics_provider_order") private var providerOrder: String = ""
    @AppStorage("enableLrclib") private var enableLrclib: Bool = true
    @AppStorage("enableKugou") private var enableKugou: Bool = true
    @AppStorage("enableBetterLyrics") private var enableBetter: Bool = true
    @AppStorage("enableSimpMusicLyrics") private var enableSimp: Bool = true
    @AppStorage("lyricsRomanizeJapanese") private var romanizeJa: Bool = false
    @AppStorage("lyricsRomanizeKorean") private var romanizeKo: Bool = false
    @AppStorage("translateLyrics") private var translateLyrics: Bool = false
    @AppStorage("preload_queue_lyrics_enabled") private var preloadLyrics: Bool = false
    @AppStorage("queue_lyrics_preload_count") private var preloadCount: Double = 3.0
    @AppStorage("lyrics_sync_offset") private var lyricsOffset: Double = 0.0
    @AppStorage("JossRedMultimedia") private var jossRed: Bool = false
    @AppStorage("proxyEnabled") private var proxyEnabled: Bool = false
    @AppStorage("proxyType") private var proxyType: String = "HTTP"
    @AppStorage("proxyUrl") private var proxyUrl: String = "host:port"
    @AppStorage("streamBypassProxy") private var bypassProxy: Bool = false
    var body: some View {
        Form {
            Section("General") {
                SettingsTextRow(title: "App language", text: $appLanguage)
                SettingsTextRow(title: "Default content language", text: $contentLanguage)
                SettingsTextRow(title: "Default content country", text: $contentCountry)
                Toggle("Hide explicit content", isOn: $hideExplicit)
                Toggle("Hide music videos", isOn: $hideVideo)
                SettingsPickerRow(title: "Quick picks", selection: $quickPicks, options: [("QUICK_PICKS", "Quick picks"), ("LAST_LISTEN", "Based on last song listened")])
            }
            Section("Lyrics") {
                Group {
                SettingsPickerRow(title: "Preferred lyrics provider", selection: $preferredProvider, options: [("LRCLIB", "LRCLIB"), ("KUGOU", "KuGou"), ("BETTER_LYRICS", "BetterLyrics"), ("SIMPMUSIC", "SimpMusic")])
                SettingsTextRow(title: "Lyrics provider order", text: $providerOrder)
                Toggle("Enable LrcLib lyrics provider", isOn: $enableLrclib)
                Toggle("Enable KuGou lyrics provider", isOn: $enableKugou)
                Toggle("Enable BetterLyrics", isOn: $enableBetter)
                Toggle("Enable SimpMusic lyrics", isOn: $enableSimp)
                }
                Group {
                Toggle("Romanize Japanese lyrics", isOn: $romanizeJa)
                Toggle("Romanize Korean lyrics", isOn: $romanizeKo)
                Toggle("Translate lyrics", isOn: $translateLyrics)
                Toggle("Preload queue lyrics", isOn: $preloadLyrics)
                SettingsSliderRow(title: "Number of songs to preload", value: $preloadCount, range: 1.0...10.0, step: 1.0, unit: "")
                SettingsSliderRow(title: "Lyrics sync offset", value: $lyricsOffset, range: -2000.0...2000.0, step: 100.0, unit: "ms")
                }
            }
            Section("Playback") {
                Toggle("Use alternative source (JossRed fallback)", isOn: $jossRed)
            }
            Section("Proxy") {
                Toggle("Enable proxy", isOn: $proxyEnabled)
                SettingsPickerRow(title: "Proxy type", selection: $proxyType, options: [("HTTP", "HTTP"), ("SOCKS", "SOCKS")])
                SettingsTextRow(title: "Proxy URL", text: $proxyUrl)
                Toggle("Bypass proxy for streams", isOn: $bypassProxy)
            }
        }
        .navigationTitle("Content")
    }
}

// MARK: - AccountSettingsFullView

struct AccountSettingsFullView: View {
    @AppStorage("accountName") private var accountName: String = ""
    @AppStorage("accountEmail") private var accountEmail: String = ""
    @AppStorage("accountChannelHandle") private var accountHandle: String = ""
    @AppStorage("ytmSync") private var ytmSync: Bool = false
    @AppStorage("ytm_selected_playlists") private var selectedPlaylists: String = ""
    @AppStorage("useLoginForBrowse") private var useLoginBrowse: Bool = true
    @AppStorage("innerTubeCookie") private var cookie: String = ""
    @AppStorage("visitorData") private var visitorData: String = ""
    @AppStorage("dataSyncId") private var dataSyncId: String = ""
    @AppStorage("poToken") private var poToken: String = ""
    var body: some View {
        Form {
            Section("YouTube Music account") {
                SettingsTextRow(title: "Account name", text: $accountName)
                SettingsTextRow(title: "Account email", text: $accountEmail)
                SettingsTextRow(title: "Channel handle", text: $accountHandle)
                Toggle("Auto sync with account", isOn: $ytmSync)
                SettingsTextRow(title: "Selected playlists to sync", text: $selectedPlaylists)
                Toggle("Use login for browse", isOn: $useLoginBrowse)
            }
            Section("Advanced login (token)") {
                SettingsTextRow(title: "Cookie", text: $cookie)
                SettingsTextRow(title: "Visitor data", text: $visitorData)
                SettingsTextRow(title: "Data sync ID", text: $dataSyncId)
                SettingsTextRow(title: "PO token", text: $poToken)
                Text("Android logs in via WebView; on iOS paste the cookie/token values. PO-token generation via WebView JS is not available in this build.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Account")
    }
}

// MARK: - IntegrationSettingsFullView

struct IntegrationSettingsFullView: View {
    @AppStorage("listenbrainz_enabled") private var listenBrainz: Bool = false
    @AppStorage("listenbrainz_token") private var listenBrainzToken: String = ""
    var body: some View {
        Form {
            Section("Scrobbling") {
                Toggle("ListenBrainz scrobbling", isOn: $listenBrainz)
                SettingsTextRow(title: "ListenBrainz token", text: $listenBrainzToken)
                Text("Discord and Last.fm have their own settings screens (below in Settings).").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Integration")
    }
}

// MARK: - StorageSettingsFullView

struct StorageSettingsFullView: View {
    @AppStorage("autoDownloadLyrics") private var autoDlLyrics: Bool = false
    @AppStorage("autoDownloadArtwork") private var autoDlArtwork: Bool = false
    @AppStorage("smartTrimmer") private var smartTrimmer: Bool = false
    @AppStorage("maxImageCacheSize") private var maxImageCache: Double = 512.0
    @AppStorage("maxSongCacheSize") private var maxSongCache: Double = 1024.0
    @AppStorage("maxCanvasCacheSize") private var maxCanvasCache: Double = 256.0
    var body: some View {
        Form {
            Section("Offline & downloads") {
                Toggle("Download lyrics automatically", isOn: $autoDlLyrics)
                Toggle("Download HD artwork", isOn: $autoDlArtwork)
                Toggle("Smart Trimmer", isOn: $smartTrimmer)
            }
            Section("Cache limits (MB, 0 = unlimited)") {
                SettingsSliderRow(title: "Max image cache size", value: $maxImageCache, range: 0.0...4096.0, step: 128.0, unit: " MB")
                SettingsSliderRow(title: "Max song cache size", value: $maxSongCache, range: 0.0...16384.0, step: 256.0, unit: " MB")
                SettingsSliderRow(title: "Max canvas cache size", value: $maxCanvasCache, range: 0.0...2048.0, step: 64.0, unit: " MB")
                Text("Clear image/song/canvas cache and clear-all-downloads actions are in Storage & backup.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Storage")
    }
}

// MARK: - PrivacySettingsFullView

struct PrivacySettingsFullView: View {
    @AppStorage("pauseListenHistory") private var pauseListen: Bool = false
    @AppStorage("pauseSearchHistory") private var pauseSearch: Bool = false
    var body: some View {
        Form {
            Section("Listen history") {
                Toggle("Pause listen history", isOn: $pauseListen)
            }
            Section("Search history") {
                Toggle("Pause search history", isOn: $pauseSearch)
            }
            Section("Misc") {
                SettingsDisabledRow(title: "Disable screenshot", caption: "iOS does not allow apps to block screenshots (only screen-recording detection).")
                Text("Clear listen/search history actions are in Privacy settings.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Privacy")
    }
}

// MARK: - AlwaysOnDisplaySettingsFullView

struct AlwaysOnDisplaySettingsFullView: View {
    @AppStorage("aod_style") private var aodStyle: String = "CLASSIC"
    @AppStorage("aod_art_shape") private var aodShape: String = "ROUNDED"
    @AppStorage("aod_darkness") private var aodDarkness: Double = 0.5
    @AppStorage("aod_art_size") private var aodArtSize: Double = 0.8
    @AppStorage("aod_show_title") private var aodTitle: Bool = true
    @AppStorage("aod_show_artist") private var aodArtist: Bool = true
    @AppStorage("aod_show_time_labels") private var aodTime: Bool = true
    @AppStorage("aod_show_progress") private var aodProgress: Bool = true
    @AppStorage("aod_show_controls") private var aodControls: Bool = true
    @AppStorage("aod_control_style") private var aodControlStyle: String = "ROUNDED"
    @AppStorage("aod_auto_activation_seconds") private var aodAuto: Double = 0.0
    @AppStorage("aod_fullscreen_mode") private var aodFullscreen: Bool = false
    @AppStorage("aod_spotlight_intensity") private var aodSpotlight: Double = 0.5
    @AppStorage("aod_spotlight_pulse") private var aodPulse: Bool = false
    @AppStorage("aod_transition_duration") private var aodTransition: Double = 600.0
    @AppStorage("aod_text_scale") private var aodTextScale: Double = 1.0
    @AppStorage("aod_show_clock") private var aodClock: Bool = false
    @AppStorage("aod_clock_24h") private var aod24h: Bool = true
    var body: some View {
        Form {
            Section {
                Group {
                Text("iOS has no app-controlled always-on display. All Android AOD options are shown disabled; values are stored for parity.").font(.caption).foregroundStyle(.secondary)
                SettingsPickerRow(title: "AOD style", selection: $aodStyle, options: [("CLASSIC", "Classic"), ("BACKGROUND", "Background"), ("MINIMAL", "Minimal"), ("LARGE", "Large"), ("SPOTLIGHT", "Spotlight")])
                SettingsPickerRow(title: "Artwork shape", selection: $aodShape, options: [("ROUNDED", "Rounded"), ("CIRCLE", "Circle"), ("SQUIRCLE", "Squircle"), ("DIAMOND", "Diamond"), ("HEXAGON", "Hexagon"), ("STAR", "Star"), ("ARCH", "Arch"), ("PETAL", "Petal")])
                SettingsSliderRow(title: "Darkness level", value: $aodDarkness, range: 0.0...1.0, step: 0.05, unit: "")
                SettingsSliderRow(title: "Artwork relative size", value: $aodArtSize, range: 0.3...1.0, step: 0.05, unit: "")
                Toggle("Show title", isOn: $aodTitle)
                Toggle("Show artist", isOn: $aodArtist)
                Toggle("Show time", isOn: $aodTime)
                Toggle("Show progress bar", isOn: $aodProgress)
                Toggle("Show controls", isOn: $aodControls)
                }
                Group {
                SettingsPickerRow(title: "Button style", selection: $aodControlStyle, options: [("ROUNDED", "Rounded"), ("SQUARE", "Square"), ("ACCENT", "Accent"), ("MINIMAL_FLAT", "Flat")])
                SettingsSliderRow(title: "Automatic activation (s, 0 = never)", value: $aodAuto, range: 0.0...120.0, step: 15.0, unit: "s")
                Toggle("Immersive mode", isOn: $aodFullscreen)
                SettingsSliderRow(title: "Spotlight intensity", value: $aodSpotlight, range: 0.0...1.0, step: 0.05, unit: "")
                Toggle("Pulse effect", isOn: $aodPulse)
                SettingsSliderRow(title: "Transition duration", value: $aodTransition, range: 100.0...2000.0, step: 100.0, unit: "ms")
                SettingsSliderRow(title: "Text size", value: $aodTextScale, range: 0.7...1.5, step: 0.1, unit: "x")
                Toggle("Show clock", isOn: $aodClock)
                Toggle("24-hour format", isOn: $aod24h)
                }
            }
        .disabled(true)
        }
        .navigationTitle("Always On Display")
    }
}

// MARK: - AndroidAutoSettingsFullView

struct AndroidAutoSettingsFullView: View {
    @AppStorage("android_auto_enabled") private var aaEnabled: Bool = true
    @AppStorage("android_auto_show_liked_songs") private var aaLiked: Bool = true
    @AppStorage("android_auto_show_downloaded") private var aaDownloaded: Bool = true
    @AppStorage("android_auto_show_youtube_playlists") private var aaYtPlaylists: Bool = true
    @AppStorage("android_auto_show_history") private var aaHistory: Bool = true
    @AppStorage("android_auto_simplified_mode") private var aaSimplified: Bool = false
    @AppStorage("android_auto_song_sort_type") private var aaSongSort: String = "CREATE_DATE"
    @AppStorage("android_auto_album_sort_type") private var aaAlbumSort: String = "CREATE_DATE"
    @AppStorage("android_auto_artist_sort_type") private var aaArtistSort: String = "CREATE_DATE"
    @AppStorage("android_auto_item_limit") private var aaItemLimit: Double = 500.0
    var body: some View {
        Form {
            Section {
                Group {
                Text("Android Auto does not exist on iOS; the equivalent is CarPlay, which needs an Apple entitlement. All options shown disabled; values stored.").font(.caption).foregroundStyle(.secondary)
                Toggle("Enable Android Auto", isOn: $aaEnabled)
                Toggle("Show liked songs", isOn: $aaLiked)
                Toggle("Show downloaded songs", isOn: $aaDownloaded)
                Toggle("Show YouTube playlists", isOn: $aaYtPlaylists)
                Toggle("Show history", isOn: $aaHistory)
                Toggle("Simplified mode", isOn: $aaSimplified)
                }
                Group {
                SettingsPickerRow(title: "Song sort order", selection: $aaSongSort, options: [("CREATE_DATE", "Create Date"), ("NAME", "Name"), ("ARTIST", "Artist"), ("PLAY_TIME", "Play Time")])
                SettingsPickerRow(title: "Album sort order", selection: $aaAlbumSort, options: [("CREATE_DATE", "Create Date"), ("NAME", "Name"), ("ARTIST", "Artist"), ("YEAR", "Year"), ("SONG_COUNT", "Song Count"), ("LENGTH", "Length"), ("PLAY_TIME", "Play Time")])
                SettingsPickerRow(title: "Artist sort order", selection: $aaArtistSort, options: [("CREATE_DATE", "Create Date"), ("NAME", "Name"), ("SONG_COUNT", "Song Count"), ("PLAY_TIME", "Play Time")])
                SettingsSliderRow(title: "Item limit", value: $aaItemLimit, range: 50.0...2000.0, step: 50.0, unit: "")
                }
            }
        .disabled(true)
        }
        .navigationTitle("Android Auto")
    }
}

// MARK: - DiscordSettingsFullView

struct DiscordSettingsFullView: View {
    @AppStorage("discordUsername") private var discordUsername: String = ""
    @AppStorage("discordName") private var discordName: String = ""
    @AppStorage("discordToken") private var discordToken: String = ""
    @AppStorage("discordSocialSdkEnabled") private var discordSocialSdk: Bool = false
    @AppStorage("discordSocialSdkLinked") private var discordLinked: Bool = false
    @AppStorage("discordRPCEnable") private var enableRpc: Bool = false
    @AppStorage("discordShowWhenPaused") private var showWhenPaused: Bool = false
    @AppStorage("discordActivityType") private var activityType: String = "LISTENING"
    @AppStorage("discordPresenceStatus") private var presenceStatus: String = "online"
    @AppStorage("discordActivityPlatform") private var platform: String = "desktop"
    @AppStorage("discordPresenceIntervalValue") private var intervalValue: Double = 15.0
    @AppStorage("discordPresenceIntervalUnit") private var intervalUnit: String = "SECONDS"
    @AppStorage("discordPresenceIntervalPreset") private var intervalPreset: String = ""
    @AppStorage("discordActivityName") private var activityName: String = "OpenTune"
    @AppStorage("discordActivityDetails") private var activityDetails: String = ""
    @AppStorage("discordActivityState") private var activityState: String = ""
    @AppStorage("discordLargeImageType") private var largeImageType: String = "ALBUM_ART"
    @AppStorage("discordLargeImageCustomUrl") private var largeImageUrl: String = ""
    @AppStorage("discordLargeTextSource") private var largeTextSource: String = "ALBUM"
    @AppStorage("discordLargeTextCustom") private var largeTextCustom: String = ""
    @AppStorage("discordSmallImageType") private var smallImageType: String = "APP_LOGO"
    @AppStorage("discordSmallImageCustomUrl") private var smallImageUrl: String = ""
    @AppStorage("discordActivityButton1Enabled") private var btn1Enabled: Bool = false
    @AppStorage("discordActivityButton1Label") private var btn1Label: String = ""
    @AppStorage("discordActivityButton1UrlSource") private var btn1Source: String = "SONG"
    @AppStorage("discordActivityButton1CustomUrl") private var btn1Url: String = ""
    @AppStorage("discordActivityButton2Enabled") private var btn2Enabled: Bool = false
    @AppStorage("discordActivityButton2Label") private var btn2Label: String = ""
    @AppStorage("discordActivityButton2UrlSource") private var btn2Source: String = "SONG"
    @AppStorage("discordActivityButton2CustomUrl") private var btn2Url: String = ""
    var body: some View {
        Form {
            Section("Account") {
                SettingsTextRow(title: "Username", text: $discordUsername)
                SettingsTextRow(title: "Name", text: $discordName)
                SettingsTextRow(title: "Account token (legacy sign-in)", text: $discordToken)
                Toggle("Official Discord Social SDK sign-in", isOn: $discordSocialSdk)
                Toggle("Signed in with Discord", isOn: $discordLinked)
                Text("Legacy token sign-in is against Discord ToS (same warning as Android). Official SDK needs Discord's iOS SDK + app registration.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Rich Presence") {
                Toggle("Enable Rich Presence", isOn: $enableRpc)
                Toggle("Show RPC when paused", isOn: $showWhenPaused)
                SettingsPickerRow(title: "Activity type", selection: $activityType, options: [("LISTENING", "Listening"), ("PLAYING", "Playing"), ("WATCHING", "Watching"), ("COMPETING", "Competing")])
                SettingsPickerRow(title: "Activity status", selection: $presenceStatus, options: [("online", "Online"), ("idle", "Idle"), ("dnd", "Dnd"), ("invisible", "Invisible")])
                SettingsPickerRow(title: "Platform", selection: $platform, options: [("desktop", "Desktop"), ("mobile", "Mobile"), ("web", "Web"), ("xbox", "Xbox"), ("ps4", "Ps4"), ("ps5", "Ps5")])
                SettingsSliderRow(title: "Presence update interval", value: $intervalValue, range: 5.0...300.0, step: 5.0, unit: "")
                SettingsPickerRow(title: "Interval unit", selection: $intervalUnit, options: [("SECONDS", "Seconds"), ("MINUTES", "Minutes")])
                SettingsTextRow(title: "Interval preset", text: $intervalPreset)
            }
            Section("Content") {
                SettingsTextRow(title: "Activity name", text: $activityName)
                SettingsTextRow(title: "Activity details", text: $activityDetails)
                SettingsTextRow(title: "Activity state", text: $activityState)
            }
            Section("Images") {
                SettingsPickerRow(title: "Large image", selection: $largeImageType, options: [("ALBUM_ART", "Album Art"), ("APP_LOGO", "App Logo"), ("CUSTOM", "Custom")])
                SettingsTextRow(title: "Large image custom URL", text: $largeImageUrl)
                SettingsPickerRow(title: "Large text", selection: $largeTextSource, options: [("ALBUM", "Album"), ("ARTIST", "Artist"), ("TITLE", "Title"), ("CUSTOM", "Custom")])
                SettingsTextRow(title: "Custom large text", text: $largeTextCustom)
                SettingsPickerRow(title: "Small image", selection: $smallImageType, options: [("APP_LOGO", "App Logo"), ("ALBUM_ART", "Album Art"), ("CUSTOM", "Custom"), ("NONE", "None")])
                SettingsTextRow(title: "Small image custom URL", text: $smallImageUrl)
            }
            Section("Buttons") {
                Toggle("Button 1", isOn: $btn1Enabled)
                SettingsTextRow(title: "Button 1 label", text: $btn1Label)
                SettingsPickerRow(title: "Button 1 URL source", selection: $btn1Source, options: [("SONG", "Song"), ("ALBUM", "Album"), ("ARTIST", "Artist"), ("CUSTOM", "Custom")])
                SettingsTextRow(title: "Button 1 custom URL", text: $btn1Url)
                Toggle("Button 2", isOn: $btn2Enabled)
                SettingsTextRow(title: "Button 2 label", text: $btn2Label)
                SettingsPickerRow(title: "Button 2 URL source", selection: $btn2Source, options: [("SONG", "Song"), ("ALBUM", "Album"), ("ARTIST", "Artist"), ("CUSTOM", "Custom")])
                SettingsTextRow(title: "Button 2 custom URL", text: $btn2Url)
            }
        }
        .navigationTitle("Discord Integration")
    }
}

// MARK: - LastFMSettingsFullView

struct LastFMSettingsFullView: View {
    @AppStorage("lastfmUsername") private var lastFmUsername: String = ""
    @AppStorage("lastfmSession") private var lastFmSession: String = ""
    @AppStorage("lastfmScrobblingEnable") private var enableScrobbling: Bool = false
    @AppStorage("lastfmUseNowPlaying") private var useNowPlaying: Bool = true
    @AppStorage("scrobbleDelayPercent") private var delayPercent: Double = 0.5
    @AppStorage("scrobbleMinSongDuration") private var minDuration: Double = 30.0
    @AppStorage("scrobbleDelaySeconds") private var delaySeconds: Double = 180.0
    var body: some View {
        Form {
            Section("Account") {
                SettingsTextRow(title: "Username", text: $lastFmUsername)
                SettingsTextRow(title: "Session key", text: $lastFmSession)
            }
            Section("Scrobbling") {
                Toggle("Enable scrobbling", isOn: $enableScrobbling)
                Toggle("Update Now Playing", isOn: $useNowPlaying)
            }
            Section("Scrobbling configuration") {
                SettingsSliderRow(title: "Scrobble delay percent", value: $delayPercent, range: 0.0...1.0, step: 0.05, unit: "")
                SettingsSliderRow(title: "Minimum track duration", value: $minDuration, range: 0.0...300.0, step: 10.0, unit: "s")
                SettingsSliderRow(title: "Scrobble delay", value: $delaySeconds, range: 0.0...600.0, step: 10.0, unit: "s")
            }
        }
        .navigationTitle("Last.fm Integration")
    }
}

// MARK: - DebugSettingsFullView

struct DebugSettingsFullView: View {
    @AppStorage("dev_show_discord_debug") private var devDiscordDebug: Bool = false
    @AppStorage("dev_show_nerd_stats") private var nerdStats: Bool = false
    @AppStorage("show_codec_on_player") private var codecOnPlayer: Bool = false
    var body: some View {
        Form {
            Section("Experimental features") {
                Toggle("Enable Discord debug lines", isOn: $devDiscordDebug)
                Toggle("Show nerd stats", isOn: $nerdStats)
                Toggle("Display codec on player", isOn: $codecOnPlayer)
                SettingsDisabledRow(title: "PO token generation", caption: "Android generates PO tokens in a WebView; not available in this iOS build.")
                SettingsDisabledRow(title: "Debug logs viewer", caption: "Android in-app log viewer; iOS logs go to Console.app / Xcode.")
            }
        }
        .navigationTitle("Experimental / Debug")
    }
}

// MARK: - CustomizeBackgroundFullView

struct CustomizeBackgroundFullView: View {
    @AppStorage("playerCustomImageUri") private var customImageUri: String = ""
    @AppStorage("playerCustomBlur") private var customBlur: Double = 0.0
    @AppStorage("playerCustomContrast") private var customContrast: Double = 1.0
    @AppStorage("playerCustomBrightness") private var customBrightness: Double = 1.0
    var body: some View {
        Form {
            Section {
                SettingsTextRow(title: "Custom image URI", text: $customImageUri)
                SettingsSliderRow(title: "Blur", value: $customBlur, range: 0.0...50.0, step: 1.0, unit: "")
                SettingsSliderRow(title: "Contrast", value: $customContrast, range: 0.0...2.0, step: 0.05, unit: "")
                SettingsSliderRow(title: "Brightness", value: $customBrightness, range: 0.0...2.0, step: 0.05, unit: "")
                Text("Pick the image from Photos/Files in the player background settings; URI stored here for parity.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Customize background")
    }
}

// MARK: - BackupAndRestoreFullView

struct BackupAndRestoreFullView: View {
    @AppStorage("show_spotify_playlists") private var showSpotify: Bool = true
    @AppStorage("spotify_account_name") private var spotifyAccount: String = ""
    var body: some View {
        Form {
            Section {
                Toggle("Show Spotify playlists", isOn: $showSpotify)
                SettingsTextRow(title: "Spotify account", text: $spotifyAccount)
                Text("Backup/restore, cloud backup (Filebin), CSV/M3U playlist import and Spotify connect actions are in Storage & backup / Integrations. iOS file access is via the Files picker (no full-storage access).").font(.caption).foregroundStyle(.secondary)
                SettingsDisabledRow(title: "Automatic cloud backup upload", caption: "Background upload needs BGTaskScheduler registration; manual export works.")
            }
        }
        .navigationTitle("Backup and restore")
    }
}

// MARK: - ChangelogFullView

struct ChangelogFullView: View {
    @AppStorage("updateChannel") private var updateChannel: String = "STABLE"
    var body: some View {
        Form {
            Section {
                SettingsPickerRow(title: "Update channel", selection: $updateChannel, options: [("STABLE", "Stable"), ("NIGHTLY", "Nightly")])
                Text("Release notes are fetched from GitHub releases, same source as Android.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Changelog")
    }
}

// MARK: - AboutFullView

struct AboutFullView: View {
    var body: some View {
        Form {
            Section {
                Text("OpenTune PC 3.1.29 — iOS port. Contributors, social links and GPL-3.0 license are fetched/linked the same as Android About.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("About")
    }
}

// MARK: - UpdateSettingsFullView

struct UpdateSettingsFullView: View {
    @AppStorage("enableUpdateNotification") private var updateNotifications: Bool = true
    @AppStorage("updateChannel") private var updateChannel: String = "STABLE"
    var body: some View {
        Form {
            Section {
                Toggle("Enable update notification", isOn: $updateNotifications)
                SettingsPickerRow(title: "Update channel", selection: $updateChannel, options: [("STABLE", "Stable"), ("NIGHTLY", "Nightly")])
                SettingsDisabledRow(title: "Download & install update in-app", caption: "iOS apps cannot self-update outside the App Store / sideloading tools.")
            }
        }
        .navigationTitle("Updates")
    }
}

// MARK: - ThemeCreatorScreen.kt

struct ThemeCreatorFullView: View {
    @AppStorage("customThemeColor") private var customThemeColor: String = ""
    @AppStorage("dynamicTheme") private var dynamicTheme: Bool = true
    @State private var themeName: String = ""
    @State private var seedPrimary: String = "#ED5564"
    @State private var seedSecondary: String = "#8E7CC3"
    @State private var seedTertiary: String = "#4ECDC4"
    @State private var seedNeutral: String = "#050507"
    @State private var importText: String = ""

    var body: some View {
        Form {
            Section("Theme details") {
                TextField("Name (optional)", text: $themeName)
                Toggle("Enable dynamic theme", isOn: $dynamicTheme)
            }
            Section("Seed colors") {
                SettingsTextRow(title: "Primary (hex)", text: $seedPrimary)
                SettingsTextRow(title: "Secondary (hex)", text: $seedSecondary)
                SettingsTextRow(title: "Tertiary (hex)", text: $seedTertiary)
                SettingsTextRow(title: "Neutral (hex)", text: $seedNeutral)
                HStack(spacing: 12) {
                    ForEach([seedPrimary, seedSecondary, seedTertiary, seedNeutral], id: \.self) { hex in
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Color(settingsHex: hex))
                            .frame(height: 44)
                    }
                }
            }
            Section("Theme preview") {
                Button("Primary") {}
                    .buttonStyle(.borderedProminent)
                Button("Secondary") {}
                    .buttonStyle(.bordered)
                Toggle("Switch", isOn: .constant(true))
                Text("Now Playing — preview track")
            }
            Section {
                Button("Apply theme") {
                    customThemeColor = seedPrimary
                    dynamicTheme = false
                }
                ShareLink(item: exportedTheme) {
                    Label("Export theme", systemImage: "square.and.arrow.up")
                }
            }
            Section("Import theme") {
                TextField("Paste theme JSON / hex", text: $importText)
                    .autocorrectionDisabled()
                Button("Import") {
                    if importText.hasPrefix("#") { seedPrimary = importText }
                }
                .disabled(importText.isEmpty)
            }
        }
        .navigationTitle("Theme Creator")
    }

    private var exportedTheme: String {
        "{\"name\":\"\(themeName)\",\"primary\":\"\(seedPrimary)\",\"secondary\":\"\(seedSecondary)\",\"tertiary\":\"\(seedTertiary)\",\"neutral\":\"\(seedNeutral)\"}"
    }
}

extension Color {
    init(settingsHex hex: String) {
        var value: UInt64 = 0
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b: Double
        if cleaned.count >= 8 {
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
        } else {
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
        }
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - PalettePickerScreen.kt (same palette names as Android strings)

struct PalettePickerFullView: View {
    @AppStorage("customThemeColor") private var customThemeColor: String = ""

    private let palettes: [String] = [
        "Default", "Custom", "Amethyst", "AMOLED Crimson", "Arctic", "Aurora",
        "Autumn", "Blush", "Bubblegum", "Candy", "Caramel Gold", "Charcoal",
        "Sakura", "Clay", "Cobalt", "Coffee", "Coral", "Crimson", "Cyberpunk",
        "Deep Space", "Dracula", "Electric", "Emerald", "Deep Forest",
        "Forest", "Golden", "Grape", "Graphite", "Hot Pink", "Lavender",
        "Magenta", "Mango", "Matcha", "Midnight", "Mint", "Mocha",
        "Neon Blue", "Neon Green", "Neon Orange", "Neon Pink", "Nordic Frost",
        "Ocean", "Ocean Blue", "Olive", "Pastel Blue", "Pastel Green",
        "Pastel Pink", "Pastel Purple", "Pastel Yellow", "Peach", "Rainbow",
        "Retro 80s", "Rose Quartz", "Royal Purple", "Ruby", "Rustle Black",
        "Rustle Liquid Glass", "Sage", "Sand", "Scarlet", "Silver",
        "Sky Blue", "Slate", "Spotify", "Spring", "Summer", "Sunset",
        "Synthwave", "Tangerine", "Teal Wave", "Terracotta", "Tokyo Night",
        "Twilight", "Ultra Violet", "Violet", "Amber", "Wine", "Winter",
        "YouTube",
    ]

    var body: some View {
        List {
            Section {
                LabeledContent("Selected theme color") {
                    Text(customThemeColor.isEmpty ? "Default" : customThemeColor)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section("Color palette") {
                ForEach(palettes, id: \.self) { name in
                    Button {
                        customThemeColor = name == "Default" ? "" : name
                    } label: {
                        HStack(spacing: 12) {
                            Text(name).foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            if customThemeColor == name || (name == "Default" && customThemeColor.isEmpty) {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                        .frame(minHeight: 44) // tap target
                        .contentShape(Rectangle())
                    }
                }
            }
        }
        .navigationTitle("Color Palette")
    }
}

