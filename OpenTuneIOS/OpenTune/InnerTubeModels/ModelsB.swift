// ModelsB.swift — LINE-BY-LINE port, Batch 1B
// OpenTune Project Original (2026), Arturo254 (github.com/Arturo254), GPL-3.0
//
// Source: full-src/innertube/src/main/kotlin/com/arturo254/opentune/innertube/models/
// Kotlin files ported (23 files, 863 lines total), every declaration:
//   body/AccountMenuBody.kt (17)            body/BrowseBody.kt (19)
//   body/CreatePlaylistBody.kt (24)         body/EditPlaylistBody.kt (52)
//   body/GetQueueBody.kt (17)               body/GetSearchSuggestionsBody.kt (16)
//   body/GetTranscriptBody.kt (16)          body/LikeBody.kt (24)
//   body/NextBody.kt (21)                   body/PlayerBody.kt (34)
//   body/SearchBody.kt (17)                 body/SubscribeBody.kt (16)
//   response/AccountMenuResponse.kt (61)
//   response/AddItemYouTubePlaylistResponse.kt (26)
//   response/BrowseResponse.kt (151)        response/ContinuationResponse.kt (26)
//   response/CreatePlaylistResponse.kt (14) response/GetQueueResponse.kt (20)
//   response/GetSearchSuggestionsResponse.kt (20)
//   response/GetTranscriptResponse.kt (71)  response/NextResponse.kt (46)
//   response/PlayerResponse.kt (114)        response/SearchResponse.kt (41)
//
// Mapping rules: Kotlin @Serializable data class -> Swift Codable struct,
// type name prefixed OT, property names and @SerialName values unchanged,
// Kotlin defaults -> Swift defaults (+ decode fallback where Kotlin would
// apply the default), Long -> Int64, sealed class -> enum with associated
// values and flat-object Codable (same JSON shape as kotlinx.serialization).
// Types defined in models/*.kt (Batch 1A) are referenced OT-prefixed:
// OTContext, OTRuns, OTThumbnails, OTAccountInfo, OTButton, OTMenu,
// OTSubscriptionButton, OTThumbnailRenderer, OTContinuation, OTGridRenderer,
// OTSectionListRenderer, OTTabs, OTResponseContext, OTNavigationEndpoint,
// OTPlaylistPanelRenderer, OTSearchSuggestionsSectionRenderer,
// OTMusicShelfRenderer, OTMusicResponsiveListItemRenderer,
// OTContinuationItemRenderer, OTMusicDetailHeaderRenderer,
// OTMusicEditablePlaylistDetailHeaderRenderer, OTYouTubeDataPage.

import Foundation

// MARK: - body/AccountMenuBody.kt

struct OTAccountMenuBody: Codable {
    var context: OTContext
    var deviceTheme: String = "DEVICE_THEME_SELECTED"
    var userInterfaceTheme: String = "USER_INTERFACE_THEME_DARK"

    enum CodingKeys: String, CodingKey {
        case context, deviceTheme, userInterfaceTheme
    }

    init(context: OTContext,
         deviceTheme: String = "DEVICE_THEME_SELECTED",
         userInterfaceTheme: String = "USER_INTERFACE_THEME_DARK") {
        self.context = context
        self.deviceTheme = deviceTheme
        self.userInterfaceTheme = userInterfaceTheme
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        context = try container.decode(OTContext.self, forKey: .context)
        deviceTheme = try container.decodeIfPresent(String.self, forKey: .deviceTheme)
            ?? "DEVICE_THEME_SELECTED"
        userInterfaceTheme = try container.decodeIfPresent(String.self, forKey: .userInterfaceTheme)
            ?? "USER_INTERFACE_THEME_DARK"
    }
}

// MARK: - body/BrowseBody.kt
// (Kotlin imports Continuation but does not use it in this file.)

struct OTBrowseBody: Codable {
    var context: OTContext
    var browseId: String?
    var params: String?
    var continuation: String?
}

// MARK: - body/CreatePlaylistBody.kt

struct OTCreatePlaylistBody: Codable {
    var context: OTContext
    var title: String
    var privacyStatus: String = PrivacyStatus.PRIVATE
    var videoIds: [String]? = nil

    enum PrivacyStatus {
        static let PRIVATE = "PRIVATE"
        static let PUBLIC = "PUBLIC"
        static let UNLISTED = "UNLISTED"
    }

    enum CodingKeys: String, CodingKey {
        case context, title, privacyStatus, videoIds
    }

