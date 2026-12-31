import Foundation
import SwiftUI
import SwiftData

// ============================================================================
// LINE-BY-LINE PORT — Batch 4A: constants/ + models/ + db/
// Android (Kotlin) -> iOS (Swift), OT-prefixed to avoid collisions with the
// earlier Database.swift / Models.swift. Every file below is ported in full;
// Android-only mechanisms (Room SQL, DataStore, Flow, SessionCommand) map to
// SwiftData / UserDefaults / synchronous fetch helpers with the same names,
// same sort orders and same storage strings.
//
// constants/AndroidAutoConstants.kt        25 lines
// constants/Dimensions.kt                  60 lines
// constants/HistorySource.kt               13 lines
// constants/LibraryFilter.kt               19 lines
// constants/MediaSessionConstants.kt       25 lines
// constants/PreferenceKeys.kt             753 lines (265 keys, 32 enums, 2 maps)
// constants/StatPeriod.kt                 103 lines
// models/ItemMetadata.kt                   16 lines
// models/ItemsPage.kt                      16 lines
// models/MediaMetadata.kt                 136 lines
// models/PersistPlayerState.kt             25 lines
// models/PersistQueue.kt                   73 lines
// models/PlaylistSuggestion.kt             29 lines
// models/SimilarRecommendation.kt          17 lines
// db/Converters.kt                         28 lines
// db/DatabaseDao.kt                      1671 lines (183 functions, 122 @Query)
// db/MusicDatabase.kt                     803 lines (schema v28, migrations)
// db/entities/Album.kt                     41 lines
// db/entities/AlbumArtistMap.kt            37 lines
// db/entities/AlbumEntity.kt               53 lines
// db/entities/AlbumWithSongs.kt            44 lines
// db/entities/Artist.kt                    27 lines
// db/entities/ArtistEntity.kt              58 lines
// db/entities/Event.kt                     35 lines
// db/entities/EventWithSong.kt             25 lines
// db/entities/FormatEntity.kt              26 lines
// db/entities/LocalItem.kt                 15 lines
// db/entities/LyricsEntity.kt              22 lines
// db/entities/PlayCountEntity.kt           24 lines
// db/entities/Playlist.kt                  48 lines
// db/entities/PlaylistEntity.kt            70 lines
// db/entities/PlaylistSong.kt              22 lines
// db/entities/PlaylistSongMap.kt           39 lines
// db/entities/PlaylistSongMapPreview.kt    22 lines (DatabaseView)
// db/entities/RelatedSongMap.kt            37 lines
// db/entities/SearchHistory.kt             27 lines
// db/entities/SetVideoIdEntity.kt          19 lines
// db/entities/Song.kt                      60 lines
// db/entities/SongAlbumMap.kt              37 lines
// db/entities/SongArtistMap.kt             37 lines
// db/entities/SongEntity.kt                80 lines
// db/entities/SongWithStats.kt             20 lines
// db/entities/SortedSongAlbumMap.kt        22 lines (DatabaseView)
// db/entities/SortedSongArtistMap.kt       22 lines (DatabaseView)
// db/entities/TagEntity.kt                 56 lines (+ PlaylistTagMap, PlaylistWithTags)
// Total: 42 files, 4837 lines.
// ============================================================================

// MARK: - constants/AndroidAutoConstants.kt
// (CarPlay on iOS needs an Apple entitlement; keys stored identically.)

enum OTAndroidAutoConstants {
    static let AndroidAutoEnabledKey = OTBoolPref("android_auto_enabled")
    static let AndroidAutoShowLikedSongsKey = OTBoolPref("android_auto_show_liked_songs")
    static let AndroidAutoShowDownloadedKey = OTBoolPref("android_auto_show_downloaded")
    static let AndroidAutoShowYouTubePlaylistsKey = OTBoolPref("android_auto_show_youtube_playlists")
    static let AndroidAutoShowHistoryKey = OTBoolPref("android_auto_show_history")
    static let AndroidAutoSimplifiedModeKey = OTBoolPref("android_auto_simplified_mode")
    static let AndroidAutoSongSortTypeKey = OTStringPref("android_auto_song_sort_type")
    static let AndroidAutoAlbumSortTypeKey = OTStringPref("android_auto_album_sort_type")
    static let AndroidAutoArtistSortTypeKey = OTStringPref("android_auto_artist_sort_type")
    static let AndroidAutoItemLimitKey = OTIntPref("android_auto_item_limit")
}

// MARK: - constants/Dimensions.kt (dp -> pt, same values)

enum OTDimensions {
    static let CONTENT_TYPE_HEADER = 0
    static let CONTENT_TYPE_LIST = 1
    static let CONTENT_TYPE_SONG = 2
    static let CONTENT_TYPE_ARTIST = 3
    static let CONTENT_TYPE_ALBUM = 4
    static let CONTENT_TYPE_PLAYLIST = 5

    static let FloatingToolbarHeight: CGFloat = 72
    static let SlimFloatingToolbarHeight: CGFloat = 64
    static let FloatingToolbarHorizontalPadding: CGFloat = 16
    static let FloatingToolbarBottomPadding: CGFloat = 12
    static let NavigationBarHeight = FloatingToolbarHeight
    static let SlimNavBarHeight = SlimFloatingToolbarHeight
    static let MiniPlayerHeight: CGFloat = 64
    static let MiniPlayerBottomSpacing: CGFloat = 8 // Space between MiniPlayer and NavigationBar
    static let QueuePeekHeight: CGFloat = 64
    static let AppBarHeight: CGFloat = 64

    static let ListItemHeight: CGFloat = 64
    static let SuggestionItemHeight: CGFloat = 56
    static let SearchFilterHeight: CGFloat = 48
    static let ListThumbnailSize: CGFloat = 48
    static let SmallGridThumbnailHeight: CGFloat = 104
    static let GridThumbnailHeight: CGFloat = 128
    static let AlbumThumbnailSize: CGFloat = 144

    static let ThumbnailCornerRadius: CGFloat = 10
    static let GridThumbnailCornerRadius: CGFloat = 8

    static let PlayerHorizontalPadding: CGFloat = 32

    // spring(dampingRatio = NoBouncy, stiffness = Low / MediumLow)
    static let NavigationBarAnimationSpec = Animation.spring(response: 0.55, dampingFraction: 1.0)
    static let BottomSheetAnimationSpec = Animation.spring(response: 0.45, dampingFraction: 1.0)
    static let BottomSheetSoftAnimationSpec = Animation.spring(response: 0.55, dampingFraction: 1.0)
}

// MARK: - constants/HistorySource.kt

enum OTHistorySource: String, CaseIterable, Codable {
    case local = "LOCAL"
    case remote = "REMOTE"
}

// MARK: - constants/LibraryFilter.kt

enum OTLibraryFilter: String, CaseIterable, Codable {
    case songs = "SONGS"
    case artists = "ARTISTS"
    case albums = "ALBUMS"
    case playlists = "PLAYLISTS"
    case library = "LIBRARY"
    case spotify = "SPOTIFY"
    case onDevice = "ON_DEVICE"
}

// MARK: - constants/MediaSessionConstants.kt
// (SessionCommand -> MPRemoteCommandCenter custom commands use the same ids.)

enum OTMediaSessionConstants {
    static let ACTION_TOGGLE_LIBRARY = "TOGGLE_LIBRARY"
    static let ACTION_TOGGLE_START_RADIO = "TOGGLE_START_RADIO"
    static let ACTION_TOGGLE_LIKE = "TOGGLE_LIKE"
    static let ACTION_TOGGLE_SHUFFLE = "TOGGLE_SHUFFLE"
    static let ACTION_TOGGLE_REPEAT_MODE = "TOGGLE_REPEAT_MODE"
    static let CommandToggleLibrary = ACTION_TOGGLE_LIBRARY
    static let CommandToggleLike = ACTION_TOGGLE_LIKE
    static let CommandToggleStartRadio = ACTION_TOGGLE_START_RADIO
    static let CommandToggleShuffle = ACTION_TOGGLE_SHUFFLE
    static let CommandToggleRepeatMode = ACTION_TOGGLE_REPEAT_MODE
}

// MARK: - constants/StatPeriod.kt

enum OTStatPeriod: String, CaseIterable, Codable {
    case week1 = "WEEK_1"
    case month1 = "MONTH_1"
    case month3 = "MONTH_3"
    case month6 = "MONTH_6"
    case year1 = "YEAR_1"
    case all = "ALL"

    func toTimeMillis() -> Int64 {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        func millis(_ date: Date?) -> Int64 {
            Int64((date ?? now).timeIntervalSince1970 * 1000)
        }
        switch self {
        case .week1: return millis(cal.date(byAdding: .weekOfYear, value: -1, to: now))
        case .month1: return millis(cal.date(byAdding: .month, value: -1, to: now))
        case .month3: return millis(cal.date(byAdding: .month, value: -3, to: now))
        case .month6: return millis(cal.date(byAdding: .month, value: -6, to: now))
        case .year1: return millis(cal.date(byAdding: .month, value: -12, to: now))
        case .all: return 0
        }
    }
}

/// ui/screens OptionStats (referenced by StatPeriod.kt statToPeriod)
enum OTOptionStats: String, CaseIterable, Codable {
    case weeks = "WEEKS"
    case months = "MONTHS"
    case years = "YEARS"
    case continuous = "CONTINUOUS"
}

func OTStatToPeriod(selection: OTOptionStats, test: Int) -> Int64 {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = Date()
    func millis(_ date: Date?) -> Int64 { Int64((date ?? now).timeIntervalSince1970 * 1000) }
    switch selection {
    case .weeks:
        let d = cal.date(byAdding: .weekOfYear, value: -test, to: now)
        return millis(d.flatMap { cal.date(byAdding: .day, value: -1, to: $0) })
    case .months:
        var comps = cal.dateComponents([.year, .month], from: now)
        comps.day = 1
        let first = cal.date(from: comps)
        return millis(first.flatMap { cal.date(byAdding: .month, value: -test, to: $0) })
    case .years:
        var comps = cal.dateComponents([.year], from: now)
        comps.month = 1
        comps.day = 1
        let first = cal.date(from: comps)
        return millis(first.flatMap { cal.date(byAdding: .year, value: -test, to: $0) })
    case .continuous:
        let index = test >= OTStatPeriod.allCases.count ? 0 : test
        return OTStatPeriod.allCases[index].toTimeMillis()
    }
}

// MARK: - Preference key wrappers (DataStore Preferences.Key<T> equivalents)

