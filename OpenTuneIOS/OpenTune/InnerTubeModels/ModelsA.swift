import Foundation

// LINE-BY-LINE port Batch 1A: innertube models (top-level .kt only).
// Source dir: full-src/innertube/src/main/kotlin/com/arturo254/opentune/innertube/models/
// Kotlin files ported (45 files, 1938 lines):
//   SearchSuggestions.kt (12), AccountInfo.kt (14), Icon.kt (14),
//   YouTubeLocale.kt (15), PlaylistDeleteBody.kt (16),
//   MusicDescriptionShelfRenderer.kt (17), MusicPlaylistShelfRenderer.kt (17),
//   Badges.kt (19), MediaInfo.kt (20), ReturnYouTubeDislikeResponse.kt (20),
//   Button.kt (22), SubscriptionButton.kt (22), ContinuationItemRenderer.kt (23),
//   Thumbnails.kt (23), AutomixPreviewVideoRenderer.kt (24), Continuation.kt (25),
//   PlaylistPanelVideoRenderer.kt (25), SearchSuggestionsSectionRenderer.kt (26),
//   MusicNavigationButtonRenderer.kt (27), PlaylistPanelRenderer.kt (27),
//   ResponseContext.kt (27), MusicResponsiveHeaderRenderer.kt (30),
//   MusicQueueRenderer.kt (31), GridRenderer.kt (32), NavigationEndpoint.kt (32),
//   Tabs.kt (32), TwoColumnBrowseResultsRenderer.kt (32), MusicShelfRenderer.kt (33),
//   ThumbnailRenderer.kt (35), MusicCardShelfRenderer.kt (36),
//   MusicCarouselShelfRenderer.kt (37), MusicEditablePlaylistDetailHeaderRenderer.kt (41),
//   Context.kt (48), Runs.kt (49), Menu.kt (57), MusicTwoRowItemRenderer.kt (58),
//   SectionListRenderer.kt (70), MusicResponsiveListItemRenderer.kt (83),
//   Endpoint.kt (112), YTItem.kt (134), YouTubeDataPage.kt (188),
//   YouTubeClient.kt (333)
// Conventions: type names prefixed OT to avoid collisions with existing app
// models (SongItem/AlbumItem/.../AccountInfo already exist); property names =
// Kotlin names = @SerialName values. @JsonNames alternates noted in comments
// and handled with custom init(from:) where decoding matters. Kotlin
// `data class` -> struct Codable Hashable; sealed class -> protocol + structs
// (Endpoint) / protocol + conforming structs (YTItem). Nested Kotlin classes
// stay nested in Swift.

// MARK: - SearchSuggestions.kt

struct OTSearchSuggestions: Codable, Hashable {
    var queries: [String]
    var recommendedItems: [OTYTItemBox]
}

// MARK: - AccountInfo.kt

struct OTAccountInfo: Codable, Hashable {
    var name: String
    var email: String?
    var channelHandle: String?
    var thumbnailUrl: String?
}

// MARK: - Icon.kt

struct OTIcon: Codable, Hashable {
    var iconType: String
}

// MARK: - YouTubeLocale.kt

struct OTYouTubeLocale: Codable, Hashable {
    var gl: String // geolocation
    var hl: String // host language
}

// MARK: - PlaylistDeleteBody.kt (package models.body in Kotlin, file lives in models/)

struct OTPlaylistDeleteBody: Codable, Hashable {
    var context: OTContext
    var playlistId: String
}

// MARK: - MusicDescriptionShelfRenderer.kt

struct OTMusicDescriptionShelfRenderer: Codable, Hashable {
    var header: OTRuns?
    var subheader: OTRuns?
    var description: OTRuns
    var footer: OTRuns?
}

// MARK: - MusicPlaylistShelfRenderer.kt

struct OTMusicPlaylistShelfRenderer: Codable, Hashable {
    var playlistId: String?
    var contents: [OTMusicShelfRenderer.Content] = []
    var collapsedItemCount: Int?
    var continuations: [OTContinuation]?
}

// MARK: - Badges.kt

struct OTBadges: Codable, Hashable {
    var musicInlineBadgeRenderer: MusicInlineBadgeRenderer?

    struct MusicInlineBadgeRenderer: Codable, Hashable {
        var icon: OTIcon
    }

    /// Helper mirroring usage across Kotlin (explicit badge check).
    var isExplicit: Bool {
        musicInlineBadgeRenderer?.icon.iconType == "MUSIC_EXPLICIT_BADGE"
    }
}

// MARK: - MediaInfo.kt

struct OTMediaInfo: Codable, Hashable {
    var videoId: String
    var title: String?
    var author: String?
    var authorId: String?
    var authorThumbnail: String?
    var description: String?
    var uploadDate: String?
    var subscribers: String?
    var viewCount: Int?
    var like: Int?
    var dislike: Int?
}

// MARK: - ReturnYouTubeDislikeResponse.kt

struct OTReturnYouTubeDislikeResponse: Codable, Hashable {
    var id: String?
    var dateCreated: String?
    var likes: Int?
    var dislikes: Int?
    var rating: Double?
    var viewCount: Int?
    var deleted: Bool?
}

// MARK: - Button.kt

struct OTButton: Codable, Hashable {
    var buttonRenderer: ButtonRenderer

    struct ButtonRenderer: Codable, Hashable {
        var text: OTRuns
        var navigationEndpoint: OTNavigationEndpoint?
        var command: OTNavigationEndpoint?
        var icon: OTIcon?
    }
}

// MARK: - SubscriptionButton.kt

struct OTSubscriptionButton: Codable, Hashable {
    var subscribeButtonRenderer: SubscribeButtonRenderer

    struct SubscribeButtonRenderer: Codable, Hashable {
        var subscribed: Bool
        var channelId: String
        var subscriberCountText: OTRuns?
        var subscriberCountWithSubscribeText: OTRuns?
    }
}

// MARK: - ContinuationItemRenderer.kt

struct OTContinuationItemRenderer: Codable, Hashable {
    var continuationEndpoint: ContinuationEndpoint?

    struct ContinuationEndpoint: Codable, Hashable {
        var continuationCommand: ContinuationCommand?

        struct ContinuationCommand: Codable, Hashable {
            var token: String?
        }
    }
}

// MARK: - Thumbnails.kt

struct OTThumbnails: Codable, Hashable {
    var thumbnails: [OTThumbnail]
}

struct OTThumbnail: Codable, Hashable {
    var url: String
    var width: Int?
    var height: Int?

    var normalizedUrl: String { url.hasPrefix("//") ? "https:" + url : url }

    /// Thumbnail resize helper used across Kotlin (googleusercontent =w-h params).
    func resized(width: Int, height: Int) -> String {
        normalizedUrl.replacingOccurrences(
            of: #"=w\d+-h\d+[^&]*"#, with: "=w\(width)-h\(height)-l90-rj",
            options: .regularExpression)
    }
}

extension Array where Element == OTThumbnail {
    /// Last (largest) thumbnail, as Kotlin `.lastOrNull()` usage.
    var bestUrl: String? { last?.normalizedUrl }
}

// MARK: - AutomixPreviewVideoRenderer.kt

struct OTAutomixPreviewVideoRenderer: Codable, Hashable {
    var content: Content

    struct Content: Codable, Hashable {
        var automixPlaylistVideoRenderer: AutomixPlaylistVideoRenderer

        struct AutomixPlaylistVideoRenderer: Codable, Hashable {
            var navigationEndpoint: OTNavigationEndpoint
        }
    }
}

// MARK: - Continuation.kt
// Kotlin @JsonNames("nextContinuationData", "nextRadioContinuationData"):
// alternate key handled in custom decoder below.

struct OTContinuation: Codable, Hashable {
    var nextContinuationData: NextContinuationData?

    struct NextContinuationData: Codable, Hashable {
        var continuation: String
    }

    enum CodingKeys: String, CodingKey {
        case nextContinuationData
        case nextRadioContinuationData
    }

