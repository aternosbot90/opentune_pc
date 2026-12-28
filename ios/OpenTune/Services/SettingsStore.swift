import SwiftUI
import Combine

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @AppStorage("uiDesignStyle") var designStyleRaw: String = UiDesignStyle.default.rawValue
    @AppStorage("appThemeMode") var themeModeRaw: String = AppThemeMode.dark.rawValue
    @AppStorage("lyricsFontStyle") var lyricsFontRaw: String = LyricsFontStyle.system.rawValue
    @AppStorage("audioQuality") var audioQualityRaw: String = AudioQualityOption.auto.rawValue
    @AppStorage("hinglishLyrics") var hinglishLyrics: Bool = false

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

    var audioQuality: AudioQualityOption {
        get { AudioQualityOption(rawValue: audioQualityRaw) ?? .auto }
        set {
            audioQualityRaw = newValue.rawValue
            AudioPlayerManager.shared.audioQuality = newValue
            objectWillChange.send()
        }
    }
}
