import SwiftUI
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    // Appearance
    @AppStorage("uiDesignStyle") var designStyleRaw: String = UiDesignStyle.default.rawValue
    @AppStorage("appThemeMode") var themeModeRaw: String = AppThemeMode.dark.rawValue
    @AppStorage("dynamicTheme") var dynamicTheme: Bool = false
    @AppStorage("customSeedHex") var customSeedHex: String = "#ED5564"
    @AppStorage("cornerRadius") var cornerRadius: Double = 16
    @AppStorage("disableBlur") var disableBlur: Bool = false
    @AppStorage("coverAnim") var coverAnim: Bool = true
    @AppStorage("showHomeChips") var showHomeChips: Bool = true

    // Player & Audio
    @AppStorage("audioQuality") var audioQualityRaw: String = AudioQualityOption.auto.rawValue
    @AppStorage("playbackSpeed") var playbackSpeed: Double = 1.0
    @AppStorage("eqPreset") var eqPresetRaw: String = EqualizerPreset.flat.rawValue
    @AppStorage("skipSilence") var skipSilence: Bool = false
    @AppStorage("persistentQueue") var persistentQueue: Bool = true
    @AppStorage("seekSeconds") var seekSeconds: Double = 5.0
    @AppStorage("showCodecBadge") var showCodecBadge: Bool = true
    @AppStorage("playerLayoutStyle") var playerLayoutRaw: String = PlayerLayoutStyle.modern.rawValue
    @AppStorage("sliderStyle") var sliderStyleRaw: String = SliderStyleOption.wavy.rawValue

    // Lyrics
    @AppStorage("lyricsProvider") var lyricsProviderRaw: String = LyricsProviderOption.auto.rawValue
    @AppStorage("lyricsFontStyle") var lyricsFontRaw: String = LyricsFontStyle.system.rawValue
    @AppStorage("lyricsFontSize") var lyricsFontSize: Double = 22
    @AppStorage("hinglishLyrics") var hinglishLyrics: Bool = false
    @AppStorage("lyricsOffsetMs") var lyricsOffsetMs: Double = 0

    // Content & Region
    @AppStorage("contentCountry") var contentCountry: String = "IN"
    @AppStorage("contentLang") var contentLang: String = "en"
    @AppStorage("hideExplicit") var hideExplicit: Bool = false
    @AppStorage("hideVideoResults") var hideVideoResults: Bool = false
    @AppStorage("pauseHistory") var pauseHistory: Bool = false

    // Account
    @AppStorage("accountName") var accountName: String = ""
    @AppStorage("accountHandle") var accountHandle: String = ""
    @AppStorage("ytCookie") var ytCookie: String = ""

    var designStyle: UiDesignStyle {
        get { UiDesignStyle(rawValue: designStyleRaw) ?? .default }
        set { designStyleRaw = newValue.rawValue; objectWillChange.send() }
    }

    var themeMode: AppThemeMode {
        get { AppThemeMode(rawValue: themeModeRaw) ?? .dark }
        set { themeModeRaw = newValue.rawValue; objectWillChange.send() }
    }

    var lyricsFont: LyricsFontStyle {
        get { LyricsFontStyle(rawValue: lyricsFontRaw) ?? .system }
        set { lyricsFontRaw = newValue.rawValue; objectWillChange.send() }
    }

    var lyricsProvider: LyricsProviderOption {
        get { LyricsProviderOption(rawValue: lyricsProviderRaw) ?? .auto }
        set { lyricsProviderRaw = newValue.rawValue; objectWillChange.send() }
    }

    var audioQuality: AudioQualityOption {
        get { AudioQualityOption(rawValue: audioQualityRaw) ?? .auto }
        set {
            audioQualityRaw = newValue.rawValue
            AudioPlayerManager.shared.audioQuality = newValue
            objectWillChange.send()
        }
    }

    var eqPreset: EqualizerPreset {
        get { EqualizerPreset(rawValue: eqPresetRaw) ?? .flat }
        set { eqPresetRaw = newValue.rawValue; objectWillChange.send() }
    }

    var playerLayout: PlayerLayoutStyle {
        get { PlayerLayoutStyle(rawValue: playerLayoutRaw) ?? .modern }
        set { playerLayoutRaw = newValue.rawValue; objectWillChange.send() }
    }

    var sliderStyle: SliderStyleOption {
        get { SliderStyleOption(rawValue: sliderStyleRaw) ?? .wavy }
        set { sliderStyleRaw = newValue.rawValue; objectWillChange.send() }
    }

    func exportBackupJSON() -> String {
        let dict: [String: Any] = [
            "app": "OpenTune-iOS",
            "version": "3.1.29",
            "designStyle": designStyleRaw,
            "themeMode": themeModeRaw,
            "dynamicTheme": dynamicTheme,
            "customSeedHex": customSeedHex,
            "audioQuality": audioQualityRaw,
            "lyricsProvider": lyricsProviderRaw,
            "lyricsFontStyle": lyricsFontRaw,
            "hinglishLyrics": hinglishLyrics,
            "contentCountry": contentCountry,
            "contentLang": contentLang
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: .prettyPrinted),
              let str = String(data: data, encoding: .utf8) else { return "{}" }
        return str
    }
}