    init(nextContinuationData: NextContinuationData?) {
        self.nextContinuationData = nextContinuationData
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        nextContinuationData = try container.decodeIfPresent(
            NextContinuationData.self, forKey: .nextContinuationData)
            ?? container.decodeIfPresent(
                NextContinuationData.self, forKey: .nextRadioContinuationData)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(nextContinuationData, forKey: .nextContinuationData)
    }
}

// Kotlin: fun List<Continuation>.getContinuation()
extension Array where Element == OTContinuation {
    func getContinuation() -> String? {
        first?.nextContinuationData?.continuation
    }
}

// MARK: - PlaylistPanelVideoRenderer.kt

struct OTPlaylistPanelVideoRenderer: Codable, Hashable {
    var title: OTRuns?
    var lengthText: OTRuns?
    var longBylineText: OTRuns?
    var shortBylineText: OTRuns?
    var badges: [OTBadges]?
    var videoId: String?
    var playlistSetVideoId: String?
    var selected: Bool
    var thumbnail: OTThumbnails
    var unplayableText: OTRuns?
    var menu: OTMenu?
    var navigationEndpoint: OTNavigationEndpoint
}

// MARK: - SearchSuggestionsSectionRenderer.kt

struct OTSearchSuggestionsSectionRenderer: Codable, Hashable {
    var contents: [Content]

    struct Content: Codable, Hashable {
        var searchSuggestionRenderer: SearchSuggestionRenderer?
        var musicResponsiveListItemRenderer: OTMusicResponsiveListItemRenderer?

        struct SearchSuggestionRenderer: Codable, Hashable {
            var suggestion: OTRuns
            var navigationEndpoint: OTNavigationEndpoint
        }
    }
}

// MARK: - MusicNavigationButtonRenderer.kt

struct OTMusicNavigationButtonRenderer: Codable, Hashable {
    var buttonText: OTRuns
    var solid: Solid?
    var iconStyle: IconStyle?
    var clickCommand: OTNavigationEndpoint

    struct Solid: Codable, Hashable {
        var leftStripeColor: Int64 // Kotlin Long
    }

    struct IconStyle: Codable, Hashable {
        var icon: OTIcon
    }
}

// MARK: - PlaylistPanelRenderer.kt

struct OTPlaylistPanelRenderer: Codable, Hashable {
    var title: String?
    var titleText: OTRuns?
    var shortBylineText: OTRuns?
    var contents: [Content]
    var isInfinite: Bool?
    var numItemsToShow: Int?
    var playlistId: String?
    var continuations: [OTContinuation]?

    struct Content: Codable, Hashable {
        var playlistPanelVideoRenderer: OTPlaylistPanelVideoRenderer?
        var automixPreviewVideoRenderer: OTAutomixPreviewVideoRenderer?
    }
}

// MARK: - ResponseContext.kt

struct OTResponseContext: Codable, Hashable {
    var visitorData: String?
    var serviceTrackingParams: [ServiceTrackingParam]?

    struct ServiceTrackingParam: Codable, Hashable {
        var params: [Param]
        var service: String

        struct Param: Codable, Hashable {
            var key: String
            var value: String
        }
    }
}

// MARK: - MusicResponsiveHeaderRenderer.kt

struct OTMusicResponsiveHeaderRenderer: Codable, Hashable {
    var thumbnail: OTThumbnailRenderer?
    var buttons: [Button]
    var title: OTRuns
    var subtitle: OTRuns
    var secondSubtitle: OTRuns?
    var straplineTextOne: OTRuns?

    struct Button: Codable, Hashable {
        var musicPlayButtonRenderer: MusicPlayButtonRenderer?
        var menuRenderer: OTMenu.MenuRenderer?

        struct MusicPlayButtonRenderer: Codable, Hashable {
            var playNavigationEndpoint: OTNavigationEndpoint?
        }
    }
}

// MARK: - MusicQueueRenderer.kt

struct OTMusicQueueRenderer: Codable, Hashable {
    var content: Content?
    var header: Header?

    struct Content: Codable, Hashable {
        var playlistPanelRenderer: OTPlaylistPanelRenderer
    }

    struct Header: Codable, Hashable {
        var musicQueueHeaderRenderer: MusicQueueHeaderRenderer?

        struct MusicQueueHeaderRenderer: Codable, Hashable {
            var title: OTRuns?
            var subtitle: OTRuns?
        }
    }
}

// MARK: - GridRenderer.kt

struct OTGridRenderer: Codable, Hashable {
    var header: Header?
    var items: [Item]
    var continuations: [OTContinuation]?

    struct Header: Codable, Hashable {
        var gridHeaderRenderer: GridHeaderRenderer

        struct GridHeaderRenderer: Codable, Hashable {
            var title: OTRuns
        }
    }

    struct Item: Codable, Hashable {
        var musicNavigationButtonRenderer: OTMusicNavigationButtonRenderer?
        var musicTwoRowItemRenderer: OTMusicTwoRowItemRenderer?
    }
}

// MARK: - NavigationEndpoint.kt

struct OTNavigationEndpoint: Codable, Hashable {
    var watchEndpoint: OTWatchEndpoint?
    var watchPlaylistEndpoint: OTWatchEndpoint?
    var browseEndpoint: OTBrowseEndpoint?
    var searchEndpoint: OTSearchEndpoint?
    var queueAddEndpoint: OTQueueAddEndpoint?
    var shareEntityEndpoint: OTShareEntityEndpoint?

    // Kotlin: val endpoint: Endpoint? (sealed class) -> protocol existential;
    // Hashable/Codable not applicable to the computed property, same as Kotlin.
    var endpoint: (any OTEndpoint)? {
        watchEndpoint
            ?? watchPlaylistEndpoint
            ?? browseEndpoint
            ?? searchEndpoint
            ?? queueAddEndpoint
            ?? shareEntityEndpoint
    }

    var anyWatchEndpoint: OTWatchEndpoint? {
        watchEndpoint ?? watchPlaylistEndpoint
    }
}

// MARK: - Tabs.kt

struct OTTabs: Codable, Hashable {
    var tabs: [Tab]

    struct Tab: Codable, Hashable {
        var tabRenderer: TabRenderer

        struct TabRenderer: Codable, Hashable {
            var title: String?
            var content: Content?
            var endpoint: OTNavigationEndpoint?

            struct Content: Codable, Hashable {
                var sectionListRenderer: OTSectionListRenderer?
                var musicQueueRenderer: OTMusicQueueRenderer?
            }
        }
    }
}

// MARK: - TwoColumnBrowseResultsRenderer.kt

struct OTTwoColumnBrowseResultsRenderer: Codable, Hashable {
    var secondaryContents: SecondaryContents?
    var tabs: [OTTabs.Tab]?

    struct SecondaryContents: Codable, Hashable {
        var sectionListRenderer: SectionListRenderer?
    }

    struct SectionListRenderer: Codable, Hashable {
        var contents: [Content]?
        var continuations: [OTContinuation]?

        struct Content: Codable, Hashable {
            var musicPlaylistShelfRenderer: OTMusicPlaylistShelfRenderer?
            var musicShelfRenderer: OTMusicShelfRenderer?
        }
    }
}

// MARK: - MusicShelfRenderer.kt

struct OTMusicShelfRenderer: Codable, Hashable {
    var title: OTRuns?
    var contents: [Content]?
    var continuations: [OTContinuation]?
    var bottomEndpoint: OTNavigationEndpoint?
    var moreContentButton: OTButton?

    struct Content: Codable, Hashable {
        var musicResponsiveListItemRenderer: OTMusicResponsiveListItemRenderer?
        var continuationItemRenderer: OTContinuationItemRenderer?
    }
}

// Kotlin: fun List<MusicShelfRenderer.Content>.getItems() / .getContinuation()
extension Array where Element == OTMusicShelfRenderer.Content {
    func getItems() -> [OTMusicResponsiveListItemRenderer] {
        compactMap { $0.musicResponsiveListItemRenderer }
    }