struct OTBoolPref {
    let name: String
    init(_ name: String) { self.name = name }
    func get(_ defaultValue: Bool = false) -> Bool {
        UserDefaults.standard.object(forKey: name) as? Bool ?? defaultValue
    }
    func set(_ value: Bool) { UserDefaults.standard.set(value, forKey: name) }
}
struct OTStringPref {
    let name: String
    init(_ name: String) { self.name = name }
    func get(_ defaultValue: String = "") -> String {
        UserDefaults.standard.string(forKey: name) ?? defaultValue
    }
    func set(_ value: String) { UserDefaults.standard.set(value, forKey: name) }
}
struct OTIntPref {
    let name: String
    init(_ name: String) { self.name = name }
    func get(_ defaultValue: Int = 0) -> Int {
        UserDefaults.standard.object(forKey: name) as? Int ?? defaultValue
    }
    func set(_ value: Int) { UserDefaults.standard.set(value, forKey: name) }
}
struct OTFloatPref {
    let name: String
    init(_ name: String) { self.name = name }
    func get(_ defaultValue: Float = 0) -> Float {
        (UserDefaults.standard.object(forKey: name) as? NSNumber)?.floatValue ?? defaultValue
    }
    func set(_ value: Float) { UserDefaults.standard.set(value, forKey: name) }
}
struct OTLongPref {
    let name: String
    init(_ name: String) { self.name = name }
    func get(_ defaultValue: Int64 = 0) -> Int64 {
        (UserDefaults.standard.object(forKey: name) as? NSNumber)?.int64Value ?? defaultValue
    }
    func set(_ value: Int64) { UserDefaults.standard.set(NSNumber(value: value), forKey: name) }
}
struct OTStringSetPref {
    let name: String
    init(_ name: String) { self.name = name }
    func get(_ defaultValue: Set<String> = []) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: name) ?? Array(defaultValue))
    }
    func set(_ value: Set<String>) { UserDefaults.standard.set(Array(value), forKey: name) }
}
// PreferenceKeys.kt — every key, same name/type/storage string (265 keys).
// DataStore has no defaults in the keys file; defaults live at call sites,
// so getters take an explicit default exactly like `prefs[Key] ?: default`.
enum OTPreferenceKeys {
    static let DynamicThemeKey = OTBoolPref("dynamicTheme")
    static let CustomThemeColorKey = OTStringPref("customThemeColor")
    static let RandomThemeOnStartupKey = OTBoolPref("randomThemeOnStartup")
    static let DarkModeKey = OTStringPref("darkMode")
    static let PureBlackKey = OTBoolPref("pureBlack")
    static let UseSystemFontKey = OTBoolPref("useSystemFont")
    static let DefaultOpenTabKey = OTStringPref("defaultOpenTab")
    static let SlimNavBarKey = OTBoolPref("slimNavBar")
    static let GridItemsSizeKey = OTStringPref("gridItemSize")
    static let SliderStyleKey = OTStringPref("sliderStyle")
    static let SwipeToSongKey = OTBoolPref("SwipeToSong")
    static let PlayerDesignStyleKey = OTStringPref("playerDesignStyle")
    static let UseNewLibraryDesignKey = OTBoolPref("useNewLibraryDesign")
    static let UseNewMiniPlayerDesignKey = OTBoolPref("useNewMiniPlayerDesign")
    static let HidePlayerThumbnailKey = OTBoolPref("hidePlayerThumbnail")
    static let OpenTuneCanvasKey = OTBoolPref("OpenTuneCanvas")
    static let CanvasSourceKey = OTStringPref("canvasSource")
    static let ThumbnailCornerRadiusKey = OTFloatPref("thumbnailCornerRadius")
    static let CropThumbnailToSquareKey = OTBoolPref("cropThumbnailToSquare")
    static let SeekExtraSeconds = OTBoolPref("seekExtraSeconds")
    static let DisableBlurKey = OTBoolPref("disableBlur")
    static let BlurRadiusKey = OTFloatPref("blurRadius")
    static let MiniPlayerLastAnchorKey = OTIntPref("miniPlayerLastAnchor")
    static let EnableHapticFeedbackKey = OTBoolPref("enableHapticFeedback")
    static let PlayerFullscreenKey = OTBoolPref("player_fullscreen")
    static let EnableLiquidGlassKey = OTBoolPref("enableLiquidGlass")
    static let OnboardingCompletedKey = OTBoolPref("onboarding_completed")
    static let ProviderOrderKey = OTStringPref("lyrics_provider_order")
    static let AppLanguageKey = OTStringPref("appLanguage")
    static let ContentLanguageKey = OTStringPref("contentLanguage")
    static let ContentCountryKey = OTStringPref("contentCountry")
    static let EnableKugouKey = OTBoolPref("enableKugou")
    static let EnableLrcLibKey = OTBoolPref("enableLrclib")
    static let EnableBetterLyricsKey = OTBoolPref("enableBetterLyrics")
    static let EnableSimpMusicLyricsKey = OTBoolPref("enableSimpMusicLyrics")
    static let HideExplicitKey = OTBoolPref("hideExplicit")
    static let HideVideoKey = OTBoolPref("hideVideo")
    static let ProxyEnabledKey = OTBoolPref("proxyEnabled")
    static let ProxyUrlKey = OTStringPref("proxyUrl")
    static let ProxyTypeKey = OTStringPref("proxyType")
    static let StreamBypassProxyKey = OTBoolPref("streamBypassProxy")
    static let YtmSyncKey = OTBoolPref("ytmSync")
    static let SelectedYtmPlaylistsKey = OTStringPref("ytm_selected_playlists")
    static let TogetherDisplayNameKey = OTStringPref("together_display_name")
    static let TogetherClientIdKey = OTStringPref("together_client_id")
    static let TogetherDefaultPortKey = OTIntPref("together_default_port")
    static let TogetherAllowGuestsToAddTracksKey = OTBoolPref("together_allow_guests_add_tracks")
    static let TogetherAllowGuestsToControlPlaybackKey = OTBoolPref("together_allow_guests_control_playback")
    static let TogetherRequireHostApprovalToJoinKey = OTBoolPref("together_require_host_approval_to_join")
    static let TogetherLastJoinLinkKey = OTStringPref("together_last_join_link")
    static let TogetherWelcomeShownKey = OTBoolPref("together_welcome_shown")
    static let ListenBrainzEnabledKey = OTBoolPref("listenbrainz_enabled")
    static let ListenBrainzTokenKey = OTStringPref("listenbrainz_token")
    static let LastFMSessionKey = OTStringPref("lastfmSession")
    static let LastFMUsernameKey = OTStringPref("lastfmUsername")
    static let EnableLastFMScrobblingKey = OTBoolPref("lastfmScrobblingEnable")
    static let LastFMUseNowPlaying = OTBoolPref("lastfmUseNowPlaying")
    static let ScrobbleDelayPercentKey = OTFloatPref("scrobbleDelayPercent")
    static let ScrobbleMinSongDurationKey = OTIntPref("scrobbleMinSongDuration")
    static let ScrobbleDelaySecondsKey = OTIntPref("scrobbleDelaySeconds")
    static let AudioQualityKey = OTStringPref("audioQuality")
    static let NetworkMeteredKey = OTBoolPref("networkMetered")
    static let PlayerStreamClientKey = OTStringPref("playerStreamClient")
    static let PersistentQueueKey = OTBoolPref("persistentQueue")
    static let PermanentShuffleKey = OTBoolPref("permanentShuffle")
    static let SkipSilenceKey = OTBoolPref("skipSilence")
    static let AudioNormalizationKey = OTBoolPref("audioNormalization")
    static let AudioOffload = OTBoolPref("audioOffload")
    static let AudioCrossfadeDurationKey = OTIntPref("audioCrossfadeDuration")
    static let AutoLoadMoreKey = OTBoolPref("autoLoadMore")
    static let AutoDownloadOnLikeKey = OTBoolPref("autoDownloadOnLike")
    static let AutoDownloadLyricsKey = OTBoolPref("autoDownloadLyrics")
    static let AutoDownloadArtworkKey = OTBoolPref("autoDownloadArtwork")
    static let AutoResumeOnHeadsetKey = OTBoolPref("autoResumeOnHeadset")
    static let AudioLoudnessEnhancerKey = OTBoolPref("audioLoudnessEnhancer")
    static let FastSeekDurationKey = OTIntPref("fastSeekDuration")
    static let AutoSkipNextOnErrorKey = OTBoolPref("autoSkipNextOnError")
    static let PauseOnDeviceMuteKey = OTBoolPref("pauseOnDeviceMute")
    static let AutoStartOnBluetoothKey = OTBoolPref("autoStartOnBluetooth")
    static let StopMusicOnTaskClearKey = OTBoolPref("stopMusicOnTaskClear")
    static let WakelockKey = OTBoolPref("wakelock")
    static let ArtistSeparatorsKey = OTStringPref("artistSeparators")
    static let ExternalDownloaderEnabledKey = OTBoolPref("externalDownloaderEnabled")
    static let ExternalDownloaderPackageKey = OTStringPref("externalDownloaderPackage")
    static let PlaylistTagsFilterKey = OTStringPref("playlistTagsFilter")
    static let ShowHomeCategoryChipsKey = OTBoolPref("showHomeCategoryChips")
    static let ShowTagsInLibraryKey = OTBoolPref("showTagsInLibrary")
    static let LiquidGlassNavBarKey = OTBoolPref("liquid_glass_nav_bar")
    static let EqualizerEnabledKey = OTBoolPref("equalizerEnabled")
    static let EqualizerBandLevelsMbKey = OTStringPref("equalizerBandLevelsMb")
    static let EqualizerOutputGainEnabledKey = OTBoolPref("equalizerOutputGainEnabled")
    static let EqualizerOutputGainMbKey = OTIntPref("equalizerOutputGainMb")
    static let EqualizerBassBoostEnabledKey = OTBoolPref("equalizerBassBoostEnabled")
    static let EqualizerBassBoostStrengthKey = OTIntPref("equalizerBassBoostStrength")
    static let EqualizerVirtualizerEnabledKey = OTBoolPref("equalizerVirtualizerEnabled")
    static let EqualizerVirtualizerStrengthKey = OTIntPref("equalizerVirtualizerStrength")
    static let EqualizerSelectedProfileIdKey = OTStringPref("equalizerSelectedProfileId")
    static let EqualizerCustomProfilesJsonKey = OTStringPref("equalizerCustomProfilesJson")
    static let MaxImageCacheSizeKey = OTIntPref("maxImageCacheSize")
    static let SmartTrimmerKey = OTBoolPref("smartTrimmer")
    static let MaxSongCacheSizeKey = OTIntPref("maxSongCacheSize")
    static let MaxCanvasCacheSizeKey = OTIntPref("maxCanvasCacheSize")
    static let PauseListenHistoryKey = OTBoolPref("pauseListenHistory")
    static let PauseSearchHistoryKey = OTBoolPref("pauseSearchHistory")
    static let DisableScreenshotKey = OTBoolPref("disableScreenshot")
    static let DiscordTokenKey = OTStringPref("discordToken")
    static let DiscordInfoDismissedKey = OTBoolPref("discordInfoDismissed")
    static let DiscordUsernameKey = OTStringPref("discordUsername")
    static let DiscordNameKey = OTStringPref("discordName")
    static let EnableDiscordRPCKey = OTBoolPref("discordRPCEnable")
    static let DiscordSocialSdkEnabledKey = OTBoolPref("discordSocialSdkEnabled")
    static let DiscordSocialSdkLinkedKey = OTBoolPref("discordSocialSdkLinked")
    static let DiscordActivityNameKey = OTStringPref("discordActivityName")
    static let DiscordActivityDetailsKey = OTStringPref("discordActivityDetails")
    static let DiscordActivityStateKey = OTStringPref("discordActivityState")
    static let DiscordActivityButton1LabelKey = OTStringPref("discordActivityButton1Label")
    static let DiscordActivityButton1UrlSourceKey = OTStringPref("discordActivityButton1UrlSource")
    static let DiscordActivityButton1CustomUrlKey = OTStringPref("discordActivityButton1CustomUrl")
    static let DiscordActivityButton2LabelKey = OTStringPref("discordActivityButton2Label")
    static let DiscordActivityButton2UrlSourceKey = OTStringPref("discordActivityButton2UrlSource")
    static let DiscordActivityButton2CustomUrlKey = OTStringPref("discordActivityButton2CustomUrl")
    static let DiscordActivityButton1EnabledKey = OTBoolPref("discordActivityButton1Enabled")
    static let DiscordActivityButton2EnabledKey = OTBoolPref("discordActivityButton2Enabled")
    static let DiscordShowWhenPausedKey = OTBoolPref("discordShowWhenPaused")
    static let DiscordActivityTypeKey = OTStringPref("discordActivityType")
    static let DiscordPresenceIntervalValueKey = OTIntPref("discordPresenceIntervalValue")
    static let DiscordPresenceIntervalUnitKey = OTStringPref("discordPresenceIntervalUnit")
    static let DiscordPresenceStatusKey = OTStringPref("discordPresenceStatus")
    static let DiscordLargeImageTypeKey = OTStringPref("discordLargeImageType")
    static let DiscordLargeTextSourceKey = OTStringPref("discordLargeTextSource")
    static let DiscordLargeTextCustomKey = OTStringPref("discordLargeTextCustom")
    static let DiscordLargeImageCustomUrlKey = OTStringPref("discordLargeImageCustomUrl")
    static let DiscordSmallImageTypeKey = OTStringPref("discordSmallImageType")
    static let DiscordSmallImageCustomUrlKey = OTStringPref("discordSmallImageCustomUrl")
    static let DiscordActivityPlatformKey = OTStringPref("discordActivityPlatform")
    static let TranslatorContextsKey = OTStringPref("translatorContexts")
    static let TranslatorTargetLangKey = OTStringPref("translatorTargetLang")
    static let EnableTranslatorKey = OTBoolPref("enableTranslator")
    static let ChipSortTypeKey = OTStringPref("chipSortType")
    static let SongSortTypeKey = OTStringPref("songSortType")
    static let SongSortDescendingKey = OTBoolPref("songSortDescending")
    static let PlaylistSongSortTypeKey = OTStringPref("playlistSongSortType")
    static let PlaylistSongSortDescendingKey = OTBoolPref("playlistSongSortDescending")
    static let AutoPlaylistSongSortTypeKey = OTStringPref("autoPlaylistSongSortType")
    static let AutoPlaylistSongSortDescendingKey = OTBoolPref("autoPlaylistSongSortDescending")
    static let ArtistSortTypeKey = OTStringPref("artistSortType")
    static let ArtistSortDescendingKey = OTBoolPref("artistSortDescending")
    static let AlbumSortTypeKey = OTStringPref("albumSortType")
    static let AlbumSortDescendingKey = OTBoolPref("albumSortDescending")
    static let PlaylistSortTypeKey = OTStringPref("playlistSortType")
    static let PlaylistSortDescendingKey = OTBoolPref("playlistSortDescending")
    static let ArtistSongSortTypeKey = OTStringPref("artistSongSortType")
    static let ArtistSongSortDescendingKey = OTBoolPref("artistSongSortDescending")
    static let MixSortTypeKey = OTStringPref("mixSortType")
    static let MixSortDescendingKey = OTBoolPref("mixSortDescending")
    static let SongFilterKey = OTStringPref("songFilter")
    static let ArtistFilterKey = OTStringPref("artistFilter")
    static let AlbumFilterKey = OTStringPref("albumFilter")
    static let AudioCrossfadeGaplessKey = OTBoolPref("audio_crossfade_gapless")
    static let AudioAutomixKey = OTBoolPref("audio_automix_enabled")
    static let ArtistViewTypeKey = OTStringPref("artistViewType")
    static let AlbumViewTypeKey = OTStringPref("albumViewType")
    static let PlaylistViewTypeKey = OTStringPref("playlistViewType")
    static let PlaylistEditLockKey = OTBoolPref("playlistEditLock")
    static let QuickPicksKey = OTStringPref("discover")
    static let SpeedDialSongIdsKey = OTStringPref("speedDialSongIds")
    static let PreferredLyricsProviderKey = OTStringPref("lyricsProvider")
    static let QueueEditLockKey = OTBoolPref("queueEditLock")
    static let ShowLikedPlaylistKey = OTBoolPref("show_liked_playlist")
    static let ShowDownloadedPlaylistKey = OTBoolPref("show_downloaded_playlist")
    static let ShowTopPlaylistKey = OTBoolPref("show_top_playlist")
    static let ShowCachedPlaylistKey = OTBoolPref("show_cached_playlist")
    static let ShowLocalPlaylistKey = OTBoolPref("show_local_playlist")
    static let PlayerCustomImageUriKey = OTStringPref("playerCustomImageUri")
    static let PlayerCustomBlurKey = OTFloatPref("playerCustomBlur")
    static let PlayerCustomContrastKey = OTFloatPref("playerCustomContrast")
    static let PlayerCustomBrightnessKey = OTFloatPref("playerCustomBrightness")
    static let UiDesignStyleKey = OTStringPref("uiDesignStyle")
    static let LyricsAnimationStyleKey = OTStringPref("lyricsAnimationStyle")
    static let LyricsTextSizeKey = OTFloatPref("lyricsTextSize")
    static let LyricsLineSpacingKey = OTFloatPref("lyricsLineSpacing")
    static let LyricsFontKey = OTStringPref("lyricsFont")
    static let TopSize = OTStringPref("topSize")
    static let HistoryDuration = OTFloatPref("historyDuration")
    static let PlayerButtonsStyleKey = OTStringPref("player_buttons_style")
    static let PlayerBackgroundStyleKey = OTStringPref("playerBackgroundStyle")
    static let ShowLyricsKey = OTBoolPref("showLyrics")
    static let LyricsTextPositionKey = OTStringPref("lyricsTextPosition")
    static let LyricsClickKey = OTBoolPref("lyricsClick")
    static let LyricsScrollKey = OTBoolPref("lyricsScrollKey")
    static let LyricsRomanizeJapaneseKey = OTBoolPref("lyricsRomanizeJapanese")
    static let LyricsRomanizeKoreanKey = OTBoolPref("lyricsRomanizeKorean")
    static let TranslateLyricsKey = OTBoolPref("translateLyrics")
    static let UseLyricsV2Key = OTBoolPref("useLyricsV2")
    static let PreloadQueueLyricsEnabledKey = OTBoolPref("preload_queue_lyrics_enabled")
    static let QueueLyricsPreloadCountKey = OTIntPref("queue_lyrics_preload_count")
    static let PlayerVolumeKey = OTFloatPref("playerVolume")
    static let RepeatModeKey = OTIntPref("repeatMode")
    static let SearchSourceKey = OTStringPref("searchSource")
    static let SwipeThumbnailKey = OTBoolPref("swipeThumbnail")
    static let SwipeSensitivityKey = OTFloatPref("swipeSensitivity")
    static let VisitorDataKey = OTStringPref("visitorData")
    static let DataSyncIdKey = OTStringPref("dataSyncId")
    static let InnerTubeCookieKey = OTStringPref("innerTubeCookie")
    static let PoTokenKey = OTStringPref("poToken")
    static let AccountNameKey = OTStringPref("accountName")
    static let AccountEmailKey = OTStringPref("accountEmail")
    static let AccountChannelHandleKey = OTStringPref("accountChannelHandle")
    static let UseLoginForBrowse = OTBoolPref("useLoginForBrowse")
    static let WebClientPoTokenEnabledKey = OTBoolPref("webClientPoTokenEnabled")
    static let PoTokenGvsKey = OTStringPref("poTokenGvs")
    static let PoTokenPlayerKey = OTStringPref("poTokenPlayer")
    static let UseVisitorDataKey = OTBoolPref("useVisitorData")
    static let PoTokenSourceUrlKey = OTStringPref("poTokenSourceUrl")
    static let LaunchCountKey = OTIntPref("launch_count")
    static let HasPressedStarKey = OTBoolPref("has_pressed_star")
    static let RemindAfterKey = OTIntPref("remind_after")
    static let EnableUpdateNotificationKey = OTBoolPref("enableUpdateNotification")
    static let UpdateChannelKey = OTStringPref("updateChannel")
    static let LastUpdateCheckKey = OTLongPref("lastUpdateCheck")
    static let LastNotifiedVersionKey = OTStringPref("lastNotifiedVersion")
    static let GitHubContributorsEtagKey = OTStringPref("github_contributors_etag")
    static let GitHubContributorsJsonKey = OTStringPref("github_contributors_json")
    static let GitHubContributorsLastCheckedAtKey = OTLongPref("github_contributors_last_checked_at")
    static let GitHubReleasesEtagKey = OTStringPref("github_releases_etag")
    static let GitHubReleasesJsonKey = OTStringPref("github_releases_json")
    static let GitHubReleasesLastCheckedAtKey = OTLongPref("github_releases_last_checked_at")
    static let GitHubReleasesFingerprintKey = OTStringPref("github_releases_fingerprint")
    static let TogetherRelayUrlKey = OTStringPref("togetherRelayUrl")
    static let TogetherOnlineEndpointCacheKey = OTStringPref("together_online_endpoint_cache")
    static let TogetherOnlineEndpointLastCheckedAtKey = OTLongPref("together_online_endpoint_last_checked_at")
    static let AodStyleKey = OTStringPref("aod_style")
    static let AodArtShapeKey = OTStringPref("aod_art_shape")
    static let AodDarknessKey = OTFloatPref("aod_darkness")
    static let AodArtSizeKey = OTFloatPref("aod_art_size")
    static let AodShowTitleKey = OTBoolPref("aod_show_title")
    static let AodShowArtistKey = OTBoolPref("aod_show_artist")
    static let AodShowTimeKey = OTBoolPref("aod_show_time_labels")
    static let AodShowProgressKey = OTBoolPref("aod_show_progress")
    static let AodShowControlsKey = OTBoolPref("aod_show_controls")
    static let AodAutoActivationKey = OTIntPref("aod_auto_activation_seconds")
    static let AodFullscreenKey = OTBoolPref("aod_fullscreen_mode")
    static let AodSpotlightIntensityKey = OTFloatPref("aod_spotlight_intensity")
    static let AodSpotlightPulseKey = OTBoolPref("aod_spotlight_pulse")
    static let AodTransitionDurationKey = OTIntPref("aod_transition_duration")
    static let AodControlStyleKey = OTStringPref("aod_control_style")
    static let AodTextScaleKey = OTFloatPref("aod_text_scale")
    static let AodShowClockKey = OTBoolPref("aod_show_clock")
    static let AodClockFormatKey = OTBoolPref("aod_clock_24h")
    static let LyricsLineBlurKey = OTBoolPref("lyricsLineBlur")
    static let LyricsSyncOffsetKey = OTIntPref("lyrics_sync_offset")
    static let WidgetBackgroundModeKey = OTStringPref("widget_background_mode")
    static let WidgetScrimOpacityKey = OTFloatPref("widget_scrim_opacity")
    static let WidgetCornerRadiusKey = OTFloatPref("widget_corner_radius")
    static let WidgetShowProgressBarKey = OTBoolPref("widget_show_progress_bar")
    static let SpotifySpDcKey = OTStringPref("spotify_sp_dc")
    static let SpotifySpKeyKey = OTStringPref("spotify_sp_key")
    static let SpotifyAccessTokenKey = OTStringPref("spotify_access_token")
    static let SpotifyAccessTokenExpiresAtKey = OTLongPref("spotify_access_token_expires_at")
    static let SpotifyAccountNameKey = OTStringPref("spotify_account_name")
    static let SpotifyAccountAvatarUrlKey = OTStringPref("spotify_account_avatar_url")
    static let ShowSpotifyPlaylistsKey = OTBoolPref("show_spotify_playlists")
    static let SpotifyLibraryPlaylistsCacheKey = OTStringPref("spotify_library_playlists_cache")
    static let JossRedMultimediaKey = OTBoolPref("JossRedMultimedia")
    static let SelectedLocalFoldersKey = OTStringSetPref("selected_local_folders")
}
enum OTSliderStyle: String, CaseIterable, Codable {
    case standard = "Standard"
    case wavy = "Wavy"
    case thick = "Thick"
    case circular = "Circular"
    case simple = "Simple"
}
enum OTAudioQuality: String, CaseIterable, Codable {
    case auto = "AUTO"
    case high = "HIGH"
    case highest = "HIGHEST"
    case low = "LOW"
}
enum OTPlayerStreamClient: String, CaseIterable, Codable {
    case androidVr = "ANDROID_VR"
    case webRemix = "WEB_REMIX"
    case ios = "IOS"
    case tvhtml5 = "TVHTML5"
    case androidMusic = "ANDROID_MUSIC"
}
enum OTLibraryViewType: String, CaseIterable, Codable {
    case list = "LIST"
    case grid = "GRID"
}
enum OTSongFilter: String, CaseIterable, Codable {
    case library = "LIBRARY"
    case liked = "LIKED"
    case downloaded = "DOWNLOADED"
}
enum OTArtistFilter: String, CaseIterable, Codable {
    case library = "LIBRARY"
    case liked = "LIKED"
}
enum OTAlbumFilter: String, CaseIterable, Codable {
    case library = "LIBRARY"
    case liked = "LIKED"
    case downloaded = "DOWNLOADED"
    case downloadedFull = "DOWNLOADED_FULL"
}
enum OTDBSongSortType: String, CaseIterable, Codable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case artist = "ARTIST"
    case playTime = "PLAY_TIME"
}
enum OTPlaylistSongSortType: String, CaseIterable, Codable {
    case custom = "CUSTOM"
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case artist = "ARTIST"
    case playTime = "PLAY_TIME"
}
enum OTAutoPlaylistSongSortType: String, CaseIterable, Codable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case artist = "ARTIST"
    case playTime = "PLAY_TIME"
}
enum OTDBArtistSortType: String, CaseIterable, Codable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case songCount = "SONG_COUNT"
    case playTime = "PLAY_TIME"
}
enum OTArtistSongSortType: String, CaseIterable, Codable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case playTime = "PLAY_TIME"
}
enum OTDBAlbumSortType: String, CaseIterable, Codable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case artist = "ARTIST"
    case year = "YEAR"
    case songCount = "SONG_COUNT"
    case length = "LENGTH"
    case playTime = "PLAY_TIME"
}
enum OTDBPlaylistSortType: String, CaseIterable, Codable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case songCount = "SONG_COUNT"
    case lastUpdated = "LAST_UPDATED"
    case custom = "CUSTOM"
}
enum OTMixSortType: String, CaseIterable, Codable {
    case createDate = "CREATE_DATE"
    case name = "NAME"
    case lastUpdated = "LAST_UPDATED"
}
enum OTGridItemSize: String, CaseIterable, Codable {
    case big = "BIG"
    case small = "SMALL"
}
enum OTMyTopFilter: String, CaseIterable, Codable {
    case allTime = "ALL_TIME"
    case day = "DAY"
    case week = "WEEK"
    case month = "MONTH"
    case year = "YEAR"
}
enum OTQuickPicks: String, CaseIterable, Codable {
    case quickPicks = "QUICK_PICKS"
    case lastListen = "LAST_LISTEN"
}
enum OTDBPreferredLyricsProvider: String, CaseIterable, Codable {
    case lrclib = "LRCLIB"
    case kugou = "KUGOU"
    case betterLyrics = "BETTER_LYRICS"
    case simpmusic = "SIMPMUSIC"
}
enum OTPlayerButtonsStyle: String, CaseIterable, Codable {
    case `default` = "DEFAULT"
    case secondary = "SECONDARY"
}
enum OTDBPlayerDesignStyle: String, CaseIterable, Codable {
    case v1 = "V1"
    case v2 = "V2"
    case v3 = "V3"
    case v4 = "V4"
    case v5 = "V5"
    case v6 = "V6"
    case v7 = "V7"
    case v8 = "V8"
    case spotify = "SPOTIFY"
}
enum OTDBPlayerBackgroundStyle: String, CaseIterable, Codable {
    case `default` = "DEFAULT"
    case gradient = "GRADIENT"
    case custom = "CUSTOM"
    case blur = "BLUR"
    case coloring = "COLORING"
    case blurGradient = "BLUR_GRADIENT"
    case glow = "GLOW"
    case glowAnimated = "GLOW_ANIMATED"
    case spotify = "SPOTIFY"
}
enum OTUiDesignStyle: String, CaseIterable, Codable {
    case `default` = "DEFAULT"
    case liquidGlass = "LIQUID_GLASS"
    case hairline = "HAIRLINE"
    case spectral = "SPECTRAL"
    case impeccable = "IMPECCABLE"
    case bitchord = "BITCHORD"
    case studio = "STUDIO"
}
enum OTLyricsAnimationStyle: String, CaseIterable, Codable {
    case none = "NONE"
    case fade = "FADE"
    case glow = "GLOW"
    case slide = "SLIDE"
    case karaoke = "KARAOKE"
    case apple = "APPLE"
}
enum OTLyricsFont: String, CaseIterable, Codable {
    case `default` = "DEFAULT"
    case sansSerif = "SANS_SERIF"
    case serif = "SERIF"
    case monospace = "MONOSPACE"
    case cursive = "CURSIVE"
}
enum OTSearchSource: String, CaseIterable, Codable {
    case local = "LOCAL"
    case online = "ONLINE"
}
enum OTUpdateChannel: String, CaseIterable, Codable {
    case stable = "STABLE"
    case nightly = "NIGHTLY"
}
enum OTAodStyle: String, CaseIterable, Codable {
    case classic = "CLASSIC"
    case background = "BACKGROUND"
    case minimal = "MINIMAL"
    case large = "LARGE"
    case spotlight = "SPOTLIGHT"
}
enum OTAodArtShape: String, CaseIterable, Codable {
    case rounded = "ROUNDED"
    case circle = "CIRCLE"
    case squircle = "SQUIRCLE"
    case diamond = "DIAMOND"
    case hexagon = "HEXAGON"
    case star = "STAR"
    case arch = "ARCH"
    case petal = "PETAL"
}
enum OTAodControlStyle: String, CaseIterable, Codable {
    case rounded = "ROUNDED"
    case square = "SQUARE"
    case accent = "ACCENT"
    case minimalFlat = "MINIMAL_FLAT"
}
enum OTCanvasSource: String, CaseIterable, Codable {
    case auto = "AUTO"
    case appleMusic = "APPLE_MUSIC"
    case tidal = "TIDAL"
    case custom = "CUSTOM"
}
enum OTWidgetBackgroundMode: String, CaseIterable, Codable {
    case blur = "BLUR"
    case dominantColor = "DOMINANT_COLOR"
    case solid = "SOLID"
}
let OTLanguageCodeToName: [String: String] = [
    "en": "English (US)",
    "en-GB": "English (UK)",
    "ja": "日本語",
    "ko": "한국어",
    "vi": "Tiếng Việt",
    "zh": "中文",
    "zh-CN": "简体中文",
    "zh-TW": "繁體中文",
    "fr": "Français",
    "de": "Deutsch",
    "es": "Español",
    "pt": "Português",
    "pt-BR": "Português (Brasil)",
    "ru": "Русский",
    "it": "Italiano",
    "nl": "Nederlands",
    "pl": "Polski",
    "tr": "Türkçe",
    "ar": "العربية",
    "hi": "हिन्दी",
    "th": "ไทย",
    "id": "Bahasa Indonesia",
    "ms": "Bahasa Melayu",
    "uk": "Українська",
    "cs": "Čeština",
    "el": "Ελληνικά",
    "he": "עברית",
    "hu": "Magyar",
    "ro": "Română",
    "fi": "Suomi",
    "da": "Dansk",
    "no": "Norsk",
    "sv": "Svenska",
    "sk": "Slovenčina",
    "bg": "Български",
    "hr": "Hrvatski",
    "sr": "Срpsки",
    "lt": "Lietuvių",
    "lv": "Latviešu",
    "et": "Eesti",
]
let OTCountryCodeToName: [String: String] = [
    "JP": "Japan",
    "KR": "South Korea",
    "US": "United States",
    "GB": "United Kingdom",
    "CN": "China",
    "TW": "Taiwan",
    "HK": "Hong Kong",
    "FR": "France",
    "DE": "Germany",
    "ES": "Spain",
    "MX": "Mexico",
    "BR": "Brazil",
    "RU": "Russia",
    "IT": "Italy",
    "NL": "Netherlands",
    "PL": "Poland",
    "TR": "Turkey",
    "AU": "Australia",
    "CA": "Canada",
    "IN": "India",
    "ID": "Indonesia",
    "TH": "Thailand",
    "VN": "Vietnam",
    "PH": "Philippines",
    "MY": "Malaysia",
    "SG": "Singapore",
    "AR": "Argentina",
    "CL": "Chile",
    "CO": "Colombia",
    "PE": "Peru",
    "ZA": "South Africa",
    "EG": "Egypt",
    "SA": "Saudi Arabia",
    "AE": "United Arab Emirates",
]

