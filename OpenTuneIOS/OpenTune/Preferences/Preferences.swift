import Foundation
import SwiftUI

// Mirrors constants/PreferenceKeys.kt — same key names, DataStore -> UserDefaults/@AppStorage.
enum PrefKey {
    static let dynamicTheme = "dynamicTheme"
    static let customThemeColor = "customThemeColor"
    static let darkMode = "darkMode"                 // ON / OFF / AUTO
    static let pureBlack = "pureBlack"
    static let defaultOpenTab = "defaultOpenTab"
    static let slimNavBar = "slimNavBar"
    static let gridItemSize = "gridItemSize"
    static let sliderStyle = "sliderStyle"
    static let playerDesignStyle = "playerDesignStyle"
    static let hidePlayerThumbnail = "hidePlayerThumbnail"
    static let thumbnailCornerRadius = "thumbnailCornerRadius"
    static let cropThumbnailToSquare = "cropThumbnailToSquare"
    static let disableBlur = "disableBlur"
    static let blurRadius = "blurRadius"
    static let enableHapticFeedback = "enableHapticFeedback"
    static let enableLiquidGlass = "enableLiquidGlass"
    static let onboardingCompleted = "onboarding_completed"
    static let lyricsProviderOrder = "lyrics_provider_order"
    static let appLanguage = "appLanguage"
    static let contentLanguage = "contentLanguage"
    static let contentCountry = "contentCountry"
    static let enableKugou = "enableKugou"
    static let enableLrclib = "enableLrclib"
    static let enableBetterLyrics = "enableBetterLyrics"
    static let enableSimpMusicLyrics = "enableSimpMusicLyrics"
    static let hideExplicit = "hideExplicit"
    static let hideVideo = "hideVideo"
    static let proxyEnabled = "proxyEnabled"
    static let proxyUrl = "proxyUrl"
    static let ytmSync = "ytmSync"
    static let togetherDisplayName = "together_display_name"
    static let togetherDefaultPort = "together_default_port"
    static let listenBrainzEnabled = "listenbrainz_enabled"
    static let listenBrainzToken = "listenbrainz_token"
    static let lastFmScrobbling = "lastfmScrobblingEnable"
    static let audioQuality = "audioQuality"         // AUTO / HIGH / LOW
    static let persistentQueue = "persistentQueue"
    static let permanentShuffle = "permanentShuffle"
    static let skipSilence = "skipSilence"
    static let audioNormalization = "audioNormalization"
    static let audioCrossfadeDuration = "audioCrossfadeDuration"
    static let autoLoadMore = "autoLoadMore"
    static let autoDownloadOnLike = "autoDownloadOnLike"
    static let autoDownloadLyrics = "autoDownloadLyrics"
    static let autoSkipNextOnError = "autoSkipNextOnError"
    static let equalizerEnabled = "equalizerEnabled"
    static let maxImageCacheSize = "maxImageCacheSize"
    static let maxSongCacheSize = "maxSongCacheSize"
    static let pauseListenHistory = "pauseListenHistory"
    static let pauseSearchHistory = "pauseSearchHistory"
    static let enableDiscordRPC = "discordRPCEnable"
    static let visitorData = "visitorData"
    static let innertubeCookie = "innertubeCookie"
    static let accountName = "accountName"
    static let accountEmail = "accountEmail"
    static let accountThumbnail = "accountThumbnail"
}

enum Prefs {
    static var defaults: UserDefaults { .standard }
    static func bool(_ key: String, _ fallback: Bool = false) -> Bool {
        defaults.object(forKey: key) as? Bool ?? fallback
    }
    static func string(_ key: String, _ fallback: String = "") -> String {
        defaults.string(forKey: key) ?? fallback
    }
    static func int(_ key: String, _ fallback: Int = 0) -> Int {
        defaults.object(forKey: key) as? Int ?? fallback
    }
}