    func getContinuation() -> String? {
        first { $0.continuationItemRenderer != nil }?
            .continuationItemRenderer?
            .continuationEndpoint?
            .continuationCommand?
            .token
    }
}

// MARK: - ThumbnailRenderer.kt
// Kotlin @JsonNames("croppedSquareThumbnailRenderer") on musicThumbnailRenderer:
// both keys decode into their own properties below (Kotlin also has a separate
// croppedSquareThumbnailRenderer property; JsonNames makes either key fill
// musicThumbnailRenderer first — replicated in custom decoder).

struct OTThumbnailRenderer: Codable, Hashable {
    var musicThumbnailRenderer: MusicThumbnailRenderer?
    var musicAnimatedThumbnailRenderer: MusicAnimatedThumbnailRenderer?
    var croppedSquareThumbnailRenderer: MusicThumbnailRenderer?

    struct MusicThumbnailRenderer: Codable, Hashable {
        var thumbnail: OTThumbnails
        var thumbnailCrop: String?
        var thumbnailScale: String?

        func getThumbnailUrl() -> String? {
            thumbnail.thumbnails.last?.normalizedUrl
        }
    }

    struct MusicAnimatedThumbnailRenderer: Codable, Hashable {
        var animatedThumbnail: OTThumbnails
        var backupRenderer: MusicThumbnailRenderer
    }

    enum CodingKeys: String, CodingKey {
        case musicThumbnailRenderer
        case musicAnimatedThumbnailRenderer
        case croppedSquareThumbnailRenderer
    }

    init(musicThumbnailRenderer: MusicThumbnailRenderer?,
         musicAnimatedThumbnailRenderer: MusicAnimatedThumbnailRenderer?,
         croppedSquareThumbnailRenderer: MusicThumbnailRenderer?) {
        self.musicThumbnailRenderer = musicThumbnailRenderer
        self.musicAnimatedThumbnailRenderer = musicAnimatedThumbnailRenderer
        self.croppedSquareThumbnailRenderer = croppedSquareThumbnailRenderer
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        croppedSquareThumbnailRenderer = try container.decodeIfPresent(
            MusicThumbnailRenderer.self, forKey: .croppedSquareThumbnailRenderer)
        musicThumbnailRenderer = try container.decodeIfPresent(
            MusicThumbnailRenderer.self, forKey: .musicThumbnailRenderer)
            ?? croppedSquareThumbnailRenderer
        musicAnimatedThumbnailRenderer = try container.decodeIfPresent(
            MusicAnimatedThumbnailRenderer.self, forKey: .musicAnimatedThumbnailRenderer)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(musicThumbnailRenderer, forKey: .musicThumbnailRenderer)
        try container.encodeIfPresent(musicAnimatedThumbnailRenderer, forKey: .musicAnimatedThumbnailRenderer)
        try container.encodeIfPresent(croppedSquareThumbnailRenderer, forKey: .croppedSquareThumbnailRenderer)
    }

    /// Convenience mirroring Kotlin call sites.
    var thumbnailUrl: String? {
        musicThumbnailRenderer?.getThumbnailUrl()
            ?? croppedSquareThumbnailRenderer?.getThumbnailUrl()
            ?? musicAnimatedThumbnailRenderer?.backupRenderer.getThumbnailUrl()
    }
}

// MARK: - MusicCardShelfRenderer.kt

struct OTMusicCardShelfRenderer: Codable, Hashable {
    var title: OTRuns
    var subtitle: OTRuns
    var thumbnail: OTThumbnailRenderer
    var header: Header?
    var contents: [Content]?
    var buttons: [OTButton]
    var onTap: OTNavigationEndpoint
    var subtitleBadges: [OTBadges]?

    struct Header: Codable, Hashable {
        var musicCardShelfHeaderBasicRenderer: MusicCardShelfHeaderBasicRenderer

        struct MusicCardShelfHeaderBasicRenderer: Codable, Hashable {
            var title: OTRuns
        }
    }

    struct Content: Codable, Hashable {
        var musicResponsiveListItemRenderer: OTMusicResponsiveListItemRenderer?
    }
}

// MARK: - MusicCarouselShelfRenderer.kt

struct OTMusicCarouselShelfRenderer: Codable, Hashable {
    var header: Header?
    var contents: [Content]
    var itemSize: String
    var numItemsPerColumn: Int?

    struct Header: Codable, Hashable {
        var musicCarouselShelfBasicHeaderRenderer: MusicCarouselShelfBasicHeaderRenderer

        struct MusicCarouselShelfBasicHeaderRenderer: Codable, Hashable {
            var strapline: OTRuns?
            var title: OTRuns
            var thumbnail: OTThumbnailRenderer?
            var moreContentButton: OTButton?
        }
    }

    struct Content: Codable, Hashable {
        var musicTwoRowItemRenderer: OTMusicTwoRowItemRenderer?
        var musicResponsiveListItemRenderer: OTMusicResponsiveListItemRenderer?
        var musicNavigationButtonRenderer: OTMusicNavigationButtonRenderer? // navigation button in explore tab
    }
}

// MARK: - MusicEditablePlaylistDetailHeaderRenderer.kt

struct OTMusicEditablePlaylistDetailHeaderRenderer: Codable, Hashable {
    var header: Header
    var editHeader: EditHeader

    struct Header: Codable, Hashable {
        var musicDetailHeaderRenderer: OTMusicDetailHeaderRenderer?
        var musicResponsiveHeaderRenderer: OTMusicResponsiveHeaderRenderer?
    }

    struct EditHeader: Codable, Hashable {
        var musicPlaylistEditHeaderRenderer: OTMusicPlaylistEditHeaderRenderer?
    }
}

struct OTMusicDetailHeaderRenderer: Codable, Hashable {
    var title: OTRuns
    var subtitle: OTRuns
    var secondSubtitle: OTRuns
    var description: OTRuns?
    var thumbnail: OTThumbnailRenderer
    var menu: OTMenu
}

struct OTMusicPlaylistEditHeaderRenderer: Codable, Hashable {
    var editTitle: OTRuns?
}

// MARK: - Context.kt

struct OTContext: Codable, Hashable {
    var client: Client
    var thirdParty: ThirdParty?
    // Kotlin: private val request/user with defaults — still serialized.
    var request: Request = Request()
    var user: User = User()

    struct Client: Codable, Hashable {
        var clientName: String
        var clientVersion: String
        var osName: String?
        var osVersion: String?
        var deviceMake: String?
        var deviceModel: String?
        var androidSdkVersion: String?
        var gl: String
        var hl: String
        var visitorData: String?
    }

    struct ThirdParty: Codable, Hashable {
        var embedUrl: String
    }

    struct Request: Codable, Hashable {
        var internalExperimentFlags: [String] = [] // Kotlin Array<String>
        var useSsl: Bool = true
    }

    struct User: Codable, Hashable {
        var lockedSafetyMode: Bool = false
        var onBehalfOfUser: String?
    }
}

// MARK: - Runs.kt

struct OTRuns: Codable, Hashable {
    var runs: [OTRun]?

    /// Plain text of all runs (Kotlin call sites use runs.joinToString).
    var text: String { (runs ?? []).map(\.text).joined() }
}

struct OTRun: Codable, Hashable {
    var text: String
    var navigationEndpoint: OTNavigationEndpoint?
}

// Kotlin: fun List<Run>.splitBySeparator()
extension Array where Element == OTRun {
    func splitBySeparator() -> [[OTRun]] {
        var res: [[OTRun]] = []
        var tmp: [OTRun] = []
        for run in self {
            if run.text == " • " {
                res.append(tmp)
                tmp = []
            } else {
                tmp.append(run)
            }
        }
        res.append(tmp)
        return res
    }

    // Kotlin: fun List<Run>.oddElements() (keeps even indices, as Kotlin)
    func oddElements() -> [OTRun] {
        enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
    }
}