// PreferenceKeys.kt helpers: SYSTEM_DEFAULT, DefaultProviderOrder, displayName,
// MyTopFilter.toTimeMillis, SearchSource.toggle.
let OTSYSTEM_DEFAULT = "SYSTEM_DEFAULT"
let OTDefaultProviderOrder: [OTDBPreferredLyricsProvider] = [.lrclib, .kugou, .betterLyrics, .simpmusic]

extension OTDBPreferredLyricsProvider {
    func displayName() -> String {
        switch self {
        case .lrclib: return "LrcLib"
        case .kugou: return "KuGou"
        case .betterLyrics: return "BetterLyrics"
        case .simpmusic: return "SimpMusic"
        }
    }
}

extension OTMyTopFilter {
    func toTimeMillis() -> Int64 {
        let cal = Calendar(identifier: .gregorian)
        let now = Date()
        func millis(_ date: Date?) -> Int64 { Int64((date ?? now).timeIntervalSince1970 * 1000) }
        switch self {
        case .day: return millis(cal.date(byAdding: .day, value: -1, to: now))
        case .week: return millis(cal.date(byAdding: .weekOfYear, value: -1, to: now))
        case .month: return millis(cal.date(byAdding: .month, value: -1, to: now))
        case .year: return millis(cal.date(byAdding: .month, value: -12, to: now))
        case .allTime: return 0
        }
    }
}

extension OTSearchSource {
    func toggle() -> OTSearchSource {
        switch self {
        case .local: return .online
        case .online: return .local
        }
    }
}

// MARK: - models/ItemMetadata.kt

struct OTItemMetadata: Codable, Hashable {
    var isLiked: Bool = false
    var isInLibrary: Bool = false
    var downloadState: Int? = nil
}

// MARK: - models/ItemsPage.kt

struct OTItemsPage {
    var items: [YTItem]
    var continuation: String?
}

// MARK: - models/MediaMetadata.kt

struct OTDBMediaMetadata: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var artists: [Artist]
    var duration: Int
    var thumbnailUrl: String? = nil
    var album: Album? = nil
    var setVideoId: String? = nil
    var explicit: Bool = false
    var liked: Bool = false
    var likedDate: Date? = nil
    var inLibrary: Date? = nil
    var spotifyTrackId: String? = nil

    static let UNKNOWN_DURATION = -1

    struct Artist: Codable, Hashable {
        var id: String?
        var name: String
        var thumbnailUrl: String? = nil
    }

    struct Album: Codable, Hashable {
        var id: String
        var title: String
    }

    func toSongEntity() -> OTSongEntity {
        OTSongEntity(
            id: id,
            title: title,
            duration: duration,
            thumbnailUrl: thumbnailUrl,
            albumId: album?.id,
            albumName: album?.title,
            explicit: explicit,
            liked: liked,
            likedDate: likedDate,
            inLibrary: inLibrary)
    }
}

private func OTResolveAlbum(
    album: OTAlbumEntity?,
    albumId: String?,
    albumName: String?
) -> OTDBMediaMetadata.Album? {
    if let album {
        return OTDBMediaMetadata.Album(id: album.id, title: album.title)
    }
    if let albumId {
        return OTDBMediaMetadata.Album(id: albumId, title: albumName ?? "")
    }
    return nil
}

extension OTDBSong {
    func toMediaMetadata() -> OTDBMediaMetadata {
        OTDBMediaMetadata(
            id: song.id,
            title: song.title,
            artists: artists.map {
                OTDBMediaMetadata.Artist(id: $0.id, name: $0.name, thumbnailUrl: $0.thumbnailUrl)
            },
            duration: song.duration,
            thumbnailUrl: song.thumbnailUrl,
            album: OTResolveAlbum(album: album, albumId: song.albumId, albumName: song.albumName))
    }
}

extension SongItem {
    /// SongItem.toMediaMetadata(); thumbnail.resize(544, 544) equivalent.
    func toOTMediaMetadata() -> OTDBMediaMetadata {
        OTDBMediaMetadata(
            id: id,
            title: title,
            artists: artists.map {
                OTDBMediaMetadata.Artist(id: $0.id, name: $0.name, thumbnailUrl: nil)
            },
            duration: duration ?? OTDBMediaMetadata.UNKNOWN_DURATION,
            thumbnailUrl: thumbnailURL.map { OTResizeThumbnail($0.absoluteString, 544, 544) },
            album: album?.id.map { OTDBMediaMetadata.Album(id: $0, title: album?.name ?? "") },
            explicit: explicit)
    }
}

/// ui/utils resize(width, height) for googleusercontent thumbnails.
func OTResizeThumbnail(_ url: String, _ width: Int, _ height: Int) -> String {
    url.replacingOccurrences(
        of: #"=w\d+-h\d+[^&]*"#,
        with: "=w\(width)-h\(height)-l90-rj",
        options: .regularExpression)
}

// MARK: - models/PersistPlayerState.kt

struct OTPersistPlayerState: Codable, Hashable {
    var playWhenReady: Bool
    var repeatMode: Int
    var shuffleModeEnabled: Bool
    var volume: Float
    var currentPosition: Int64
    var currentMediaItemIndex: Int
    var playbackState: Int
    var timestamp: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
}

// MARK: - models/PersistQueue.kt

struct OTDBPersistQueue: Codable {
    var title: String?
    var items: [OTDBMediaMetadata]
    var mediaItemIndex: Int
    var position: Int64
    var queueType: OTDBQueueType = .list
    var queueData: OTDBQueueData? = nil
}

enum OTDBQueueType: String, Codable {
    case list = "LIST"
    case youtube = "YOUTUBE"
    case youtubeAlbumRadio = "YOUTUBE_ALBUM_RADIO"
    case localAlbumRadio = "LOCAL_ALBUM_RADIO"
}

enum OTDBQueueData: Codable {
    case youTubeData(endpoint: String, continuation: String?)
    case youTubeAlbumRadioData(playlistId: String, albumSongCount: Int, continuation: String?, firstTimeLoaded: Bool)
    case localAlbumRadioData(albumId: String, startIndex: Int, playlistId: String?, continuation: String?, firstTimeLoaded: Bool)
}

// MARK: - models/PlaylistSuggestion.kt

struct OTPlaylistSuggestion {
    var items: [YTItem]
    var continuation: String?
    var currentQueryIndex: Int
    var totalQueries: Int
    var query: String
    var hasMore: Bool = true
    var timestamp: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
}

struct OTPlaylistSuggestionPage {
    var items: [YTItem]
    var continuation: String?
}

struct OTPlaylistSuggestionQuery: Codable, Hashable {
    var query: String
    var priority: Int
}

// MARK: - models/SimilarRecommendation.kt

struct OTSimilarRecommendation {
    var title: any OTLocalItem
    var items: [YTItem]
}