    init(context: OTContext,
         title: String,
         privacyStatus: String = PrivacyStatus.PRIVATE,
         videoIds: [String]? = nil) {
        self.context = context
        self.title = title
        self.privacyStatus = privacyStatus
        self.videoIds = videoIds
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        context = try container.decode(OTContext.self, forKey: .context)
        title = try container.decode(String.self, forKey: .title)
        privacyStatus = try container.decodeIfPresent(String.self, forKey: .privacyStatus)
            ?? PrivacyStatus.PRIVATE
        videoIds = try container.decodeIfPresent([String].self, forKey: .videoIds)
    }
}

// MARK: - body/EditPlaylistBody.kt

struct OTEditPlaylistBody: Codable {
    var context: OTContext
    var playlistId: String
    var actions: [OTAction]
}

/// Kotlin: @Serializable sealed class Action
enum OTAction: Codable {
    case addVideo(AddVideoAction)
    case addPlaylist(AddPlaylistAction)
    case moveVideo(MoveVideoAction)
    case removeVideo(RemoveVideoAction)
    case renamePlaylist(RenamePlaylistAction)

    struct AddVideoAction: Codable {
        var action: String = "ACTION_ADD_VIDEO"
        var addedVideoId: String

        enum CodingKeys: String, CodingKey { case action, addedVideoId }

        init(action: String = "ACTION_ADD_VIDEO", addedVideoId: String) {
            self.action = action
            self.addedVideoId = addedVideoId
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            action = try container.decodeIfPresent(String.self, forKey: .action)
                ?? "ACTION_ADD_VIDEO"
            addedVideoId = try container.decode(String.self, forKey: .addedVideoId)
        }
    }

    struct AddPlaylistAction: Codable {
        var action: String = "ACTION_ADD_PLAYLIST"
        var addedFullListId: String

        enum CodingKeys: String, CodingKey { case action, addedFullListId }

        init(action: String = "ACTION_ADD_PLAYLIST", addedFullListId: String) {
            self.action = action
            self.addedFullListId = addedFullListId
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            action = try container.decodeIfPresent(String.self, forKey: .action)
                ?? "ACTION_ADD_PLAYLIST"
            addedFullListId = try container.decode(String.self, forKey: .addedFullListId)
        }
    }

    struct MoveVideoAction: Codable {
        var action: String = "ACTION_MOVE_VIDEO_BEFORE"
        var setVideoId: String
        var movedSetVideoIdSuccessor: String?

        enum CodingKeys: String, CodingKey {
            case action, setVideoId, movedSetVideoIdSuccessor
        }

        init(action: String = "ACTION_MOVE_VIDEO_BEFORE",
             setVideoId: String,
             movedSetVideoIdSuccessor: String?) {
            self.action = action
            self.setVideoId = setVideoId
            self.movedSetVideoIdSuccessor = movedSetVideoIdSuccessor
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            action = try container.decodeIfPresent(String.self, forKey: .action)
                ?? "ACTION_MOVE_VIDEO_BEFORE"
            setVideoId = try container.decode(String.self, forKey: .setVideoId)
            movedSetVideoIdSuccessor = try container.decodeIfPresent(
                String.self, forKey: .movedSetVideoIdSuccessor)
        }
    }

    struct RemoveVideoAction: Codable {
        var action: String = "ACTION_REMOVE_VIDEO"
        var setVideoId: String
        var removedVideoId: String

        enum CodingKeys: String, CodingKey { case action, setVideoId, removedVideoId }

        init(action: String = "ACTION_REMOVE_VIDEO",
             setVideoId: String,
             removedVideoId: String) {
            self.action = action
            self.setVideoId = setVideoId
            self.removedVideoId = removedVideoId
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            action = try container.decodeIfPresent(String.self, forKey: .action)
                ?? "ACTION_REMOVE_VIDEO"
            setVideoId = try container.decode(String.self, forKey: .setVideoId)
            removedVideoId = try container.decode(String.self, forKey: .removedVideoId)
        }
    }

    struct RenamePlaylistAction: Codable {
        var action: String = "ACTION_SET_PLAYLIST_NAME"
        var playlistName: String

        enum CodingKeys: String, CodingKey { case action, playlistName }

        init(action: String = "ACTION_SET_PLAYLIST_NAME", playlistName: String) {
            self.action = action
            self.playlistName = playlistName
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            action = try container.decodeIfPresent(String.self, forKey: .action)
                ?? "ACTION_SET_PLAYLIST_NAME"
            playlistName = try container.decode(String.self, forKey: .playlistName)
        }
    }