// Kotlin: fun List<List<Run>>.clean()
extension Array where Element == [OTRun] {
    func clean() -> [[OTRun]] {
        let firstRun = first?.first
        let containsSeparatorChars = firstRun?.text.range(
            of: "[&,]", options: .regularExpression) != nil
        // Kotlin: if (first.navigationEndpoint != null || text.contains([&,]) != false) this else drop(1)
        // Note: `!= false` is true when text is null (contains returns null).
        if firstRun?.navigationEndpoint != nil || firstRun == nil || containsSeparatorChars {
            return self
        } else {
            return Array(dropFirst())
        }
    }
}

// MARK: - Menu.kt

struct OTMenu: Codable, Hashable {
    var menuRenderer: MenuRenderer

    struct MenuRenderer: Codable, Hashable {
        var items: [Item]?
        var topLevelButtons: [TopLevelButton]?

        struct Item: Codable, Hashable {
            var menuNavigationItemRenderer: MenuNavigationItemRenderer?
            var menuServiceItemRenderer: MenuServiceItemRenderer?
            var toggleMenuServiceItemRenderer: ToggleMenuServiceRenderer?

            struct MenuNavigationItemRenderer: Codable, Hashable {
                var text: OTRuns
                var icon: OTIcon
                var navigationEndpoint: OTNavigationEndpoint
            }

            struct MenuServiceItemRenderer: Codable, Hashable {
                var text: OTRuns
                var icon: OTIcon
                var serviceEndpoint: OTNavigationEndpoint
            }

            struct ToggleMenuServiceRenderer: Codable, Hashable {
                var defaultIcon: OTIcon
                var defaultServiceEndpoint: OTDefaultServiceEndpoint
            }
        }

        struct TopLevelButton: Codable, Hashable {
            var buttonRenderer: ButtonRenderer?

            struct ButtonRenderer: Codable, Hashable {
                var icon: OTIcon
                var navigationEndpoint: OTNavigationEndpoint
            }
        }
    }
}

// MARK: - MusicTwoRowItemRenderer.kt
// Two row: a big thumbnail, a title, and a subtitle.
// Used in GridRenderer and MusicCarouselShelfRenderer.
// Item type: song, video, album, playlist, artist.

struct OTMusicTwoRowItemRenderer: Codable, Hashable {
    var title: OTRuns
    var subtitle: OTRuns?
    var subtitleBadges: [OTBadges]?
    var menu: OTMenu?
    var thumbnailRenderer: OTThumbnailRenderer
    var navigationEndpoint: OTNavigationEndpoint
    var thumbnailOverlay: OTMusicResponsiveListItemRenderer.Overlay?

    private var pageType: String? {
        navigationEndpoint.browseEndpoint?
            .browseEndpointContextSupportedConfigs?
            .browseEndpointContextMusicConfig
            .pageType
    }

    var isSong: Bool {
        navigationEndpoint.endpoint is OTWatchEndpoint
    }
    var isPlaylist: Bool {
        pageType == OTBrowseEndpoint.BrowseEndpointContextSupportedConfigs
            .BrowseEndpointContextMusicConfig.MUSIC_PAGE_TYPE_PLAYLIST
    }
    var isAlbum: Bool {
        pageType == OTBrowseEndpoint.BrowseEndpointContextSupportedConfigs
            .BrowseEndpointContextMusicConfig.MUSIC_PAGE_TYPE_ALBUM
            || pageType == OTBrowseEndpoint.BrowseEndpointContextSupportedConfigs
            .BrowseEndpointContextMusicConfig.MUSIC_PAGE_TYPE_AUDIOBOOK
    }
    var isArtist: Bool {
        pageType == OTBrowseEndpoint.BrowseEndpointContextSupportedConfigs
            .BrowseEndpointContextMusicConfig.MUSIC_PAGE_TYPE_ARTIST
    }
}

// MARK: - SectionListRenderer.kt
// Kotlin @JsonNames("musicImmersiveCarouselShelfRenderer") on
// musicCarouselShelfRenderer handled in Content's custom decoder.

struct OTSectionListRenderer: Codable, Hashable {
    var header: Header?
    var contents: [Content]?
    var continuations: [OTContinuation]?

    struct Header: Codable, Hashable {
        var chipCloudRenderer: ChipCloudRenderer?

        struct ChipCloudRenderer: Codable, Hashable {
            var chips: [Chip]

            struct Chip: Codable, Hashable {
                var chipCloudChipRenderer: ChipCloudChipRenderer

                struct ChipCloudChipRenderer: Codable, Hashable {
                    var isSelected: Bool
                    var navigationEndpoint: OTNavigationEndpoint
                    var onDeselectedCommand: OTNavigationEndpoint?
                    // The close button doesn't have the following two fields
                    var text: OTRuns?
                    var uniqueId: String?
                }
            }
        }
    }

    struct Content: Codable, Hashable {
        var musicCarouselShelfRenderer: OTMusicCarouselShelfRenderer?
        var musicShelfRenderer: OTMusicShelfRenderer?
        var musicCardShelfRenderer: OTMusicCardShelfRenderer?
        var musicPlaylistShelfRenderer: OTMusicPlaylistShelfRenderer?
        var musicDescriptionShelfRenderer: OTMusicDescriptionShelfRenderer?
        var musicResponsiveHeaderRenderer: OTMusicResponsiveHeaderRenderer?
        var musicEditablePlaylistDetailHeaderRenderer: OTMusicEditablePlaylistDetailHeaderRenderer?
        var gridRenderer: OTGridRenderer?
        var itemSectionRenderer: ItemSectionRenderer?

        enum CodingKeys: String, CodingKey {
            case musicCarouselShelfRenderer
            case musicImmersiveCarouselShelfRenderer
            case musicShelfRenderer
            case musicCardShelfRenderer
            case musicPlaylistShelfRenderer
            case musicDescriptionShelfRenderer
            case musicResponsiveHeaderRenderer
            case musicEditablePlaylistDetailHeaderRenderer
            case gridRenderer
            case itemSectionRenderer
        }

        init(musicCarouselShelfRenderer: OTMusicCarouselShelfRenderer? = nil,
             musicShelfRenderer: OTMusicShelfRenderer? = nil,
             musicCardShelfRenderer: OTMusicCardShelfRenderer? = nil,
             musicPlaylistShelfRenderer: OTMusicPlaylistShelfRenderer? = nil,
             musicDescriptionShelfRenderer: OTMusicDescriptionShelfRenderer? = nil,
             musicResponsiveHeaderRenderer: OTMusicResponsiveHeaderRenderer? = nil,
             musicEditablePlaylistDetailHeaderRenderer: OTMusicEditablePlaylistDetailHeaderRenderer? = nil,
             gridRenderer: OTGridRenderer? = nil,
             itemSectionRenderer: ItemSectionRenderer? = nil) {
            self.musicCarouselShelfRenderer = musicCarouselShelfRenderer
            self.musicShelfRenderer = musicShelfRenderer
            self.musicCardShelfRenderer = musicCardShelfRenderer
            self.musicPlaylistShelfRenderer = musicPlaylistShelfRenderer
            self.musicDescriptionShelfRenderer = musicDescriptionShelfRenderer
            self.musicResponsiveHeaderRenderer = musicResponsiveHeaderRenderer
            self.musicEditablePlaylistDetailHeaderRenderer = musicEditablePlaylistDetailHeaderRenderer
            self.gridRenderer = gridRenderer
            self.itemSectionRenderer = itemSectionRenderer
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            musicCarouselShelfRenderer = try container.decodeIfPresent(
                OTMusicCarouselShelfRenderer.self, forKey: .musicCarouselShelfRenderer)
                ?? container.decodeIfPresent(
                    OTMusicCarouselShelfRenderer.self, forKey: .musicImmersiveCarouselShelfRenderer)
            musicShelfRenderer = try container.decodeIfPresent(OTMusicShelfRenderer.self, forKey: .musicShelfRenderer)
            musicCardShelfRenderer = try container.decodeIfPresent(OTMusicCardShelfRenderer.self, forKey: .musicCardShelfRenderer)
            musicPlaylistShelfRenderer = try container.decodeIfPresent(OTMusicPlaylistShelfRenderer.self, forKey: .musicPlaylistShelfRenderer)
            musicDescriptionShelfRenderer = try container.decodeIfPresent(OTMusicDescriptionShelfRenderer.self, forKey: .musicDescriptionShelfRenderer)
            musicResponsiveHeaderRenderer = try container.decodeIfPresent(OTMusicResponsiveHeaderRenderer.self, forKey: .musicResponsiveHeaderRenderer)
            musicEditablePlaylistDetailHeaderRenderer = try container.decodeIfPresent(OTMusicEditablePlaylistDetailHeaderRenderer.self, forKey: .musicEditablePlaylistDetailHeaderRenderer)
            gridRenderer = try container.decodeIfPresent(OTGridRenderer.self, forKey: .gridRenderer)
            itemSectionRenderer = try container.decodeIfPresent(ItemSectionRenderer.self, forKey: .itemSectionRenderer)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encodeIfPresent(musicCarouselShelfRenderer, forKey: .musicCarouselShelfRenderer)
            try container.encodeIfPresent(musicShelfRenderer, forKey: .musicShelfRenderer)
            try container.encodeIfPresent(musicCardShelfRenderer, forKey: .musicCardShelfRenderer)
            try container.encodeIfPresent(musicPlaylistShelfRenderer, forKey: .musicPlaylistShelfRenderer)
            try container.encodeIfPresent(musicDescriptionShelfRenderer, forKey: .musicDescriptionShelfRenderer)
            try container.encodeIfPresent(musicResponsiveHeaderRenderer, forKey: .musicResponsiveHeaderRenderer)
            try container.encodeIfPresent(musicEditablePlaylistDetailHeaderRenderer, forKey: .musicEditablePlaylistDetailHeaderRenderer)
            try container.encodeIfPresent(gridRenderer, forKey: .gridRenderer)
            try container.encodeIfPresent(itemSectionRenderer, forKey: .itemSectionRenderer)
        }
    }