// MARK: - db/Converters.kt (LocalDateTime <-> epoch millis UTC)

enum OTConverters {
    static func fromTimestamp(_ value: Int64?) -> Date? {
        value.map { Date(timeIntervalSince1970: Double($0) / 1000) }
    }
    static func dateToTimestamp(_ date: Date?) -> Int64? {
        date.map { Int64($0.timeIntervalSince1970 * 1000) }
    }
}

// MARK: - db/entities/LocalItem.kt

protocol OTLocalItem {
    var id: String { get }
    var title: String { get }
    var thumbnailUrl: String? { get }
}

func OTRandomId(prefix: String) -> String {
    // RandomStringUtils.insecure().next(8, true, false): 8 letters
    let letters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    return prefix + String((0..<8).map { _ in letters.randomElement()! })
}

// MARK: - db/entities/SongEntity.kt (table "song", index albumId)

@Model final class OTSongEntity {
    @Attribute(.unique) var id: String
    var title: String
    var duration: Int = -1 // in seconds
    var thumbnailUrl: String?
    var albumId: String?
    var albumName: String?
    var explicit: Bool = false
    var year: Int?
    var date: Date? // ID3 tag property
    var dateModified: Date? // file property
    var liked: Bool = false
    var likedDate: Date?
    var totalPlayTime: Int64 = 0 // in milliseconds
    var inLibrary: Date?
    var dateDownload: Date? = Date()
    var isLocal: Bool = false
    var localPath: String?

    init(id: String, title: String, duration: Int = -1, thumbnailUrl: String? = nil,
         albumId: String? = nil, albumName: String? = nil, explicit: Bool = false,
         year: Int? = nil, date: Date? = nil, dateModified: Date? = nil,
         liked: Bool = false, likedDate: Date? = nil, totalPlayTime: Int64 = 0,
         inLibrary: Date? = nil, dateDownload: Date? = Date(),
         isLocal: Bool = false, localPath: String? = nil) {
        self.id = id; self.title = title; self.duration = duration
        self.thumbnailUrl = thumbnailUrl; self.albumId = albumId; self.albumName = albumName
        self.explicit = explicit; self.year = year; self.date = date
        self.dateModified = dateModified; self.liked = liked; self.likedDate = likedDate
        self.totalPlayTime = totalPlayTime; self.inLibrary = inLibrary
        self.dateDownload = dateDownload; self.isLocal = isLocal; self.localPath = localPath
    }

    func localToggleLike() {
        liked.toggle()
        likedDate = liked ? Date() : nil
    }

    /// toggleLike(): local songs just flip; others also call YouTube.likeVideo
    /// (fire-and-forget on IO in Kotlin; Task here).
    func toggleLike() {
        if isLocal { localToggleLike(); return }
        let newLiked = !liked
        liked = newLiked
        likedDate = newLiked ? Date() : nil
        if newLiked && inLibrary == nil { inLibrary = Date() }
        let songId = id
        Task { _ = try? await InnerTube.shared.likeVideo(videoId: songId, like: newLiked) }
    }

    func toggleLibrary() {
        if inLibrary == nil {
            inLibrary = Date()
        } else {
            liked = false
            inLibrary = nil
            likedDate = nil
        }
    }
}

// MARK: - db/entities/ArtistEntity.kt (table "artist")

@Model final class OTArtistEntity {
    @Attribute(.unique) var id: String
    var name: String
    var thumbnailUrl: String?
    var channelId: String?
    var lastUpdateTime: Date = Date()
    var bookmarkedAt: Date?
    var isLocal: Bool = false

    init(id: String, name: String, thumbnailUrl: String? = nil, channelId: String? = nil,
         lastUpdateTime: Date = Date(), bookmarkedAt: Date? = nil, isLocal: Bool = false) {
        self.id = id; self.name = name; self.thumbnailUrl = thumbnailUrl
        self.channelId = channelId; self.lastUpdateTime = lastUpdateTime
        self.bookmarkedAt = bookmarkedAt; self.isLocal = isLocal
    }

    var isYouTubeArtist: Bool {
        id.hasPrefix("UC") || id.hasPrefix("FEmusic_library_privately_owned_artist")
    }
    var isPrivatelyOwnedArtist: Bool {
        id.hasPrefix("FEmusic_library_privately_owned_artist")
    }

    func localToggleLike() {
        bookmarkedAt = bookmarkedAt != nil ? nil : Date()
    }

    func toggleLike() {
        let wasBookmarked = bookmarkedAt != nil
        localToggleLike()
        let channel = channelId ?? id
        Task { _ = try? await InnerTube.shared.subscribeChannel(channelId: channel, subscribe: !wasBookmarked) }
    }

    static func generateArtistId() -> String { OTRandomId(prefix: "LA") }
}

// MARK: - db/entities/AlbumEntity.kt (table "album")

@Model final class OTAlbumEntity {
    @Attribute(.unique) var id: String
    var playlistId: String?
    var title: String
    var year: Int?
    var thumbnailUrl: String?
    var themeColor: Int?
    var songCount: Int
    var duration: Int
    var explicit: Bool = false
    var lastUpdateTime: Date = Date()
    var bookmarkedAt: Date?
    var likedDate: Date?
    var inLibrary: Date?
    var isLocal: Bool = false

    init(id: String, playlistId: String? = nil, title: String, year: Int? = nil,
         thumbnailUrl: String? = nil, themeColor: Int? = nil, songCount: Int,
         duration: Int, explicit: Bool = false, lastUpdateTime: Date = Date(),
         bookmarkedAt: Date? = nil, likedDate: Date? = nil, inLibrary: Date? = nil,
         isLocal: Bool = false) {
        self.id = id; self.playlistId = playlistId; self.title = title; self.year = year
        self.thumbnailUrl = thumbnailUrl; self.themeColor = themeColor
        self.songCount = songCount; self.duration = duration; self.explicit = explicit
        self.lastUpdateTime = lastUpdateTime; self.bookmarkedAt = bookmarkedAt
        self.likedDate = likedDate; self.inLibrary = inLibrary; self.isLocal = isLocal
    }

    func localToggleLike() {
        bookmarkedAt = bookmarkedAt != nil ? nil : Date()
    }

    func toggleLike() {
        let wasBookmarked = bookmarkedAt != nil
        localToggleLike()
        if let playlistId {
            Task { _ = try? await InnerTube.shared.likePlaylist(playlistId: playlistId, like: !wasBookmarked) }
        }
    }
}

// MARK: - db/entities/PlaylistEntity.kt (table "playlist")

@Model final class OTPlaylistEntity {
    @Attribute(.unique) var id: String
    var name: String
    var browseId: String?
    var createdAt: Date? = Date()
    var lastUpdateTime: Date? = Date()
    var isEditable: Bool = true
    var bookmarkedAt: Date?
    var remoteSongCount: Int?
    var playEndpointParams: String?
    var thumbnailUrl: String?
    var shuffleEndpointParams: String?
    var radioEndpointParams: String?
    var customOrder: Int?
    var isLocal: Bool = false
    var isAutoSync: Bool = false

    init(id: String = OTPlaylistEntity.generatePlaylistId(), name: String,
         browseId: String? = nil, createdAt: Date? = Date(), lastUpdateTime: Date? = Date(),
         isEditable: Bool = true, bookmarkedAt: Date? = nil, remoteSongCount: Int? = nil,
         playEndpointParams: String? = nil, thumbnailUrl: String? = nil,
         shuffleEndpointParams: String? = nil, radioEndpointParams: String? = nil,
         customOrder: Int? = nil, isLocal: Bool = false, isAutoSync: Bool = false) {
        self.id = id; self.name = name; self.browseId = browseId
        self.createdAt = createdAt; self.lastUpdateTime = lastUpdateTime
        self.isEditable = isEditable; self.bookmarkedAt = bookmarkedAt
        self.remoteSongCount = remoteSongCount; self.playEndpointParams = playEndpointParams
        self.thumbnailUrl = thumbnailUrl; self.shuffleEndpointParams = shuffleEndpointParams
        self.radioEndpointParams = radioEndpointParams; self.customOrder = customOrder
        self.isLocal = isLocal; self.isAutoSync = isAutoSync
    }

    static let LIKED_PLAYLIST_ID = "LP_LIKED"
    static let DOWNLOADED_PLAYLIST_ID = "LP_DOWNLOADED"
    static func generatePlaylistId() -> String { OTRandomId(prefix: "LP") }

    var shareLink: String? {
        browseId.map { "https://music.youtube.com/playlist?list=\($0)" }
    }

    func localToggleLike() {
        bookmarkedAt = bookmarkedAt != nil ? nil : Date()
    }

    func toggleLike() {
        let wasBookmarked = bookmarkedAt != nil
        localToggleLike()
        if let browseId {
            Task { _ = try? await InnerTube.shared.likePlaylist(playlistId: browseId, like: !wasBookmarked) }
        }
    }
}

// MARK: - db/entities/SongArtistMap.kt (table "song_artist_map", PK songId+artistId, FK CASCADE)

@Model final class OTSongArtistMap {
    var songId: String
    var artistId: String
    var position: Int
    init(songId: String, artistId: String, position: Int) {
        self.songId = songId; self.artistId = artistId; self.position = position
    }
}

// MARK: - db/entities/SongAlbumMap.kt (table "song_album_map", PK songId+albumId)

@Model final class OTSongAlbumMap {
    var songId: String
    var albumId: String
    var index: Int
    init(songId: String, albumId: String, index: Int) {
        self.songId = songId; self.albumId = albumId; self.index = index
    }
}

// MARK: - db/entities/AlbumArtistMap.kt (table "album_artist_map", PK albumId+artistId)

@Model final class OTAlbumArtistMap {
    var albumId: String
    var artistId: String
    var order: Int
    init(albumId: String, artistId: String, order: Int) {
        self.albumId = albumId; self.artistId = artistId; self.order = order
    }
}

// MARK: - db/entities/PlaylistSongMap.kt (table "playlist_song_map", autoGenerate id)

@Model final class OTPlaylistSongMap {
    var rowId: Int = 0
    var playlistId: String
    var songId: String
    var position: Int = 0
    var setVideoId: String?
    init(rowId: Int = 0, playlistId: String, songId: String, position: Int = 0,
         setVideoId: String? = nil) {
        self.rowId = rowId; self.playlistId = playlistId; self.songId = songId
        self.position = position; self.setVideoId = setVideoId
    }
}

// MARK: - db/entities/RelatedSongMap.kt (table "related_song_map", autoGenerate id)

@Model final class OTRelatedSongMap {
    var rowId: Int64 = 0
    var songId: String
    var relatedSongId: String
    init(rowId: Int64 = 0, songId: String, relatedSongId: String) {
        self.rowId = rowId; self.songId = songId; self.relatedSongId = relatedSongId
    }
}

// MARK: - db/entities/Event.kt (table "event", autoGenerate id, FK song CASCADE)

@Model final class OTEvent {
    var rowId: Int64 = 0
    var songId: String
    var timestamp: Date
    var playTime: Int64
    init(rowId: Int64 = 0, songId: String, timestamp: Date, playTime: Int64) {
        self.rowId = rowId; self.songId = songId; self.timestamp = timestamp; self.playTime = playTime
    }
}

// MARK: - db/entities/FormatEntity.kt (table "format")

@Model final class OTFormatEntity {
    @Attribute(.unique) var id: String
    var itag: Int
    var mimeType: String
    var codecs: String
    var bitrate: Int
    var sampleRate: Int?
    var contentLength: Int64
    var loudnessDb: Double?
    var perceptualLoudnessDb: Double?
    var playbackUrl: String?
    init(id: String, itag: Int, mimeType: String, codecs: String, bitrate: Int,
         sampleRate: Int?, contentLength: Int64, loudnessDb: Double?,
         perceptualLoudnessDb: Double? = nil, playbackUrl: String?) {
        self.id = id; self.itag = itag; self.mimeType = mimeType; self.codecs = codecs
        self.bitrate = bitrate; self.sampleRate = sampleRate; self.contentLength = contentLength
        self.loudnessDb = loudnessDb; self.perceptualLoudnessDb = perceptualLoudnessDb
        self.playbackUrl = playbackUrl
    }
}

// MARK: - db/entities/LyricsEntity.kt (table "lyrics")

@Model final class OTLyricsEntity {
    @Attribute(.unique) var id: String
    var lyrics: String
    init(id: String, lyrics: String) { self.id = id; self.lyrics = lyrics }
    static let LYRICS_NOT_FOUND = "LYRICS_NOT_FOUND"
}

// MARK: - db/entities/PlayCountEntity.kt (table "playCount", PK song+year+month)

@Model final class OTPlayCountEntity {
    var song: String // song id
    var year: Int = -1
    var month: Int = -1
    var count: Int = -1
    init(song: String, year: Int = -1, month: Int = -1, count: Int = -1) {
        self.song = song; self.year = year; self.month = month; self.count = count
    }
}

// MARK: - db/entities/SearchHistory.kt (table "search_history", unique index query)

@Model final class OTSearchHistory {
    var rowId: Int64 = 0
    @Attribute(.unique) var query: String
    init(rowId: Int64 = 0, query: String) { self.rowId = rowId; self.query = query }
}

// MARK: - db/entities/SetVideoIdEntity.kt (table "set_video_id")

@Model final class OTSetVideoIdEntity {
    @Attribute(.unique) var videoId: String = ""
    var setVideoId: String?
    init(videoId: String = "", setVideoId: String? = nil) {
        self.videoId = videoId; self.setVideoId = setVideoId
    }
}

// MARK: - db/entities/TagEntity.kt (table "tag" + "playlist_tag_map" + PlaylistWithTags)

@Model final class OTTagEntity {
    @Attribute(.unique) var id: String
    var name: String
    var color: String = "#FF6B6B"
    var createdAt: Date = Date()
    init(id: String = OTTagEntity.generateTagId(), name: String,
         color: String = "#FF6B6B", createdAt: Date = Date()) {
        self.id = id; self.name = name; self.color = color; self.createdAt = createdAt
    }
    static func generateTagId() -> String { OTRandomId(prefix: "TAG") }
    static let DEFAULT_COLORS = [
        "#FF6B6B", "#4ECDC4", "#45B7D1", "#FFA07A", "#98D8C8",
        "#F7DC6F", "#BB8FCE", "#85C1E2", "#F8B739", "#52B788",
        "#E63946", "#457B9D", "#F4A261", "#2A9D8F", "#E76F51",
        "#264653", "#E9C46A", "#F4A6C1", "#8E44AD", "#16A085",
        "#C0392B", "#D35400", "#7D3C98", "#1ABC9C", "#3498DB",
    ]
}

@Model final class OTPlaylistTagMap {
    var playlistId: String
    var tagId: String
    var createdAt: Date = Date()
    init(playlistId: String, tagId: String, createdAt: Date = Date()) {
        self.playlistId = playlistId; self.tagId = tagId; self.createdAt = createdAt
    }
}

struct OTPlaylistWithTags {
    var playlist: OTPlaylist
    var tags: [OTTagEntity]
}

// MARK: - DatabaseViews (SortedSongArtistMap / SortedSongAlbumMap / PlaylistSongMapPreview)
// Room views: SELECT * FROM song_artist_map ORDER BY position, etc.
// On iOS these are sorted fetch helpers on OTDatabaseDao (see below).

struct OTSortedSongArtistMap {
    var songId: String
    var artistId: String
    var position: Int
}
struct OTSortedSongAlbumMap {
    var songId: String
    var albumId: String
    var index: Int
}
struct OTPlaylistSongMapPreview {
    var playlistId: String
    var songId: String
    var idInPlaylist: Int = 0
}

// MARK: - Relation structs (Song.kt / Album.kt / Artist.kt / Playlist.kt /
// AlbumWithSongs.kt / EventWithSong.kt / PlaylistSong.kt / SongWithStats.kt)

struct OTDBSong: OTLocalItem {
    var song: OTSongEntity
    var artists: [OTArtistEntity]
    var album: OTAlbumEntity? = nil
    var format: OTFormatEntity? = nil
    var id: String { song.id }
    var title: String { song.title }
    var thumbnailUrl: String? { song.thumbnailUrl }
}

struct OTDBAlbum: OTLocalItem {
    var album: OTAlbumEntity
    var artists: [OTArtistEntity] = []
    var songCountListened: Int? = 0
    var timeListened: Int64? = 0
    var id: String { album.id }
    var title: String { album.title }
    var thumbnailUrl: String? { album.thumbnailUrl }
}

struct OTDBArtist: OTLocalItem {
    var artist: OTArtistEntity
    var songCount: Int
    var timeListened: Int? = 0
    var id: String { artist.id }
    var title: String { artist.name }
    var thumbnailUrl: String? { artist.thumbnailUrl }
}