    private enum CodingKeys: String, CodingKey { case action }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let action = try container.decodeIfPresent(String.self, forKey: .action)
        switch action {
        case "ACTION_ADD_VIDEO":
            self = .addVideo(try AddVideoAction(from: decoder))
        case "ACTION_ADD_PLAYLIST":
            self = .addPlaylist(try AddPlaylistAction(from: decoder))
        case "ACTION_MOVE_VIDEO_BEFORE":
            self = .moveVideo(try MoveVideoAction(from: decoder))
        case "ACTION_REMOVE_VIDEO":
            self = .removeVideo(try RemoveVideoAction(from: decoder))
        case "ACTION_SET_PLAYLIST_NAME":
            self = .renamePlaylist(try RenamePlaylistAction(from: decoder))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .action, in: container,
                debugDescription: "Unknown OTAction action: \(action ?? "nil")")
        }
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .addVideo(let value): try value.encode(to: encoder)
        case .addPlaylist(let value): try value.encode(to: encoder)
        case .moveVideo(let value): try value.encode(to: encoder)
        case .removeVideo(let value): try value.encode(to: encoder)
        case .renamePlaylist(let value): try value.encode(to: encoder)
        }
    }
}

// MARK: - body/GetQueueBody.kt

struct OTGetQueueBody: Codable {
    var context: OTContext
    var videoIds: [String]?
    var playlistId: String?
}

// MARK: - body/GetSearchSuggestionsBody.kt

struct OTGetSearchSuggestionsBody: Codable {
    var context: OTContext
    var input: String
}

// MARK: - body/GetTranscriptBody.kt

struct OTGetTranscriptBody: Codable {
    var context: OTContext
    var params: String
}

// MARK: - body/LikeBody.kt

struct OTLikeBody: Codable {
    var context: OTContext
    var target: Target

    /// Kotlin: @Serializable sealed class Target
    enum Target: Codable {
        case video(VideoTarget)
        case playlist(PlaylistTarget)

        struct VideoTarget: Codable {
            var videoId: String
        }

        struct PlaylistTarget: Codable {
            var playlistId: String
        }

        private enum CodingKeys: String, CodingKey { case videoId, playlistId }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if container.contains(.videoId) {
                self = .video(try VideoTarget(from: decoder))
            } else if container.contains(.playlistId) {
                self = .playlist(try PlaylistTarget(from: decoder))
            } else {
                throw DecodingError.dataCorrupted(
                    DecodingError.Context(
                        codingPath: decoder.codingPath,
                        debugDescription: "OTLikeBody.Target has neither videoId nor playlistId"))
            }
        }

        func encode(to encoder: Encoder) throws {
            switch self {
            case .video(let value): try value.encode(to: encoder)
            case .playlist(let value): try value.encode(to: encoder)
            }
        }
    }
}

// MARK: - body/NextBody.kt

struct OTNextBody: Codable {
    var context: OTContext
    var videoId: String?
    var playlistId: String?
    var playlistSetVideoId: String?
    var index: Int?
    var params: String?
    var continuation: String?
}

// MARK: - body/PlayerBody.kt

struct OTPlayerBody: Codable {
    var context: OTContext
    var videoId: String
    var playlistId: String?
    var playbackContext: PlaybackContext? = nil
    var serviceIntegrityDimensions: ServiceIntegrityDimensions? = nil

    struct PlaybackContext: Codable {
        var contentPlaybackContext: ContentPlaybackContext

        struct ContentPlaybackContext: Codable {
            var signatureTimestamp: Int
        }
    }

    struct ServiceIntegrityDimensions: Codable {
        var poToken: String
    }
}

// MARK: - body/SearchBody.kt

struct OTSearchBody: Codable {
    var context: OTContext
    var query: String?
    var params: String?
}

// MARK: - body/SubscribeBody.kt
// (Kotlin property order: channelIds first, then context.)

struct OTSubscribeBody: Codable {
    var channelIds: [String]
    var context: OTContext
}

// MARK: - response/AccountMenuResponse.kt
// (Kotlin imports Thumbnail but only uses Thumbnails in this file.)

struct OTAccountMenuResponse: Codable {
    var actions: [Action]

    struct Action: Codable {
        var openPopupAction: OpenPopupAction

        struct OpenPopupAction: Codable {
            var popup: Popup

            struct Popup: Codable {
                var multiPageMenuRenderer: MultiPageMenuRenderer

                struct MultiPageMenuRenderer: Codable {
                    var header: Header?