    struct ItemSectionRenderer: Codable, Hashable {
        var contents: [ItemSectionContent]?

        struct ItemSectionContent: Codable, Hashable {
            var musicResponsiveListItemRenderer: OTMusicResponsiveListItemRenderer?
            var gridRenderer: OTGridRenderer?
            var musicShelfRenderer: OTMusicShelfRenderer?
        }
    }
}

// MARK: - MusicResponsiveListItemRenderer.kt
// Typical list item. Used in MusicCarouselShelfRenderer, MusicShelfRenderer.
// Appears in quick picks, search results, table items, etc.
// Kotlin @JsonNames("musicResponsiveListItemFixedColumnRenderer") on
// FlexColumn.musicResponsiveListItemFlexColumnRenderer handled below.

struct OTMusicResponsiveListItemRenderer: Codable, Hashable {
    var badges: [OTBadges]?
    var fixedColumns: [FlexColumn]?
    var flexColumns: [FlexColumn]
    var thumbnail: OTThumbnailRenderer?
    var menu: OTMenu?
    var playlistItemData: PlaylistItemData?
    var overlay: Overlay?
    var navigationEndpoint: OTNavigationEndpoint?

    private var pageType: String? {
        navigationEndpoint?.browseEndpoint?
            .browseEndpointContextSupportedConfigs?
            .browseEndpointContextMusicConfig
            .pageType
    }
    private typealias PageType = OTBrowseEndpoint.BrowseEndpointContextSupportedConfigs.BrowseEndpointContextMusicConfig

    var isSong: Bool {
        navigationEndpoint == nil
            || navigationEndpoint?.watchEndpoint != nil
            || navigationEndpoint?.watchPlaylistEndpoint != nil
    }
    var isPlaylist: Bool { pageType == PageType.MUSIC_PAGE_TYPE_PLAYLIST }
    var isAlbum: Bool {
        pageType == PageType.MUSIC_PAGE_TYPE_ALBUM
            || pageType == PageType.MUSIC_PAGE_TYPE_AUDIOBOOK
    }
    var isArtist: Bool {
        pageType == PageType.MUSIC_PAGE_TYPE_ARTIST
            || pageType == PageType.MUSIC_PAGE_TYPE_LIBRARY_ARTIST
    }

    struct FlexColumn: Codable, Hashable {
        var musicResponsiveListItemFlexColumnRenderer: MusicResponsiveListItemFlexColumnRenderer

        struct MusicResponsiveListItemFlexColumnRenderer: Codable, Hashable {
            var text: OTRuns?
        }

        enum CodingKeys: String, CodingKey {
            case musicResponsiveListItemFlexColumnRenderer
            case musicResponsiveListItemFixedColumnRenderer
        }

        init(musicResponsiveListItemFlexColumnRenderer: MusicResponsiveListItemFlexColumnRenderer) {
            self.musicResponsiveListItemFlexColumnRenderer = musicResponsiveListItemFlexColumnRenderer
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            musicResponsiveListItemFlexColumnRenderer = try container.decodeIfPresent(
                MusicResponsiveListItemFlexColumnRenderer.self,
                forKey: .musicResponsiveListItemFlexColumnRenderer)
                ?? container.decode(
                    MusicResponsiveListItemFlexColumnRenderer.self,
                    forKey: .musicResponsiveListItemFixedColumnRenderer)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(musicResponsiveListItemFlexColumnRenderer,
                                 forKey: .musicResponsiveListItemFlexColumnRenderer)
        }
    }

    struct PlaylistItemData: Codable, Hashable {
        var playlistSetVideoId: String?
        var videoId: String
    }

    struct Overlay: Codable, Hashable {
        var musicItemThumbnailOverlayRenderer: MusicItemThumbnailOverlayRenderer

        struct MusicItemThumbnailOverlayRenderer: Codable, Hashable {
            var content: Content

            struct Content: Codable, Hashable {
                var musicPlayButtonRenderer: MusicPlayButtonRenderer

                struct MusicPlayButtonRenderer: Codable, Hashable {
                    var playNavigationEndpoint: OTNavigationEndpoint?
                }
            }
        }
    }
}

// MARK: - Endpoint.kt
// Kotlin sealed class Endpoint -> protocol; subclasses -> structs.

protocol OTEndpoint: Codable, Hashable {}

struct OTWatchEndpoint: OTEndpoint {
    var videoId: String?
    var playlistId: String?
    var playlistSetVideoId: String?
    var params: String?
    var index: Int?
    var watchEndpointMusicSupportedConfigs: WatchEndpointMusicSupportedConfigs?

    struct WatchEndpointMusicSupportedConfigs: Codable, Hashable {
        var watchEndpointMusicConfig: WatchEndpointMusicConfig

        struct WatchEndpointMusicConfig: Codable, Hashable {
            var musicVideoType: String

            // Kotlin companion object consts
            static let MUSIC_VIDEO_TYPE_OMV = "MUSIC_VIDEO_TYPE_OMV"
            static let MUSIC_VIDEO_TYPE_UGC = "MUSIC_VIDEO_TYPE_UGC"
            static let MUSIC_VIDEO_TYPE_ATV = "MUSIC_VIDEO_TYPE_ATV"
        }
    }
}

struct OTBrowseEndpoint: OTEndpoint {
    var browseId: String
    var params: String?
    var browseEndpointContextSupportedConfigs: BrowseEndpointContextSupportedConfigs?

    private var pageType: String? {
        browseEndpointContextSupportedConfigs?.browseEndpointContextMusicConfig.pageType
    }
    private typealias PageType = BrowseEndpointContextSupportedConfigs.BrowseEndpointContextMusicConfig

    var isArtistEndpoint: Bool { pageType == PageType.MUSIC_PAGE_TYPE_ARTIST }
    var isAlbumEndpoint: Bool {
        pageType == PageType.MUSIC_PAGE_TYPE_ALBUM
            || pageType == PageType.MUSIC_PAGE_TYPE_AUDIOBOOK
    }
    var isPlaylistEndpoint: Bool { pageType == PageType.MUSIC_PAGE_TYPE_PLAYLIST }