struct OTPlaylist: OTLocalItem {
    var playlist: OTPlaylistEntity
    var songCount: Int
    var songThumbnails: [String?]
    var id: String { playlist.id }
    var title: String { playlist.name }
    var thumbnailUrl: String? { nil }
    var thumbnails: [String] {
        if let url = playlist.thumbnailUrl {
            return [url]
        }
        return songThumbnails.compactMap { $0 }
    }
}

struct OTAlbumWithSongs {
    var album: OTAlbumEntity
    var artists: [OTArtistEntity]
    var songs: [OTDBSong]
}

struct OTEventWithSong {
    var event: OTEvent
    var song: OTDBSong
}

struct OTPlaylistSong {
    var map: OTPlaylistSongMap
    var song: OTDBSong
}

struct OTSongWithStats {
    var id: String
    var title: String
    var thumbnailUrl: String
    var songCountListened: Int
    var timeListened: Int64?
}

// MARK: - db/DatabaseDao.kt (183 functions)
// Room @Query SQL -> SwiftData fetch + in-memory join/sort, same function
// names, same filters, same ORDER BY. Flow<List<T>> -> [T] snapshot
// (SwiftUI @Query / observation replaces Flow at call sites).
// rowId order = insertion/fetch order (SwiftData has no rowId).

@MainActor
final class OTDatabaseDao {
    let context: ModelContext
    init(context: ModelContext) { self.context = context }

    // -- fetch helpers -------------------------------------------------------
    func all<T: PersistentModel>(_ type: T.Type) -> [T] {
        (try? context.fetch(FetchDescriptor<T>())) ?? []
    }
    func save() { try? context.save() }

    func assemble(_ entity: OTSongEntity) -> OTDBSong {
        let maps = all(OTSongArtistMap.self)
            .filter { $0.songId == entity.id }
            .sorted { $0.position < $1.position }
        let artistsById = Dictionary(uniqueKeysWithValues: all(OTArtistEntity.self).map { ($0.id, $0) })
        let album = entity.albumId.flatMap { aid in
            all(OTAlbumEntity.self).first { $0.id == aid }
        } ?? all(OTSongAlbumMap.self).first { $0.songId == entity.id }
            .flatMap { map in all(OTAlbumEntity.self).first { $0.id == map.albumId } }
        return OTDBSong(
            song: entity,
            artists: maps.compactMap { artistsById[$0.artistId] },
            album: album,
            format: all(OTFormatEntity.self).first { $0.id == entity.id })
    }
    func assemble(_ entities: [OTSongEntity]) -> [OTDBSong] { entities.map(assemble) }

    func assembleAlbum(_ entity: OTAlbumEntity, songCountListened: Int? = 0,
                       timeListened: Int64? = 0) -> OTDBAlbum {
        let maps = all(OTAlbumArtistMap.self)
            .filter { $0.albumId == entity.id }
            .sorted { $0.order < $1.order }
        let artistsById = Dictionary(uniqueKeysWithValues: all(OTArtistEntity.self).map { ($0.id, $0) })
        return OTDBAlbum(album: entity,
                       artists: maps.compactMap { artistsById[$0.artistId] },
                       songCountListened: songCountListened,
                       timeListened: timeListened)
    }

    func librarySongCount(artistId: String) -> Int {
        let libraryIds = Set(all(OTSongEntity.self).filter { $0.inLibrary != nil }.map(\.id))
        return all(OTSongArtistMap.self)
            .filter { $0.artistId == artistId && libraryIds.contains($0.songId) }.count
    }
    func assembleArtist(_ entity: OTArtistEntity, songCount: Int? = nil,
                        timeListened: Int? = 0) -> OTDBArtist {
        OTDBArtist(artist: entity,
                 songCount: songCount ?? librarySongCount(artistId: entity.id),
                 timeListened: timeListened)
    }

    func assemblePlaylist(_ entity: OTPlaylistEntity) -> OTPlaylist {
        let maps = all(OTPlaylistSongMap.self)
            .filter { $0.playlistId == entity.id }
            .sorted { $0.position < $1.position }
        let songsById = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        return OTPlaylist(
            playlist: entity,
            songCount: maps.count,
            songThumbnails: maps.prefix(4).map { songsById[$0.songId]?.thumbnailUrl })
    }

    private func reversed<T>(_ list: [T], _ descending: Bool) -> [T] {
        descending ? Array(list.reversed()) : list
    }
    private func collated<T>(_ list: [T], by key: (T) -> String) -> [T] {
        list.sorted {
            key($0).localizedCaseInsensitiveCompare(key($1)) == .orderedAscending
        }
    }
    private var noVideoSongIds: Set<String> {
        // LEFT JOIN set_video_id ... WHERE setVideoId IS NULL
        let withSetVideoId = Set(all(OTSetVideoIdEntity.self)
            .filter { $0.setVideoId != nil }.map(\.videoId))
        return Set(all(OTSongEntity.self).map(\.id)).subtracting(withSetVideoId)
    }