                    struct Header: Codable {
                        var activeAccountHeaderRenderer: ActiveAccountHeaderRenderer

                        struct ActiveAccountHeaderRenderer: Codable {
                            var accountName: OTRuns
                            var email: OTRuns?
                            var channelHandle: OTRuns?
                            var accountPhoto: OTThumbnails

                            func toAccountInfo() -> OTAccountInfo? {
                                guard let name = accountName.runs?.first?.text else {
                                    return nil
                                }
                                return OTAccountInfo(
                                    name: name,
                                    email: email?.runs?.first?.text,
                                    channelHandle: channelHandle?.runs?.first?.text,
                                    thumbnailUrl: accountPhoto.thumbnails.last?.normalizedUrl
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - response/AddItemYouTubePlaylistResponse.kt

struct OTAddItemYouTubePlaylistResponse: Codable {
    var status: String
    var playlistEditResults: [PlaylistEditResult]

    struct PlaylistEditResult: Codable {
        var playlistEditVideoAddedResultData: PlaylistEditVideoAddedResultData

        struct PlaylistEditVideoAddedResultData: Codable {
            var setVideoId: String
            var videoId: String
        }
    }
}

// MARK: - response/BrowseResponse.kt

struct OTBrowseResponse: Codable {
    var contents: Contents?
    var continuationContents: ContinuationContents?
    var onResponseReceivedActions: [ResponseAction]?
    var header: Header?
    var microformat: Microformat?
    var responseContext: OTResponseContext
    var background: OTThumbnailRenderer?

    struct Contents: Codable {
        var singleColumnBrowseResultsRenderer: OTTabs?
        var sectionListRenderer: OTSectionListRenderer?
        var twoColumnBrowseResultsRenderer: TwoColumnBrowseResultsRenderer?
    }

    struct TwoColumnBrowseResultsRenderer: Codable {
        var tabs: [OTTabs.Tab?]?
        var secondaryContents: SecondaryContents?
    }

    struct SecondaryContents: Codable {
        var sectionListRenderer: OTSectionListRenderer?
    }

    struct ContinuationContents: Codable {
        var sectionListContinuation: SectionListContinuation?
        var musicPlaylistShelfContinuation: MusicPlaylistShelfContinuation?
        var gridContinuation: GridContinuation?
        var musicShelfContinuation: OTMusicShelfRenderer?

        struct SectionListContinuation: Codable {
            var contents: [OTSectionListRenderer.Content] = []
            var continuations: [OTContinuation]?

            enum CodingKeys: String, CodingKey { case contents, continuations }

            init(contents: [OTSectionListRenderer.Content] = [],
                 continuations: [OTContinuation]?) {
                self.contents = contents
                self.continuations = continuations
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                contents = try container.decodeIfPresent(
                    [OTSectionListRenderer.Content].self, forKey: .contents) ?? []
                continuations = try container.decodeIfPresent(
                    [OTContinuation].self, forKey: .continuations)
            }
        }

        struct MusicPlaylistShelfContinuation: Codable {
            var contents: [OTMusicShelfRenderer.Content] = []
            var continuations: [OTContinuation]?

            enum CodingKeys: String, CodingKey { case contents, continuations }

            init(contents: [OTMusicShelfRenderer.Content] = [],
                 continuations: [OTContinuation]?) {
                self.contents = contents
                self.continuations = continuations
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                contents = try container.decodeIfPresent(
                    [OTMusicShelfRenderer.Content].self, forKey: .contents) ?? []
                continuations = try container.decodeIfPresent(
                    [OTContinuation].self, forKey: .continuations)
            }
        }

        struct GridContinuation: Codable {
            var items: [OTGridRenderer.Item] = []
            var continuations: [OTContinuation]?

            enum CodingKeys: String, CodingKey { case items, continuations }

            init(items: [OTGridRenderer.Item] = [],
                 continuations: [OTContinuation]?) {
                self.items = items
                self.continuations = continuations
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                items = try container.decodeIfPresent(
                    [OTGridRenderer.Item].self, forKey: .items) ?? []
                continuations = try container.decodeIfPresent(
                    [OTContinuation].self, forKey: .continuations)
            }
        }
    }

    struct ResponseAction: Codable {
        var appendContinuationItemsAction: ContinuationItems?

        struct ContinuationItems: Codable {
            var continuationItems: [OTMusicShelfRenderer.Content]?
        }
    }

    struct Header: Codable {
        var musicImmersiveHeaderRenderer: MusicImmersiveHeaderRenderer?
        var musicDetailHeaderRenderer: OTMusicDetailHeaderRenderer?
        var musicEditablePlaylistDetailHeaderRenderer: OTMusicEditablePlaylistDetailHeaderRenderer?
        var musicVisualHeaderRenderer: MusicVisualHeaderRenderer?
        var musicHeaderRenderer: MusicHeaderRenderer?

        struct MusicImmersiveHeaderRenderer: Codable {
            var title: OTRuns
            var description: OTRuns?
            var thumbnail: OTThumbnailRenderer?
            var playButton: OTButton?
            var startRadioButton: OTButton?
            var subscriptionButton: OTSubscriptionButton?
            var monthlyListenerCount: OTRuns? = nil
            var menu: OTMenu
        }

        struct MusicVisualHeaderRenderer: Codable {
            var title: OTRuns
            var foregroundThumbnail: OTThumbnailRenderer
            var thumbnail: OTThumbnailRenderer?
        }

        struct Buttons: Codable {
            var menuRenderer: OTMenu.MenuRenderer?
        }

        struct MusicHeaderRenderer: Codable {
            var buttons: [Buttons]?
            var title: OTRuns?
            var thumbnail: MusicThumbnailRenderer?
            var subtitle: OTRuns?
            var secondSubtitle: OTRuns?
            var straplineTextOne: OTRuns?
            var straplineThumbnail: MusicThumbnailRenderer?
        }

        struct MusicThumbnail: Codable {
            var url: String?

            var normalizedUrl: String? {
                guard let url else { return nil }
                return url.hasPrefix("//") ? "https:\(url)" : url
            }
        }

        // Kotlin data class is self-recursive
        // (musicThumbnailRenderer: MusicThumbnailRenderer); a Swift struct
        // cannot contain itself, so this one type is a final class with the
        // identical properties and JSON shape.
        final class MusicThumbnailRenderer: Codable {
            var musicThumbnailRenderer: MusicThumbnailRenderer
            var thumbnails: [MusicThumbnail]?

            init(musicThumbnailRenderer: MusicThumbnailRenderer,
                 thumbnails: [MusicThumbnail]?) {
                self.musicThumbnailRenderer = musicThumbnailRenderer
                self.thumbnails = thumbnails
            }
        }
    }

    struct Microformat: Codable {
        var microformatDataRenderer: MicroformatDataRenderer?

        struct MicroformatDataRenderer: Codable {
            var urlCanonical: String?
        }
    }
}

// MARK: - response/ContinuationResponse.kt

struct OTContinuationResponse: Codable {
    var onResponseReceivedActions: [ResponseAction]?

    struct ResponseAction: Codable {
        var appendContinuationItemsAction: ContinuationItems?
    }

    struct ContinuationItems: Codable {
        var continuationItems: [OTMusicShelfRenderer.Content]?
    }
}

// MARK: - response/CreatePlaylistResponse.kt

struct OTCreatePlaylistResponse: Codable {
    var playlistId: String
}

// MARK: - response/GetQueueResponse.kt

struct OTGetQueueResponse: Codable {
    var queueDatas: [QueueData]

    struct QueueData: Codable {
        var content: OTPlaylistPanelRenderer.Content
    }
}

// MARK: - response/GetSearchSuggestionsResponse.kt

struct OTGetSearchSuggestionsResponse: Codable {
    var contents: [Content]?

    struct Content: Codable {
        var searchSuggestionsSectionRenderer: OTSearchSuggestionsSectionRenderer
    }
}

// MARK: - response/GetTranscriptResponse.kt

struct OTGetTranscriptResponse: Codable {
    var actions: [Action]?

    struct Action: Codable {
        var updateEngagementPanelAction: UpdateEngagementPanelAction

        struct UpdateEngagementPanelAction: Codable {
            var content: Content

            struct Content: Codable {
                var transcriptRenderer: TranscriptRenderer

                struct TranscriptRenderer: Codable {
                    var body: Body

                    struct Body: Codable {
                        var transcriptBodyRenderer: TranscriptBodyRenderer

                        struct TranscriptBodyRenderer: Codable {
                            var cueGroups: [CueGroup]

                            struct CueGroup: Codable {
                                var transcriptCueGroupRenderer: TranscriptCueGroupRenderer

                                struct TranscriptCueGroupRenderer: Codable {
                                    var cues: [Cue]

                                    struct Cue: Codable {
                                        var transcriptCueRenderer: TranscriptCueRenderer

                                        struct TranscriptCueRenderer: Codable {
                                            var cue: SimpleText
                                            var startOffsetMs: Int64
                                            var durationMs: Int64

                                            struct SimpleText: Codable {
                                                var simpleText: String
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
}

// MARK: - response/NextResponse.kt

struct OTNextResponse: Codable {
    var contents: Contents
    var continuationContents: ContinuationContents?
    var currentVideoEndpoint: OTNavigationEndpoint?

    struct Contents: Codable {
        var singleColumnMusicWatchNextResultsRenderer: SingleColumnMusicWatchNextResultsRenderer?
        var twoColumnWatchNextResults: OTYouTubeDataPage.Contents.TwoColumnWatchNextResults?

        struct SingleColumnMusicWatchNextResultsRenderer: Codable {
            var tabbedRenderer: TabbedRenderer?

            struct TabbedRenderer: Codable {
                var watchNextTabbedResultsRenderer: WatchNextTabbedResultsRenderer?

                struct WatchNextTabbedResultsRenderer: Codable {
                    var tabs: [OTTabs.Tab]
                }
            }
        }
    }

    struct ContinuationContents: Codable {
        var playlistPanelContinuation: OTPlaylistPanelRenderer
    }
}

// MARK: - response/PlayerResponse.kt
// PlayerResponse with YouTubeClient.WEB_REMIX client (Kotlin doc comment).

struct OTPlayerResponse: Codable {
    var responseContext: OTResponseContext
    var playabilityStatus: PlayabilityStatus
    var playerConfig: PlayerConfig?
    var streamingData: StreamingData?
    var videoDetails: VideoDetails?
    // @SerialName("playbackTracking") — same as property name
    var playbackTracking: PlaybackTracking?

    struct PlayabilityStatus: Codable {
        var status: String
        var reason: String?
    }

    struct PlayerConfig: Codable {
        var audioConfig: AudioConfig

        struct AudioConfig: Codable {
            var loudnessDb: Double?
            var perceptualLoudnessDb: Double?
        }
    }

    struct StreamingData: Codable {
        var formats: [Format]?
        var adaptiveFormats: [Format]
        var expiresInSeconds: Int? = nil

        struct Format: Codable {
            var itag: Int
            var url: String?
            var mimeType: String
            var bitrate: Int
            var width: Int?
            var height: Int?
            var contentLength: Int64?
            var quality: String
            var fps: Int?
            var qualityLabel: String?
            var averageBitrate: Int?
            var audioQuality: String?
            var approxDurationMs: String?
            var audioSampleRate: Int?
            var audioChannels: Int?
            var loudnessDb: Double?
            var lastModified: Int64?
            var signatureCipher: String?
            var cipher: String?

            var isAudio: Bool {
                width == nil
            }
        }
    }

    struct VideoDetails: Codable {
        var videoId: String
        var title: String
        var author: String
        var channelId: String
        var lengthSeconds: String
        var musicVideoType: String?
        var viewCount: String
        var thumbnail: OTThumbnails
    }

    struct PlaybackTracking: Codable {
        // @SerialName("videostatsPlaybackUrl") — same as property name
        var videostatsPlaybackUrl: VideostatsPlaybackUrl?
        // @SerialName("videostatsWatchtimeUrl") — same as property name
        var videostatsWatchtimeUrl: VideostatsWatchtimeUrl?
        // @SerialName("atrUrl") — same as property name
        var atrUrl: AtrUrl?

        struct VideostatsPlaybackUrl: Codable {
            // @SerialName("baseUrl") — same as property name
            var baseUrl: String?
        }

        struct VideostatsWatchtimeUrl: Codable {
            // @SerialName("baseUrl") — same as property name
            var baseUrl: String?
        }

        struct AtrUrl: Codable {
            // @SerialName("baseUrl") — same as property name
            var baseUrl: String?
        }
    }
}

// MARK: - response/SearchResponse.kt

struct OTSearchResponse: Codable {
    var contents: Contents?
    var continuationContents: ContinuationContents?

    struct Contents: Codable {
        var tabbedSearchResultsRenderer: OTTabs?
    }

    struct ContinuationContents: Codable {
        var musicShelfContinuation: MusicShelfContinuation

        struct MusicShelfContinuation: Codable {
            var contents: [Content]
            var continuations: [OTContinuation]?

            struct Content: Codable {
                var musicResponsiveListItemRenderer: OTMusicResponsiveListItemRenderer? = nil
                var continuationItemRenderer: OTContinuationItemRenderer? = nil
            }
        }
    }
}