    struct BrowseEndpointContextSupportedConfigs: Codable, Hashable {
        var browseEndpointContextMusicConfig: BrowseEndpointContextMusicConfig

        struct BrowseEndpointContextMusicConfig: Codable, Hashable {
            var pageType: String

            // Kotlin companion object consts
            static let MUSIC_PAGE_TYPE_ALBUM = "MUSIC_PAGE_TYPE_ALBUM"
            static let MUSIC_PAGE_TYPE_AUDIOBOOK = "MUSIC_PAGE_TYPE_AUDIOBOOK"
            static let MUSIC_PAGE_TYPE_PLAYLIST = "MUSIC_PAGE_TYPE_PLAYLIST"
            static let MUSIC_PAGE_TYPE_ARTIST = "MUSIC_PAGE_TYPE_ARTIST"
            static let MUSIC_PAGE_TYPE_LIBRARY_ARTIST = "MUSIC_PAGE_TYPE_LIBRARY_ARTIST"
            static let MUSIC_PAGE_TYPE_USER_CHANNEL = "MUSIC_PAGE_TYPE_USER_CHANNEL"
            static let MUSIC_PAGE_TYPE_TRACK_LYRICS = "MUSIC_PAGE_TYPE_TRACK_LYRICS"
            static let MUSIC_PAGE_TYPE_TRACK_RELATED = "MUSIC_PAGE_TYPE_TRACK_RELATED"
        }
    }
}

struct OTSearchEndpoint: OTEndpoint {
    var params: String?
    var query: String
}

struct OTQueueAddEndpoint: OTEndpoint {
    var queueInsertPosition: String
    var queueTarget: QueueTarget

    struct QueueTarget: Codable, Hashable {
        var videoId: String?
        var playlistId: String?
    }
}

struct OTShareEntityEndpoint: OTEndpoint {
    var serializedShareEntity: String
}

struct OTDefaultServiceEndpoint: OTEndpoint {
    var subscribeEndpoint: SubscribeEndpoint? // Kotlin var

    struct SubscribeEndpoint: OTEndpoint {
        var channelIds: [String]
        var params: String?
    }
}

// MARK: - YTItem.kt
// Kotlin sealed class YTItem -> protocol; data classes -> structs.

protocol OTYTItem: Codable, Hashable {
    var id: String { get }
    var title: String { get }
    var thumbnail: String? { get }
    var explicit: Bool { get }
    var shareLink: String { get }
}

/// Type-erased box so [YTItem] lists (e.g. SearchSuggestions.recommendedItems)
/// stay Codable/Hashable in Swift; Kotlin's list is heterogeneous at runtime.
enum OTYTItemBox: Codable, Hashable {
    case song(OTSongItem)
    case album(OTAlbumItem)
    case playlist(OTPlaylistItem)
    case artist(OTArtistItem)

    var item: any OTYTItem {
        switch self {
        case .song(let v): return v
        case .album(let v): return v
        case .playlist(let v): return v
        case .artist(let v): return v
        }
    }
}

struct OTArtist: Codable, Hashable {
    var name: String
    var id: String?
}

struct OTAlbum: Codable, Hashable {
    var name: String
    var id: String
}

enum OTAlbumReleaseType: String, Codable, Hashable, CaseIterable {
    case album = "ALBUM"
    case single = "SINGLE"
    case ep = "EP"

    // Kotlin companion object fromLabel()
    static func fromLabel(_ label: String?) -> OTAlbumReleaseType {
        switch label?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "single", "singles": return .single
        case "ep", "eps": return .ep
        default: return .album
        }
    }
}

struct OTSongItem: OTYTItem {
    var id: String
    var title: String
    var artists: [OTArtist]
    var album: OTAlbum?
    var duration: Int?
    var chartPosition: Int?
    var chartChange: String?
    var thumbnail: String?
    var explicit: Bool = false
    var endpoint: OTWatchEndpoint?
    var setVideoId: String?

    var shareLink: String { "https://music.youtube.com/watch?v=\(id)" }
}

struct OTAlbumItem: OTYTItem {
    var browseId: String
    var playlistId: String
    var id: String
    var title: String
    var artists: [OTArtist]?
    var year: Int?
    var thumbnail: String?
    var explicit: Bool = false
    var releaseType: OTAlbumReleaseType = .album

    // Kotlin: override val id: String = browseId (default)
    init(browseId: String, playlistId: String, id: String? = nil, title: String,
         artists: [OTArtist]?, year: Int? = nil, thumbnail: String?,
         explicit: Bool = false, releaseType: OTAlbumReleaseType = .album) {
        self.browseId = browseId
        self.playlistId = playlistId
        self.id = id ?? browseId
        self.title = title
        self.artists = artists
        self.year = year
        self.thumbnail = thumbnail
        self.explicit = explicit
        self.releaseType = releaseType
    }

    var shareLink: String { "https://music.youtube.com/playlist?list=\(playlistId)" }
}

struct OTPlaylistItem: OTYTItem {
    var id: String
    var title: String
    var author: OTArtist?
    var songCountText: String?
    var thumbnail: String?
    var playEndpoint: OTWatchEndpoint?
    var shuffleEndpoint: OTWatchEndpoint?
    var radioEndpoint: OTWatchEndpoint?
    var isEditable: Bool = false
    var description: String?

    var explicit: Bool { false }
    var shareLink: String { "https://music.youtube.com/playlist?list=\(id)" }
}

struct OTArtistItem: OTYTItem {
    var id: String
    var title: String
    var thumbnail: String?
    var channelId: String?
    var playEndpoint: OTWatchEndpoint?
    var shuffleEndpoint: OTWatchEndpoint?
    var radioEndpoint: OTWatchEndpoint?
    var subscriberCountText: String?
    var monthlyListenerCountText: String?

    var explicit: Bool { false }
    var shareLink: String { "https://music.youtube.com/channel/\(id)" }
}

// Kotlin: fun <T : YTItem> List<T>.filterExplicit(enabled)
extension Array where Element: OTYTItem {
    func filterExplicit(enabled: Bool = true) -> [Element] {
        if enabled {
            return filter { !$0.explicit }
        } else {
            return self
        }
    }
}

// Kotlin: fun <T : YTItem> List<T>.filterVideo(enabled)
extension Array where Element == OTSongItem {
    func filterVideo(enabled: Bool = true) -> [OTSongItem] {
        if enabled {
            return filter { item in
                let musicVideoType = item.endpoint?
                    .watchEndpointMusicSupportedConfigs?
                    .watchEndpointMusicConfig
                    .musicVideoType
                let isMusicVideo = musicVideoType
                    == OTWatchEndpoint.WatchEndpointMusicSupportedConfigs
                        .WatchEndpointMusicConfig.MUSIC_VIDEO_TYPE_OMV
                    || musicVideoType
                    == OTWatchEndpoint.WatchEndpointMusicSupportedConfigs
                        .WatchEndpointMusicConfig.MUSIC_VIDEO_TYPE_UGC
                return !isMusicVideo
            }
        } else {
            return self
        }
    }
}

// For heterogeneous lists Kotlin's when-branch keeps non-SongItem as-is.
extension Array where Element == OTYTItemBox {
    func filterExplicit(enabled: Bool = true) -> [OTYTItemBox] {
        enabled ? filter { !$0.item.explicit } : self
    }

    func filterVideo(enabled: Bool = true) -> [OTYTItemBox] {
        guard enabled else { return self }
        return filter { box in
            switch box {
            case .song(let item):
                let musicVideoType = item.endpoint?
                    .watchEndpointMusicSupportedConfigs?
                    .watchEndpointMusicConfig
                    .musicVideoType
                let isMusicVideo = musicVideoType
                    == OTWatchEndpoint.WatchEndpointMusicSupportedConfigs
                        .WatchEndpointMusicConfig.MUSIC_VIDEO_TYPE_OMV
                    || musicVideoType
                    == OTWatchEndpoint.WatchEndpointMusicSupportedConfigs
                        .WatchEndpointMusicConfig.MUSIC_VIDEO_TYPE_UGC
                return !isMusicVideo
            default:
                return true
            }
        }
    }
}