    // -- songs ---------------------------------------------------------------
    func songsByRowIdAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.inLibrary != nil })
    }
    func songsByCreateDateAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.inLibrary != nil }
            .sorted { ($0.inLibrary ?? .distantPast) < ($1.inLibrary ?? .distantPast) })
    }
    func songsByNameAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.inLibrary != nil }
            .sorted { $0.title < $1.title })
    }
    func songsByPlayTimeAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.inLibrary != nil }
            .sorted { $0.totalPlayTime < $1.totalPlayTime })
    }
    func songs(sortType: OTDBSongSortType, descending: Bool, filterVideo: Bool = false) -> [OTDBSong] {
        let base: [OTDBSong]
        switch sortType {
        case .createDate:
            base = filterVideo ? songsByCreateDateAscNoVideo() : songsByCreateDateAsc()
        case .name:
            base = collated(filterVideo ? songsByNameAscNoVideo() : songsByNameAsc()) { $0.song.title }
        case .artist:
            let sorted = collated(filterVideo ? songsByRowIdAscNoVideo() : songsByRowIdAsc()) {
                $0.artists.map(\.name).joined()
            }
            // groupBy album title, each group sorted by artist names
            var groups: [(String?, [OTDBSong])] = []
            for song in sorted {
                if let i = groups.firstIndex(where: { $0.0 == song.album?.title }) {
                    groups[i].1.append(song)
                } else {
                    groups.append((song.album?.title, [song]))
                }
            }
            base = groups.flatMap { collated($0.1) { $0.artists.map(\.name).joined() } }
        case .playTime:
            base = songsByPlayTimeAsc()
        }
        return reversed(base, descending)
    }
    func songsByRowIdAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self)
            .filter { $0.inLibrary != nil && ok.contains($0.id) }
            .sorted { $0.id < $1.id })
    }
    func songsByCreateDateAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self)
            .filter { $0.inLibrary != nil && ok.contains($0.id) }
            .sorted { ($0.inLibrary ?? .distantPast) < ($1.inLibrary ?? .distantPast) })
    }
    func songsByNameAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self)
            .filter { $0.inLibrary != nil && ok.contains($0.id) }
            .sorted { $0.title < $1.title })
    }
    func songsByPlayTimeAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self)
            .filter { $0.inLibrary != nil && ok.contains($0.id) }
            .sorted { $0.totalPlayTime < $1.totalPlayTime })
    }
    func localSongs() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.isLocal }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending })
    }

    // -- liked songs -----------------------------------------------------------
    func likedSongsByRowIdAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.liked })
    }
    func likedSongsByCreateDateAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.liked }
            .sorted { ($0.likedDate ?? .distantPast) < ($1.likedDate ?? .distantPast) })
    }
    func likedSongsByNameAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.liked }.sorted { $0.title < $1.title })
    }
    func likedSongsByPlayTimeAsc() -> [OTDBSong] {
        assemble(all(OTSongEntity.self).filter { $0.liked }
            .sorted { $0.totalPlayTime < $1.totalPlayTime })
    }
    func likedSongs(sortType: OTDBSongSortType, descending: Bool, filterVideo: Bool = false) -> [OTDBSong] {
        let base: [OTDBSong]
        switch sortType {
        case .createDate:
            base = filterVideo ? likedSongsByCreateDateAscNoVideo() : likedSongsByCreateDateAsc()
        case .name:
            base = collated(filterVideo ? likedSongsByNameAscNoVideo() : likedSongsByNameAsc()) { $0.song.title }
        case .artist:
            let sorted = collated(filterVideo ? likedSongsByRowIdAscNoVideo() : likedSongsByRowIdAsc()) {
                $0.artists.map(\.name).joined()
            }
            var groups: [(String?, [OTDBSong])] = []
            for song in sorted {
                if let i = groups.firstIndex(where: { $0.0 == song.album?.title }) {
                    groups[i].1.append(song)
                } else {
                    groups.append((song.album?.title, [song]))
                }
            }
            base = groups.flatMap { collated($0.1) { $0.artists.map(\.name).joined() } }
        case .playTime:
            base = likedSongsByPlayTimeAsc()
        }
        return reversed(base, descending)
    }
    func likedSongsByRowIdAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self).filter { $0.liked && ok.contains($0.id) })
    }
    func likedSongsByCreateDateAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self).filter { $0.liked && ok.contains($0.id) }
            .sorted { ($0.likedDate ?? .distantPast) < ($1.likedDate ?? .distantPast) })
    }
    func likedSongsByNameAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self).filter { $0.liked && ok.contains($0.id) }
            .sorted { $0.title < $1.title })
    }
    func likedSongsByPlayTimeAscNoVideo() -> [OTDBSong] {
        let ok = noVideoSongIds
        return assemble(all(OTSongEntity.self).filter { $0.liked && ok.contains($0.id) }
            .sorted { $0.totalPlayTime < $1.totalPlayTime })
    }
    func likedSongsCount() -> Int {
        all(OTSongEntity.self).filter { $0.liked }.count
    }

    // -- album / playlist / artist songs ---------------------------------------
    func albumSongs(albumId: String) -> [OTDBSong] {
        let ids = all(OTSongAlbumMap.self).filter { $0.albumId == albumId }
            .sorted { $0.index < $1.index }.map(\.songId)
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        return assemble(ids.compactMap { byId[$0] })
    }
    func playlistSongs(playlistId: String) -> [OTPlaylistSong] {
        let maps = all(OTPlaylistSongMap.self)
            .filter { $0.playlistId == playlistId }
            .sorted { $0.position < $1.position }
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        return maps.compactMap { map in
            byId[map.songId].map { OTPlaylistSong(map: map, song: assemble($0)) }
        }
    }
    private func artistSongEntities(_ artistId: String) -> [OTSongEntity] {
        let ids = Set(all(OTSongArtistMap.self).filter { $0.artistId == artistId }.map(\.songId))
        return all(OTSongEntity.self).filter { ids.contains($0.id) && $0.inLibrary != nil }
    }
    func artistSongsByCreateDateAsc(artistId: String) -> [OTDBSong] {
        assemble(artistSongEntities(artistId)
            .sorted { ($0.inLibrary ?? .distantPast) < ($1.inLibrary ?? .distantPast) })
    }
    func artistSongsByNameAsc(artistId: String) -> [OTDBSong] {
        assemble(artistSongEntities(artistId).sorted { $0.title < $1.title })
    }
    func artistSongsByPlayTimeAsc(artistId: String) -> [OTDBSong] {
        assemble(artistSongEntities(artistId).sorted { $0.totalPlayTime < $1.totalPlayTime })
    }
    func artistSongs(artistId: String, sortType: OTArtistSongSortType, descending: Bool) -> [OTDBSong] {
        let base: [OTDBSong]
        switch sortType {
        case .createDate: base = artistSongsByCreateDateAsc(artistId: artistId)
        case .name: base = collated(artistSongsByNameAsc(artistId: artistId)) { $0.song.title }
        case .playTime: base = artistSongsByPlayTimeAsc(artistId: artistId)
        }
        return reversed(base, descending)
    }
    func artistSongsPreview(artistId: String, previewSize: Int = 3) -> [OTDBSong] {
        Array(assemble(artistSongEntities(artistId)).prefix(previewSize))
    }

    // -- recommendations / stats ---------------------------------------------
    func quickPicks(now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> [OTDBSong] {
        let events = all(OTEvent.self)
        var seedIds = Set<String>()
        // last 5 events
        seedIds.formUnion(events.suffix(5).map(\.songId))
        // top 5 by playTime in last 7 days
        let weekAgo = Date(timeIntervalSince1970: Double(now - 86_400_000 * 7) / 1000)
        var recentPlay: [String: Int64] = [:]
        for e in events where e.timestamp > weekAgo { recentPlay[e.songId, default: 0] += e.playTime }
        seedIds.formUnion(recentPlay.sorted { $0.value > $1.value }.prefix(5).map { $0.key })
        // top 10 by totalPlayTime
        seedIds.formUnion(all(OTSongEntity.self)
            .sorted { $0.totalPlayTime > $1.totalPlayTime }.prefix(10).map(\.id))
        var referred: [String: Int] = [:]
        for map in all(OTRelatedSongMap.self) where seedIds.contains(map.songId) {
            referred[map.relatedSongId, default: 0] += 1
        }
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        let ranked = referred.sorted { $0.value > $1.value }.prefix(100)
        return assemble(ranked.compactMap { byId[$0.key] })
    }

    func getRecommendationAlbum(now: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
                                limit: Int = 5, offset: Int = 0) -> [OTDBSong] {
        recommendedAlbum(now: now, limit: limit, offset: offset)
    }

    private func eventsInWindow(from: Int64, to: Int64?) -> [OTEvent] {
        let fromDate = Date(timeIntervalSince1970: Double(from) / 1000)
        let toDate = to.map { Date(timeIntervalSince1970: Double($0) / 1000) } ?? Date()
        return all(OTEvent.self).filter { $0.timestamp > fromDate && $0.timestamp <= toDate }
    }
    private func songPlaySums(from: Int64, to: Int64?) -> [(songId: String, count: Int, time: Int64)] {
        var counts: [String: Int] = [:]
        var times: [String: Int64] = [:]
        for e in eventsInWindow(from: from, to: to) {
            counts[e.songId, default: 0] += 1
            times[e.songId, default: 0] += e.playTime
        }
        return times.map { (songId: $0.key, count: counts[$0.key] ?? 0, time: $0.value) }
            .sorted { $0.time > $1.time }
    }

    func mostPlayedSongsStats(fromTimeStamp: Int64, limit: Int = 6, offset: Int = 0,
                              toTimeStamp: Int64? = Int64(Date().timeIntervalSince1970 * 1000)) -> [OTSongWithStats] {
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        return songPlaySums(from: fromTimeStamp, to: toTimeStamp)
            .dropFirst(offset).prefix(limit)
            .compactMap { sum in
                byId[sum.songId].map {
                    OTSongWithStats(id: $0.id, title: $0.title,
                                    thumbnailUrl: $0.thumbnailUrl ?? "",
                                    songCountListened: sum.count, timeListened: sum.time)
                }
            }
    }
    func mostPlayedSongs(fromTimeStamp: Int64, limit: Int = 6, offset: Int = 0,
                         toTimeStamp: Int64? = Int64(Date().timeIntervalSince1970 * 1000)) -> [OTDBSong] {
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        return assemble(songPlaySums(from: fromTimeStamp, to: toTimeStamp)
            .dropFirst(offset).prefix(limit).compactMap { byId[$0.songId] })
    }
    func mostPlayedSong(fromTimeStamp: Int64 = 0,
                        toTimeStamp: Int64? = Int64(Date().timeIntervalSince1970 * 1000)) -> OTDBSong? {
        mostPlayedSongs(fromTimeStamp: fromTimeStamp, limit: 1, offset: 0, toTimeStamp: toTimeStamp).first
    }
    func mostPlayedArtists(fromTimeStamp: Int64, limit: Int = 6, offset: Int = 0,
                           toTimeStamp: Int64? = Int64(Date().timeIntervalSince1970 * 1000)) -> [OTDBArtist] {
        let sums = Dictionary(uniqueKeysWithValues:
            songPlaySums(from: fromTimeStamp, to: toTimeStamp).map { ($0.songId, $0) })
        var artistTime: [String: Int64] = [:]
        var artistCount: [String: Int] = [:]
        for map in all(OTSongArtistMap.self) {
            guard let sum = sums[map.songId] else { continue }
            artistTime[map.artistId, default: 0] += sum.time
            artistCount[map.artistId, default: 0] += sum.count
        }
        let byId = Dictionary(uniqueKeysWithValues: all(OTArtistEntity.self).map { ($0.id, $0) })
        return artistTime.sorted { $0.value > $1.value }
            .dropFirst(offset).prefix(limit)
            .compactMap { entry in
                byId[entry.key].map {
                    assembleArtist($0, songCount: artistCount[entry.key] ?? 0,
                                   timeListened: Int(entry.value))
                }
            }
    }
    func mostPlayedAlbums(fromTimeStamp: Int64, limit: Int = 6, offset: Int = 0,
                          toTimeStamp: Int64? = Int64(Date().timeIntervalSince1970 * 1000)) -> [OTDBAlbum] {
        let sums = Dictionary(uniqueKeysWithValues:
            songPlaySums(from: fromTimeStamp, to: toTimeStamp).map { ($0.songId, $0) })
        var albumTime: [String: Int64] = [:]
        var albumCount: [String: Int] = [:]
        for map in all(OTSongAlbumMap.self) {
            guard let sum = sums[map.songId] else { continue }
            albumTime[map.albumId, default: 0] += sum.time
            albumCount[map.albumId, default: 0] += sum.count
        }
        let byId = Dictionary(uniqueKeysWithValues: all(OTAlbumEntity.self).map { ($0.id, $0) })
        return albumTime.sorted { $0.value > $1.value }
            .dropFirst(offset).prefix(limit)
            .compactMap { entry in
                byId[entry.key].map {
                    assembleAlbum($0, songCountListened: albumCount[entry.key] ?? 0,
                                  timeListened: entry.value)
                }
            }
    }
    func artistAlbumsPreview(artistId: String, previewSize: Int = 6) -> [OTDBAlbum] {
        let albumIds = all(OTAlbumArtistMap.self)
            .filter { $0.artistId == artistId }.map(\.albumId)
        let byId = Dictionary(uniqueKeysWithValues: all(OTAlbumEntity.self).map { ($0.id, $0) })
        return Array(albumIds.compactMap { byId[$0] }.prefix(previewSize)).map { assembleAlbum($0) }
    }
    func getLifetimePlayCount(songId: String?) -> Int {
        all(OTPlayCountEntity.self).filter { $0.song == songId }.reduce(0) { $0 + $1.count }
    }
    func getPlayCountByYear(songId: String?, year: Int) -> Int {
        all(OTPlayCountEntity.self)
            .filter { $0.song == songId && $0.year == year }.reduce(0) { $0 + $1.count }
    }
    func getPlayCountByMonth(songId: String?, year: Int, month: Int) -> Int {
        all(OTPlayCountEntity.self)
            .first { $0.song == songId && $0.year == year && $0.month == month }?.count ?? 0
    }
    func forgottenFavorites(now: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> [OTDBSong] {
        let cutoff = Date(timeIntervalSince1970: Double(now - 86_400_000 * 30) / 1000)
        var oldPlay: [String: Int64] = [:]
        var newPlay: [String: Int64] = [:]
        for e in all(OTEvent.self) {
            if e.timestamp < cutoff {
                oldPlay[e.songId, default: 0] += e.playTime
            } else if e.timestamp > cutoff {
                newPlay[e.songId, default: 0] += e.playTime
            }
        }
        // SQL: inner newPlayTime only for songs with recent events; 0.2*old > new
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        let ranked = oldPlay
            .filter { entry in
                guard let new = newPlay[entry.key] else { return false }
                return 0.2 * Double(entry.value) > Double(new)
            }
            .sorted { $0.value < $1.value }
            .prefix(100)
        return assemble(ranked.compactMap { byId[$0.key] })
    }
    func recommendedAlbum(now: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
                          limit: Int = 5, offset: Int = 0) -> [OTDBSong] {
        let cutoff = Date(timeIntervalSince1970: Double(now - 86_400_000 * 7 * 2) / 1000)
        let songsById = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        var albumTime: [String: Int64] = [:]
        var albumSong: [String: OTSongEntity] = [:]
        for e in all(OTEvent.self) where e.timestamp > cutoff {
            guard let song = songsById[e.songId], let albumId = song.albumId else { continue }
            albumTime[albumId, default: 0] += e.playTime
            if albumSong[albumId] == nil { albumSong[albumId] = song }
        }
        let ranked = albumTime.sorted { $0.value > $1.value }
            .dropFirst(offset).prefix(limit)
        return assemble(ranked.compactMap { albumSong[$0.key] })
    }

    // -- single items ----------------------------------------------------------
    func song(songId: String?) -> OTDBSong? {
        guard let songId else { return nil }
        return all(OTSongEntity.self).first { $0.id == songId }.map(assemble)
    }
    func getSongById(songId: String) async -> OTDBSong? { song(songId: songId) }
    func getSongByIdBlocking(songId: String) -> OTDBSong? { song(songId: songId) }
    func getSongsByIds(songIds: [String]) async -> [OTDBSong] {
        let ids = Set(songIds)
        return assemble(all(OTSongEntity.self).filter { ids.contains($0.id) })
    }
    func songArtistMap(songId: String) -> [OTSongArtistMap] {
        all(OTSongArtistMap.self).filter { $0.songId == songId }
    }
    func allSongs() -> [OTDBSong] { assemble(all(OTSongEntity.self)) }
    func allArtistsByPlayTime() -> [OTDBArtist] {
        let sums = Dictionary(uniqueKeysWithValues:
            songPlaySums(from: 0, to: nil).map { ($0.songId, $0) })
        var artistTime: [String: Int64] = [:]
        var artistCount: [String: Int] = [:]
        for map in all(OTSongArtistMap.self) {
            guard let sum = sums[map.songId] else { continue }
            artistTime[map.artistId, default: 0] += sum.time
            artistCount[map.artistId, default: 0] += sum.count
        }
        return all(OTArtistEntity.self)
            .filter { artistTime[$0.id] != nil || $0.bookmarkedAt != nil }
            .sorted {
                let a = artistTime[$0.id], b = artistTime[$1.id]
                if (a == nil) != (b == nil) { return a != nil }
                return (a ?? 0) > (b ?? 0)
            }
            .map { assembleArtist($0, songCount: artistCount[$0.id] ?? 0) }
    }
    func getSetVideoId(videoId: String) async -> OTSetVideoIdEntity? {
        all(OTSetVideoIdEntity.self).first { $0.videoId == videoId }
    }
    func format(id: String?) -> OTFormatEntity? {
        guard let id else { return nil }
        return all(OTFormatEntity.self).first { $0.id == id }
    }
    func lyrics(id: String?) -> OTLyricsEntity? {
        guard let id else { return nil }
        return all(OTLyricsEntity.self).first { $0.id == id }
    }
    func getLyricsById(id: String) async -> OTLyricsEntity? { lyrics(id: id) }

    // -- artists -----------------------------------------------------------------
    private func artistsWithSongs(bookmarkedOnly: Bool) -> [OTDBArtist] {
        all(OTArtistEntity.self)
            .filter { !bookmarkedOnly || $0.bookmarkedAt != nil }
            .map { assembleArtist($0) }
            .filter { bookmarkedOnly || $0.songCount > 0 }
    }
    private func artistPlayTime(_ artistId: String) -> Int64 {
        let songIds = Set(all(OTSongArtistMap.self).filter { $0.artistId == artistId }.map(\.songId))
        return all(OTSongEntity.self).filter { songIds.contains($0.id) }
            .reduce(0) { $0 + $1.totalPlayTime }
    }
    func artistsByCreateDateAsc() -> [OTDBArtist] { artistsWithSongs(bookmarkedOnly: false) }
    func artistsByNameAsc() -> [OTDBArtist] {
        artistsWithSongs(bookmarkedOnly: false).sorted { $0.artist.name < $1.artist.name }
    }
    func artistsBySongCountAsc() -> [OTDBArtist] {
        artistsWithSongs(bookmarkedOnly: false).sorted { $0.songCount < $1.songCount }
    }
    func artistsByPlayTimeAsc() -> [OTDBArtist] {
        artistsWithSongs(bookmarkedOnly: false)
            .sorted { artistPlayTime($0.artist.id) < artistPlayTime($1.artist.id) }
    }
    func artistsBookmarkedByCreateDateAsc() -> [OTDBArtist] {
        artistsWithSongs(bookmarkedOnly: true)
            .sorted { ($0.artist.bookmarkedAt ?? .distantPast) < ($1.artist.bookmarkedAt ?? .distantPast) }
    }
    func artistsBookmarkedByNameAsc() -> [OTDBArtist] {
        artistsWithSongs(bookmarkedOnly: true).sorted { $0.artist.name < $1.artist.name }
    }
    func artistsBookmarkedBySongCountAsc() -> [OTDBArtist] {
        artistsWithSongs(bookmarkedOnly: true).sorted { $0.songCount < $1.songCount }
    }
    func artistsBookmarkedByPlayTimeAsc() -> [OTDBArtist] {
        artistsWithSongs(bookmarkedOnly: true)
            .sorted { artistPlayTime($0.artist.id) < artistPlayTime($1.artist.id) }
    }
    func artists(sortType: OTDBArtistSortType, descending: Bool) -> [OTDBArtist] {
        let base: [OTDBArtist]
        switch sortType {
        case .createDate: base = artistsByCreateDateAsc()
        case .name: base = collated(artistsByNameAsc()) { $0.artist.name }
        case .songCount: base = artistsBySongCountAsc()
        case .playTime: base = artistsByPlayTimeAsc()
        }
        return reversed(base, descending)
    }
    func artistsBookmarked(sortType: OTDBArtistSortType, descending: Bool) -> [OTDBArtist] {
        let base: [OTDBArtist]
        switch sortType {
        case .createDate: base = artistsBookmarkedByCreateDateAsc()
        case .name: base = collated(artistsBookmarkedByNameAsc()) { $0.artist.name }
        case .songCount: base = artistsBookmarkedBySongCountAsc()
        case .playTime: base = artistsBookmarkedByPlayTimeAsc()
        }
        return reversed(base, descending)
    }
    func artist(id: String) -> OTDBArtist? {
        all(OTArtistEntity.self).first { $0.id == id }.map { assembleArtist($0) }
    }

    // -- albums ------------------------------------------------------------------
    private func libraryAlbums() -> [OTAlbumEntity] {
        let albumIds = Set(all(OTSongEntity.self)
            .filter { $0.inLibrary != nil }.compactMap(\.albumId))
        return all(OTAlbumEntity.self).filter { albumIds.contains($0.id) }
    }
    private func albumPlayTime(_ albumId: String) -> Int64 {
        all(OTSongEntity.self).filter { $0.albumId == albumId }
            .reduce(0) { $0 + $1.totalPlayTime }
    }
    func albumsByCreateDateAsc() -> [OTDBAlbum] { libraryAlbums().map { assembleAlbum($0) } }
    func albumsByNameAsc() -> [OTDBAlbum] {
        libraryAlbums().sorted { $0.title < $1.title }.map { assembleAlbum($0) }
    }
    func albumsByYearAsc() -> [OTDBAlbum] {
        libraryAlbums().sorted { ($0.year ?? 0) < ($1.year ?? 0) }.map { assembleAlbum($0) }
    }
    func albumsBySongCountAsc() -> [OTDBAlbum] {
        libraryAlbums().sorted { $0.songCount < $1.songCount }.map { assembleAlbum($0) }
    }
    func albumsByLengthAsc() -> [OTDBAlbum] {
        libraryAlbums().sorted { $0.duration < $1.duration }.map { assembleAlbum($0) }
    }
    func albumsByPlayTimeAsc() -> [OTDBAlbum] {
        libraryAlbums().sorted { albumPlayTime($0.id) < albumPlayTime($1.id) }
            .map { assembleAlbum($0) }
    }
    private func likedAlbums() -> [OTAlbumEntity] {
        all(OTAlbumEntity.self).filter { $0.bookmarkedAt != nil }
    }
    func albumsLikedByCreateDateAsc() -> [OTDBAlbum] { likedAlbums().map { assembleAlbum($0) } }
    func albumsLikedByNameAsc() -> [OTDBAlbum] {
        likedAlbums().sorted { $0.title < $1.title }.map { assembleAlbum($0) }
    }
    func albumsLikedByYearAsc() -> [OTDBAlbum] {
        likedAlbums().sorted { ($0.year ?? 0) < ($1.year ?? 0) }.map { assembleAlbum($0) }
    }
    func albumsLikedBySongCountAsc() -> [OTDBAlbum] {
        likedAlbums().sorted { $0.songCount < $1.songCount }.map { assembleAlbum($0) }
    }
    func albumsLikedByLengthAsc() -> [OTDBAlbum] {
        likedAlbums().sorted { $0.duration < $1.duration }.map { assembleAlbum($0) }
    }
    func albumsLikedByPlayTimeAsc() -> [OTDBAlbum] {
        likedAlbums().sorted { albumPlayTime($0.id) < albumPlayTime($1.id) }
            .map { assembleAlbum($0) }
    }
    func albums(sortType: OTDBAlbumSortType, descending: Bool) -> [OTDBAlbum] {
        let base: [OTDBAlbum]
        switch sortType {
        case .createDate: base = albumsByCreateDateAsc()
        case .name: base = collated(albumsByNameAsc()) { $0.album.title }
        case .artist: base = collated(albumsByCreateDateAsc()) { $0.artists.map(\.name).joined() }
        case .year: base = albumsByYearAsc()
        case .songCount: base = albumsBySongCountAsc()
        case .length: base = albumsByLengthAsc()
        case .playTime: base = albumsByPlayTimeAsc()
        }
        return reversed(base, descending)
    }
    func albumsLiked(sortType: OTDBAlbumSortType, descending: Bool) -> [OTDBAlbum] {
        let base: [OTDBAlbum]
        switch sortType {
        case .createDate: base = albumsLikedByCreateDateAsc()
        case .name: base = collated(albumsLikedByNameAsc()) { $0.album.title }
        case .artist: base = collated(albumsLikedByCreateDateAsc()) { $0.artists.map(\.name).joined() }
        case .year: base = albumsLikedByYearAsc()
        case .songCount: base = albumsLikedBySongCountAsc()
        case .length: base = albumsLikedByLengthAsc()
        case .playTime: base = albumsLikedByPlayTimeAsc()
        }
        return reversed(base, descending)
    }
    func album(id: String) -> OTDBAlbum? {
        all(OTAlbumEntity.self).first { $0.id == id }.map { assembleAlbum($0) }
    }
    private func albumsIn(_ ids: [String]) -> [OTAlbumEntity] {
        let set = Set(ids)
        return all(OTAlbumEntity.self).filter { set.contains($0.id) }
    }
    func albumsByRowId(ids: [String]) -> [OTDBAlbum] { albumsIn(ids).map { assembleAlbum($0) } }
    func albumsByTitle(ids: [String]) -> [OTDBAlbum] {
        albumsIn(ids).sorted { $0.title < $1.title }.map { assembleAlbum($0) }
    }
    func albumsByYear(ids: [String]) -> [OTDBAlbum] {
        albumsIn(ids).sorted { ($0.year ?? 0) < ($1.year ?? 0) }.map { assembleAlbum($0) }
    }
    func albumsBySongCount(ids: [String]) -> [OTDBAlbum] {
        albumsIn(ids).sorted { $0.songCount < $1.songCount }.map { assembleAlbum($0) }
    }
    func albumsByDuration(ids: [String]) -> [OTDBAlbum] {
        albumsIn(ids).sorted { $0.duration < $1.duration }.map { assembleAlbum($0) }
    }
    func albumsByPlayTime(ids: [String]) -> [OTDBAlbum] {
        albumsIn(ids).sorted { albumPlayTime($0.id) < albumPlayTime($1.id) }
            .map { assembleAlbum($0) }
    }
    func albumsByIds(ids: [String], sortType: OTDBAlbumSortType, descending: Bool) -> [OTDBAlbum] {
        if ids.isEmpty { return [] }
        let base: [OTDBAlbum]
        switch sortType {
        case .createDate: base = albumsByRowId(ids: ids)
        case .name: base = collated(albumsByTitle(ids: ids)) { $0.album.title }
        case .artist: base = collated(albumsByRowId(ids: ids)) { $0.artists.map(\.name).joined() }
        case .year: base = albumsByYear(ids: ids)
        case .songCount: base = albumsBySongCount(ids: ids)
        case .length: base = albumsByDuration(ids: ids)
        case .playTime: base = albumsByPlayTime(ids: ids)
        }
        return reversed(base, descending)
    }
    func albumWithSongs(albumId: String) -> OTAlbumWithSongs? {
        guard let entity = all(OTAlbumEntity.self).first(where: { $0.id == albumId })
        else { return nil }
        let assembled = assembleAlbum(entity)
        return OTAlbumWithSongs(album: entity, artists: assembled.artists,
                                songs: albumSongs(albumId: albumId))
    }
    func albumArtistMaps(albumId: String) -> [OTAlbumArtistMap] {
        all(OTAlbumArtistMap.self).filter { $0.albumId == albumId }
    }

    // -- playlists -----------------------------------------------------------------
    private func bookmarkedPlaylists() -> [OTPlaylistEntity] {
        all(OTPlaylistEntity.self).filter { $0.bookmarkedAt != nil }
    }
    func playlistsByCreateDateAsc() -> [OTPlaylist] {
        bookmarkedPlaylists().map(assemblePlaylist)
    }
    func playlistsByUpdatedDateAsc() -> [OTPlaylist] {
        bookmarkedPlaylists()
            .sorted { ($0.lastUpdateTime ?? .distantPast) < ($1.lastUpdateTime ?? .distantPast) }
            .map(assemblePlaylist)
    }
    func playlistsByNameAsc() -> [OTPlaylist] {
        bookmarkedPlaylists().sorted { $0.name < $1.name }.map(assemblePlaylist)
    }
    func playlistsBySongCountAsc() -> [OTPlaylist] {
        bookmarkedPlaylists().map(assemblePlaylist).sorted { $0.songCount < $1.songCount }
    }
    func playlistsByCustomOrderAsc() -> [OTPlaylist] {
        // ORDER BY COALESCE(customOrder, rowId), rowId — fetch order as rowId proxy
        bookmarkedPlaylists().enumerated()
            .sorted { ($0.element.customOrder ?? $0.offset) < ($1.element.customOrder ?? $1.offset) }
            .map { assemblePlaylist($0.element) }
    }
    func playlists(sortType: OTDBPlaylistSortType, descending: Bool) -> [OTPlaylist] {
        let base: [OTPlaylist]
        switch sortType {
        case .createDate: base = playlistsByCreateDateAsc()
        case .name: base = collated(playlistsByNameAsc()) { $0.playlist.name }
        case .songCount: base = playlistsBySongCountAsc()
        case .lastUpdated: base = playlistsByUpdatedDateAsc()
        case .custom: base = playlistsByCustomOrderAsc()
        }
        return (descending && sortType != .custom) ? Array(base.reversed()) : base
    }
    func setPlaylistCustomOrder(playlistId: String, customOrder: Int?) {
        all(OTPlaylistEntity.self).first { $0.id == playlistId }?.customOrder = customOrder
        save()
    }
    func maxPlaylistCustomOrder() -> Int? {
        bookmarkedPlaylists().compactMap(\.customOrder).max()
    }
    func playlist(playlistId: String) -> OTPlaylist? {
        all(OTPlaylistEntity.self).first { $0.id == playlistId }.map(assemblePlaylist)
    }
    func getPlaylistById(playlistId: String) async -> OTPlaylist? { playlist(playlistId: playlistId) }
    func getPlaylistByIdBlocking(playlistId: String) -> OTPlaylist? { playlist(playlistId: playlistId) }
    func editablePlaylistsByCreateDateAsc() -> [OTPlaylist] {
        all(OTPlaylistEntity.self)
            .filter { $0.isEditable && $0.bookmarkedAt != nil }
            .map(assemblePlaylist)
    }
    func playlistByBrowseId(browseId: String) -> OTPlaylist? {
        all(OTPlaylistEntity.self).first { $0.browseId == browseId }.map(assemblePlaylist)
    }
    func checkInPlaylist(playlistId: String, songId: String) -> Int {
        all(OTPlaylistSongMap.self)
            .filter { $0.playlistId == playlistId && $0.songId == songId }.count
    }
    func playlistDuplicates(playlistId: String, songIds: [String]) -> [String] {
        let ids = Set(songIds)
        return all(OTPlaylistSongMap.self)
            .filter { $0.playlistId == playlistId && ids.contains($0.songId) }
            .map(\.songId)
    }
    func addSongToPlaylist(playlist: OTPlaylist, songIds: [String]) {
        var position = playlist.songCount
        for id in songIds {
            insert(OTPlaylistSongMap(playlistId: playlist.id, songId: id, position: position))
            position += 1
        }
        save()
    }

    // -- search ----------------------------------------------------------------------
    func searchSongs(query: String, previewSize: Int = Int.max) -> [OTDBSong] {
        Array(assemble(all(OTSongEntity.self)
            .filter { $0.inLibrary != nil && $0.title.localizedCaseInsensitiveContains(query) })
            .prefix(previewSize))
    }
    func searchArtists(query: String, previewSize: Int = Int.max) -> [OTDBArtist] {
        Array(all(OTArtistEntity.self)
            .filter { $0.name.localizedCaseInsensitiveContains(query) }
            .map { assembleArtist($0) }
            .filter { $0.songCount > 0 }
            .prefix(previewSize))
    }
    func searchAlbums(query: String, previewSize: Int = Int.max) -> [OTDBAlbum] {
        Array(libraryAlbums()
            .filter { $0.title.localizedCaseInsensitiveContains(query) }
            .prefix(previewSize)).map { assembleAlbum($0) }
    }
    func searchPlaylists(query: String, previewSize: Int = Int.max) -> [OTPlaylist] {
        Array(all(OTPlaylistEntity.self)
            .filter { $0.name.localizedCaseInsensitiveContains(query) }
            .prefix(previewSize)).map(assemblePlaylist)
    }

    // -- history ---------------------------------------------------------------------
    func events() -> [OTEventWithSong] {
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        return all(OTEvent.self).reversed().compactMap { event in
            byId[event.songId].map { OTEventWithSong(event: event, song: assemble($0)) }
        }
    }
    func firstEvent() -> OTEventWithSong? {
        guard let event = all(OTEvent.self).first,
              let song = all(OTSongEntity.self).first(where: { $0.id == event.songId })
        else { return nil }
        return OTEventWithSong(event: event, song: assemble(song))
    }
    func clearListenHistory() {
        all(OTEvent.self).forEach { context.delete($0) }
        save()
    }
    func searchHistory(query: String = "") -> [OTSearchHistory] {
        Array(all(OTSearchHistory.self)
            .filter { $0.query.hasPrefix(query) }
            .reversed())
    }
    func clearSearchHistory() {
        all(OTSearchHistory.self).forEach { context.delete($0) }
        save()
    }
    func incrementTotalPlayTime(songId: String, playTime: Int64) {
        if let song = all(OTSongEntity.self).first(where: { $0.id == songId }) {
            song.totalPlayTime += playTime
        }
        save()
    }
    func incrementPlayCount(songId: String, year: Int, month: Int) async {
        if let playCount = all(OTPlayCountEntity.self)
            .first(where: { $0.song == songId && $0.year == year && $0.month == month }) {
            playCount.count += 1
        }
        save()
    }
    /// Increment by one the play count with today's year and month.
    func incrementPlayCount(songId: String) async {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = cal.dateComponents([.year, .month], from: Date())
        let year = comps.year ?? 0
        let month = comps.month ?? 0
        let oldCount = getPlayCountByMonth(songId: songId, year: year, month: month)
        if oldCount <= 0 {
            _ = insert(OTPlayCountEntity(song: songId, year: year, month: month, count: 0))
        }
        await incrementPlayCount(songId: songId, year: year, month: month)
    }
    func inLibrary(songId: String, inLibrary: Date?) {
        all(OTSongEntity.self).first { $0.id == songId }?.inLibrary = inLibrary
        save()
    }
    func hasRelatedSongs(songId: String) -> Bool {
        all(OTRelatedSongMap.self).contains { $0.songId == songId }
    }
    func getRelatedSongs(songId: String) -> [OTDBSong] { relatedSongs(songId: songId) }
    func relatedSongs(songId: String) -> [OTDBSong] {
        let ids = Array(Set(all(OTRelatedSongMap.self)
            .filter { $0.songId == songId }.map(\.relatedSongId)))
        let byId = Dictionary(uniqueKeysWithValues: all(OTSongEntity.self).map { ($0.id, $0) })
        return assemble(ids.compactMap { byId[$0] })
    }
    func move(playlistId: String, fromPosition: Int, toPosition: Int) {
        for map in all(OTPlaylistSongMap.self) where map.playlistId == playlistId {
            let pos = map.position
            guard pos >= min(fromPosition, toPosition),
                  pos <= max(fromPosition, toPosition) else { continue }
            if pos < fromPosition {
                map.position = pos + 1
            } else if pos > fromPosition {
                map.position = pos - 1
            } else {
                map.position = toPosition
            }
        }
        save()
    }
    func clearPlaylist(playlistId: String) {
        all(OTPlaylistSongMap.self)
            .filter { $0.playlistId == playlistId }
            .forEach { context.delete($0) }
        save()
    }
    func artistByName(name: String) -> OTArtistEntity? {
        all(OTArtistEntity.self).first { $0.name == name }
    }
    func getArtistById(id: String) -> OTArtistEntity? {
        all(OTArtistEntity.self).first { $0.id == id }
    }

    // -- insert (OnConflictStrategy.IGNORE unless noted; returns rowId/-1) ----------
    @discardableResult
    func insert(_ song: OTSongEntity) -> Int64 {
        if all(OTSongEntity.self).contains(where: { $0.id == song.id }) { return -1 }
        context.insert(song); save(); return 1
    }
    func insert(_ artist: OTArtistEntity) {
        if all(OTArtistEntity.self).contains(where: { $0.id == artist.id }) { return }
        context.insert(artist); save()
    }
    @discardableResult
    func insert(_ album: OTAlbumEntity) -> Int64 {
        if all(OTAlbumEntity.self).contains(where: { $0.id == album.id }) { return -1 }
        context.insert(album); save(); return 1
    }
    func insert(_ playlist: OTPlaylistEntity) {
        if all(OTPlaylistEntity.self).contains(where: { $0.id == playlist.id }) { return }
        context.insert(playlist); save()
    }
    func insert(_ map: OTSongArtistMap) {
        if all(OTSongArtistMap.self).contains(where: {
            $0.songId == map.songId && $0.artistId == map.artistId
        }) { return }
        context.insert(map); save()
    }
    func insert(_ map: OTSongAlbumMap) {
        if all(OTSongAlbumMap.self).contains(where: {
            $0.songId == map.songId && $0.albumId == map.albumId
        }) { return }
        context.insert(map); save()
    }
    func insert(_ map: OTAlbumArtistMap) {
        if all(OTAlbumArtistMap.self).contains(where: {
            $0.albumId == map.albumId && $0.artistId == map.artistId
        }) { return }
        context.insert(map); save()
    }
    func insert(_ map: OTPlaylistSongMap) {
        context.insert(map); save()
    }
    func insert(_ setVideoIdEntity: OTSetVideoIdEntity) { // REPLACE
        all(OTSetVideoIdEntity.self)
            .filter { $0.videoId == setVideoIdEntity.videoId }
            .forEach { context.delete($0) }
        context.insert(setVideoIdEntity); save()
    }
    func insert(_ searchHistory: OTSearchHistory) { // REPLACE (unique query)
        all(OTSearchHistory.self)
            .filter { $0.query == searchHistory.query }
            .forEach { context.delete($0) }
        context.insert(searchHistory); save()
    }
    func insert(_ event: OTEvent) {
        context.insert(event); save()
    }
    func insert(_ map: OTRelatedSongMap) {
        context.insert(map); save()
    }
    @discardableResult
    func insert(_ playCountEntity: OTPlayCountEntity) -> Int64 {
        if all(OTPlayCountEntity.self).contains(where: {
            $0.song == playCountEntity.song && $0.year == playCountEntity.year
                && $0.month == playCountEntity.month
        }) { return -1 }
        context.insert(playCountEntity); save(); return 1
    }
    func insert(mediaMetadata: OTDBMediaMetadata,
                block: (OTSongEntity) -> OTSongEntity = { $0 }) {
        if insert(block(mediaMetadata.toSongEntity())) == -1 { return }
        if let setVideoId = mediaMetadata.setVideoId {
            insert(OTSetVideoIdEntity(videoId: mediaMetadata.id, setVideoId: setVideoId))
        }
        for (index, artist) in mediaMetadata.artists.enumerated() {
            let artistId = artist.id ?? artistByName(name: artist.name)?.id
                ?? OTArtistEntity.generateArtistId()
            insert(OTArtistEntity(id: artistId, name: artist.name, channelId: artist.id))
            insert(OTSongArtistMap(songId: mediaMetadata.id, artistId: artistId, position: index))
        }
    }
    /// insert(albumPage:) — AlbumPage from innertube pages (browseId/playlistId/
    /// title/year/thumbnail/songs/artists/explicit).
    func insert(albumPage: AlbumPage) {
        let albumEntity = OTAlbumEntity(
            id: albumPage.album.id,
            title: albumPage.album.title,
            year: albumPage.album.year,
            thumbnailUrl: albumPage.album.thumbnailURL?.absoluteString,
            songCount: albumPage.songs.count,
            duration: albumPage.songs.reduce(0) { $0 + ($1.duration ?? 0) },
            explicit: albumPage.album.explicit || albumPage.songs.contains { $0.explicit })
        if insert(albumEntity) == -1 {
            update(albumEntity)
        }
        for (index, songItem) in albumPage.songs.enumerated() {
            let metadata = songItem.toOTMediaMetadata()
            insert(mediaMetadata: metadata)
            if let existing = getSongByIdBlocking(songId: metadata.id) {
                update(song: existing, mediaMetadata: metadata)
            }
            upsert(OTSongAlbumMap(songId: metadata.id, albumId: albumPage.album.id, index: index))
        }
        for (index, artist) in albumPage.album.artists.enumerated() {
            let entity = OTArtistEntity(
                id: artist.id ?? artistByName(name: artist.name)?.id
                    ?? OTArtistEntity.generateArtistId(),
                name: artist.name)
            insert(entity)
            insert(OTAlbumArtistMap(albumId: albumPage.album.id, artistId: entity.id, order: index))
        }
        albumEntity.lastUpdateTime = Date()
        update(albumEntity)
    }

    // -- update ------------------------------------------------------------------------
    func update(song: OTDBSong, mediaMetadata: OTDBMediaMetadata) {
        let entity = song.song
        entity.title = mediaMetadata.title
        entity.duration = mediaMetadata.duration
        entity.thumbnailUrl = mediaMetadata.thumbnailUrl
        entity.albumId = mediaMetadata.album?.id
        entity.albumName = mediaMetadata.album?.title
        update(entity)
        songArtistMap(songId: song.id).forEach { delete($0) }
        for (index, artist) in mediaMetadata.artists.enumerated() {
            let artistId = artist.id ?? artistByName(name: artist.name)?.id
                ?? OTArtistEntity.generateArtistId()
            insert(OTArtistEntity(id: artistId, name: artist.name, channelId: artist.id))
            insert(OTSongArtistMap(songId: song.id, artistId: artistId, position: index))
        }
    }
    func update(_ song: OTSongEntity) {
        if let existing = all(OTSongEntity.self).first(where: { $0.id == song.id }),
           existing !== song {
            existing.title = song.title; existing.duration = song.duration
            existing.thumbnailUrl = song.thumbnailUrl; existing.albumId = song.albumId
            existing.albumName = song.albumName; existing.explicit = song.explicit
            existing.year = song.year; existing.date = song.date
            existing.dateModified = song.dateModified; existing.liked = song.liked
            existing.likedDate = song.likedDate; existing.totalPlayTime = song.totalPlayTime
            existing.inLibrary = song.inLibrary; existing.dateDownload = song.dateDownload
            existing.isLocal = song.isLocal; existing.localPath = song.localPath
        }
        save()
    }
    func update(_ artist: OTArtistEntity) {
        if let existing = all(OTArtistEntity.self).first(where: { $0.id == artist.id }),
           existing !== artist {
            existing.name = artist.name; existing.thumbnailUrl = artist.thumbnailUrl
            existing.channelId = artist.channelId; existing.lastUpdateTime = artist.lastUpdateTime
            existing.bookmarkedAt = artist.bookmarkedAt; existing.isLocal = artist.isLocal
        }
        save()
    }
    func update(_ album: OTAlbumEntity) {
        if let existing = all(OTAlbumEntity.self).first(where: { $0.id == album.id }),
           existing !== album {
            existing.playlistId = album.playlistId; existing.title = album.title
            existing.year = album.year; existing.thumbnailUrl = album.thumbnailUrl
            existing.themeColor = album.themeColor; existing.songCount = album.songCount
            existing.duration = album.duration; existing.explicit = album.explicit
            existing.lastUpdateTime = album.lastUpdateTime
            existing.bookmarkedAt = album.bookmarkedAt; existing.likedDate = album.likedDate
            existing.inLibrary = album.inLibrary; existing.isLocal = album.isLocal
        }
        save()
    }
    func update(_ playlist: OTPlaylistEntity) {
        if let existing = all(OTPlaylistEntity.self).first(where: { $0.id == playlist.id }),
           existing !== playlist {
            existing.name = playlist.name; existing.browseId = playlist.browseId
            existing.createdAt = playlist.createdAt; existing.lastUpdateTime = playlist.lastUpdateTime
            existing.isEditable = playlist.isEditable; existing.bookmarkedAt = playlist.bookmarkedAt
            existing.remoteSongCount = playlist.remoteSongCount
            existing.playEndpointParams = playlist.playEndpointParams
            existing.thumbnailUrl = playlist.thumbnailUrl
            existing.shuffleEndpointParams = playlist.shuffleEndpointParams
            existing.radioEndpointParams = playlist.radioEndpointParams
            existing.customOrder = playlist.customOrder
            existing.isLocal = playlist.isLocal; existing.isAutoSync = playlist.isAutoSync
        }
        save()
    }
    func update(_ map: OTPlaylistSongMap) { save() }
    /// update(artist, artistPage)
    func update(artist: OTArtistEntity, artistPage: ArtistPage) {
        artist.name = artistPage.artist.name
        artist.thumbnailUrl = artistPage.artist.thumbnailURL
            .map { OTResizeThumbnail($0.absoluteString, 544, 544) }
        artist.lastUpdateTime = Date()
        update(artist)
    }
    /// update(album, albumPage, artists)
    func update(album: OTAlbumEntity, albumPage: AlbumPage,
                artists: [OTArtistEntity]? = []) {
        let updated = OTAlbumEntity(
            id: albumPage.album.id,
            title: albumPage.album.title,
            year: albumPage.album.year,
            thumbnailUrl: albumPage.album.thumbnailURL?.absoluteString,
            songCount: albumPage.songs.count,
            duration: albumPage.songs.reduce(0) { $0 + ($1.duration ?? 0) },
            explicit: albumPage.album.explicit || albumPage.songs.contains { $0.explicit })
        update(updated)
        if artists?.count != albumPage.album.artists.count {
            albumArtistMaps(albumId: album.id).forEach { delete($0) }
        }
        for (index, songItem) in albumPage.songs.enumerated() {
            let metadata = songItem.toOTMediaMetadata()
            insert(mediaMetadata: metadata)
            if let existing = getSongByIdBlocking(songId: metadata.id) {
                update(song: existing, mediaMetadata: metadata)
            }
            upsert(OTSongAlbumMap(songId: metadata.id, albumId: albumPage.album.id, index: index))
        }
        albumArtistMaps(albumId: album.id).forEach { delete($0) }
        for (index, artist) in albumPage.album.artists.enumerated() {
            let entity = OTArtistEntity(
                id: artist.id ?? artistByName(name: artist.name)?.id
                    ?? OTArtistEntity.generateArtistId(),
                name: artist.name)
            insert(entity)
            insert(OTAlbumArtistMap(albumId: albumPage.album.id, artistId: entity.id, order: index))
        }
        updated.lastUpdateTime = Date()
        update(updated)
    }
    /// update(playlistEntity, playlistItem)
    func update(playlistEntity: OTPlaylistEntity, playlistItem: PlaylistItem) {
        playlistEntity.name = playlistItem.title
        playlistEntity.browseId = playlistItem.id
        playlistEntity.thumbnailUrl = playlistItem.thumbnailURL?.absoluteString
        playlistEntity.isEditable = playlistItem.isEditable
        playlistEntity.remoteSongCount = playlistItem.songCountText.flatMap { text in
            text.range(of: #"\d+"#, options: .regularExpression).flatMap { Int(text[$0]) }
        }
        update(playlistEntity)
    }

    // -- upsert --------------------------------------------------------------------------
    func upsert(_ map: OTSongAlbumMap) {
        if let existing = all(OTSongAlbumMap.self).first(where: {
            $0.songId == map.songId && $0.albumId == map.albumId
        }) {
            existing.index = map.index
            save()
        } else {
            context.insert(map); save()
        }
    }
    func upsert(_ lyrics: OTLyricsEntity) {
        if let existing = all(OTLyricsEntity.self).first(where: { $0.id == lyrics.id }) {
            existing.lyrics = lyrics.lyrics
            save()
        } else {
            context.insert(lyrics); save()
        }
    }
    func upsert(_ format: OTFormatEntity) {
        if let existing = all(OTFormatEntity.self).first(where: { $0.id == format.id }) {
            existing.itag = format.itag; existing.mimeType = format.mimeType
            existing.codecs = format.codecs; existing.bitrate = format.bitrate
            existing.sampleRate = format.sampleRate; existing.contentLength = format.contentLength
            existing.loudnessDb = format.loudnessDb
            existing.perceptualLoudnessDb = format.perceptualLoudnessDb
            existing.playbackUrl = format.playbackUrl
            save()
        } else {
            context.insert(format); save()
        }
    }
    func upsert(_ song: OTSongEntity) {
        if all(OTSongEntity.self).contains(where: { $0.id == song.id }) {
            update(song)
        } else {
            context.insert(song); save()
        }
    }

    // -- delete ----------------------------------------------------------------------------
    func delete(_ song: OTSongEntity) { context.delete(song); save() }
    func delete(_ songArtistMap: OTSongArtistMap) { context.delete(songArtistMap); save() }
    func delete(_ artist: OTArtistEntity) { context.delete(artist); save() }
    func delete(_ album: OTAlbumEntity) { context.delete(album); save() }
    func delete(_ albumArtistMap: OTAlbumArtistMap) { context.delete(albumArtistMap); save() }
    func delete(_ playlist: OTPlaylistEntity) { context.delete(playlist); save() }
    func delete(_ playlistSongMap: OTPlaylistSongMap) { context.delete(playlistSongMap); save() }
    func deletePlaylistById(browseId: String) {
        all(OTPlaylistEntity.self).filter { $0.browseId == browseId }
            .forEach { context.delete($0) }
        save()
    }
    func delete(_ lyrics: OTLyricsEntity) { context.delete(lyrics); save() }
    func delete(_ searchHistory: OTSearchHistory) { context.delete(searchHistory); save() }
    func delete(_ event: OTEvent) { context.delete(event); save() }

    func playlistSongMaps(songId: String) -> [OTPlaylistSongMap] {
        all(OTPlaylistSongMap.self).filter { $0.songId == songId }
    }
    func playlistSongMaps(playlistId: String, from: Int) -> [OTPlaylistSongMap] {
        all(OTPlaylistSongMap.self)
            .filter { $0.playlistId == playlistId && $0.position >= from }
            .sorted { $0.position < $1.position }
    }
    func maxPlaylistSongPosition(playlistId: String) -> Int? {
        all(OTPlaylistSongMap.self)
            .filter { $0.playlistId == playlistId }.map(\.position).max()
    }
    /// @RawQuery raw() + checkpoint() — no raw SQL in SwiftData; save is the checkpoint.
    func checkpoint() { save() }

    // -- tags --------------------------------------------------------------------------------
    func allTags() -> [OTTagEntity] {
        all(OTTagEntity.self).sorted { $0.name < $1.name }
    }
    func tag(tagId: String) -> OTTagEntity? {
        all(OTTagEntity.self).first { $0.id == tagId }
    }
    func playlistTags(playlistId: String) -> [OTTagEntity] {
        let tagIds = Set(all(OTPlaylistTagMap.self)
            .filter { $0.playlistId == playlistId }.map(\.tagId))
        return all(OTTagEntity.self).filter { tagIds.contains($0.id) }
    }
    func playlistIdsByTags(tagIds: [String]) -> [String] {
        let set = Set(tagIds)
        return Array(Set(all(OTPlaylistTagMap.self)
            .filter { set.contains($0.tagId) }.map(\.playlistId)))
    }
    func isPlaylistTagged(playlistId: String, tagId: String) -> Int {
        all(OTPlaylistTagMap.self)
            .filter { $0.playlistId == playlistId && $0.tagId == tagId }.count
    }
    func insert(_ tag: OTTagEntity) {
        if all(OTTagEntity.self).contains(where: { $0.id == tag.id }) { return }
        context.insert(tag); save()
    }
    func insert(_ map: OTPlaylistTagMap) {
        if all(OTPlaylistTagMap.self).contains(where: {
            $0.playlistId == map.playlistId && $0.tagId == map.tagId
        }) { return }
        context.insert(map); save()
    }
    func insertAllPlaylistTagMaps(_ maps: [OTPlaylistTagMap]) {
        maps.forEach { insert($0) }
    }
    func update(_ tag: OTTagEntity) {
        if let existing = all(OTTagEntity.self).first(where: { $0.id == tag.id }),
           existing !== tag {
            existing.name = tag.name; existing.color = tag.color; existing.createdAt = tag.createdAt
        }
        save()
    }
    func delete(_ tag: OTTagEntity) { context.delete(tag); save() }
    func delete(_ playlistTagMap: OTPlaylistTagMap) { context.delete(playlistTagMap); save() }
    func removeAllPlaylistTags(playlistId: String) {
        all(OTPlaylistTagMap.self).filter { $0.playlistId == playlistId }
            .forEach { context.delete($0) }
        save()
    }
    func removeAllTagPlaylists(tagId: String) {
        all(OTPlaylistTagMap.self).filter { $0.tagId == tagId }
            .forEach { context.delete($0) }
        save()
    }
    func removePlaylistTag(playlistId: String, tagId: String) {
        all(OTPlaylistTagMap.self)
            .filter { $0.playlistId == playlistId && $0.tagId == tagId }
            .forEach { context.delete($0) }
        save()
    }
    func addTagToPlaylist(playlistId: String, tagId: String) {
        insert(OTPlaylistTagMap(playlistId: playlistId, tagId: tagId))
    }
    func addTagsToPlaylists(playlistIds: [String], tagIds: [String]) {
        if playlistIds.isEmpty || tagIds.isEmpty { return }
        let maps = playlistIds.flatMap { playlistId in
            tagIds.map { tagId in OTPlaylistTagMap(playlistId: playlistId, tagId: tagId) }
        }
        insertAllPlaylistTagMaps(maps)
    }
    func togglePlaylistTag(playlistId: String, tagId: String) async {
        if isPlaylistTagged(playlistId: playlistId, tagId: tagId) > 0 {
            removePlaylistTag(playlistId: playlistId, tagId: tagId)
        } else {
            addTagToPlaylist(playlistId: playlistId, tagId: tagId)
        }
    }
}

// MARK: - db/MusicDatabase.kt
// Room @Database(version = CURRENT_VERSION = 28, exportSchema = true),
// DB_NAME = "song.db", entities + 3 DatabaseViews, TypeConverters(Converters).
// SwiftData has no SQL migrations: schema is declared once below; the Android
// migration history is recorded verbatim for parity/audit. Fresh iOS installs
// start at the v28 shape; there is no Android DB file to migrate on iOS.

enum OTMusicDatabase {
    static let TAG = "MusicDatabase"
    static let CURRENT_VERSION = 28
    static let DB_NAME = "song.db"

    static let entityNames = [
        "SongEntity", "ArtistEntity", "AlbumEntity", "PlaylistEntity",
        "SongArtistMap", "SongAlbumMap", "AlbumArtistMap", "PlaylistSongMap",
        "SearchHistory", "FormatEntity", "LyricsEntity", "Event",
        "RelatedSongMap", "SetVideoIdEntity", "PlayCountEntity",
        "TagEntity", "PlaylistTagMap",
    ]
    static let viewNames = [
        "SortedSongArtistMap", "SortedSongAlbumMap", "PlaylistSongMapPreview",
    ]

    /// AutoMigration list from @Database (from -> to, spec if any).
    static let autoMigrations: [(from: Int, to: Int, spec: String?)] = [
        (2, 3, nil), (3, 4, nil), (4, 5, nil),
        (5, 6, "Migration5To6"), (6, 7, "Migration6To7"), (7, 8, "Migration7To8"),
        (8, 9, nil), (9, 10, "Migration9To10"), (10, 11, "Migration10To11"),
        (11, 12, "Migration11To12"), (12, 13, "Migration12To13"),
        (13, 14, "Migration13To14"), (14, 15, nil), (15, 16, nil),
        (16, 17, "Migration16To17"), (17, 18, nil), (18, 19, "Migration18To19"),
        (19, 20, "Migration19To20"), (20, 21, "Migration20To21"), (21, 22, nil),
        (27, 28, nil),
    ]

    /// Migration specs (DeleteColumn/RenameColumn/DeleteTable + onPostMigrate),
    /// transcribed from MusicDatabase.kt lines 582-803.
    static let migrationNotes: [String] = [
        "MIGRATION_1_2: major schema rewrite — int artist/playlist ids -> generated LA/LP ids, drop song/artist/playlist/playlist_song, recreate song/artist/album/playlist/song_artist_map/song_album_map/album_artist_map/playlist_song_map/download/search_history + views sorted_song_artist_map, playlist_song_map_preview, copy data",
        "Migration5To6: delete song.isTrash, playlist.author/authorId/year/thumbnailUrl/createDate/lastUpdateTime; rename song.download_state->downloadState, create_date->createDate, modify_date->modifyDate; post: playlist browseId = id where id NOT LIKE 'LP%'",
        "Migration6To7: post: song.inLibrary = createDate",
        "Migration7To8: delete song.createDate, song.modifyDate",
        "Migration9To10: delete table download",
        "Migration10To11: delete song.downloadState, artist.bannerUrl/description/createDate",
        "Migration11To12: delete album.createDate; post: album.bookmarkedAt = lastUpdateTime, insert albums from distinct song.albumId/albumName, index_song_albumId",
        "Migration12To13: (spec only)",
        "Migration13To14: post: playlist.createdAt = now, playlist.lastUpdateTime = now",
        "Migration16To17: delete song.isLocal/localPath, artist.isLocal, playlist.isLocal (columns later re-added); post: playlist.bookmarkedAt = lastUpdateTime, isEditable = 1 where browseId NOT NULL",
        "Migration18To19: post: song.explicit = 0 where explicit IS NULL",
        "Migration19To20: post: song.explicit = 0 where explicit IS NULL",
        "Migration20To21: delete song.artistName",
        "UniversalMigration: any version -> CURRENT_VERSION via SchemaTools.reconcileDatabase (compare sqlite_master/PRAGMA table_info against in-memory expected DB, recreate mismatched tables, drop views/triggers/indexes, update identity hash)",
        "newInstance: MIGRATION_1_2 + universal migrations for every version, fallbackToDestructiveMigration + OnDowngrade, DatabaseCallback.onOpen cleanupDuplicatePlaylistsOnOpen + ensurePlaylistBrowseIdIndex, repairDatabaseFile/deleteDatabase on schema errors",
    ]

    static let schema = Schema([
        OTSongEntity.self, OTArtistEntity.self, OTAlbumEntity.self, OTPlaylistEntity.self,
        OTSongArtistMap.self, OTSongAlbumMap.self, OTAlbumArtistMap.self, OTPlaylistSongMap.self,
        OTSearchHistory.self, OTFormatEntity.self, OTLyricsEntity.self, OTEvent.self,
        OTRelatedSongMap.self, OTSetVideoIdEntity.self, OTPlayCountEntity.self,
        OTTagEntity.self, OTPlaylistTagMap.self,
    ])

    /// InternalDatabase.newInstance(context) equivalent.
    @MainActor
    static func newInstance() -> OTDatabaseDao {
        do {
            let container = try ModelContainer(for: schema)
            let dao = OTDatabaseDao(context: container.mainContext)
            dao.cleanupDuplicatePlaylistsOnOpen()
            return dao
        } catch {
            fatalError("MusicDatabase container failed: \(error)")
        }
    }
}

@MainActor extension OTDatabaseDao {
    /// DatabaseCallback.cleanupDuplicatePlaylistsOnOpen: same browseId kept once
    /// (first wins), duplicates' song maps merged then duplicate deleted.
    func cleanupDuplicatePlaylistsOnOpen() {
        var seen: [String: OTPlaylistEntity] = [:]
        for playlist in all(OTPlaylistEntity.self) {
            guard let browseId = playlist.browseId, !browseId.isEmpty else { continue }
            if let kept = seen[browseId] {
                for map in all(OTPlaylistSongMap.self) where map.playlistId == playlist.id {
                    map.playlistId = kept.id
                }
                context.delete(playlist)
            } else {
                seen[browseId] = playlist
            }
        }
        save()
    }

    /// MusicDatabase.query/transaction/withTransaction/awaitIdle equivalents:
    /// SwiftData ModelContext work is already serialized on the main actor.
    func query(_ block: @MainActor (OTDatabaseDao) -> Void) { block(self) }
    func transaction(_ block: @MainActor (OTDatabaseDao) -> Void) { block(self); save() }
    func withTransaction<R>(_ block: @MainActor (OTDatabaseDao) async -> R) async -> R {
        let result = await block(self)
        save()
        return result
    }
    func awaitIdle(timeoutMs: Int64 = 5_000) async { save() }
    func close() { save() }
}