// MARK: - YouTubeDataPage.kt
// All Kotlin @SerialName values equal the property names, so Swift Codable
// keys match 1:1. Nested structure replicated exactly (including the
// doubly-nested Results and the local Run/Thumbnail shadow types).

struct OTYouTubeDataPage: Codable, Hashable {
    var contents: Contents?

    struct Contents: Codable, Hashable {
        var twoColumnWatchNextResults: TwoColumnWatchNextResults?

        struct TwoColumnWatchNextResults: Codable, Hashable {
            var results: Results?

            struct Results: Codable, Hashable {
                var results: Results?

                struct Results: Codable, Hashable {
                    var content: [Content?]? // Kotlin @SerialName("contents")
                    enum CodingKeys: String, CodingKey { case content = "contents" }

                    struct Content: Codable, Hashable {
                        var videoPrimaryInfoRenderer: VideoPrimaryInfoRenderer?
                        var videoSecondaryInfoRenderer: VideoSecondaryInfoRenderer?
                        var itemSectionRenderer: ItemSectionRenderer?

                        struct ItemSectionRenderer: Codable, Hashable {
                            var contents: [Content?]?

                            struct Content: Codable, Hashable {
                                var continuationItemRenderer: ContinuationItemRenderer?

                                struct ContinuationItemRenderer: Codable, Hashable {
                                    var trigger: String?
                                    var continuationEndpoint: ContinuationEndpoint?

                                    struct ContinuationEndpoint: Codable, Hashable {
                                        var clickTrackingParams: String?
                                        var continuationCommand: ContinuationCommand?

                                        struct ContinuationCommand: Codable, Hashable {
                                            var token: String?
                                            var request: String?
                                        }
                                    }
                                }
                            }
                        }

                        struct VideoPrimaryInfoRenderer: Codable, Hashable {
                            var title: Title?
                            var viewCount: ViewCount?
                            var dateText: DateText?

                            struct Title: Codable, Hashable {
                                var runs: [Run]?

                                struct Run: Codable, Hashable {
                                    var text: String?
                                }
                            }

                            struct ViewCount: Codable, Hashable {
                                var videoViewCountRenderer: VideoViewCountRenderer?

                                struct VideoViewCountRenderer: Codable, Hashable {
                                    var viewCount: ViewCount?

                                    struct ViewCount: Codable, Hashable {
                                        var simpleText: String?
                                    }
                                }
                            }

                            struct DateText: Codable, Hashable {
                                var simpleText: String?
                            }
                        }

                        struct VideoSecondaryInfoRenderer: Codable, Hashable {
                            var owner: Owner?
                            var attributedDescription: AttributedDescription?

                            struct AttributedDescription: Codable, Hashable {
                                var content: String?
                            }

                            struct Owner: Codable, Hashable {
                                var videoOwnerRenderer: VideoOwnerRenderer?

                                struct VideoOwnerRenderer: Codable, Hashable {
                                    var thumbnail: Thumbnail?
                                    var subscriberCountText: SubscriberCountText?
                                    var title: Title?
                                    var navigationEndpoint: OTNavigationEndpoint?

                                    struct Thumbnail: Codable, Hashable {
                                        // Kotlin: List<models.Thumbnail> (top-level type)
                                        var thumbnails: [OTThumbnail]?
                                    }

                                    struct SubscriberCountText: Codable, Hashable {
                                        var simpleText: String?
                                    }

                                    struct Title: Codable, Hashable {
                                        var runs: [Run]?

                                        struct Run: Codable, Hashable {
                                            var text: String?
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - YouTubeClient.kt

struct OTYouTubeClient: Codable, Hashable {
    var clientName: String
    var clientVersion: String
    var clientId: String
    var userAgent: String
    var osName: String?
    var osVersion: String?
    var deviceMake: String?
    var deviceModel: String?
    var androidSdkVersion: String?
    var buildId: String?
    var cronetVersion: String?
    var packageName: String?
    var friendlyName: String?
    var loginSupported: Bool = false
    var loginRequired: Bool = false
    var useSignatureTimestamp: Bool = false
    var isEmbedded: Bool = false

    func toContext(locale: OTYouTubeLocale, visitorData: String?, dataSyncId: String?) -> OTContext {
        OTContext(
            client: OTContext.Client(
                clientName: clientName,
                clientVersion: clientVersion,
                osName: osName,
                osVersion: osVersion,
                deviceMake: deviceMake,
                deviceModel: deviceModel,
                androidSdkVersion: androidSdkVersion,
                gl: locale.gl,
                hl: locale.hl,
                visitorData: visitorData
            ),
            user: OTContext.User(
                onBehalfOfUser: loginSupported ? dataSyncId : nil
            )
        )
    }

    func requestOrigin() -> String {
        switch clientName.uppercased() {
        case "TVHTML5", "TVHTML5_SIMPLY_EMBEDDED_PLAYER", "TVHTML5_SIMPLY":
            return OTYouTubeClient.ORIGIN_YOUTUBE
        default:
            return OTYouTubeClient.ORIGIN_YOUTUBE_MUSIC
        }
    }

    func requestReferer() -> String {
        switch clientName.uppercased() {
        case "TVHTML5", "TVHTML5_SIMPLY_EMBEDDED_PLAYER", "TVHTML5_SIMPLY":
            return OTYouTubeClient.REFERER_YOUTUBE_TV
        default:
            return OTYouTubeClient.REFERER_YOUTUBE_MUSIC
        }
    }

    // Kotlin companion object consts
    static let USER_AGENT_WEB = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Safari/537.36"

    static let ORIGIN_YOUTUBE_MUSIC = "https://music.youtube.com"
    static let REFERER_YOUTUBE_MUSIC = "\(ORIGIN_YOUTUBE_MUSIC)/"
    static let API_URL_YOUTUBE_MUSIC = "\(ORIGIN_YOUTUBE_MUSIC)/youtubei/v1/"

    static let ORIGIN_YOUTUBE = "https://www.youtube.com"
    static let REFERER_YOUTUBE_TV = "\(ORIGIN_YOUTUBE)/tv"


    static let WEB = OTYouTubeClient(
        clientName: "WEB",
        clientVersion: "2.20260114.00.00",
        clientId: "1",
        userAgent: OTYouTubeClient.USER_AGENT_WEB
    )

    static let WEB_REMIX = OTYouTubeClient(
        clientName: "WEB_REMIX",
        clientVersion: "1.20260114.01.00",
        clientId: "67",
        userAgent: OTYouTubeClient.USER_AGENT_WEB,
        loginSupported: true,
        useSignatureTimestamp: true
    )

    static let WEB_CREATOR = OTYouTubeClient(
        clientName: "WEB_CREATOR",
        clientVersion: "1.20260114.00.00",
        clientId: "62",
        userAgent: OTYouTubeClient.USER_AGENT_WEB,
        loginSupported: true,
        loginRequired: true,
        useSignatureTimestamp: true
    )

    static let TVHTML5 = OTYouTubeClient(
        clientName: "TVHTML5",
        clientVersion: "7.20260114.00.00",
        clientId: "7",
        userAgent: "Mozilla/5.0(SMART-TV; Linux; Tizen 4.0.0.2) AppleWebkit/605.1.15 (KHTML, like Gecko) SamsungBrowser/9.2 TV Safari/605.1.15",
        loginSupported: true,
        loginRequired: true,
        useSignatureTimestamp: true
    )

    static let TVHTML5_SIMPLY_EMBEDDED_PLAYER = OTYouTubeClient(
        clientName: "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
        clientVersion: "2.0",
        clientId: "85",
        userAgent: "Mozilla/5.0 (PlayStation; PlayStation 4/12.02) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.4 Safari/605.1.15",
        loginSupported: true,
        loginRequired: true,
        useSignatureTimestamp: true,
        isEmbedded: true
    )

    static let IOS = OTYouTubeClient(
        clientName: "IOS",
        clientVersion: "19.29.1",
        clientId: "5",
        userAgent: "com.google.ios.youtube/19.29.1 (iPhone16,2; U; CPU iOS 17_5_1 like Mac OS X;)",
        osVersion: "17.5.1.21F90"
    )

    static let MOBILE = OTYouTubeClient(
        clientName: "ANDROID",
        clientVersion: "21.10.38",
        clientId: "3",
        userAgent: "com.google.android.youtube/21.10.38 (Linux; U; Android 15; en_US; Pixel 9 Pro; Build/AP4A.250205.002; Cronet/132.0.6834.79) gzip",
        loginSupported: true,
        useSignatureTimestamp: true
    )

    static let ANDROID_VR_NO_AUTH = OTYouTubeClient(
        clientName: "ANDROID_VR",
        clientVersion: "1.37",
        clientId: "28",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.37 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/107.0.5284.2)",
        osName: "Android",
        osVersion: "12",
        deviceMake: "Oculus",
        deviceModel: "Quest 3",
        androidSdkVersion: "32",
        loginSupported: false,
        useSignatureTimestamp: false
    )

    static let ANDROID_VR_1_61_48 = OTYouTubeClient(
        clientName: "ANDROID_VR",
        clientVersion: "1.61.48",
        clientId: "28",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)",
        osName: "Android",
        osVersion: "12",
        deviceMake: "Oculus",
        deviceModel: "Quest 3",
        androidSdkVersion: "32",
        buildId: "SQ3A.220605.009.A1",
        cronetVersion: "132.0.6808.3",
        packageName: "com.google.android.apps.youtube.vr.oculus",
        friendlyName: "Android VR 1.61",
        loginSupported: false,
        useSignatureTimestamp: false
    )

    static let ANDROID_VR_1_43_32 = OTYouTubeClient(
        clientName: "ANDROID_VR",
        clientVersion: "1.43.32",
        clientId: "28",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.43.32 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/107.0.5284.2)",
        osName: "Android",
        osVersion: "12",
        deviceMake: "Oculus",
        deviceModel: "Quest 3",
        androidSdkVersion: "32",
        buildId: "SQ3A.220605.009.A1",
        cronetVersion: "107.0.5284.2",
        packageName: "com.google.android.apps.youtube.vr.oculus",
        friendlyName: "Android VR 1.43",
        loginSupported: false,
        useSignatureTimestamp: false
    )

    static let ANDROID_CREATOR = OTYouTubeClient(
        clientName: "ANDROID_CREATOR",
        clientVersion: "23.47.101",
        clientId: "14",
        userAgent: "com.google.android.apps.youtube.creator/23.47.101 (Linux; U; Android 15; en_US; Pixel 9 Pro Fold; Build/AP3A.241005.015.A2; Cronet/132.0.6779.0)",
        osName: "Android",
        osVersion: "15",
        deviceMake: "Google",
        deviceModel: "Pixel 9 Pro Fold",
        androidSdkVersion: "35",
        buildId: "AP3A.241005.015.A2",
        cronetVersion: "132.0.6779.0",
        packageName: "com.google.android.apps.youtube.creator",
        friendlyName: "Android Studio",
        loginSupported: true,
        useSignatureTimestamp: true
    )

    static let VISIONOS = OTYouTubeClient(
        clientName: "VISIONOS",
        clientVersion: "0.1",
        clientId: "101",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
        osName: "visionOS",
        osVersion: "1.3.21O771",
        deviceMake: "Apple",
        deviceModel: "RealityDevice14,1",
        friendlyName: "visionOS",
        loginSupported: false,
        useSignatureTimestamp: false
    )

    static let IPADOS = OTYouTubeClient(
        clientName: "IOS",
        clientVersion: "19.22.3",
        clientId: "5",
        userAgent: "com.google.ios.youtube/19.22.3 (iPad7,6; U; CPU iPadOS 17_7_10 like Mac OS X; en-US)",
        osName: "iPadOS",
        osVersion: "17.7.10.21H450",
        deviceMake: "Apple",
        deviceModel: "iPad7,6",
        friendlyName: "iPadOS",
        loginSupported: false,
        useSignatureTimestamp: false,
        packageName: "com.google.ios.youtube"
    )

    static let MWEB = OTYouTubeClient(
        clientName: "MWEB",
        clientVersion: "2.20260114.00.00",
        clientId: "2",
        userAgent: "Mozilla/5.0 (Linux; Android 15; Pixel 9 Pro) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0.0.0 Mobile Safari/537.36",
        friendlyName: "Mobile Web"
    )

    static let WEB_SAFARI = OTYouTubeClient(
        clientName: "WEB",
        clientVersion: "2.20260114.00.00",
        clientId: "1",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7_4) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15",
        friendlyName: "Web (Safari)"
    )

    static let WEB_EMBEDDED = OTYouTubeClient(
        clientName: "WEB_EMBEDDED_PLAYER",
        clientVersion: "1.20260114.00.00",
        clientId: "56",
        userAgent: OTYouTubeClient.USER_AGENT_WEB,
        friendlyName: "Web Embedded Player",
        isEmbedded: true
    )

    static let WEB_MUSIC = OTYouTubeClient(
        clientName: "WEB_REMIX",
        clientVersion: "1.20260114.01.00",
        clientId: "67",
        userAgent: OTYouTubeClient.USER_AGENT_WEB,
        friendlyName: "Web Music (YouTube Music)",
        loginSupported: true,
        useSignatureTimestamp: true
    )

    static let ANDROID_MUSIC = OTYouTubeClient(
        clientName: "ANDROID_MUSIC",
        clientVersion: "7.27.52",
        clientId: "21",
        userAgent: "com.google.android.apps.youtube.music/7.27.52 (Linux; U; Android 15; en_US; Pixel 9 Pro; Build/AP4A.250205.002; Cronet/132.0.6834.79) gzip",
        osName: "Android",
        osVersion: "15",
        deviceMake: "Google",
        deviceModel: "Pixel 9 Pro",
        androidSdkVersion: "35",
        buildId: "AP4A.250205.002",
        cronetVersion: "132.0.6834.79",
        packageName: "com.google.android.apps.youtube.music",
        friendlyName: "Android Music",
        loginSupported: true,
        useSignatureTimestamp: true
    )

    static let ANDROID_TESTSUITE = OTYouTubeClient(
        clientName: "ANDROID_TESTSUITE",
        clientVersion: "1.9",
        clientId: "30",
        userAgent: "com.google.android.youtube/1.9 (Linux; U; Android 15; en_US; Pixel 9 Pro; Build/AP4A.250205.002) gzip",
        osName: "Android",
        osVersion: "15",
        deviceMake: "Google",
        deviceModel: "Pixel 9 Pro",
        androidSdkVersion: "35",
        friendlyName: "Android TestSuite",
        loginSupported: false,
        useSignatureTimestamp: false
    )

    static let ANDROID_UNPLUGGED = OTYouTubeClient(
        clientName: "ANDROID_UNPLUGGED",
        clientVersion: "8.49.0",
        clientId: "29",
        userAgent: "com.google.android.apps.youtube.unplugged/8.49.0 (Linux; U; Android 15; en_US; Pixel 9 Pro; Build/AP4A.250205.002; Cronet/132.0.6834.79) gzip",
        osName: "Android",
        osVersion: "15",
        deviceMake: "Google",
        deviceModel: "Pixel 9 Pro",
        androidSdkVersion: "35",
        friendlyName: "Android TV",
        loginSupported: true,
        useSignatureTimestamp: true
    )

    static let IOS_MUSIC = OTYouTubeClient(
        clientName: "IOS_MUSIC",
        clientVersion: "7.27.0",
        clientId: "26",
        userAgent: "com.google.ios.youtubemusic/7.27.0 (iPhone16,2; U; CPU iOS 17_5_1 like Mac OS X;)",
        osName: "iOS",
        osVersion: "17.5.1.21F90",
        deviceMake: "Apple",
        deviceModel: "iPhone16,2",
        friendlyName: "iOS Music",
        loginSupported: false,
        useSignatureTimestamp: false
    )
}
