// ScreensA.swift — Batch 7C line-by-line port: ui/screens A-H
// AccountScreen.kt (208), AiAssistantScreen.kt (1513), AlbumScreen.kt (2027),
// AlwaysOnDisplayScreen.kt (1428), BrowseScreen.kt (152), CarModeScreen.kt (1865),
// ChartsScreen.kt (346), DownloadQueueScreen.kt (183), ExploreScreen.kt (441),
// FloatingVoiceOverlay.kt (230), HistoryScreen.kt (518), HomeScreen.kt (504),
// HomeScreenComponents.kt (1289), artist/ArtistAlbumsScreen.kt (165),
// artist/ArtistItemsScreen.kt (345), artist/ArtistScreen.kt (1610),
// artist/ArtistSongsScreen.kt (219) — 17 files, 13043 Kotlin lines.
// iOS limits captioned inline: always-on wake word, true AOD, CarPlay entitlement,
// MediaStore cover save, Palette extraction, Toast/Snackbar.
import SwiftUI
import Foundation

// ScreensA_part1.swift — Batch 7C Part 1: line-by-line Android (Compose) -> iOS 17 SwiftUI port.
// Parent adds: import SwiftUI (no imports in this fragment, per task).
// Uses existing OTTheme (#ED5564 accent / #050507 bg), Font.poppins, View.otBackground() from Theme.swift.
// ComponentsA/B type names were skimmed only (OT/OTCB prefixed); their initializers were NOT read,
// so rows/chips/placeholders below are self-contained SA1-suffixed replicas (no name collisions,
// no guessed component signatures) matching the Android call sites' layout/order/text/actions.
// All nav/player/DB/ViewModel deps are injected closures/bindings with defaults; routes are passed
// verbatim as Android route strings ("album/<id>", "online_playlist/<id>", "artist/<id>", ...)
// for the parent router to resolve. LocalPlayerAwareWindowInsets -> bottom padding 168
// (floating toolbar 72 + 12 + mini player 64 + spacing) + SwiftUI safe area; edge-to-edge bg.
// HapticFeedbackType.LongPress -> .sensoryFeedback(.impact(weight: .heavy)) trigger counters.
// combinedClickable(onClick/onLongClick) -> LongPressGesture.exclusively(before: TapGesture()).

extension Color {
    init(otsa1Hex hex: UInt) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// InnerTube YTItem (SongItem/AlbumItem/ArtistItem/PlaylistItem) flattened for the UI layer.
struct OTSA1Item: Identifiable, Hashable {
    enum Kind: String, Hashable { case song, album, artist, playlist, video }
    var id: String
    var title: String
    var subtitle: String = ""
    var thumbnailURL: URL? = nil
    var kind: Kind = .song
    /// Artist names, for History search filtering (song.artists.any { it.name.contains(query) }).
    var artistNames: [String] = []
}

/// ChartsPage.Section / HistoryPage section (title + items).
struct OTSA1Section: Identifiable {
    var id: String
    var title: String?
    var items: [OTSA1Item]
    init(id: String? = nil, title: String?, items: [OTSA1Item]) {
        self.id = id ?? (title ?? "")
        self.title = title
        self.items = items
    }
}

extension Array where Element == OTSA1Item {
    /// Kotlin distinctBy { it.id }.
    var distinctByIDSA1: [OTSA1Item] {
        var seen = Set<String>()
        return filter { seen.insert($0.id).inserted }
    }
}

/// ui/component/IconButton.kt: tap + optional long-press (backToMain).
struct OTSA1IconButton: View {
    var systemName: String
    var size: CGFloat = 24
    var action: () -> Void = {}
    var longPressAction: (() -> Void)? = nil
    var body: some View {
        // Exclusive long-press vs tap so backToMain does not also fire navigateUp.
        Image(systemName: systemName)
            .font(.system(size: size * 0.82))
            .foregroundStyle(Color.white)
            .frame(width: 48, height: 48)
            .otsa1CombinedClickable(onClick: action, onLongClick: { longPressAction?() })
            .accessibilityAddTraits(.isButton)
    }
}

/// Material3 TopAppBar (titleLarge Poppins, back arrow, trailing actions), fixed header replica.
struct OTSA1TopBar<Title: View, Actions: View>: View {
    var backIcon: String = "arrow.left" // R.drawable.arrow_back / R.drawable.close
    var onBack: () -> Void = {}
    var onBackLongPress: (() -> Void)? = nil
    @ViewBuilder var title: () -> Title
    @ViewBuilder var actions: () -> Actions
    var body: some View {
        HStack(spacing: 0) {
            OTSA1IconButton(systemName: backIcon, action: onBack, longPressAction: onBackLongPress)
            title()
                .font(.poppins(22))
                .foregroundStyle(Color.white)
                .lineLimit(1)
            Spacer(minLength: 0)
            actions()
        }
        .padding(.horizontal, 4)
        .frame(height: 64)
        .background(OTTheme.background)
    }
}

extension OTSA1TopBar where Title == Text, Actions == EmptyView {
    init(titleText: String, onBack: @escaping () -> Void = {},
         onBackLongPress: (() -> Void)? = nil) {
        self.onBack = onBack
        self.onBackLongPress = onBackLongPress
        self.title = { Text(titleText) }
        self.actions = { EmptyView() }
    }
}

/// ui/component/ChipsRow.kt: horizontally scrolling filter chips.
struct OTSA1ChipsRow<T: Hashable>: View {
    var chips: [(T, String)]
    var currentValue: T
    var onValueUpdate: (T) -> Void = { _ in }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in
                    let selected = chip.0 == currentValue
                    Button { onValueUpdate(chip.0) } label: {
                        Text(chip.1)
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(selected ? Color.white : OTTheme.onSurfaceVariant)
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(selected ? OTTheme.accent : OTTheme.surfaceContainerHigh)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}

/// ui/component/NavigationTitle.kt: section title, optionally clickable (chevron affordance).
struct OTSA1NavigationTitle: View {
    var title: String
    var onClick: (() -> Void)? = nil
    var body: some View {
        Button { onClick?() } label: {
            HStack(spacing: 4) {
                Text(title)
                    .font(.poppins(20, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                if onClick != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(onClick == nil)
    }
}

struct OTSA1CombinedClickable: ViewModifier {
    var onClick: () -> Void = {}
    var onLongClick: () -> Void = {}
    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .gesture(
                LongPressGesture(minimumDuration: 0.5)
                    .exclusively(before: TapGesture())
                    .onEnded { value in
                        switch value {
                        case .first(_): onLongClick()
                        case .second(_): onClick()
                        }
                    }
            )
    }
}

extension View {
    func otsa1CombinedClickable(onClick: @escaping () -> Void = {},
                                onLongClick: @escaping () -> Void = {}) -> some View {
        modifier(OTSA1CombinedClickable(onClick: onClick, onLongClick: onLongClick))
    }
}

/// Async thumbnail with music_note placeholder (Coil AsyncImage replica).
struct OTSA1Thumbnail: View {
    var url: URL?
    var cornerRadius: CGFloat = OTTheme.thumbnailCornerRadius
    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    OTTheme.surfaceContainerHigh
                    Image(systemName: "music.note")
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

/// Playing indicator overlay (Items.kt PlayingIndicatorBox): accent disc, play/pause glyph.
struct OTSA1PlayingBadge: View {
    var isPlaying: Bool
    var body: some View {
        ZStack {
            Circle().fill(OTTheme.accent.opacity(0.9))
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: 14))
                .foregroundStyle(Color.white)
        }
        .frame(width: 36, height: 36)
    }
}

/// ui/component/YouTubeGridItem.kt (fillMaxWidth variant): square thumb, title, subtitle.
struct OTSA1GridItem: View {
    var item: OTSA1Item
    var isActive: Bool = false
    var isPlaying: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                OTSA1Thumbnail(url: item.thumbnailURL, cornerRadius: OTTheme.gridThumbnailCornerRadius)
                    .aspectRatio(1, contentMode: .fit)
                if isActive { OTSA1PlayingBadge(isPlaying: isPlaying) }
            }
            Text(item.title)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(isActive ? OTTheme.accent : Color.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if !item.subtitle.isEmpty {
                Text(item.subtitle)
                    .font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
    }
}

/// ui/component/YouTubeListItem.kt / SongListItem.kt: 64pt row, 48pt thumb (ListItemHeight).
struct OTSA1ListItem<Trailing: View>: View {
    var item: OTSA1Item
    var isActive: Bool = false
    var isPlaying: Bool = false
    var showInLibraryIcon: Bool = false
    var isSelected: Bool = false
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                OTSA1Thumbnail(url: item.thumbnailURL)
                    .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize)
                if isActive {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.white)
                        .shadow(radius: 4)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(item.title)
                        .font(.poppins(16))
                        .foregroundStyle(isActive ? OTTheme.accent : Color.white)
                        .lineLimit(1)
                    if showInLibraryIcon {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.poppins(14))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(OTTheme.accent)
            }
            trailing()
        }
        .padding(.horizontal, 12)
        .frame(height: OTTheme.listItemHeight)
        .background(isSelected ? OTTheme.primaryContainer : Color.clear)
    }
}

extension OTSA1ListItem where Trailing == EmptyView {
    init(item: OTSA1Item, isActive: Bool = false, isPlaying: Bool = false,
         showInLibraryIcon: Bool = false, isSelected: Bool = false) {
        self.item = item
        self.isActive = isActive
        self.isPlaying = isPlaying
        self.showInLibraryIcon = showInLibraryIcon
        self.isSelected = isSelected
        self.trailing = { EmptyView() }
    }
}

/// ui/component/shimmer/ShimmerHost.kt: pulsing opacity over placeholder content.
struct OTSA1ShimmerHost<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var dimmed = false
    var body: some View {
        content()
            .opacity(dimmed ? 0.45 : 0.9)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    dimmed = true
                }
            }
    }
}

/// ui/component/shimmer/TextPlaceholder.kt.
struct OTSA1TextPlaceholder: View {
    var height: CGFloat = 36
    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(OTTheme.surfaceContainerHigh)
            .frame(height: height)
    }
}

/// ui/component/shimmer/GridItemPlaceHolder.kt (fillMaxWidth variant).
struct OTSA1GridItemPlaceholder: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: OTTheme.gridThumbnailCornerRadius)
                .fill(OTTheme.surfaceContainerHigh)
                .aspectRatio(1, contentMode: .fit)
            RoundedRectangle(cornerRadius: 4).fill(OTTheme.surfaceContainerHigh)
                .frame(height: 14)
            RoundedRectangle(cornerRadius: 4).fill(OTTheme.surfaceContainerHigh)
                .frame(width: 80, height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
    }
}

/// Charts/Explore loading shimmer: title placeholder + 4-row horizontal list placeholders
/// + grid placeholders. Explore adds a second grid block and mood-button placeholders.
struct OTSA1ChartsShimmer: View {
    var includeExploreExtras: Bool = false
    var body: some View {
        OTSA1ShimmerHost {
            VStack(alignment: .leading, spacing: 0) {
                OTSA1TextPlaceholder(height: 36)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 160) // fillMaxWidth(0.5f) approx
                GeometryReader { geo in
                    let factor: CGFloat = geo.size.width * 0.475 >= 320 ? 0.475 : 0.9
                    let itemWidth = geo.size.width * factor
                    LazyHGrid(
                        rows: Array(repeating: GridItem(.fixed(OTTheme.listItemHeight), spacing: 0), count: 4),
                        spacing: 0
                    ) {
                        ForEach(0..<4, id: \.self) { _ in
                            HStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.white.opacity(0.9)) // onSurface
                                    .frame(width: OTTheme.listItemHeight - 16,
                                           height: OTTheme.listItemHeight - 16)
                                VStack(alignment: .leading, spacing: 8) {
                                    Rectangle().fill(Color.white.opacity(0.9))
                                        .frame(width: 120, height: 16)
                                    Rectangle().fill(Color.white.opacity(0.9))
                                        .frame(width: 80, height: 12)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(8)
                            .frame(width: itemWidth)
                        }
                    }
                    .padding(.leading, 4)
                }
                .frame(height: OTTheme.listItemHeight * 4)
                gridPlaceholderBlock
                if includeExploreExtras {
                    gridPlaceholderBlock
                    OTSA1TextPlaceholder(height: 36)
                        .padding(.vertical, 12).padding(.horizontal, 12)
                        .frame(width: 274, alignment: .leading)
                    ForEach(0..<4, id: \.self) { _ in
                        HStack(spacing: 0) {
                            ForEach(0..<2, id: \.self) { _ in
                                OTSA1TextPlaceholder(height: 108) // MoodAndGenresButtonHeight
                                    .padding(.horizontal, 6)
                                    .frame(width: 212)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }
    private var gridPlaceholderBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTSA1TextPlaceholder(height: 36)
                .padding(.vertical, 12).padding(.horizontal, 12)
                .frame(width: 274, alignment: .leading) // width(250.dp) + padding
            HStack(spacing: 0) {
                OTSA1GridItemPlaceholder().frame(width: 160)
                OTSA1GridItemPlaceholder().frame(width: 160)
                Spacer(minLength: 0)
            }
        }
    }
}

/// LazyHorizontalGrid(rows = Fixed(4)) of YouTubeListItem with snap fling
/// (SnapLayoutInfoProvider -> iOS 17 .scrollTargetBehavior(.viewAligned), approximated).
struct OTSA1HorizontalSongGrid: View {
    var songs: [OTSA1Item]
    var activeID: String? = nil
    var isPlaying: Bool = false
    var onTapSong: (OTSA1Item) -> Void = { _ in }
    var onLongPressSong: (OTSA1Item) -> Void = { _ in }
    var onMenuSong: (OTSA1Item) -> Void = { _ in }
    var body: some View {
        GeometryReader { geo in
            // horizontalLazyGridItemWidthFactor = if (maxWidth * 0.475f >= 320.dp) 0.475f else 0.9f
            let factor: CGFloat = geo.size.width * 0.475 >= 320 ? 0.475 : 0.9
            let itemWidth = geo.size.width * factor
            // scaledItemHeight (fontScale) -> fixed ListItemHeight 64; Dynamic Type scales text only.
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(
                    rows: Array(repeating: GridItem(.fixed(OTTheme.listItemHeight), spacing: 0), count: 4),
                    spacing: 0
                ) {
                    ForEach(songs.distinctByIDSA1) { song in
                        OTSA1ListItem(item: song, isActive: song.id == activeID, isPlaying: isPlaying) {
                            OTSA1IconButton(systemName: "ellipsis") { onMenuSong(song) } // more_vert
                        }
                        .frame(width: itemWidth)
                        .otsa1CombinedClickable(
                            onClick: { onTapSong(song) },
                            onLongClick: { onLongPressSong(song) }
                        )
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
        .frame(height: OTTheme.listItemHeight * 4)
    }
}

/// LazyRow of YouTubeGridItem (Top music videos / New release albums).
struct OTSA1GridRow: View {
    var items: [OTSA1Item]
    var activeID: String? = nil
    var isPlaying: Bool = false
    var onTapItem: (OTSA1Item) -> Void = { _ in }
    var onLongPressItem: (OTSA1Item) -> Void = { _ in }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(items.distinctByIDSA1) { item in
                    OTSA1GridItem(item: item, isActive: item.id == activeID, isPlaying: isPlaying)
                        .frame(width: OTTheme.gridThumbnailHeight + 24)
                        .otsa1CombinedClickable(
                            onClick: { onTapItem(item) },
                            onLongClick: { onLongPressItem(item) }
                        )
                        .transition(.opacity) // Modifier.animateItem() approx
                }
            }
        }
    }
}

/// Shared song tap: togglePlayPause if active, else playQueue(YouTubeQueue(WatchEndpoint(videoId))).
struct OTSA1SongTapHandler {
    var activeID: String?
    var onTogglePlayPause: () -> Void
    var onPlaySong: (OTSA1Item) -> Void
    func callAsFunction(_ song: OTSA1Item) {
        if song.id == activeID { onTogglePlayPause() } else { onPlaySong(song) }
    }
}

// MARK: - AccountScreen.kt (208 lines)

/// viewmodels/AccountContentType.
enum OTAccountContentTypeSA1: Hashable { case playlists, albums, artists }

struct OTAccountScreen: View {
    // AccountViewModel StateFlows; nil = still loading (shimmer), as in Android.
    var playlists: [OTSA1Item]? = nil
    var albums: [OTSA1Item]? = nil
    var artists: [OTSA1Item]? = nil
    var onSelectContentType: (OTAccountContentTypeSA1) -> Void = { _ in }
    var onNavigate: (String) -> Void = { _ in }
    var onBack: () -> Void = {}
    var onBackLongPress: () -> Void = {} // navController.backToMain()
    // LocalMenuState.show { YouTubePlaylistMenu / YouTubeAlbumMenu / YouTubeArtistMenu }
    var onShowPlaylistMenu: (OTSA1Item) -> Void = { _ in }
    var onShowAlbumMenu: (OTSA1Item) -> Void = { _ in }
    var onShowArtistMenu: (OTSA1Item) -> Void = { _ in }

    @State private var selectedContentType: OTAccountContentTypeSA1 = .playlists
    @State private var hapticCount = 0

    var body: some View {
        VStack(spacing: 0) {
            OTSA1TopBar(titleText: "Account", onBack: onBack, onBackLongPress: onBackLongPress)
            ScrollView {
                VStack(spacing: 0) {
                    // ChipsRow spanning maxLineSpan
                    OTSA1ChipsRow(
                        chips: [
                            (.playlists, "Playlists"), // R.string.filter_playlists
                            (.albums, "Albums"),       // R.string.filter_albums
                            (.artists, "Artists"),     // R.string.filter_artists
                        ],
                        currentValue: selectedContentType,
                        onValueUpdate: {
                            selectedContentType = $0
                            onSelectContentType($0) // viewModel.setSelectedContentType(it)
                        }
                    )
                    // LazyVerticalGrid(columns = GridCells.Adaptive(GridThumbnailHeight + 24.dp))
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: OTTheme.gridThumbnailHeight + 24), spacing: 0)],
                        spacing: 0
                    ) {
                        switch selectedContentType {
                        case .playlists:
                            gridItems(playlists, routePrefix: "online_playlist", menu: onShowPlaylistMenu)
                        case .albums:
                            gridItems(albums, routePrefix: "album", menu: onShowAlbumMenu)
                        case .artists:
                            gridItems(artists, routePrefix: "artist", menu: onShowArtistMenu)
                        }
                    }
                }
                .padding(.bottom, 168) // LocalPlayerAwareWindowInsets
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background.ignoresSafeArea())
        .otBackground()
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticCount)
    }

    @ViewBuilder
    private func gridItems(_ items: [OTSA1Item]?, routePrefix: String,
                           menu: @escaping (OTSA1Item) -> Void) -> some View {
        ForEach((items ?? []).distinctByIDSA1) { item in
            OTSA1GridItem(item: item)
                .otsa1CombinedClickable(
                    onClick: { onNavigate("\(routePrefix)/\(item.id)") },
                    onLongClick: {
                        hapticCount += 1 // HapticFeedbackType.LongPress
                        menu(item)
                    }
                )
        }
        if items == nil {
            ForEach(0..<8, id: \.self) { _ in
                OTSA1ShimmerHost { OTSA1GridItemPlaceholder() }
            }
        }
    }
}

// MARK: - BrowseScreen.kt (152 lines)

struct OTBrowseScreen: View {
    var browseId: String? = nil
    // BrowseViewModel.title / .items; items nil = nothing rendered, empty = 8 shimmers (Android quirk kept).
    var title: String? = nil
    var items: [OTSA1Item]? = nil
    var isPlaying: Bool = false
    // mediaMetadata is collected in Android but unused in this screen; activeID kept for parity.
    var activeID: String? = nil
    var onNavigate: (String) -> Void = { _ in }
    var onBack: () -> Void = {}
    var onBackLongPress: () -> Void = {}
    var onShowAlbumMenu: (OTSA1Item) -> Void = { _ in }
    var onShowPlaylistMenu: (OTSA1Item) -> Void = { _ in }
    var onShowArtistMenu: (OTSA1Item) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            OTSA1TopBar(titleText: title ?? "", onBack: onBack, onBackLongPress: onBackLongPress)
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: OTTheme.gridThumbnailHeight + 24), spacing: 0)],
                    spacing: 0
                ) {
                    if let items {
                        ForEach(items.distinctByIDSA1) { item in
                            // YouTubeGridItem(isPlaying = isPlaying, fillMaxWidth = true); no isActive in Android.
                            OTSA1GridItem(item: item, isActive: false, isPlaying: isPlaying)
                                .otsa1CombinedClickable(
                                    onClick: {
                                        switch item.kind {
                                        case .album: onNavigate("album/\(item.id)")
                                        case .playlist: onNavigate("online_playlist/\(item.id)")
                                        case .artist: onNavigate("artist/\(item.id)")
                                        default: break // else -> Do nothing
                                        }
                                    },
                                    onLongClick: {
                                        switch item.kind {
                                        case .album: onShowAlbumMenu(item)
                                        case .playlist: onShowPlaylistMenu(item)
                                        case .artist: onShowArtistMenu(item)
                                        default: break // else -> Do nothing
                                        }
                                    }
                                )
                        }
                        if items.isEmpty {
                            ForEach(0..<8, id: \.self) { _ in
                                OTSA1ShimmerHost { OTSA1GridItemPlaceholder() }
                            }
                        }
                    }
                }
                .padding(.bottom, 168)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background.ignoresSafeArea())
        .otBackground()
    }
}

// MARK: - ChartsScreen.kt (346 lines)

struct OTChartsScreen: View {
    // ChartsViewModel.chartsPage / .isLoading
    var sections: [OTSA1Section]? = nil
    var isLoading: Bool = false
    var isPlaying: Bool = false
    var activeID: String? = nil // mediaMetadata?.id
    var onLoadCharts: () -> Void = {} // viewModel.loadCharts()
    var onTogglePlayPause: () -> Void = {}
    var onPlaySong: (OTSA1Item) -> Void = { _ in } // playQueue(YouTubeQueue(WatchEndpoint(videoId), preloadItem))
    var onShowSongMenu: (OTSA1Item) -> Void = { _ in } // YouTubeSongMenu
    var onBack: () -> Void = {}
    var onBackLongPress: () -> Void = {}

    @State private var hapticCount = 0

    private var tapSong: OTSA1SongTapHandler {
        OTSA1SongTapHandler(activeID: activeID,
                            onTogglePlayPause: onTogglePlayPause, onPlaySong: onPlaySong)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Scaffold(topBar = TopAppBar(R.string.charts))
            OTSA1TopBar(titleText: "Charts", onBack: onBack, onBackLongPress: onBackLongPress)
            if isLoading || sections == nil {
                ScrollView {
                    OTSA1ChartsShimmer()
                        .padding(16)
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach((sections ?? []).filter { $0.title != "Top music videos" }) { section in
                            OTSA1NavigationTitle(
                                title: section.title == "Trending"
                                    ? "Trending" // R.string.trending
                                    : (section.title ?? "Charts")
                            )
                            OTSA1HorizontalSongGrid(
                                songs: section.items.filter { $0.kind == .song },
                                activeID: activeID, isPlaying: isPlaying,
                                onTapSong: { tapSong($0) },
                                onLongPressSong: { song in
                                    hapticCount += 1
                                    onShowSongMenu(song)
                                },
                                onMenuSong: onShowSongMenu
                            )
                        }
                        if let topVideos = (sections ?? []).first(where: { $0.title == "Top music videos" }) {
                            OTSA1NavigationTitle(title: "Top music videos") // R.string.top_music_videos
                            OTSA1GridRow(
                                items: topVideos.items.filter { $0.kind == .song },
                                activeID: activeID, isPlaying: isPlaying,
                                onTapItem: { tapSong($0) },
                                onLongPressItem: { video in
                                    hapticCount += 1
                                    onShowSongMenu(video)
                                }
                            )
                        }
                    }
                    .padding(.bottom, 168)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background.ignoresSafeArea())
        .otBackground()
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticCount)
        .task { // LaunchedEffect(Unit) { if (chartsPage == null) viewModel.loadCharts() }
            if sections == nil { onLoadCharts() }
        }
    }
}

// MARK: - DownloadQueueScreen.kt (183 lines)

/// androidx.media3.exoplayer.offline.Download.STATE_* (iOS: URLSessionDownloadTask, parent maps states).
enum OTDownloadStateSA1: Hashable {
    case queued, downloading, restarting, failed, stopped, completed, removing, other
}

/// viewmodels/DownloadItem (download.request.id, title, song.song.thumbnailUrl, percentDownloaded).
struct OTDownloadItemSA1: Identifiable, Hashable {
    var id: String
    var title: String
    var thumbnailURL: URL? = nil
    var state: OTDownloadStateSA1 = .queued
    var percentDownloaded: Double = 0 // 0...100; media3 may report -1 when unknown (clamped in UI)
}

struct OTDownloadQueueScreen: View {
    var downloads: [OTDownloadItemSA1] = []
    var isPaused: Bool = false // viewModel.downloadsPaused
    var onBack: () -> Void = {} // navController.popBackStack() (no long-press in Android)
    var onPauseAll: () -> Void = {}
    var onResumeAll: () -> Void = {}
    var onRemoveAll: () -> Void = {}
    var onRemoveDownload: (String) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            OTSA1TopBar(
                onBack: onBack,
                title: { Text("Download Queue") }, // R.string.download_queue
                actions: {
                    if !downloads.isEmpty {
                        OTSA1IconButton(systemName: isPaused ? "play.fill" : "pause.fill") {
                            if isPaused { onResumeAll() } else { onPauseAll() }
                        }
                        OTSA1IconButton(systemName: "xmark") { onRemoveAll() } // R.drawable.close
                    }
                }
            )
            if downloads.isEmpty {
                // EmptyPlaceholder(icon = R.drawable.downloading, text = R.string.no_active_downloads)
                VStack(spacing: 16) {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 64))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                    Text("No active downloads")
                        .font(.poppins(16))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(downloads) { item in
                            OTDownloadQueueItem(item: item) {
                                onRemoveDownload(item.id)
                            }
                        }
                    }
                    .padding(.bottom, 80) // contentPadding = PaddingValues(bottom = 80.dp)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background.ignoresSafeArea())
        .otBackground()
    }
}

/// DownloadQueueItem composable (same file).
struct OTDownloadQueueItem: View {
    var item: OTDownloadItemSA1
    var onRemove: () -> Void = {}
    @State private var animatedProgress: Double = 0

    private var progress: Double { min(max(item.percentDownloaded / 100, 0), 1) }
    private var statusText: String {
        switch item.state {
        case .queued: return "Queued"           // R.string.queued
        case .downloading: return "Downloading" // R.string.downloading
        case .restarting: return "Restarting"   // R.string.restarting
        case .failed: return "Failed"           // R.string.failed
        case .stopped: return "Paused"          // R.string.paused
        default: return ""
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            OTSA1Thumbnail(url: item.thumbnailURL, cornerRadius: 8)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title)
                    .font(.poppins(16, weight: .medium)) // bodyLarge + FontWeight.Medium
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                Text(statusText)
                    .font(.poppins(12)) // bodySmall
                    .foregroundStyle(OTTheme.onSurfaceVariant) // colorScheme.secondary approx
                Spacer().frame(height: 4)
                if item.state == .downloading || item.state == .stopped {
                    // LinearProgressIndicator(progress = animatedProgress), height 4, radius 2
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(OTTheme.surfaceContainerHigh)
                            Capsule().fill(OTTheme.accent)
                                .frame(width: geo.size.width * CGFloat(animatedProgress))
                        }
                    }
                    .frame(height: 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onRemove) {
                Image(systemName: "xmark") // R.drawable.close, size 20, R.string.remove
                    .font(.system(size: 16))
                    .foregroundStyle(Color.white)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.3)) { animatedProgress = progress }
        }
        .onChange(of: progress) { _, newValue in
            withAnimation(.easeInOut(duration: 0.3)) { animatedProgress = newValue }
        }
    }
}

// MARK: - ExploreScreen.kt (441 lines)

/// ExplorePage.MoodAndGenre (title, stripeColor, endpoint.browseId/params).
struct OTMoodGenreSA1: Identifiable, Hashable {
    var title: String
    var stripeColor: Color
    var browseId: String
    var params: String? = nil
    var id: String { title }
}

/// MoodAndGenresButton (defined in MoodAndGenresScreen.kt, not in this batch):
/// 180 wide, MoodAndGenresButtonHeight 108, colored stripe + title; shape approximated.
struct OTMoodAndGenresButtonSA1: View {
    var title: String
    var stripeColor: Color
    var onClick: () -> Void = {}
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                Rectangle().fill(stripeColor).frame(width: 8)
                Text(title)
                    .font(.poppins(16, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 12)
                Spacer(minLength: 0)
            }
            .frame(width: 180, height: 108)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct OTExploreScreen: View {
    // ChartsViewModel + ExploreViewModel state
    var chartsSections: [OTSA1Section]? = nil
    var isChartsLoading: Bool = false
    var isExploreLoading: Bool = false // explorePage == null
    var newReleaseAlbums: [OTSA1Item]? = nil
    var moodAndGenres: [OTMoodGenreSA1]? = nil
    var isPlaying: Bool = false
    var activeID: String? = nil
    var activeAlbumID: String? = nil // mediaMetadata?.album?.id
    /// savedStateHandle "scrollToTop" flow; parent sets true to scroll to top (reset here).
    var scrollToTop: Binding<Bool> = .constant(false)
    var onLoadCharts: () -> Void = {}
    var onNavigate: (String) -> Void = { _ in }
    var onTogglePlayPause: () -> Void = {}
    var onPlaySong: (OTSA1Item) -> Void = { _ in }
    var onShowSongMenu: (OTSA1Item) -> Void = { _ in }
    var onShowAlbumMenu: (OTSA1Item) -> Void = { _ in }

    @State private var hapticCount = 0

    private var tapSong: OTSA1SongTapHandler {
        OTSA1SongTapHandler(activeID: activeID,
                            onTogglePlayPause: onTogglePlayPause, onPlaySong: onPlaySong)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id("otsa1-explore-top")
                    if isChartsLoading || chartsSections == nil || isExploreLoading {
                        OTSA1ChartsShimmer(includeExploreExtras: true)
                    } else {
                        ForEach((chartsSections ?? []).filter { $0.title != "Top music videos" }) { section in
                            OTSA1NavigationTitle(
                                title: section.title == "Trending"
                                    ? "Trending"
                                    : (section.title ?? "Charts")
                            )
                            OTSA1HorizontalSongGrid(
                                songs: section.items.filter { $0.kind == .song },
                                activeID: activeID, isPlaying: isPlaying,
                                onTapSong: { tapSong($0) },
                                onLongPressSong: { song in
                                    hapticCount += 1
                                    onShowSongMenu(song)
                                },
                                onMenuSong: onShowSongMenu
                            )
                        }
                        if let newReleaseAlbums {
                            OTSA1NavigationTitle(title: "New release albums") {
                                onNavigate("new_release")
                            }
                            OTSA1GridRow(
                                items: newReleaseAlbums,
                                activeID: activeAlbumID, isPlaying: isPlaying,
                                onTapItem: { onNavigate("album/\($0.id)") },
                                onLongPressItem: { album in
                                    hapticCount += 1
                                    onShowAlbumMenu(album)
                                }
                            )
                        }
                        if let topVideos = (chartsSections ?? []).first(where: { $0.title == "Top music videos" }) {
                            OTSA1NavigationTitle(title: "Top music videos")
                            OTSA1GridRow(
                                items: topVideos.items.filter { $0.kind == .song },
                                activeID: activeID, isPlaying: isPlaying,
                                onTapItem: { tapSong($0) },
                                onLongPressItem: { video in
                                    hapticCount += 1
                                    onShowSongMenu(video)
                                }
                            )
                        }
                        if let moodAndGenres {
                            OTSA1NavigationTitle(title: "Mood & Genres") {
                                // Screens.MoodAndGenres.route
                                onNavigate("mood_and_genres")
                            }
                            // LazyHorizontalGrid(rows = Fixed(4), contentPadding 6,
                            // height = (108 + 12) * 4 + 12 = 492)
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHGrid(
                                    rows: Array(repeating: GridItem(.fixed(120), spacing: 0), count: 4),
                                    spacing: 0
                                ) {
                                    ForEach(moodAndGenres) { genre in
                                        OTMoodAndGenresButtonSA1(
                                            title: genre.title,
                                            stripeColor: genre.stripeColor
                                        ) {
                                            onNavigate("youtube_browse/\(genre.browseId)?params=\(genre.params ?? "null")")
                                        }
                                        .padding(6)
                                    }
                                }
                                .padding(6)
                            }
                            .frame(height: 492)
                        }
                    }
                    Spacer().frame(height: 168) // bottom player-aware inset
                }
            }
            .onChange(of: scrollToTop.wrappedValue) { _, newValue in
                if newValue {
                    withAnimation { proxy.scrollTo("otsa1-explore-top", anchor: .top) }
                    scrollToTop.wrappedValue = false
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background.ignoresSafeArea())
        .otBackground()
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticCount)
        .task {
            if chartsSections == nil { onLoadCharts() }
        }
    }
}

// MARK: - FloatingVoiceOverlay.kt (230 lines)

// iOS-impossible: always-on background wake word (GlobalWakeWordController) has no iOS equivalent —
// iOS forbids background mic listening for third-party apps. Foreground-only approximation:
// parent drives visible/transcript/phase/rms from SFSpeechRecognizer while app is active,
// after NSMicrophoneUsageDescription + NSSpeechRecognitionUsageDescription permission
// (Android RECORD_AUDIO check -> micPermissionGranted). bindConnection/bindDatabase: parent injects.
struct OTFloatingVoiceOverlay: View {
    var isPlayerExpanded: Bool = false
    var currentRoute: String? = nil
    var hasMiniPlayer: Bool = false // player.currentMediaItem != null
    // GlobalWakeWordController flows
    var visible: Bool = false
    var transcript: String = ""
    var phase: String = "listening" // "listening" | "thinking" | "reply"
    var rms: Double = 0
    var activeMic: String = "" // MicDeviceManager.activeMicLabel
    // Auto-start config (OpenTuneAiService.loadConfig().wakeWordEnabled, default true)
    var wakeWordEnabled: Bool = true
    var micPermissionGranted: Bool = false
    var isWakeWordEnabled: Bool = false
    var onStartWakeWord: () -> Void = {}
    var onNavigateAI: () -> Void = {} // navController.navigate("ai_assistant")
    var onDismissOverlay: () -> Void = {} // GlobalWakeWordController.dismissOverlay(player)

    @State private var pulse = false

    private var glowBrush: LinearGradient {
        LinearGradient(
            colors: [
                Color(otsa1Hex: 0x4285F4),
                Color(otsa1Hex: 0x9B72CB),
                Color(otsa1Hex: 0xD96570),
                OTTheme.accent, // colorScheme.primary
            ],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
    }
    private var showFab: Bool {
        !visible && !isPlayerExpanded && currentRoute != "ai_assistant" && currentRoute != "music_video"
    }
    private var fabBottomPadding: CGFloat { hasMiniPlayer ? 182 : 104 }

    var body: some View {
        ZStack {
            // Compact floating sparkle button for 1-tap OpenTune AI access when overlay is hidden
            if showFab {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: onNavigateAI) {
                            ZStack {
                                Circle().fill(OTTheme.surfaceContainerHigh.opacity(0.92))
                                // AnimatedAiBotIcon(size 22, tint primary) — signature not skimmed;
                                // sparkles glyph replica (OTAnimatedAiBotIcon exists in ComponentsA).
                                Image(systemName: "sparkles")
                                    .font(.system(size: 20))
                                    .foregroundStyle(OTTheme.accent)
                            }
                            .frame(width: 46, height: 46)
                            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.trailing, 18)
                .padding(.bottom, fabBottomPadding)
                .zIndex(98)
                .transition(.opacity) // fadeIn/fadeOut
            }
            if visible {
                VStack {
                    Spacer()
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(glowBrush) // copyAlphaFallback() is a no-op in Android
                                .frame(width: 46, height: 46)
                                .scaleEffect(phase == "listening"
                                    ? CGFloat((pulse ? 1.18 : 0.92) + rms * 0.25)
                                    : 1)
                            ZStack {
                                Circle().fill(glowBrush).frame(width: 38, height: 38)
                                Image(systemName: "mic.fill") // R.drawable.mic
                                    .font(.system(size: 18))
                                    .foregroundStyle(Color.white)
                            }
                        }
                        .frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(phase == "thinking" ? "OpenTune AI • Thinking..."
                                 : phase == "reply" ? "OpenTune AI"
                                 : "OpenTune AI • Listening...")
                                .font(.poppins(12, weight: .bold)) // labelMedium + Bold
                                .foregroundStyle(OTTheme.accent)
                            Text(transcript.isEmpty ? "I'm listening..." : transcript)
                                .font(.poppins(14)) // bodyMedium
                                .foregroundStyle(Color.white)
                            Text("Mic: \(activeMic)")
                                .font(.poppins(11)) // labelSmall
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(OTTheme.surfaceContainerHigh.opacity(0.96))
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                    .overlay(
                        RoundedRectangle(cornerRadius: 28)
                            .stroke(glowBrush, lineWidth: 1.6)
                    )
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                    .onTapGesture { onDismissOverlay() }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 108)
                .zIndex(99)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                // slideInVertically(it/2)+fadeIn / slideOutVertically(it/2)+fadeOut approx
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.3), value: visible)
        .animation(.easeInOut(duration: 0.3), value: showFab)
        .onAppear {
            // infiniteRepeatable(tween(850, FastOutSlowInEasing), RepeatMode.Reverse) 0.92 -> 1.18
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                pulse = true
            }
            // LaunchedEffect(Unit): auto-start wake word when enabled + permission granted
            if wakeWordEnabled && micPermissionGranted && !isWakeWordEnabled {
                onStartWakeWord()
            }
        }
    }
}

// MARK: - HistoryScreen.kt (518 lines)

/// constants/HistorySource.
enum OTHistorySourceSA1: Hashable { case local, remote }

/// viewmodels/DateAgo.
enum OTDateAgoSA1: Hashable {
    case today, yesterday, thisWeek, lastWeek
    case other(String) // formatted "yyyy/MM"
    var key: String {
        switch self {
        case .today: return "today"
        case .yesterday: return "yesterday"
        case .thisWeek: return "thisWeek"
        case .lastWeek: return "lastWeek"
        case .other(let value): return "other_\(value)"
        }
    }
    var title: String {
        switch self {
        case .today: return "Today"         // R.string.today
        case .yesterday: return "Yesterday" // R.string.yesterday
        case .thisWeek: return "This week"  // R.string.this_week
        case .lastWeek: return "Last week"  // R.string.last_week
        case .other(let value): return value
        }
    }
}

/// db/entities/EventWithSong (event.id + song).
struct OTHistoryEventSA1: Identifiable, Hashable {
    var id: String // event.id
    var song: OTSA1Item
}

/// viewModel.events: Map<DateAgo, List<EventWithSong>> as ordered groups.
struct OTHistoryGroupSA1: Identifiable {
    var dateAgo: OTDateAgoSA1
    var events: [OTHistoryEventSA1]
    var id: String { dateAgo.key }
}

struct OTHistoryScreen: View {
    var localGroups: [OTHistoryGroupSA1] = []
    var remoteSections: [OTSA1Section]? = nil // viewModel.historyPage?.sections (songs in items)
    /// "SAPISID" in parseCookieString(InnerTubeCookie) — parent computes from stored cookie.
    var isLoggedIn: Bool = false
    var isPlaying: Bool = false
    var activeID: String? = nil
    var onHistorySourceChange: (OTHistorySourceSA1) -> Void = { _ in }
    var onFetchRemoteHistory: () -> Void = {} // viewModel.fetchRemoteHistory()
    var onTogglePlayPause: () -> Void = {}
    /// playQueue(ListQueue(title, items, startIndex)) local group tap.
    var onPlayLocalQueue: (String, [OTSA1Item], Int) -> Void = { _, _, _ in }
    /// playQueue(YouTubeQueue.radio(song.toMediaMetadata())) remote tap.
    var onPlayRadio: (OTSA1Item) -> Void = { _ in }
    /// Shuffle FAB: playQueue(ListQueue("History", items.shuffled())).
    var onPlayShuffled: (String, [OTSA1Item]) -> Void = { _, _ in }
    var onShowSongMenu: (OTHistoryEventSA1) -> Void = { _ in } // SongMenu(originalSong, event)
    var onShowYouTubeSongMenu: (OTSA1Item) -> Void = { _ in }
    /// SelectionMediaMetadataMenu(songSelection, clearAction = { selection = false }, currentItems = [])
    var onShowSelectionMenu: ([OTSA1Item]) -> Void = { _ in }
    var onBack: () -> Void = {}
    var onBackLongPress: () -> Void = {}

    @State private var historySource: OTHistorySourceSA1 = .local
    @State private var selection = false
    @State private var isSearching = false
    @State private var query = ""
    @State private var selectedEventIDs = Set<String>() // WrappedHistoryItem.isSelected
    @State private var hapticCount = 0
    @State private var fabVisible = true
    @State private var lastScrollOffset: CGFloat = 0
    @FocusState private var searchFocused: Bool

    private func matches(_ item: OTSA1Item) -> Bool {
        query.isEmpty
            || item.title.localizedCaseInsensitiveContains(query)
            || item.artistNames.contains { $0.localizedCaseInsensitiveContains(query) }
    }
    private var filteredGroups: [OTHistoryGroupSA1] {
        if query.isEmpty { return localGroups }
        return localGroups
            .map { OTHistoryGroupSA1(dateAgo: $0.dateAgo, events: $0.events.filter { matches($0.song) }) }
            .filter { !$0.events.isEmpty }
    }
    private var filteredRemoteSections: [OTSA1Section]? {
        guard let remoteSections else { return nil }
        if query.isEmpty { return remoteSections }
        return remoteSections
            .map { OTSA1Section(id: $0.id, title: $0.title, items: $0.items.filter { matches($0) }) }
            .filter { !$0.items.isEmpty }
    }
    private var allEvents: [OTHistoryEventSA1] { filteredGroups.flatMap(\.events) }
    private var selectedCount: Int { allEvents.filter { selectedEventIDs.contains($0.id) }.count }
    private var showShuffleFAB: Bool {
        historySource == .remote
            ? (filteredRemoteSections?.contains { !$0.items.isEmpty } ?? false)
            : !allEvents.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        OTSA1ChipsRow(
                            chips: isLoggedIn
                                ? [(.local, "Local"), (.remote, "Remote")] // local_history / remote_history
                                : [(.local, "Local")],
                            currentValue: historySource,
                            onValueUpdate: { source in
                                historySource = source
                                onHistorySourceChange(source)
                                if source == .remote { onFetchRemoteHistory() }
                            }
                        )
                        if historySource == .remote && isLoggedIn {
                            ForEach(filteredRemoteSections ?? []) { section in
                                Section {
                                    ForEach(Array(section.items.enumerated()), id: \.offset) { _, song in
                                        OTSA1ListItem(item: song, isActive: song.id == activeID,
                                                      isPlaying: isPlaying) {
                                            OTSA1IconButton(systemName: "ellipsis") {
                                                onShowYouTubeSongMenu(song)
                                            }
                                        }
                                        .otsa1CombinedClickable(
                                            onClick: {
                                                if song.id == activeID { onTogglePlayPause() }
                                                else { onPlayRadio(song) }
                                            },
                                            onLongClick: { onShowYouTubeSongMenu(song) }
                                        )
                                    }
                                } header: {
                                    OTSA1NavigationTitle(title: section.title ?? "")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(OTTheme.background) // colorScheme.background
                                }
                            }
                        } else {
                            ForEach(filteredGroups) { group in
                                Section {
                                    ForEach(Array(group.events.enumerated()), id: \.offset) { index, event in
                                        OTSA1ListItem(
                                            item: event.song,
                                            isActive: event.song.id == activeID,
                                            isPlaying: isPlaying,
                                            showInLibraryIcon: true,
                                            isSelected: selection && selectedEventIDs.contains(event.id)
                                        ) {
                                            OTSA1IconButton(systemName: "ellipsis") {
                                                if !selection { onShowSongMenu(event) }
                                            }
                                        }
                                        .otsa1CombinedClickable(
                                            onClick: {
                                                if !selection {
                                                    if event.song.id == activeID {
                                                        onTogglePlayPause()
                                                    } else {
                                                        onPlayLocalQueue(
                                                            group.dateAgo.title,
                                                            group.events.map(\.song),
                                                            index
                                                        )
                                                    }
                                                } else if selectedEventIDs.contains(event.id) {
                                                    selectedEventIDs.remove(event.id)
                                                } else {
                                                    selectedEventIDs.insert(event.id)
                                                }
                                            },
                                            onLongClick: {
                                                hapticCount += 1
                                                if !selection {
                                                    selection = true
                                                    selectedEventIDs = [event.id]
                                                }
                                            }
                                        )
                                    }
                                } header: {
                                    OTSA1NavigationTitle(title: group.dateAgo.title)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(OTTheme.surface) // colorScheme.surface
                                }
                            }
                        }
                        Spacer().frame(height: 168)
                    }
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: OTSA1ScrollOffsetKey.self,
                                value: geo.frame(in: .named("otsa1-history-scroll")).minY
                            )
                        }
                    )
                }
                .coordinateSpace(.named("otsa1-history-scroll"))
                .onPreferenceChange(OTSA1ScrollOffsetKey.self) { offset in
                    // HideOnScrollFAB approx: hide scrolling down, show scrolling up.
                    if offset < lastScrollOffset - 12 { fabVisible = false }
                    if offset > lastScrollOffset + 12 { fabVisible = true }
                    lastScrollOffset = offset
                }
                if showShuffleFAB && fabVisible {
                    Button {
                        if historySource == .remote && remoteSections != nil {
                            let songs = (filteredRemoteSections ?? []).flatMap(\.items)
                            if !songs.isEmpty {
                                onPlayShuffled("History", songs.shuffled())
                            }
                        } else {
                            onPlayShuffled("History", allEvents.map(\.song).shuffled())
                        }
                    } label: {
                        ZStack {
                            Circle().fill(OTTheme.accent)
                            Image(systemName: "shuffle") // R.drawable.shuffle
                                .font(.system(size: 22))
                                .foregroundStyle(Color.white)
                        }
                        .frame(width: 56, height: 56)
                        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 16)
                    .padding(.bottom, 176) // above mini player + floating toolbar
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: fabVisible)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background.ignoresSafeArea())
        .otBackground()
        .sensoryFeedback(.impact(weight: .heavy), trigger: hapticCount)
        .onChange(of: isSearching) { _, newValue in
            if newValue { searchFocused = true } // focusRequester.requestFocus()
        }
        // BackHandler (search/selection) has no iOS hardware-back equivalent; the top-bar
        // back/close button below performs the same state resets. Swipe-back is parent nav.
    }

    private var topBar: some View {
        OTSA1TopBar(
            backIcon: selection ? "xmark" : "arrow.left",
            onBack: {
                if isSearching {
                    isSearching = false
                    query = ""
                } else if selection {
                    selection = false
                } else {
                    onBack()
                }
            },
            onBackLongPress: {
                if !isSearching && !selection { onBackLongPress() }
            },
            title: {
                if selection {
                    // pluralStringResource(R.plurals.n_song, count, count)
                    Text(selectedCount == 1 ? "1 song" : "\(selectedCount) songs")
                } else if isSearching {
                    TextField("Search", text: $query) // R.string.search, titleLarge, transparent
                        .font(.poppins(22))
                        .foregroundStyle(Color.white)
                        .tint(OTTheme.accent)
                        .submitLabel(.search) // ImeAction.Search
                        .focused($searchFocused)
                        .autocorrectionDisabled()
                } else {
                    Text("History") // R.string.history
                }
            },
            actions: {
                if selection {
                    OTSA1IconButton(
                        systemName: selectedCount == allEvents.count
                            ? "square"              // R.drawable.deselect
                            : "checkmark.square"    // R.drawable.select_all
                    ) {
                        if selectedCount == allEvents.count {
                            selectedEventIDs = []
                        } else {
                            selectedEventIDs = Set(allEvents.map(\.id))
                        }
                    }
                    OTSA1IconButton(systemName: "ellipsis") {
                        onShowSelectionMenu(
                            allEvents.filter { selectedEventIDs.contains($0.id) }.map(\.song)
                        )
                        // clearAction { selection = false } runs in parent after menu action;
                        // selection is left untouched here, matching Android menu ownership.
                    }
                } else if !isSearching {
                    OTSA1IconButton(systemName: "magnifyingglass") { // R.drawable.search
                        isSearching = true
                    }
                }
            }
        )
    }
}

/// Scroll offset preference for HideOnScrollFAB approximation.
struct OTSA1ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// ScreensA part 2 (Batch 7C) — fragment, no imports (parent adds SwiftUI/Foundation).
// Literal replica: accent #ED5564 / bg #050507 via OTTheme, Poppins via Font.poppins,
// edge-to-edge (ignoresSafeArea where Android is fullscreen; safe-area padding otherwise).
// All player/AI/DB/speech deps are injected closures so this file compiles standalone
// against Theme.swift + ComponentsA/B + MenuTheme (OTFlowLayout reused; no name collisions:
// every new type is OT-prefixed with S2/Ai/Aod/Car infix not present in those files).

// MARK: - Shared ScreensA-part2 helpers (M3 FilterChip / OutlinedTextField / Buttons / Card)

struct OTS2Chip: View {
    var label: String
    var selected: Bool = false
    var systemImage: String? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 18))
                }
                Text(label)
                    .font(.poppins(13, weight: selected ? .bold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Color.white : OTTheme.onSurfaceVariant)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(selected ? OTTheme.primaryContainer : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(selected ? Color.clear : OTTheme.outline.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.15), value: selected)
    }
}

struct OTS2Field: View {
    var label: String? = nil
    var placeholder: String = ""
    @Binding var text: String
    var minLines: Int = 1
    var secure: Bool = false
    var onSubmit: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label {
                Text(label).font(.poppins(12, weight: .medium))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else if minLines > 1 {
                    TextField(placeholder, text: $text, axis: .vertical)
                        .lineLimit(minLines...max(minLines, 6))
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .font(.poppins(15))
            .foregroundStyle(.white)
            .tint(OTTheme.accent)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(OTTheme.surfaceContainer)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(OTTheme.outline.opacity(0.7), lineWidth: 1))
            .onSubmit { onSubmit?() }
        }
    }
}

struct OTS2Button: View {
    var title: String
    var filled: Bool = true
    var enabled: Bool = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.poppins(14, weight: .semibold)).lineLimit(1)
                .foregroundStyle(filled ? Color.white : OTTheme.accent)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(filled ? OTTheme.accent : Color.clear)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(filled ? Color.clear : OTTheme.outline, lineWidth: 1))
                .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain).disabled(!enabled)
    }
}

struct OTS2TextButton: View {
    var title: String
    var enabled: Bool = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.poppins(13, weight: .semibold)).lineLimit(1)
                .foregroundStyle(OTTheme.accent)
                .padding(.horizontal, 6).padding(.vertical, 6)
                .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain).disabled(!enabled)
    }
}

/// Coil AsyncImage + music_note fallback, ContentScale.Crop.
struct OTS2Artwork: View {
    var url: String?
    var size: CGFloat
    var cornerRadius: CGFloat = 10
    var fallbackIcon: String = "music.note"
    var body: some View {
        Group {
            if let url, let parsed = URL(string: url), !url.isEmpty {
                AsyncImage(url: parsed) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .clipped()
    }
    private var placeholder: some View {
        ZStack {
            OTTheme.surfaceContainerHigh
            Image(systemName: fallbackIcon)
                .font(.system(size: size * 0.4))
                .foregroundStyle(OTTheme.onSurfaceVariant)
        }
    }
}

func ots2TimeString(_ ms: Int64) -> String {
    // utils.makeTimeString / formatCarDuration: "%d:%02d" (h:mm:ss past an hour).
    let totalSec = max(0, ms / 1000)
    let h = totalSec / 3600, m = (totalSec % 3600) / 60, s = totalSec % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s)
                 : String(format: "%d:%02d", m, s)
}

// MARK: - AiAssistantScreen.kt (1513 lines)

/// ai.AiConfig (field order/defaults as constructed in AiSettingsDialog onSave).
struct OTSAiConfig: Equatable {
    var provider: String = "opentune_mini"
    var model: String = "opentune-mini-v1"
    var apiKey: String = ""
    var customEndpoint: String = ""
    var translateLanguage: String = "English"
    var voiceReplies: Bool = true
    var wakePhrase: String = "hey opentune"
    var wakeWordEnabled: Bool = true
    var speechLanguage: String = "auto"
    var preferredMicId: Int = -1
    var wakeAliases: [String] = []
}

/// OpenTuneAiService.PROVIDERS entry (id + defaultModel used by the dialog).
struct OTSAiProvider: Identifiable, Equatable {
    var id: String
    var defaultModel: String
}

struct OTSAiModelOption: Identifiable, Equatable {
    var id: String
    var label: String
}

/// ai.AiTrackSuggestion (title/artist/reason as rendered by TrackSuggestionRow).
struct OTSAiTrack: Identifiable, Equatable, Hashable {
    var title: String
    var artist: String = ""
    var reason: String = ""
    var id: String { "\(title)|\(artist)" }
}

/// ai.AiChatMessage (+ action payload read in sendChat).
struct OTSAiMessage: Identifiable, Equatable {
    var id = UUID()
    var role: String            // "user" | "assistant"
    var content: String
    var provider: String = ""
    var model: String = ""
    var tracks: [OTSAiTrack] = []
    var playlistTitle: String = ""
    var actionType: String? = nil
    var actionQuery: String = ""
    var actionName: String = ""
    var actionView: String = ""
}

struct OTSAiPlaylistResult: Equatable {
    var title: String
    var description: String = ""
    var tracks: [OTSAiTrack] = []
}

struct OTSAiLyricsResult: Equatable {
    var mood: String = ""
    var meaning: String = ""
    var translation: String = ""
}

struct OTSAiDjResult: Equatable {
    var djIntro: String = ""
    var tracks: [OTSAiTrack] = []
}

/// MiniIntentClassifier prediction (offline branch of sendChat).
struct OTSAiOfflinePrediction: Equatable {
    var intent: String
    var reply: String = ""
    var actionType: String? = nil
    var actionView: String = ""
}

struct OTSAiMicOption: Identifiable, Equatable {
    var id: Int
    var label: String
}

/// OfflineSpeechModelManager.PACKS entry + downloadState.
struct OTSAiSpeechPack: Identifiable, Equatable {
    var id: String
    var label: String
    var subtitle: String
    var approxSizeMb: Int
}
struct OTSAiSpeechDownloadState: Equatable {
    var packId: String? = nil
    var progress: Int = 0
    var status: String = ""
    var error: String? = nil
}

/// Injected AI/player/speech dependencies (LocalPlayerConnection, LocalDatabase,
/// OpenTuneAiService, GlobalWakeWordController, TextToSpeech, SpeechRecognizer).
/// iOS limits: no always-on background wake word (mic needs foreground + permission;
/// SFSpeechRecognizer sessions are time-boxed), no system media-volume control
/// (volume commands duck/adjust player volume only), TTS via AVSpeechSynthesizer.
struct OTSAiDeps {
    var providers: [OTSAiProvider] = [
        .init(id: "opentune_mini", defaultModel: "opentune-mini-v1"),
        .init(id: "pollinations", defaultModel: "openai-fast"),
        .init(id: "groq", defaultModel: "llama-3.3-70b-versatile"),
        .init(id: "gemini", defaultModel: "gemini-3.1-flash-lite-preview"),
        .init(id: "openrouter", defaultModel: ""),
        .init(id: "custom", defaultModel: ""),
    ]
    var loadConfig: () -> OTSAiConfig = { OTSAiConfig() }
    var saveConfig: (OTSAiConfig) -> Void = { _ in }
    var chat: (OTSAiConfig, [OTSAiMessage], String, String) async throws -> OTSAiMessage =
        { _, _, _, _ in OTSAiMessage(role: "assistant", content: "") }
    var generatePlaylist: (OTSAiConfig, String, Int) async throws -> OTSAiPlaylistResult =
        { _, _, _ in OTSAiPlaylistResult(title: "") }
    /// (config,title,artist,body,language,mode); parent fetches NetEase->LRCLIB
    /// lyrics + strips [mm:ss] stamps when body is blank, as handleLyricsAnalysis does.
    var analyzeLyrics: (OTSAiConfig, String, String, String, String, String) async throws -> (result: OTSAiLyricsResult, fetchedBody: String) =
        { _, _, _, body, _, _ in (OTSAiLyricsResult(), body) }
    var aiDjQueue: (OTSAiConfig, String?, String?, String, Int) async throws -> OTSAiDjResult =
        { _, _, _, _, _ in OTSAiDjResult() }
    var listModels: (OTSAiConfig) async throws -> [OTSAiModelOption] = { _ in [] }
    var testConnection: (OTSAiConfig) async throws -> String = { _ in "" }
    // Player / library (resolveSongsOnYt + playQueue/addToQueue/insert playlist).
    var currentTitle: () -> String = { "" }
    var currentArtist: () -> String = { "" }
    var nextTitle: () -> String? = { nil }
    var hasCurrentMedia: () -> Bool = { false }
    var playQuery: (String, Bool, Bool) async -> String? = { _, _, _ in nil } // query,wantsPlaylist,preferLibrary -> spoken result
    var queueQuery: (String) async -> String = { "Could not find \"\($0)\"." }
    var playAll: (String, [OTSAiTrack]) async -> String? = { _, _ in nil }    // nil = no match
    var addAllToQueue: ([OTSAiTrack]) async -> Int = { _ in 0 }
    var savePlaylist: (String, [OTSAiTrack]) async -> Int = { _, _ in 0 }
    var pause: () -> Void = {}
    var resume: () -> Void = {}
    var next: () -> Void = {}
    var previous: () -> Void = {}
    var restart: () -> Void = {}
    var toggleShuffle: () -> Bool = { false }
    var setShuffle: (Bool) -> Void = { _ in }
    var setRepeat: (Int) -> Void = { _ in }        // 0 off, 1 one, 2 all (Player.REPEAT_MODE_*)
    var seekBySeconds: (Int64) -> Void = { _ in }  // signed
    var setVolumePercent: (Int) -> Void = { _ in }
    var adjustVolume: (Int) -> Void = { _ in }     // +1 up, -1 down, 0 mute
    var navigate: (String) -> Void = { _ in }
    var openSearch: (String) -> Void = { _ in }
    var onBack: () -> Void = {}
    // Voice / wake word / TTS.
    var isOnline: () -> Bool = { true }
    var offlinePredict: (String) -> OTSAiOfflinePrediction? = { _ in nil }
    var speak: (String) -> Void = { _ in }
    var duckMusic: () -> Void = {}
    var restoreMusic: () -> Void = {}
    var voiceInput: () async -> String? = { nil }  // RecognizerIntent prompt below
    var wakeWordEnabled: () -> Bool = { false }
    var wakeStatus: () -> String = { "" }
    var setWakeWord: (Bool) async -> String? = { _ in nil } // error text, if any
    var restartWakeWord: () -> Void = {}
    var enrollWakeSample: () async throws -> String = { "" }
    var refreshWakeAliases: () -> Void = {}
    var naturalControlCommand: (String) -> String? = { _ in nil }
    var parsePlayCommand: (String) -> (query: String, wantsPlaylist: Bool, preferLibrary: Bool)? = { _ in nil }
    // Settings-dialog extras.
    var isMiniInstalled: () -> Bool = { false }
    var downloadMini: () async -> Void = {}
    var deleteMini: () -> Void = {}
    var micOptions: () -> [OTSAiMicOption] = { [] }
    var activeMicLabel: () -> String = { "Auto (Default)" }
    var refreshMics: (Int) -> Void = { _ in }
    var applyPreferredMic: (Int) -> Void = { _ in }
    var speechPacks: [OTSAiSpeechPack] = []
    var installedPackIds: () -> Set<String> = { [] }
    var speechDownloadState: () -> OTSAiSpeechDownloadState = { OTSAiSpeechDownloadState() }
    var downloadPack: (OTSAiSpeechPack) async -> Void = { _ in }
    var deletePack: (String) -> Void = { _ in }
    var openURL: (String) -> Void = { _ in }
    var openOfflineSpeechSettings: () -> Void = {}
}

struct OTAiAssistantScreen: View {
    var deps: OTSAiDeps = OTSAiDeps()
    static let route = "ai_assistant"   // AiAssistantRoute

    @State private var config = OTSAiConfig()
    @State private var selectedTab = 0
    @State private var showSettings = false
    @State private var messages: [OTSAiMessage] = []
    @State private var chatInput = ""
    @State private var isBusy = false
    @State private var errorText: String? = nil
    @State private var playlistPrompt = ""
    @State private var playlistCount = 12
    @State private var playlistResult: OTSAiPlaylistResult? = nil
    @State private var lyricsTitle = ""
    @State private var lyricsArtist = ""
    @State private var lyricsBody = ""
    @State private var lyricsResult: OTSAiLyricsResult? = nil
    @State private var djMood = ""
    @State private var djResult: OTSAiDjResult? = nil
    @State private var actionStatus = ""
    @State private var wakeEnabled = false
    @State private var wakeStatus = ""

    private var currentPlayingTitle: String { deps.currentTitle() }
    private var currentPlayingArtist: String { deps.currentArtist() }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            tabPill
            if !wakeStatus.isEmpty {
                Text(wakeStatus)
                    .font(.poppins(11, weight: .medium))
                    .foregroundStyle(OTTheme.accent)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(OTTheme.primaryContainer.opacity(0.45))
                    .clipShape(Capsule())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 4)
            }
            if !actionStatus.isEmpty {
                Text(actionStatus)
                    .font(.poppins(11))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14).padding(.vertical, 4)
            }
            if let errorText {
                Text(errorText)
                    .font(.poppins(12))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(red: 0.36, green: 0.12, blue: 0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(12)
            }
            switch selectedTab {
            case 1: playlistTab
            case 2: lyricsTab
            case 3: djTab
            default: chatTab
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background)
        .foregroundStyle(.white)
        .onAppear {
            config = deps.loadConfig()
            lyricsTitle = currentPlayingTitle
            lyricsArtist = currentPlayingArtist
            wakeEnabled = deps.wakeWordEnabled()
            wakeStatus = deps.wakeStatus()
        }
        .onDisappear { deps.restoreMusic() }   // DisposableEffect: tts shutdown + restoreMusic
        .sheet(isPresented: $showSettings) {
            OTSAiSettingsDialog(initial: config, deps: deps,
                                onDismiss: { showSettings = false }) { next in
                deps.saveConfig(next)
                config = next
                showSettings = false
                if next.wakeWordEnabled { deps.restartWakeWord() }
            }
            .presentationDetents([.large])
        }
    }

    // TopAppBar: back, "OpenTune AI" + provider subtitle, Mini/Cloud, Wake, Voice, Settings.
    private var topBar: some View {
        HStack(spacing: 2) {
            Button { deps.onBack() } label: {
                Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white).frame(width: 40, height: 40)
            }.buttonStyle(.plain).accessibilityLabel("Back")
            VStack(alignment: .leading, spacing: 0) {
                Text("OpenTune AI").font(.poppins(17, weight: .bold)).lineLimit(1)
                Text(config.provider == "opentune_mini" ? "OpenTune Mini • Offline"
                     : config.provider == "pollinations" ? "Free Cloud • No Key"
                     : "\(config.provider.uppercased()) • \(config.model)")
                    .font(.poppins(11)).foregroundStyle(OTTheme.accent).lineLimit(1)
            }
            Spacer(minLength: 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    OTS2TextButton(title: config.provider == "opentune_mini" ? "Mini" : "Cloud") {
                        let isMini = config.provider == "opentune_mini"
                        var next = config
                        next.provider = isMini ? "pollinations" : "opentune_mini"
                        next.model = isMini ? "openai-fast" : "opentune-mini-v1"
                        deps.saveConfig(next); config = next
                    }
                    OTS2TextButton(title: wakeEnabled ? "Wake On" : "Wake Off") {
                        Task {
                            if let err = await deps.setWakeWord(!wakeEnabled) {
                                errorText = err
                            } else {
                                wakeEnabled.toggle()
                                wakeStatus = deps.wakeStatus()
                            }
                        }
                    }
                    OTS2TextButton(title: config.voiceReplies ? "Voice On" : "Voice Off") {
                        var next = config
                        next.voiceReplies.toggle()
                        deps.saveConfig(next); config = next
                    }
                    OTS2TextButton(title: "Settings") { showSettings = true }
                }
            }
            .frame(maxWidth: 260)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(OTTheme.background)
    }

    // Pill tab row: Chat / Playlist / Lyrics AI / AI DJ (999dp surface, primaryContainer active).
    private var tabPill: some View {
        HStack(spacing: 4) {
            ForEach(Array(["Chat", "Playlist", "Lyrics AI", "AI DJ"].enumerated()), id: \.offset) { idx, label in
                let active = selectedTab == idx
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { selectedTab = idx }
                    errorText = nil
                } label: {
                    Text(label)
                        .font(.poppins(13, weight: active ? .bold : .medium))
                        .foregroundStyle(active ? Color.white : OTTheme.onSurfaceVariant)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(active ? OTTheme.primaryContainer : Color.clear)
                        .clipShape(Capsule())
                }.buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(Capsule())
        .padding(.horizontal, 12).padding(.vertical, 6)
    }

    // Tab 0 — Chat
    private var chatTab: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if messages.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Ask or speak to OpenTune AI")
                                    .font(.poppins(16, weight: .bold))
                                Text("Tap Mic to speak commands like \"play Starboy\" or ask for mood recommendations.")
                                    .font(.poppins(12))
                                    .foregroundStyle(OTTheme.onSurfaceVariant)
                                OTFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                    ForEach(["next song", "shuffle", "volume 50", "repeat one",
                                             "what's next", "Late night rainy drive lo-fi"], id: \.self) { chip in
                                        OTS2Chip(label: chip) { sendChat(chip) }
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 20)
                        }
                        ForEach(messages) { msg in
                            messageCard(msg).id(msg.id)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            HStack(spacing: 6) {
                OTS2Button(title: "Mic", filled: false) { launchVoiceInput() }
                OTS2Field(placeholder: "Ask or say \"play...\"", text: $chatInput) {
                    let text = chatInput; chatInput = ""; sendChat(text)
                }
                Button {
                    let text = chatInput; chatInput = ""; sendChat(text)
                } label: {
                    Group {
                        if isBusy {
                            ProgressView().tint(.white).frame(height: 16)
                        } else {
                            Text("Send").font(.poppins(14, weight: .semibold))
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(OTTheme.accent)
                    .clipShape(Capsule())
                    .opacity(!isBusy && !chatInput.trimmingCharacters(in: .whitespaces).isEmpty ? 1 : 0.45)
                }
                .buttonStyle(.plain)
                .disabled(isBusy || chatInput.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(10)
            // imePadding + miniPlayerBottomPad (92dp with media, 12dp without; keyboard
            // avoidance is automatic in SwiftUI, so only the mini-player inset remains).
            .padding(.bottom, deps.hasCurrentMedia() ? 84 : 4)
        }
    }

    private func messageCard(_ msg: OTSAiMessage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(msg.content).font(.poppins(14))
                .frame(maxWidth: .infinity, alignment: .leading)
            if !msg.tracks.isEmpty {
                HStack {
                    Text(msg.playlistTitle.isEmpty ? "Suggested Tracks" : msg.playlistTitle)
                        .font(.poppins(12, weight: .bold)).foregroundStyle(OTTheme.accent)
                    Spacer()
                    OTS2TextButton(title: "Save Playlist") {
                        saveSuggestionsAsPlaylist(
                            title: msg.playlistTitle.isEmpty ? "OpenTune AI Mix" : msg.playlistTitle,
                            tracks: msg.tracks)
                    }
                }
                ForEach(msg.tracks) { track in
                    OTSAiTrackRow(track: track,
                                  onPlay: { playSongDirectly("\(track.title) \(track.artist)") },
                                  onQueue: { queueSongDirectly("\(track.title) \(track.artist)") })
                }
            }
            if !msg.provider.isEmpty {
                Text("\(msg.provider) • \(msg.model)")
                    .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(msg.role == "user" ? OTTheme.primaryContainer : OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // Tab 1 — Playlist
    private var playlistTab: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                OTS2Field(label: "Describe your playlist vibe", text: $playlistPrompt, minLines: 3)
                OTFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach([8, 12, 16, 20], id: \.self) { cnt in
                        OTS2Chip(label: "\(cnt) songs", selected: playlistCount == cnt) {
                            playlistCount = cnt
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                OTS2Button(title: isBusy ? "Curating..." : "Generate Playlist (\(playlistCount) songs)",
                           enabled: !isBusy && !playlistPrompt.trimmingCharacters(in: .whitespaces).isEmpty) {
                    isBusy = true; errorText = nil
                    Task {
                        do { playlistResult = try await deps.generatePlaylist(config, playlistPrompt, playlistCount) }
                        catch { errorText = error.localizedDescription }
                        isBusy = false
                    }
                }.frame(maxWidth: .infinity)
                if let pl = playlistResult {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pl.title).font(.poppins(16, weight: .bold))
                        Text(pl.description).font(.poppins(12))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        HStack(spacing: 8) {
                            OTS2Button(title: "Play All") { playAllSuggestions(title: pl.title, tracks: pl.tracks) }
                            OTS2Button(title: "Save Playlist", filled: false) {
                                saveSuggestionsAsPlaylist(title: pl.title, tracks: pl.tracks)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(pl.tracks) { track in
                        OTSAiTrackRow(track: track,
                                      onPlay: { playSongDirectly("\(track.title) \(track.artist)") },
                                      onQueue: { queueSongDirectly("\(track.title) \(track.artist)") })
                    }
                }
            }
            .padding(12)
        }
    }

    // Tab 2 — Lyrics AI
    private var lyricsTab: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if !currentPlayingTitle.isEmpty {
                    Text("Now Playing: \(currentPlayingTitle)\(currentPlayingArtist.isEmpty ? "" : " — \(currentPlayingArtist)") (leave lyrics blank to auto-fetch)")
                        .font(.poppins(12)).foregroundStyle(OTTheme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(OTTheme.surfaceContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                OTS2Field(label: "Song Title (auto-detected)", text: $lyricsTitle)
                OTS2Field(label: "Artist", text: $lyricsArtist)
                OTS2Field(label: "Lyrics (optional — auto-fetched)", text: $lyricsBody, minLines: 3)
                OTFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    OTS2Button(title: "Explain", filled: false, enabled: !isBusy) { handleLyricsAnalysis("explain") }
                    OTS2Button(title: "Translate (\(config.translateLanguage))", filled: false, enabled: !isBusy) {
                        handleLyricsAnalysis("translate")
                    }
                    OTS2Button(title: isBusy ? "Analyzing..." : "Both", enabled: !isBusy) {
                        handleLyricsAnalysis("both")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if let res = lyricsResult {
                    VStack(alignment: .leading, spacing: 8) {
                        if !res.mood.isEmpty {
                            Text("Mood: \(res.mood)").font(.poppins(14, weight: .semibold))
                                .foregroundStyle(OTTheme.accent)
                        }
                        if !res.meaning.isEmpty {
                            Text("Meaning").font(.poppins(14, weight: .bold))
                            Text(res.meaning).font(.poppins(14))
                        }
                        if !res.translation.isEmpty {
                            Text("Translation (\(config.translateLanguage))").font(.poppins(14, weight: .bold))
                            Text(res.translation).font(.poppins(14))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(OTTheme.surfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(12)
        }
    }

    // Tab 3 — AI DJ
    private var djTab: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if !currentPlayingTitle.isEmpty {
                    Text("Mixing from: \(currentPlayingTitle)\(currentPlayingArtist.isEmpty ? "" : " — \(currentPlayingArtist)")")
                        .font(.poppins(12, weight: .medium)).foregroundStyle(OTTheme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                OTS2Field(label: "DJ Vibe / Transition Mood",
                          placeholder: "e.g., build energy, chill acoustic...", text: $djMood)
                OTS2Button(title: isBusy ? "Mixing..." : "Mix Next Set", enabled: !isBusy) {
                    isBusy = true; errorText = nil
                    Task {
                        do {
                            djResult = try await deps.aiDjQueue(
                                config,
                                currentPlayingTitle.isEmpty ? nil : currentPlayingTitle,
                                currentPlayingArtist.isEmpty ? nil : currentPlayingArtist,
                                djMood, 6)
                        } catch { errorText = error.localizedDescription }
                        isBusy = false
                    }
                }.frame(maxWidth: .infinity)
                if let dj = djResult {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("AI DJ Set").font(.poppins(16, weight: .bold))
                        Text(dj.djIntro).font(.poppins(12))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        OTS2Button(title: "Add All to Up Next") { addAllToQueue(dj.tracks) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(dj.tracks) { track in
                        OTSAiTrackRow(track: track,
                                      onPlay: { playSongDirectly("\(track.title) \(track.artist)") },
                                      onQueue: { queueSongDirectly("\(track.title) \(track.artist)") })
                    }
                }
            }
            .padding(12)
        }
    }

    // MARK: AiAssistantScreen logic (speak/duck, queue/play/save, lyrics, local commands)

    private func speak(_ text: String) {
        guard config.voiceReplies, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        deps.duckMusic()                       // player.volume *= 0.22
        deps.speak(String(text.prefix(260)))   // QUEUE_FLUSH, "opentune_ai"
        Task { try? await Task.sleep(nanoseconds: 4_500_000_000); deps.restoreMusic() }
    }

    private func queueSongDirectly(_ query: String) {
        Task {
            actionStatus = await deps.queueQuery(query)
            if actionStatus.hasPrefix("Added") { speak(actionStatus) }
        }
    }

    private func playAllSuggestions(title: String, tracks: [OTSAiTrack]) {
        isBusy = true; actionStatus = "Matching \(tracks.count) songs on YouTube Music..."
        Task {
            if let status = await deps.playAll(title, tracks) {
                actionStatus = status
                speak("Playing \(title).")
            } else {
                errorText = "Could not match those songs on YouTube Music."
                actionStatus = ""
            }
            isBusy = false
        }
    }

    private func addAllToQueue(_ tracks: [OTSAiTrack]) {
        isBusy = true; actionStatus = "Adding \(tracks.count) tracks to Up Next..."
        Task {
            let added = await deps.addAllToQueue(tracks)
            if added > 0 {
                actionStatus = "Added \(added) tracks to Up Next!"
                speak("Added \(added) tracks to your queue.")
            } else {
                errorText = "Could not match those songs on YouTube Music."
                actionStatus = ""
            }
            isBusy = false
        }
    }

    private func saveSuggestionsAsPlaylist(title: String, tracks: [OTSAiTrack]) {
        isBusy = true; actionStatus = "Resolving & saving \"\(title)\"..."
        Task {
            let saved = await deps.savePlaylist(title.isEmpty ? "OpenTune AI Mix" : title, tracks)
            if saved > 0 {
                actionStatus = "Saved \"\(title)\" (\(saved) songs) to Library!"
                speak("Saved playlist \(title).")
            } else {
                errorText = "Could not match songs to save."
                actionStatus = ""
            }
            isBusy = false
        }
    }

    private func handleLyricsAnalysis(_ mode: String) {
        let t = lyricsTitle.isEmpty ? currentPlayingTitle : lyricsTitle
        let a = lyricsArtist.isEmpty ? currentPlayingArtist : lyricsArtist
        if t.isEmpty && lyricsBody.trimmingCharacters(in: .whitespaces).isEmpty {
            errorText = "Play a song or enter a title / lyrics first."
            return
        }
        isBusy = true; errorText = nil; actionStatus = "Fetching & analyzing lyrics..."
        Task {
            do {
                let outcome = try await deps.analyzeLyrics(
                    config, t, a, lyricsBody.trimmingCharacters(in: .whitespacesAndNewlines),
                    config.translateLanguage, mode)
                if !outcome.fetchedBody.isEmpty { lyricsBody = outcome.fetchedBody }
                if outcome.fetchedBody.trimmingCharacters(in: .whitespaces).isEmpty
                    && lyricsBody.trimmingCharacters(in: .whitespaces).isEmpty {
                    errorText = "No lyrics found automatically — paste them above."
                } else {
                    lyricsResult = outcome.result
                }
                actionStatus = ""
            } catch {
                errorText = error.localizedDescription; actionStatus = ""
            }
            isBusy = false
        }
    }

    private func playSongDirectly(_ query: String, wantsPlaylist: Bool = false, preferLibrary: Bool? = nil) {
        Task {
            if let played = await deps.playQuery(query, wantsPlaylist, preferLibrary ?? wantsPlaylist) {
                messages.append(OTSAiMessage(role: "assistant", content: played,
                                             provider: "library", model: "direct-play"))
                speak(played)
            } else {
                deps.openSearch(query)   // search/{encoded}
            }
        }
    }

    private static let typoMap: [String: String] = [
        "reusme": "resume", "resum": "resume", "resme": "resume", "rsum": "resume", "rezume": "resume",
        "paus": "pause", "paush": "pause", "puse": "pause",
        "plya": "play", "paly": "play", "plau": "play",
        "nxt": "next", "nex": "next",
        "previos": "previous", "previus": "previous", "privious": "previous",
        "shufle": "shuffle", "shuffel": "shuffle",
        "repaet": "repeat", "repet": "repeat",
        "volum": "volume", "volme": "volume", "valume": "volume",
        "lyrcs": "lyrics", "lirics": "lyrics",
        "sng": "song", "sonng": "song", "trak": "track", "musci": "music", "msuic": "music",
    ]

    private func handleLocalCommand(_ raw: String) -> String? {
        var t = raw.trimmingCharacters(in: .whitespaces).lowercased()
        while let last = t.last, ".,!?".contains(last) { t.removeLast() }
        t = t.split(whereSeparator: { $0.isWhitespace })
            .map { Self.typoMap[String($0)] ?? String($0) }
            .joined(separator: " ")
        for prefix in ["please ", "can you ", "could you ", "hey ", "ok ", "okay ", "just "] {
            if t.hasPrefix(prefix) { t = String(t.dropFirst(prefix.count)); break }
        }
        for suffix in [" please", " for me", " right now", " now"] {
            if t.hasSuffix(suffix) { t = String(t.dropLast(suffix.count)); break }
        }
        t = t.trimmingCharacters(in: .whitespaces)

        if let natural = deps.naturalControlCommand(t) { return natural }

        switch t {
        case "pause", "stop", "pause music", "stop music", "pause song", "pause the song":
            deps.pause(); return "Paused playback."
        case "resume", "continue", "unpause", "resume music", "resume song", "resume the song",
             "resume this song", "resume track", "resume the track", "resume the music",
             "continue playing", "play again":
            deps.resume(); return "Resumed playback."
        case "next", "skip", "next song", "next track", "skip song":
            deps.next(); return "Skipped to the next song."
        case "previous", "prev", "back", "previous song", "last song":
            deps.previous(); return "Went back to the previous song."
        case "restart", "start over", "beginning":
            deps.restart(); return "Restarted the current song."
        case "shuffle", "shuffle on", "toggle shuffle":
            return deps.toggleShuffle() ? "Shuffle turned on." : "Shuffle turned off."
        case "shuffle off":
            deps.setShuffle(false); return "Shuffle turned off."
        case "repeat one", "loop song", "loop this":
            deps.setRepeat(1); return "Repeat set to current song."
        case "repeat all", "loop queue":
            deps.setRepeat(2); return "Repeat set to all songs."
        case "repeat off", "no repeat":
            deps.setRepeat(0); return "Repeat turned off."
        case "mute", "mute audio":
            deps.adjustVolume(0); return "Muted media volume."
        case "volume up":
            deps.adjustVolume(1); return "Turned volume up."
        case "volume down":
            deps.adjustVolume(-1); return "Turned volume down."
        case "what's playing", "what song is this", "current song":
            let title = currentPlayingTitle
            return title.isEmpty ? "Nothing is playing right now." : "Now playing \"\(title)\"."
        case "what's next", "what is next", "next in queue":
            if let next = deps.nextTitle(), !next.isEmpty { return "Up next: \"\(next)\"." }
            return "Nothing queued up next yet."
        default:
            break
        }

        if let sec = Self.regexInt(#"^(?:skip |seek |jump )?(?:forward|ahead)\s+(\d+)"#, in: t) {
            let clamped = min(max(sec, 1), 300)
            deps.seekBySeconds(clamped)
            return "Skipped forward \(clamped) seconds."
        }
        if let sec = Self.regexInt(#"^(?:skip |seek |jump |go )?(?:back|backward|rewind)\s+(\d+)"#, in: t) {
            let clamped = min(max(sec, 1), 300)
            deps.seekBySeconds(-clamped)
            return "Rewound \(clamped) seconds."
        }
        if let pct = Self.regexInt(#"^(?:set )?volume (?:to )?(\d{1,3})\s*%?$"#, in: t) {
            let clamped = min(max(pct, 0), 100)
            deps.setVolumePercent(Int(clamped))
            return "Volume set to \(clamped)%."
        }
        if let view = Self.regexGroup(#"^(?:open|go to|show) (home|search|playlists|liked|history|stats|settings)$"#, in: t) {
            let route = view == "liked" ? "auto_playlist/liked"
                : view == "playlists" ? "library" : view
            deps.navigate(route)
            return "Opened \(view)."
        }
        if let cmd = deps.parsePlayCommand(t) {
            playSongDirectly(cmd.query, wantsPlaylist: cmd.wantsPlaylist, preferLibrary: cmd.preferLibrary)
            return cmd.wantsPlaylist ? "Finding your playlist \"\(cmd.query)\"..."
                                     : "Finding and playing \"\(cmd.query)\"..."
        }
        return nil
    }

    private static func regexGroup(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
    private static func regexInt(_ pattern: String, in text: String) -> Int64? {
        regexGroup(pattern, in: text).flatMap { Int64($0) }
    }

    private func sendChat(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !isBusy else { return }
        errorText = nil
        messages.append(OTSAiMessage(role: "user", content: text))

        if let localReply = handleLocalCommand(text) {
            messages.append(OTSAiMessage(role: "assistant", content: localReply,
                                         provider: "offline-local", model: "instant"))
            speak(localReply)
            return
        }

        if !deps.isOnline() {
            if let pred = deps.offlinePredict(text) {
                if pred.intent == "play_song" || pred.intent == "song_search" {
                    playSongDirectly(text, wantsPlaylist: false, preferLibrary: true)
                    let msg = "Searching your offline library for \"\(text)\"..."
                    messages.append(OTSAiMessage(role: "assistant", content: msg,
                                                 provider: "opentune_mini", model: "opentune-mini-v2"))
                    speak(msg)
                    return
                }
                if pred.intent != "web_search" {
                    let msg = pred.reply.isEmpty ? "Done!" : pred.reply
                    messages.append(OTSAiMessage(role: "assistant", content: msg,
                                                 provider: "opentune_mini", model: "opentune-mini-v2"))
                    speak(msg)
                    switch pred.actionType {
                    case "pause": deps.pause()
                    case "resume": deps.resume()
                    case "next": deps.next()
                    case "previous": deps.previous()
                    case "restart": deps.restart()
                    case "navigate":
                        if !pred.actionView.isEmpty { deps.navigate(pred.actionView) }
                    default: break
                    }
                    return
                }
            }
            let offlineMsg = "Offline mode: try \"next song\", \"pause\", \"resume\", \"volume 50\", \"shuffle\", \"repeat one\", \"forward 30\"."
            messages.append(OTSAiMessage(role: "assistant", content: offlineMsg,
                                         provider: "offline", model: "local"))
            speak(offlineMsg)
            return
        }

        isBusy = true
        Task {
            do {
                let msg = try await deps.chat(config, messages, currentPlayingTitle, currentPlayingArtist)
                let rawContent = msg.content
                let tagPlay = Self.regexGroup(#"\[ACTION:PLAY\|([^\]]+)]"#, in: rawContent)?
                    .trimmingCharacters(in: .whitespaces)
                let tagQueue = Self.regexGroup(#"\[ACTION:QUEUE\|([^\]]+)]"#, in: rawContent)?
                    .trimmingCharacters(in: .whitespaces)
                let tagCmd = Self.regexGroup(#"\[ACTION:CMD\|([^\]]+)]"#, in: rawContent)?
                    .trimmingCharacters(in: .whitespaces)
                var cleanContent = rawContent
                if let strip = try? NSRegularExpression(pattern: #"\[ACTION:[^\]]+]"#,
                                                        options: [.caseInsensitive]) {
                    cleanContent = strip.stringByReplacingMatches(
                        in: rawContent,
                        range: NSRange(rawContent.startIndex..., in: rawContent),
                        withTemplate: "").trimmingCharacters(in: .whitespaces)
                }
                var cleanMsg = msg
                cleanMsg.content = cleanContent.isEmpty ? rawContent : cleanContent
                messages.append(cleanMsg)
                speak(cleanMsg.content)

                if let act = msg.actionType {
                    switch act {
                    case "play_song":
                        if !msg.actionQuery.isEmpty { playSongDirectly(msg.actionQuery, wantsPlaylist: false) }
                    case "play_playlist":
                        if !msg.actionName.isEmpty {
                            playSongDirectly(msg.actionName, wantsPlaylist: true, preferLibrary: true)
                        }
                    case "pause": deps.pause()
                    case "resume": deps.resume()
                    case "next": deps.next()
                    case "previous": deps.previous()
                    case "restart": deps.restart()
                    case "navigate":
                        if !msg.actionView.isEmpty { deps.navigate(msg.actionView) }
                    default: break
                    }
                } else if let tagCmd, !tagCmd.isEmpty {
                    _ = handleLocalCommand(tagCmd)
                } else if let tagPlay, !tagPlay.isEmpty {
                    playSongDirectly(tagPlay, wantsPlaylist: false)
                } else if let tagQueue, !tagQueue.isEmpty {
                    playSongDirectly(tagQueue, wantsPlaylist: false)
                } else if let quoted = Self.regexGroup(
                    #"(?:now\s+)?playing\s+"([^"]+)"(?:\s+by\s+([^\n.!?]+))?"#, in: cleanContent),
                    !quoted.isEmpty {
                    let artist = Self.regexGroup(
                        #"(?:now\s+)?playing\s+"[^"]+"\s+by\s+([^\n.!?]+)"#, in: cleanContent) ?? ""
                    playSongDirectly("\(quoted) \(artist)".trimmingCharacters(in: .whitespaces),
                                     wantsPlaylist: false)
                }
            } catch {
                errorText = error.localizedDescription
            }
            isBusy = false
        }
    }

    private func launchVoiceInput() {
        deps.duckMusic()
        Task {
            // RecognizerIntent prompt: Say "play Starboy" or ask OpenTune AI...
            let spoken = await deps.voiceInput()
            deps.restoreMusic()
            if let spoken, !spoken.trimmingCharacters(in: .whitespaces).isEmpty {
                selectedTab = 0
                sendChat(spoken)
            } else if spoken == nil {
                errorText = "Voice input is not available on this device."
            }
        }
    }
}

/// TrackSuggestionRow: surfaceContainer card, title + "artist • reason", + Queue / Play.
struct OTSAiTrackRow: View {
    var track: OTSAiTrack
    var onPlay: () -> Void
    var onQueue: () -> Void = {}
    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.poppins(14, weight: .semibold))
                Text([track.artist, track.reason].filter { !$0.isEmpty }.joined(separator: " • "))
                    .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Spacer(minLength: 4)
            OTS2TextButton(title: "+ Queue", action: onQueue)
            OTS2Button(title: "Play", filled: false, action: onPlay)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// AiSettingsDialog (AlertDialog, scrollable 460dp body, Save/Cancel).
struct OTSAiSettingsDialog: View {
    var initial: OTSAiConfig
    var deps: OTSAiDeps = OTSAiDeps()
    var onDismiss: () -> Void
    var onSave: (OTSAiConfig) -> Void

    @State private var provider = ""
    @State private var model = ""
    @State private var apiKey = ""
    @State private var endpoint = ""
    @State private var lang = ""
    @State private var wakePhrase = ""
    @State private var wakeAliases: [String] = []
    @State private var isEnrollingWake = false
    @State private var enrollStatus = ""
    @State private var speechLang = ""
    @State private var preferredMicId = -1
    @State private var testStatus = ""
    @State private var fetchedModels: [OTSAiModelOption] = []
    @State private var miniInstalled = false
    @State private var miniBusy = false
    @State private var micOptions: [OTSAiMicOption] = []
    @State private var activeMicLabel = ""
    @State private var installedPacks: Set<String> = []
    @State private var dlState = OTSAiSpeechDownloadState()

    var body: some View {
        VStack(spacing: 0) {
            Text("OpenTune AI Settings")
                .font(.poppins(18, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    OTFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(deps.providers) { p in
                            OTS2Chip(label: p.id.prefix(1).uppercased() + String(p.id.dropFirst()),
                                     selected: provider == p.id) {
                                provider = p.id
                                model = p.defaultModel
                                fetchedModels = []
                            }
                        }
                    }
                    OTS2Field(label: "Model", text: $model)
                    if !fetchedModels.isEmpty {
                        Menu {
                            ForEach(fetchedModels) { opt in
                                Button(opt.label) { model = opt.id }
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Fetched Models").font(.poppins(11))
                                        .foregroundStyle(OTTheme.onSurfaceVariant)
                                    Text(fetchedModels.first { $0.id == model }?.label ?? model)
                                        .font(.poppins(14)).foregroundStyle(.white).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.down").foregroundStyle(OTTheme.onSurfaceVariant)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(OTTheme.surfaceContainer)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8)
                                .stroke(OTTheme.outline.opacity(0.7), lineWidth: 1))
                        }
                    }
                    if provider != "pollinations" && provider != "opentune_mini" {
                        OTS2Field(label: "API Key (Free Tier)", text: $apiKey, secure: true)
                    }
                    if provider == "custom" {
                        OTS2Field(label: "Custom Endpoint URL", text: $endpoint)
                    }
                    OTS2Field(label: "Translation Language", text: $lang)
                    OTFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(["English", "Hindi", "Hinglish", "Spanish", "Japanese", "Korean"], id: \.self) { l in
                            OTS2Chip(label: l, selected: lang == l) { lang = l }
                        }
                    }
                    OTS2Field(label: "Voice Wake Phrase", placeholder: "hey opentune", text: $wakePhrase)
                    trainVoiceCard
                    HStack(spacing: 8) {
                        OTS2Button(title: "Fetch Models", filled: false) {
                            testStatus = "Fetching models..."
                            Task {
                                do {
                                    let list = try await deps.listModels(currentConfig)
                                    fetchedModels = list
                                    if !list.isEmpty && !list.contains(where: { $0.id == model }) {
                                        model = list[0].id
                                    }
                                    testStatus = "Loaded \(list.count) models!"
                                } catch {
                                    testStatus = "Fetch failed: \(error.localizedDescription)"
                                }
                            }
                        }
                        OTS2TextButton(title: "Test") {
                            testStatus = "Testing..."
                            Task {
                                do { testStatus = try await deps.testConnection(currentConfig) }
                                catch { testStatus = "Failed: \(error.localizedDescription)" }
                            }
                        }
                    }
                    if !testStatus.isEmpty {
                        Text(testStatus).font(.poppins(11)).foregroundStyle(OTTheme.accent)
                    }
                    freeKeyCard
                    miniCard
                    micCard
                    offlinePacksCard
                }
                .padding(.horizontal, 20).padding(.bottom, 12)
            }
            .frame(maxHeight: 460)
            HStack {
                Spacer()
                OTS2TextButton(title: "Cancel", action: onDismiss)
                OTS2Button(title: "Save") { onSave(currentConfig) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .background(OTTheme.surfaceContainerHigh)
        .foregroundStyle(.white)
        .onAppear {
            provider = initial.provider
            model = initial.model
            apiKey = initial.apiKey
            endpoint = initial.customEndpoint
            lang = initial.translateLanguage
            wakePhrase = initial.wakePhrase
            wakeAliases = initial.wakeAliases
            speechLang = initial.speechLanguage
            preferredMicId = initial.preferredMicId
            refreshDialogState()
        }
        .onChange(of: preferredMicId) { _, _ in refreshDialogState() }
    }

    private var currentConfig: OTSAiConfig {
        OTSAiConfig(provider: provider, model: model, apiKey: apiKey,
                    customEndpoint: endpoint, translateLanguage: lang,
                    voiceReplies: initial.voiceReplies, wakePhrase: wakePhrase,
                    wakeWordEnabled: initial.wakeWordEnabled, speechLanguage: speechLang,
                    preferredMicId: preferredMicId, wakeAliases: wakeAliases)
    }

    private func refreshDialogState() {
        miniInstalled = deps.isMiniInstalled()
        installedPacks = deps.installedPackIds()
        dlState = deps.speechDownloadState()
        deps.refreshMics(preferredMicId)
        micOptions = deps.micOptions()
        activeMicLabel = deps.activeMicLabel()
    }

    private var trainVoiceCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Train My Voice Wake Word").font(.poppins(12, weight: .bold))
                    Text("Record your own voice (even low/helmet voice) so wake-up recognizes you faster.")
                        .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                }
                Spacer(minLength: 4)
                OTS2Button(title: isEnrollingWake ? "Listening..." : "Record Voice",
                           filled: false, enabled: !isEnrollingWake) {
                    isEnrollingWake = true
                    enrollStatus = "Listening for 3.5s — say \"\(wakePhrase)\"..."
                    Task {
                        do {
                            let heard = try await deps.enrollWakeSample()
                            let clean = heard.trimmingCharacters(in: .whitespaces).lowercased()
                            if clean.count >= 3 {
                                wakeAliases.append(clean)
                                var updated = deps.loadConfig()
                                updated.wakeAliases = wakeAliases
                                deps.saveConfig(updated)
                                deps.refreshWakeAliases()
                                enrollStatus = "Added \"\(clean)\" to your voice wake aliases!"
                            } else {
                                enrollStatus = "Too short (\"\(clean)\"). Try again."
                            }
                        } catch {
                            enrollStatus = error.localizedDescription
                        }
                        isEnrollingWake = false
                    }
                }
            }
            // iOS limit: enrollment only works foreground with mic permission;
            // there is no always-on background wake-word listener.
            if !enrollStatus.isEmpty {
                Text(enrollStatus).font(.poppins(11)).foregroundStyle(OTTheme.accent)
            }
            if !wakeAliases.isEmpty {
                OTFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(wakeAliases, id: \.self) { alias in
                        OTS2Chip(label: "\(alias) ×", selected: true) {
                            wakeAliases.removeAll { $0 == alias }
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var freeKeyCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Get a FREE API Key:").font(.poppins(12, weight: .bold))
            Text("Recommended free Gemini model: gemini-3.1-flash-lite-preview")
                .font(.poppins(11)).foregroundStyle(OTTheme.accent)
            HStack(spacing: 8) {
                OTS2TextButton(title: "Groq") { deps.openURL("https://console.groq.com/keys") }
                OTS2TextButton(title: "Gemini") { deps.openURL("https://aistudio.google.com/apikey") }
                OTS2TextButton(title: "OpenRouter") { deps.openURL("https://openrouter.ai/keys") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var miniCard: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("OpenTune Mini (Instant Engine)").font(.poppins(12, weight: .bold))
                Text(miniInstalled ? "Instant command model cached offline"
                                   : "Cache instant command dataset (0.2 MB)")
                    .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
            Spacer(minLength: 4)
            OTS2TextButton(title: miniBusy ? "..." : miniInstalled ? "Delete" : "Download",
                           enabled: !miniBusy) {
                if miniInstalled {
                    deps.deleteMini()
                    miniInstalled = false
                } else {
                    miniBusy = true
                    Task {
                        await deps.downloadMini()
                        miniInstalled = deps.isMiniInstalled()
                        miniBusy = false
                    }
                }
            }
        }
        .padding(10)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var micCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Microphone Input").font(.poppins(12, weight: .bold))
                Spacer()
                OTS2TextButton(title: "Refresh") { refreshDialogState() }
            }
            Text("Active Mic: \(activeMicLabel)")
                .font(.poppins(11)).foregroundStyle(OTTheme.accent)
            OTFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(micOptions) { mic in
                    OTS2Chip(label: mic.label, selected: preferredMicId == mic.id) {
                        preferredMicId = mic.id
                        deps.applyPreferredMic(mic.id)
                    }
                }
            }
        }
        .padding(10)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var offlinePacksCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("In-App Offline Voice Models (No Google Needed)")
                .font(.poppins(12, weight: .bold))
            Text("Select language for offline \"hey opentune\" wake word & commands:")
                .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
            OTFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(["auto|Auto", "en-in|Hinglish", "en|English", "hi|Hindi"], id: \.self) { pair in
                    let parts = pair.split(separator: "|").map(String.init)
                    OTS2Chip(label: parts[1], selected: speechLang == parts[0]) {
                        speechLang = parts[0]
                    }
                }
            }
            ForEach(deps.speechPacks) { pack in
                let isInstalled = installedPacks.contains(pack.id)
                let isDownloading = dlState.packId == pack.id
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pack.label).font(.poppins(14, weight: .semibold))
                            Text("\(pack.subtitle) (~\(pack.approxSizeMb) MB)")
                                .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                        Spacer(minLength: 4)
                        if isInstalled {
                            OTS2TextButton(title: "Delete") {
                                deps.deletePack(pack.id)
                                refreshDialogState()
                            }
                        } else {
                            OTS2Button(title: isDownloading ? "\(dlState.progress)%" : "Download",
                                       filled: false, enabled: dlState.packId == nil) {
                                Task {
                                    await deps.downloadPack(pack)
                                    refreshDialogState()
                                }
                            }
                        }
                    }
                    if isDownloading {
                        ProgressView(value: min(max(Double(dlState.progress) / 100, 0), 1))
                            .tint(OTTheme.accent)
                    }
                }
            }
            if !dlState.status.isEmpty {
                Text(dlState.status).font(.poppins(11)).foregroundStyle(OTTheme.accent)
            }
            if let err = dlState.error {
                Text("Error: \(err)").font(.poppins(11)).foregroundStyle(.red)
            }
            // openOfflineSpeechPackSettings(): Android intent chain has no iOS
            // equivalent; parent opens Settings > General > Keyboard / Dictation.
            OTS2TextButton(title: "Open Google Offline Speech Settings (Optional)") {
                deps.openOfflineSpeechSettings()
            }
            .frame(maxWidth: .infinity)
        }
        .padding(10)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - AlwaysOnDisplayScreen.kt (1428 lines)
// iOS limits: third-party apps get no true always-on display / lock-screen AOD and
// cannot hide the home indicator or force max dimming; this is a foreground,
// keep-screen-on (idle timer disabled via deps) pure-black screen. Content is
// pixel-shifted ±2pt every minute and art/text crossfade to limit OLED burn-in.

/// Aod* preference keys with their Android defaults.
struct OTSAodPrefs: Equatable {
    var style: OTAodStyle = .classic            // AodStyleKey
    var artShape: OTAodArtShape = .rounded      // AodArtShapeKey
    var darkness: Double = 0.55                 // AodDarknessKey
    var artSizeFrac: Double = 0.65              // AodArtSizeKey
    var showTitle = true                        // AodShowTitleKey
    var showArtist = true                       // AodShowArtistKey
    var showTime = true                         // AodShowTimeKey
    var showProgress = true                     // AodShowProgressKey
    var showControls = true                     // AodShowControlsKey
    var spotlightIntensity: Double = 0.75       // AodSpotlightIntensityKey
    var spotlightPulse = true                   // AodSpotlightPulseKey
    var transitionDurationMs = 700              // AodTransitionDurationKey
    var controlStyle: OTAodControlStyle = .rounded // AodControlStyleKey
    var textScale: Double = 1.0                 // AodTextScaleKey
    var showClock = false                       // AodShowClockKey
    var clockFormat24h = true                   // AodClockFormatKey
    var fullscreen = true                       // AodFullscreenKey
}

/// AodMediaState — shared identity so art/title/artist crossfade in sync.
struct OTSAodMediaState: Equatable {
    var id: String? = nil
    var thumbnailUrl: String? = nil
    var title: String = ""
    var artist: String = ""
}

struct OTSAodDeps {
    var mediaState: () -> OTSAodMediaState = { OTSAodMediaState() }
    var dominantColor: () -> Color = { .white }  // Palette vibrant/dominant/lightVibrant
    var isPlaying: () -> Bool = { false }
    var canSkipPrevious: () -> Bool = { false }
    var canSkipNext: () -> Bool = { false }
    var positionMs: () -> Int64 = { 0 }
    var durationMs: () -> Int64 = { 0 }
    var seekTo: (Int64) -> Void = { _ in }
    var skipPrevious: () -> Void = {}
    var togglePlayPause: () -> Void = {}
    var skipNext: () -> Void = {}
    var onCollapse: () -> Void = {}              // navController.navigateUp()
    var setKeepScreenOn: (Bool) -> Void = { _ in } // view.keepScreenOn / idle timer
}

struct OTAlwaysOnDisplayScreen: View {
    var prefs: OTSAodPrefs = OTSAodPrefs()
    var deps: OTSAodDeps = OTSAodDeps()

    @State private var position: Int64 = 0
    @State private var duration: Int64 = 0
    @State private var sliderPosition: Int64? = nil
    @State private var clockText = ""
    @State private var burnInShift = CGSize.zero
    @State private var tick = 0

    private var media: OTSAodMediaState { deps.mediaState() }
    private var displayPosition: Int64 { sliderPosition ?? position }
    private var progressFraction: Double {
        duration > 0 ? min(max(Double(displayPosition) / Double(duration), 0), 1) : 0
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let artSize = min(max(isLandscape ? geo.size.width * 0.35
                                              : geo.size.width * prefs.artSizeFrac, 100),
                              geo.size.width)
            let params = OTSAodParams(
                media: media, dominantColor: deps.dominantColor(),
                progressFraction: progressFraction, displayPosition: displayPosition,
                duration: duration, isPlaying: deps.isPlaying(),
                canSkipPrev: deps.canSkipPrevious(), canSkipNext: deps.canSkipNext(),
                prefs: prefs, clockText: clockText, isLandscape: isLandscape,
                onSeekChange: { fraction in
                    if duration > 0 {
                        sliderPosition = min(max(Int64(fraction * Double(duration)), 0), duration)
                    }
                },
                onSeekFinished: {
                    if let target = sliderPosition { deps.seekTo(target); position = target }
                    sliderPosition = nil
                },
                onSkipPrev: deps.skipPrevious,
                onPlayPause: deps.togglePlayPause,
                onSkipNext: deps.skipNext,
                onCollapse: deps.onCollapse)
            ZStack {
                Color.black
                switch prefs.style {
                case .background:
                    OTSAodBackgroundLayout(params: params, artSize: artSize)
                case .minimal:
                    OTSAodMinimalLayout(params: params)
                case .spotlight:
                    OTSAodSpotlightLayout(params: params, artSize: artSize)
                case .large:
                    OTSAodLargeLayout(params: params)
                case .classic:
                    OTSAodClassicLayout(params: params, artSize: artSize)
                }
            }
            .offset(burnInShift)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .background(Color.black)
        .ignoresSafeArea()   // fullscreenMode: hide system bars (best effort on iOS)
        .statusBarHidden(prefs.fullscreen)
        .persistentSystemOverlays(prefs.fullscreen ? .hidden : .automatic)
        .onAppear { deps.setKeepScreenOn(true) }
        .onDisappear { deps.setKeepScreenOn(false) }
        .task(id: media.id) {
            // LaunchedEffect(id, STATE_READY): poll position/duration every 200ms.
            while !Task.isCancelled {
                position = deps.positionMs()
                duration = deps.durationMs()
                if let pending = sliderPosition, abs(position - pending) <= 1_500 {
                    sliderPosition = nil
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        .task(id: prefs.showClock) {
            guard prefs.showClock else { return }
            let formatter = DateFormatter()
            formatter.dateFormat = prefs.clockFormat24h ? "HH:mm" : "hh:mm a"
            while !Task.isCancelled {
                clockText = formatter.string(from: Date())
                try? await Task.sleep(nanoseconds: 10_000_000_000)
            }
        }
        .task {
            // Burn-in mitigation (no Android equivalent needed there): ±2pt shift.
            let shifts = [CGSize.zero, CGSize(width: 2, height: 1),
                          CGSize(width: -2, height: 2), CGSize(width: 1, height: -2)]
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                tick += 1
                withAnimation(.easeInOut(duration: 2)) {
                    burnInShift = shifts[tick % shifts.count]
                }
            }
        }
    }
}

/// AodCommonParams — unified params handed to every layout.
struct OTSAodParams {
    var media: OTSAodMediaState
    var dominantColor: Color
    var progressFraction: Double
    var displayPosition: Int64
    var duration: Int64
    var isPlaying: Bool
    var canSkipPrev: Bool
    var canSkipNext: Bool
    var prefs: OTSAodPrefs
    var clockText: String
    var isLandscape: Bool
    var onSeekChange: (Double) -> Void
    var onSeekFinished: () -> Void
    var onSkipPrev: () -> Void
    var onPlayPause: () -> Void
    var onSkipNext: () -> Void
    var onCollapse: () -> Void
    var transition: Double { Double(prefs.transitionDurationMs) / 1000 }
}

/// AodArtShape.toShape()
struct OTSAodArtShapeView: Shape {
    var shape: OTAodArtShape
    func path(in rect: CGRect) -> Path {
        switch shape {
        case .circle:
            return Path(ellipseIn: rect)
        case .rounded:
            return Path(roundedRect: rect, cornerRadius: rect.width * 0.08)
        case .squircle:
            return Path(roundedRect: rect, cornerRadius: rect.width * 0.28)
        case .arch:
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addArc(center: CGPoint(x: rect.midX, y: rect.midY),
                     radius: rect.width / 2,
                     startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.closeSubpath()
            return p
        case .diamond:
            return polygon(rect, points: 4, innerRatio: 1, rotation: -90)
        case .hexagon:
            return polygon(rect, points: 6, innerRatio: 1, rotation: -90)
        case .star:
            return polygon(rect, points: 5, innerRatio: 0.55, rotation: -90)
        case .petal:
            var p = Path()
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                           control: CGPoint(x: rect.maxX, y: rect.minY))
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY),
                           control: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.midY),
                           control: CGPoint(x: rect.minX, y: rect.maxY))
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY),
                           control: CGPoint(x: rect.minX, y: rect.minY))
            return p
        }
    }
    private func polygon(_ rect: CGRect, points: Int, innerRatio: Double, rotation: Double) -> Path {
        var p = Path()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let steps = innerRatio < 1 ? points * 2 : points
        for i in 0..<steps {
            let r = (i % 2 == 1 && innerRatio < 1) ? radius * innerRatio : radius
            let angle = (rotation + Double(i) * 360 / Double(steps)) * .pi / 180
            let point = CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
}

/// SyncedArtImage — AnimatedContent fade (in: duration, out: duration*0.85).
struct OTSAodSyncedArt: View {
    var media: OTSAodMediaState
    var size: CGFloat
    var shape: OTAodArtShape
    var duration: Double
    var body: some View {
        ZStack {
            if let url = media.thumbnailUrl, let parsed = URL(string: url) {
                AsyncImage(url: parsed) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Color.white.opacity(0.06)
                    }
                }
            } else {
                ZStack {
                    Color.white.opacity(0.06)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.35))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(OTSAodArtShapeView(shape: shape))
        .id(media.id ?? media.thumbnailUrl ?? "")
        .transition(.opacity)
        .animation(.easeInOut(duration: duration), value: media.id)
    }
}

/// AmbientHalo — radial dominant-color glow, 800ms color animation.
struct OTSAodAmbientHalo: View {
    var color: Color
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(0.22), color.opacity(0.07), .clear],
                                 center: .center, startRadius: 0, endRadius: 260))
            .animation(.easeInOut(duration: 0.8), value: color)
    }
}

/// SyncedText — crossfade keyed like the art (out: duration*0.75).
struct OTSAodSyncedText<Content: View>: View {
    var key: String
    var duration: Double
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .id(key)
            .transition(.opacity)
            .animation(.easeInOut(duration: duration), value: key)
    }
}

/// TimeRow — position left, duration right, white 0.38, 10/12sp * textScale.
struct OTSAodTimeRow: View {
    var displayPosition: Int64
    var duration: Int64
    var textScale: Double
    var isLandscape: Bool
    var body: some View {
        HStack {
            Text(ots2TimeString(displayPosition))
            Spacer()
            if duration > 0 { Text(ots2TimeString(duration)) }
        }
        .font(.poppins((isLandscape ? 12 : 10) * textScale))
        .foregroundStyle(.white.opacity(0.38))
        .padding(.horizontal, 2)
    }
}

/// SquigglySlider (me.saket.squiggles) — wavy active track, white thumb/track,
/// inactive white 0.22; drag to seek, release fires onSeekFinished.
struct OTSAodSquigglySlider: View {
    var value: Double
    var onChange: (Double) -> Void
    var onFinished: () -> Void
    @State private var phase: Double = 0
    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let activeWidth = width * min(max(value, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                    .frame(height: 4)
                Canvas { context, size in
                    var path = Path()
                    let midY = size.height / 2
                    let wavelength: CGFloat = 14
                    var x: CGFloat = 0
                    path.move(to: CGPoint(x: 0, y: midY))
                    while x <= activeWidth {
                        let y = midY + sin((x / wavelength) * .pi * 2 + phase) * 3
                        path.addLine(to: CGPoint(x: x, y: y))
                        x += 2
                    }
                    context.stroke(path, with: .color(.white),
                                   style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                .frame(width: max(activeWidth, 0), height: 20)
                Circle().fill(Color.white)
                    .frame(width: 16, height: 16)
                    .offset(x: min(max(activeWidth - 8, 0), max(width - 16, 0)))
            }
            .frame(height: 28)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        onChange(min(max(drag.location.x / max(width, 1), 0), 1))
                    }
                    .onEnded { _ in onFinished() }
            )
        }
        .frame(height: 28)
        .onAppear {
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                phase = .pi * 2
            }
        }
    }
}

/// CollapseButton — 44dp circle, white 0.09, expand_more white 0.70, 26dp.
struct OTSAodCollapseButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.down")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white.opacity(0.70))
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.09))
                .clipShape(Circle())
        }.buttonStyle(.plain)
    }
}

/// AodButton — expand to 1.2x over 150ms linear on tap, style-driven bg/tint/shape.
struct OTSAodButton: View {
    var systemImage: String
    var enabled: Bool
    var baseSize: CGFloat
    var iconSize: CGFloat
    var isExpanded: Bool
    var controlStyle: OTAodControlStyle
    var accentColor: Color
    var isPlayButton: Bool = false
    var playBg: Color = .white
    var playTint: Color = .black
    var action: () -> Void

    private var bg: Color {
        if isPlayButton { return playBg }
        if controlStyle == .accent { return accentColor.opacity(enabled ? 0.22 : 0.06) }
        return Color.white.opacity(enabled ? 0.10 : 0.04)
    }
    private var tint: Color {
        if isPlayButton { return playTint }
        if controlStyle == .accent && enabled { return accentColor.opacity(0.95) }
        return Color.white.opacity(enabled ? 0.92 : 0.28)
    }
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: iconSize * 0.85, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: isExpanded ? baseSize * 1.2 : baseSize,
                       height: isExpanded ? baseSize * 1.2 : baseSize)
                .background(bg)
                .clipShape(controlStyle == .square
                           ? AnyShape(RoundedRectangle(cornerRadius: 12))
                           : AnyShape(Circle()))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .animation(.linear(duration: 0.15), value: isExpanded)
    }
}

/// AodControlButtons — prev/play/next with exact size tables + expanded weight 1.3.
struct OTSAodControlButtons: View {
    var params: OTSAodParams
    var isLandscape: Bool = false
    var minimal: Bool = false
    @State private var expandedButton: Int? = nil

    private var buttonSize: CGFloat { isLandscape ? (minimal ? 56 : 64) : (minimal ? 48 : 56) }
    private var playButtonSize: CGFloat { isLandscape ? (minimal ? 72 : 84) : (minimal ? 62 : 74) }
    private var iconSize: CGFloat { isLandscape ? (minimal ? 26 : 32) : (minimal ? 22 : 28) }
    private var playIconSize: CGFloat { isLandscape ? (minimal ? 32 : 38) : (minimal ? 26 : 32) }
    private var playBg: Color {
        switch params.prefs.controlStyle {
        case .rounded, .square: return .white
        case .accent: return params.dominantColor.opacity(0.90)
        case .minimalFlat: return Color.white.opacity(0.08)
        }
    }
    private var playTint: Color {
        switch params.prefs.controlStyle {
        case .accent: return .white
        case .minimalFlat: return Color.white.opacity(0.90)
        default: return .black
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            OTSAodButton(systemImage: "backward.fill", enabled: params.canSkipPrev,
                         baseSize: buttonSize, iconSize: iconSize,
                         isExpanded: expandedButton == 0,
                         controlStyle: params.prefs.controlStyle,
                         accentColor: params.dominantColor) {
                tap(0, params.onSkipPrev)
            }
            .frame(maxWidth: .infinity)
            OTSAodButton(systemImage: params.isPlaying ? "pause.fill" : "play.fill",
                         enabled: true, baseSize: playButtonSize, iconSize: playIconSize,
                         isExpanded: expandedButton == 1,
                         controlStyle: params.prefs.controlStyle,
                         accentColor: params.dominantColor,
                         isPlayButton: true, playBg: playBg, playTint: playTint) {
                tap(1, params.onPlayPause)
            }
            .frame(maxWidth: .infinity)
            OTSAodButton(systemImage: "forward.fill", enabled: params.canSkipNext,
                         baseSize: buttonSize, iconSize: iconSize,
                         isExpanded: expandedButton == 2,
                         controlStyle: params.prefs.controlStyle,
                         accentColor: params.dominantColor) {
                tap(2, params.onSkipNext)
            }
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    private func tap(_ index: Int, _ action: () -> Void) {
        expandedButton = index
        action()
        Task {
            try? await Task.sleep(nanoseconds: 160_000_000)
            if expandedButton == index { expandedButton = nil }   // finishedListener
        }
    }
}

/// AodMetaAndControls — clock, marquee title/artist, squiggly progress, time, controls.
struct OTSAodMetaAndControls: View {
    var params: OTSAodParams
    var isLandscape: Bool = false
    var body: some View {
        VStack(spacing: 0) {
            if params.prefs.showClock && !params.clockText.isEmpty && params.media.id != nil {
                Text(params.clockText)
                    .font(.poppins(28, weight: .light))
                    .foregroundStyle(.white.opacity(0.60))
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 8)
            }
            if params.prefs.showTitle {
                OTSAodSyncedText(key: params.media.title, duration: params.transition) {
                    Text(params.media.title)
                        .font(.poppins((isLandscape ? 28 : 24) * params.prefs.textScale, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                Spacer().frame(height: isLandscape ? 6 : 4)
            }
            if params.prefs.showArtist {
                OTSAodSyncedText(key: params.media.artist, duration: params.transition) {
                    Text(params.media.artist)
                        .font(.poppins((isLandscape ? 18 : 16) * params.prefs.textScale))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            if (params.prefs.showTitle || params.prefs.showArtist)
                && (params.prefs.showProgress || params.prefs.showControls) {
                Spacer().frame(height: isLandscape ? 20 : 30)
            }
            if params.prefs.showProgress {
                OTSAodSquigglySlider(value: params.progressFraction,
                                     onChange: params.onSeekChange,
                                     onFinished: params.onSeekFinished)
            }
            if params.prefs.showTime {
                OTSAodTimeRow(displayPosition: params.displayPosition, duration: params.duration,
                              textScale: params.prefs.textScale, isLandscape: isLandscape)
            }
            if (params.prefs.showProgress || params.prefs.showTime) && params.prefs.showControls {
                Spacer().frame(height: isLandscape ? 24 : 34)
            }
            if params.prefs.showControls {
                OTSAodControlButtons(params: params, isLandscape: isLandscape)
            }
        }
    }
}

/// CLASSIC — halo + art 1.28x box, 28dp gap, meta/controls; landscape row 48dp.
struct OTSAodClassicLayout: View {
    var params: OTSAodParams
    var artSize: CGFloat
    var body: some View {
        ZStack(alignment: .topLeading) {
            if params.isLandscape {
                HStack(spacing: 32) {
                    ZStack {
                        OTSAodAmbientHalo(color: params.dominantColor)
                        OTSAodSyncedArt(media: params.media, size: artSize,
                                        shape: params.prefs.artShape, duration: params.transition)
                    }
                    .frame(width: artSize * 1.28, height: artSize * 1.28)
                    OTSAodMetaAndControls(params: params, isLandscape: true)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 48)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 0) {
                    Spacer()
                    ZStack {
                        OTSAodAmbientHalo(color: params.dominantColor)
                        OTSAodSyncedArt(media: params.media, size: artSize,
                                        shape: params.prefs.artShape, duration: params.transition)
                    }
                    .frame(width: artSize * 1.28, height: artSize * 1.28)
                    Spacer().frame(height: 28)
                    OTSAodMetaAndControls(params: params)
                    Spacer()
                }
                .padding(.horizontal, 36)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !params.prefs.fullscreen {
                OTSAodCollapseButton(action: params.onCollapse).padding(14)
            }
        }
    }
}

/// BACKGROUND / AMBIENT — cloudy(100) blurred art scale 1.10, darkness overlay
/// alpha (0.28+darkness*0.62) in 0.22...0.92, top/bottom vignettes, art 0.72x.
struct OTSAodBackgroundLayout: View {
    var params: OTSAodParams
    var artSize: CGFloat
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ZStack {
                    if let url = params.media.thumbnailUrl, let parsed = URL(string: url) {
                        AsyncImage(url: parsed) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else { Color.black }
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .blur(radius: 50)          // cloudy radius 100
                        .scaleEffect(1.10)
                        .clipped()
                        .id(url)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: params.transition), value: url)
                    } else {
                        Color.black
                    }
                    Color.black.opacity(min(max(0.28 + params.prefs.darkness * 0.62, 0.22), 0.92))
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.black.opacity(0.82), .clear],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: geo.size.height * 0.28)
                        Spacer()
                        LinearGradient(colors: [.clear, .black.opacity(0.72)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: geo.size.height * 0.38)
                    }
                }
                if params.isLandscape {
                    HStack(spacing: 32) {
                        OTSAodSyncedArt(media: params.media,
                                        size: max(artSize * 0.72, 100),
                                        shape: params.prefs.artShape, duration: params.transition)
                        OTSAodMetaAndControls(params: params, isLandscape: true)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 48)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        Spacer()
                        OTSAodSyncedArt(media: params.media,
                                        size: max(artSize * 0.72, 100),
                                        shape: params.prefs.artShape, duration: params.transition)
                        Spacer().frame(height: 24)
                        OTSAodMetaAndControls(params: params)
                        Spacer()
                    }
                    .padding(.horizontal, 36)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if !params.prefs.fullscreen {
                    OTSAodCollapseButton(action: params.onCollapse).padding(14)
                }
            }
        }
    }
}

/// MINIMAL — clock displaySmall light, uppercase letter-spaced artist, 20% hairline,
/// bold title, squiggly slider, time row, minimal controls; 48/80dp padding.
struct OTSAodMinimalLayout: View {
    var params: OTSAodParams
    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                if params.prefs.showClock && !params.clockText.isEmpty {
                    OTSAodSyncedText(key: params.clockText, duration: 0.4) {
                        Text(params.clockText)
                            .font(.poppins(36, weight: .light))
                            .foregroundStyle(.white.opacity(0.80))
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    Spacer().frame(height: 16)
                }
                if params.prefs.showArtist {
                    OTSAodSyncedText(key: params.media.artist, duration: params.transition) {
                        Text(params.media.artist.uppercased())
                            .font(.poppins((params.isLandscape ? 12 : 10) * params.prefs.textScale))
                            .tracking(2)
                            .foregroundStyle(.white.opacity(0.40))
                            .lineLimit(1)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    .transition(.opacity)
                }
                if params.prefs.showArtist && params.prefs.showTitle {
                    Spacer().frame(height: 10)
                    Rectangle().fill(Color.white.opacity(0.18))
                        .frame(width: 72, height: 0.8)   // fillMaxWidth(0.20f)
                    Spacer().frame(height: 10)
                }
                if params.prefs.showTitle {
                    OTSAodSyncedText(key: params.media.title, duration: params.transition) {
                        Text(params.media.title)
                            .font(.poppins((params.isLandscape ? 28 : 24) * params.prefs.textScale,
                                           weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(params.isLandscape ? 1 : 2)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    .transition(.opacity)
                }
                if (params.prefs.showTitle || params.prefs.showArtist)
                    && (params.prefs.showProgress || params.prefs.showControls || params.prefs.showTime) {
                    Spacer().frame(height: params.isLandscape ? 24 : 36)
                }
                if params.prefs.showProgress {
                    OTSAodSquigglySlider(value: params.progressFraction,
                                         onChange: params.onSeekChange,
                                         onFinished: params.onSeekFinished)
                        .transition(.opacity)
                }
                if params.prefs.showTime {
                    OTSAodTimeRow(displayPosition: params.displayPosition, duration: params.duration,
                                  textScale: params.prefs.textScale, isLandscape: params.isLandscape)
                        .transition(.opacity)
                }
                if (params.prefs.showProgress || params.prefs.showTime) && params.prefs.showControls {
                    Spacer().frame(height: params.isLandscape ? 24 : 32)
                }
                if params.prefs.showControls {
                    OTSAodControlButtons(params: params, isLandscape: params.isLandscape, minimal: true)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, params.isLandscape ? 80 : 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !params.prefs.fullscreen {
                OTSAodCollapseButton(action: params.onCollapse).padding(14)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: params.prefs.showControls)
    }
}

/// LARGE — full-bleed square art, DstIn vertical fade (opaque to 0.18 -> clear),
/// bottom gradient 0.42 height, meta pinned bottom (36/48dp, 28/32dp bottom),
/// collapse top-END (only layout that does this).
struct OTSAodLargeLayout: View {
    var params: OTSAodParams
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topTrailing) {
                ZStack(alignment: .bottom) {
                    if let url = params.media.thumbnailUrl, let parsed = URL(string: url) {
                        AsyncImage(url: parsed) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else { Color.black }
                        }
                        .frame(width: params.isLandscape ? geo.size.height : geo.size.width,
                               height: params.isLandscape ? geo.size.height : geo.size.width)
                        .clipShape(OTSAodArtShapeView(shape: params.prefs.artShape))
                        .mask(
                            LinearGradient(stops: [
                                .init(color: .black, location: 0),
                                .init(color: .black, location: 0.18),
                                .init(color: .clear, location: 1),
                            ], startPoint: .top, endPoint: .bottom)
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .id(url)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: params.transition), value: url)
                    }
                    LinearGradient(colors: [.clear, .black.opacity(0.7), .black.opacity(0.92)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: geo.size.height * 0.42)
                }
                VStack(spacing: 0) {
                    Spacer()
                    if params.prefs.showClock && !params.clockText.isEmpty {
                        Text(params.clockText)
                            .font(.poppins(24, weight: .light))
                            .foregroundStyle(.white.opacity(0.70))
                            .frame(maxWidth: .infinity)
                        Spacer().frame(height: 8)
                    }
                    OTSAodMetaAndControls(params: params, isLandscape: params.isLandscape)
                }
                .padding(.horizontal, params.isLandscape ? 48 : 36)
                .padding(.bottom, params.isLandscape ? 32 : 28)
                if !params.prefs.fullscreen {
                    OTSAodCollapseButton(action: params.onCollapse).padding(14)
                }
            }
        }
    }
}

/// SPOTLIGHT — 6-layer Canvas halo in dominant color: outer glow 3.6r, cone 1.9r,
/// white corona 1.28r, rings 1.14r/1.60r, edge darkening; breathing pulse
/// 0.92<->1.08 scale, 0.85<->1.0 alpha, 2800ms FastOutSlowIn reverse.
struct OTSAodSpotlightLayout: View {
    var params: OTSAodParams
    var artSize: CGFloat
    @State private var pulseScale: Double = 0.92
    @State private var pulseAlpha: Double = 0.85

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    let radius = artSize / 2
                    let center = CGPoint(x: size.width / 2,
                                         y: params.isLandscape ? size.height / 2 : size.height * 0.38)
                    let maxAlpha = min(max(params.prefs.spotlightIntensity, 0.10), 1.0)
                    let halo = params.dominantColor
                    func glow(_ r: CGFloat, _ stops: [Gradient.Stop]) {
                        let rect = CGRect(x: center.x - r, y: center.y - r,
                                          width: r * 2, height: r * 2)
                        context.fill(Path(ellipseIn: rect),
                                     with: .radialGradient(Gradient(stops: stops),
                                                           center: center,
                                                           startRadius: 0, endRadius: r))
                    }
                    // 1 outer diffuse glow
                    glow(radius * 3.6 * pulseScale, [
                        .init(color: halo.opacity(maxAlpha * 0.22 * pulseAlpha), location: 0),
                        .init(color: halo.opacity(maxAlpha * 0.08 * pulseAlpha), location: 0.55),
                        .init(color: .clear, location: 1),
                    ])
                    // 2 middle cone
                    glow(radius * 1.9 * pulseScale, [
                        .init(color: halo.opacity(maxAlpha * 0.55 * pulseAlpha), location: 0),
                        .init(color: halo.opacity(maxAlpha * 0.18 * pulseAlpha), location: 0.6),
                        .init(color: .clear, location: 1),
                    ])
                    // 3 bright corona
                    glow(radius * 1.28 * pulseScale, [
                        .init(color: Color.white.opacity(maxAlpha * 0.45 * pulseAlpha), location: 0),
                        .init(color: halo.opacity(maxAlpha * 0.75 * pulseAlpha), location: 0.45),
                        .init(color: halo.opacity(maxAlpha * 0.20 * pulseAlpha), location: 0.8),
                        .init(color: .clear, location: 1),
                    ])
                    // 4 edge ring 1.5dp
                    let ring1 = radius * 1.14
                    context.stroke(
                        Path(ellipseIn: CGRect(x: center.x - ring1, y: center.y - ring1,
                                               width: ring1 * 2, height: ring1 * 2)),
                        with: .color(halo.opacity(maxAlpha * 0.38 * pulseAlpha)),
                        lineWidth: 1.5)
                    // 5 decorative outer ring 0.8dp
                    let ring2 = radius * 1.60
                    context.stroke(
                        Path(ellipseIn: CGRect(x: center.x - ring2, y: center.y - ring2,
                                               width: ring2 * 2, height: ring2 * 2)),
                        with: .color(halo.opacity(maxAlpha * 0.12 * pulseAlpha)),
                        lineWidth: 0.8)
                    // 6 darken away from center
                    glow(max(size.width, size.height) * 0.75, [
                        .init(color: .clear, location: 0),
                        .init(color: Color.black.opacity(params.prefs.darkness * 0.5), location: 1),
                    ])
                }
                .animation(.easeInOut(duration: params.transition + 0.2), value: params.dominantColor)
                if params.isLandscape {
                    HStack(spacing: 32) {
                        OTSAodSyncedArt(media: params.media, size: artSize,
                                        shape: params.prefs.artShape, duration: params.transition)
                        OTSAodMetaAndControls(params: params, isLandscape: true)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 48)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        Spacer()
                        OTSAodSyncedArt(media: params.media, size: artSize,
                                        shape: params.prefs.artShape, duration: params.transition)
                        Spacer().frame(height: 32)
                        OTSAodMetaAndControls(params: params)
                        Spacer()
                    }
                    .padding(.horizontal, 36)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if !params.prefs.fullscreen {
                    OTSAodCollapseButton(action: params.onCollapse).padding(14)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onAppear {
            guard params.prefs.spotlightPulse else {
                pulseScale = 1; pulseAlpha = 1; return
            }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                pulseScale = 1.08
                pulseAlpha = 1.0
            }
        }
    }
}

// MARK: - CarModeScreen.kt (1865 lines)
// iOS limits: this is the in-app car UI only — real CarPlay needs the CarPlay
// audio entitlement + CPTemplate scenes (no custom SwiftUI, no video, strict
// list limits) and cannot render this layout; video embed is an injected
// WKWebView (parent) since YouTube embeds may be blocked while driving/CarPlay.

/// CarTab (label + drawable -> SF Symbol).
enum OTSCarTab: String, CaseIterable, Identifiable {
    case home = "Home", search = "Search", songs = "Songs"
    case playlists = "Playlists", video = "Video", ai = "AI"
    var id: String { rawValue }
    var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .songs: return "music.note"
        case .playlists: return "list.bullet.rectangle"
        case .video: return "play.rectangle.on.rectangle"
        case .ai: return "sparkles"
        }
    }
}

/// CarSearchFilter.
enum OTSCarSearchFilter: String, CaseIterable, Identifiable {
    case songs = "Songs", videos = "Videos", playlists = "Playlists"
    var id: String { rawValue }
}

/// db Song / innertube SongItem flattened for rows (id,title,artists,thumbnail).
struct OTSCarSong: Identifiable, Equatable, Hashable {
    var id: String
    var title: String
    var artist: String = ""
    var thumbnailUrl: String? = nil
}

/// db Playlist (name,songCount,thumbnails) / innertube PlaylistItem.
struct OTSCarPlaylist: Identifiable, Equatable, Hashable {
    var id: String
    var name: String
    var songCount: Int = 0
    var thumbnailUrl: String? = nil
    var author: String? = nil
    var isOnline: Bool = false
}

struct OTSCarSearchResults: Equatable {
    var songs: [OTSCarSong] = []
    var videos: [OTSCarSong] = []
    var playlists: [OTSCarPlaylist] = []
}

struct OTSCarDeps {
    // Library data (database.songs/likedSongs/playlistsByCreateDateAsc/events).
    var allSongs: [OTSCarSong] = []
    var likedSongs: [OTSCarSong] = []
    var recentSongs: [OTSCarSong] = []
    var playlists: [OTSCarPlaylist] = []
    var playlistSongs: (OTSCarPlaylist) async -> [OTSCarSong] = { _ in [] }
    var onlinePlaylistSongs: (OTSCarPlaylist) async -> [OTSCarSong] = { _ in [] }
    // Now playing (mediaMetadata/isPlaying + 500ms position poll).
    var title: String? = nil
    var artist: String? = nil
    var artworkUrl: String? = nil
    var isPlaying: Bool = false
    var positionMs: () -> Int64 = { 0 }
    var durationMs: () -> Int64 = { 0 }
    var shuffleEnabled: () -> Bool = { false }
    var repeatMode: () -> Int = { 0 }            // 0 off, 1 one, 2 all
    var seekTo: (Int64) -> Void = { _ in }
    var playPause: () -> Void = {}
    var pause: () -> Void = {}
    var previous: () -> Void = {}
    var next: () -> Void = {}
    var toggleShuffle: () -> Void = {}
    var toggleRepeat: () -> Void = {}
    var toggleLike: () -> Void = {}
    // Playback actions (ListQueue / YouTubeQueue.radio).
    var playLocalSongs: ([OTSCarSong], Int, String) -> Void = { _, _, _ in }
    var playOnlineSong: (OTSCarSong) -> Void = { _ in }
    var playSuggestion: (String, String) async -> Void = { _, _ in }
    // Search / video / AI / voice.
    var search: (String, OTSCarSearchFilter) async -> OTSCarSearchResults = { _, _ in OTSCarSearchResults() }
    var findVideoMatches: (String) async -> [OTSCarSong] = { _ in [] }
    var aiChat: ([OTSAiMessage], String?, String?) async throws -> OTSAiMessage =
        { _, _, _ in OTSAiMessage(role: "assistant", content: "") }
    var voiceInput: (Bool) async -> String? = { _ in nil }  // forAi; prompts below
    var onExit: () -> Void = {}
    /// CarVideoEmbedPlayer: youtube-nocookie embed, autoplay/playsinline/fs.
    var videoPlayer: (String) -> AnyView = { _ in
        AnyView(ZStack {
            Color.black
            Image(systemName: "play.rectangle.fill")
                .font(.system(size: 44)).foregroundStyle(.white.opacity(0.6))
        })
    }
}

struct OTCarModeScreen: View {
    var deps: OTSCarDeps = OTSCarDeps()
    static let route = "car_mode"   // CarModeRoute

    @State private var activeTab: OTSCarTab = .home
    @State private var showInlineVideo = false
    @State private var isVideoFullscreen = false
    @State private var activeVideoId: String? = nil
    @State private var activeVideoTitle = ""
    @State private var videoMatches: [OTSCarSong] = []
    @State private var isVideoLoading = false
    @State private var searchQuery = ""
    @State private var searchFilter: OTSCarSearchFilter = .songs
    @State private var isSearching = false
    @State private var songResults: [OTSCarSong] = []
    @State private var videoResults: [OTSCarSong] = []
    @State private var playlistResults: [OTSCarPlaylist] = []
    @State private var selectedPlaylist: OTSCarPlaylist? = nil
    @State private var selectedPlaylistSongs: [OTSCarSong] = []
    @State private var selectedOnlinePlaylist: OTSCarPlaylist? = nil
    @State private var selectedOnlinePlaylistSongs: [OTSCarSong] = []
    @State private var aiMessages: [OTSAiMessage] = []
    @State private var aiPrompt = ""
    @State private var isAiBusy = false
    @State private var currentPosMs: Int64 = 0
    @State private var durationMs: Int64 = 0
    @State private var shuffleEnabled = false
    @State private var repeatMode = 0

    var body: some View {
        Group {
            if isVideoFullscreen, let activeVideoId, !activeVideoId.isEmpty {
                ZStack(alignment: .topTrailing) {
                    Color.black.ignoresSafeArea()
                    deps.videoPlayer(activeVideoId)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    OTS2Button(title: "Exit Fullscreen", filled: false) {
                        isVideoFullscreen = false
                    }
                    .padding(16)
                }
            } else {
                GeometryReader { geo in
                    let isUltrawide = geo.size.width >= 1000
                    let isLandscapeOrWide = geo.size.width >= 600 || geo.size.width > geo.size.height
                    let isCompactHeight = geo.size.height < 520
                    VStack(spacing: 0) {
                        OTSCarTopBar(isCompact: isCompactHeight,
                                     onExit: deps.onExit,
                                     onVoiceSearch: { launchVoiceInput(forAi: false) },
                                     onVoiceAi: { launchVoiceInput(forAi: true) },
                                     onOpenVideo: {
                                         activeTab = .video
                                         findAndPlayVideoForCurrentSong()
                                     })
                        if isUltrawide {
                            // 3-column ultrawide cockpit: 0.32 / 0.40 / 0.28
                            HStack(spacing: 12) {
                                nowPlayingPane(isCompactHeight: isCompactHeight)
                                    .frame(width: max(geo.size.width * 0.32 - 16, 200))
                                browserPane(tabs: [.home, .search, .songs, .playlists, .video],
                                            active: activeTab == .ai ? .home : activeTab,
                                            includeAi: false)
                                    .frame(maxWidth: .infinity)
                                aiPane.frame(width: max(geo.size.width * 0.28 - 16, 200))
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                        } else if isLandscapeOrWide {
                            // 2-column: 0.43 now playing / 0.57 browser
                            HStack(spacing: 10) {
                                nowPlayingPane(isCompactHeight: isCompactHeight)
                                    .frame(width: max(geo.size.width * 0.43 - 15, 220))
                                browserPane(tabs: OTSCarTab.allCases, active: activeTab,
                                            includeAi: true)
                                    .frame(maxWidth: .infinity)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                        } else {
                            // Compact portrait
                            VStack(spacing: 8) {
                                nowPlayingPane(isCompactHeight: true)
                                browserPane(tabs: OTSCarTab.allCases, active: activeTab,
                                            includeAi: true)
                                    .frame(maxHeight: .infinity)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 6)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .background(OTTheme.background)
            }
        }
        .foregroundStyle(.white)
        .task {
            // LaunchedEffect(playerConnection): 500ms poll.
            while !Task.isCancelled {
                currentPosMs = max(deps.positionMs(), 0)
                durationMs = max(deps.durationMs(), 0)
                shuffleEnabled = deps.shuffleEnabled()
                repeatMode = deps.repeatMode()
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        .task(id: selectedPlaylist?.id) {
            if let selectedPlaylist {
                selectedPlaylistSongs = await deps.playlistSongs(selectedPlaylist)
            } else {
                selectedPlaylistSongs = []
            }
        }
    }

    private func nowPlayingPane(isCompactHeight: Bool) -> some View {
        OTSCarNowPlayingPane(
            isCompactHeight: isCompactHeight,
            title: deps.title ?? "Ready to Play",
            artist: deps.artist ?? "Select a song or ask AI",
            artworkUrl: deps.artworkUrl,
            isPlaying: deps.isPlaying,
            currentPosMs: currentPosMs, durationMs: durationMs,
            shuffleEnabled: shuffleEnabled, repeatMode: repeatMode,
            showVideo: showInlineVideo && !(activeVideoId ?? "").isEmpty,
            activeVideoId: activeVideoId,
            videoPlayer: deps.videoPlayer,
            onToggleVideo: {
                if showInlineVideo { showInlineVideo = false }
                else { findAndPlayVideoForCurrentSong() }
            },
            onFullscreenVideo: { isVideoFullscreen = true },
            onSeek: deps.seekTo,
            onPlayPause: deps.playPause,
            onPrevious: deps.previous,
            onNext: deps.next,
            onShuffle: deps.toggleShuffle,
            onRepeat: deps.toggleRepeat,
            onLike: deps.toggleLike)
    }

    private func browserPane(tabs: [OTSCarTab], active: OTSCarTab, includeAi: Bool) -> some View {
        OTSCarBrowserPane(
            tabs: tabs, activeTab: active,
            onSelectTab: { tab in
                activeTab = tab
                if tab == .video { findAndPlayVideoForCurrentSong() }
            },
            searchQuery: $searchQuery,
            searchFilter: searchFilter,
            onSearchFilterChange: { filter in
                searchFilter = filter
                if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    runSearch(searchQuery)
                }
            },
            isSearching: isSearching,
            onRunSearch: { runSearch(searchQuery) },
            onVoiceSearch: { launchVoiceInput(forAi: false) },
            songResults: songResults, videoResults: videoResults,
            playlistResults: playlistResults,
            allSongs: deps.allSongs, likedSongs: deps.likedSongs,
            recentSongs: deps.recentSongs, playlists: deps.playlists,
            selectedPlaylist: selectedPlaylist,
            selectedPlaylistSongs: selectedPlaylistSongs,
            selectedOnlinePlaylist: selectedOnlinePlaylist,
            selectedOnlinePlaylistSongs: selectedOnlinePlaylistSongs,
            videoMatches: videoMatches, isVideoLoading: isVideoLoading,
            onPlayLocalSong: { list, idx, title in playLocalSongs(list, startIndex: idx, title: title) },
            onPlayOnlineSong: { playOnlineSong($0) },
            onPlayVideo: { id, title in playVideoForItem(id, title: title) },
            onSelectLocalPlaylist: { selectedPlaylist = $0 },
            onSelectOnlinePlaylist: { playlist in
                selectedOnlinePlaylist = playlist
                Task { selectedOnlinePlaylistSongs = await deps.onlinePlaylistSongs(playlist) }
            },
            onBackFromPlaylist: {
                selectedPlaylist = nil
                selectedOnlinePlaylist = nil
                selectedOnlinePlaylistSongs = []
            },
            aiContent: { if includeAi { aiPane } })
    }

    private var aiPane: some View {
        OTSCarAiPane(messages: aiMessages, prompt: $aiPrompt, isBusy: isAiBusy,
                     onSend: { sendAiQuery($0) },
                     onVoiceAi: { launchVoiceInput(forAi: true) },
                     onPlaySuggestion: { title, artist in
                         Task { await deps.playSuggestion(title, artist) }
                     })
    }

    // MARK: CarModeScreen logic

    private func playLocalSongs(_ songs: [OTSCarSong], startIndex: Int = 0, title: String = "Car Queue") {
        guard !songs.isEmpty else { return }
        showInlineVideo = false
        isVideoFullscreen = false
        deps.playLocalSongs(songs, min(max(startIndex, 0), songs.count - 1), title)
    }

    private func playOnlineSong(_ song: OTSCarSong) {
        showInlineVideo = false
        isVideoFullscreen = false
        deps.playOnlineSong(song)
    }

    private func playVideoForItem(_ videoId: String, title: String) {
        activeVideoId = videoId
        activeVideoTitle = title
        showInlineVideo = true
        deps.pause()
    }

    private func findAndPlayVideoForCurrentSong() {
        let title = deps.title ?? ""
        let artist = deps.artist ?? ""
        let query = title.isEmpty ? "trending music videos"
            : "\(title) \(artist) official music video".trimmingCharacters(in: .whitespaces)
        isVideoLoading = true
        Task {
            let items = await deps.findVideoMatches(query)
            videoMatches = items
            if let first = items.first, activeVideoId == nil {
                playVideoForItem(first.id, title: first.title)
            }
            isVideoLoading = false
        }
    }

    private func runSearch(_ query: String) {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        isSearching = true
        Task {
            let results = await deps.search(q, searchFilter)
            switch searchFilter {
            case .songs: songResults = results.songs
            case .videos: videoResults = results.videos
            case .playlists: playlistResults = results.playlists
            }
            isSearching = false
        }
    }

    private func sendAiQuery(_ prompt: String) {
        let q = prompt.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, !isAiBusy else { return }
        aiMessages.append(OTSAiMessage(role: "user", content: q))
        aiPrompt = ""
        isAiBusy = true
        Task {
            do {
                let reply = try await deps.aiChat(aiMessages, deps.title, deps.artist)
                aiMessages.append(reply)
                if let type = reply.actionType,
                   (type == "play_song" || type == "search_and_play"),
                   !reply.actionQuery.isEmpty {
                    await deps.playSuggestion(reply.actionQuery, "")
                } else if let first = reply.tracks.first,
                          q.lowercased().contains("play") {
                    await deps.playSuggestion(first.title, first.artist)
                }
            } catch {
                aiMessages.append(OTSAiMessage(
                    role: "assistant",
                    content: "AI error: \(error.localizedDescription)"))
            }
            isAiBusy = false
        }
    }

    private func launchVoiceInput(forAi: Bool) {
        Task {
            // Prompts: "Ask OpenTune AI..." / "Search song, video, or playlist..."
            guard let spoken = await deps.voiceInput(forAi),
                  !spoken.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            if forAi {
                activeTab = .ai
                sendAiQuery(spoken)
            } else {
                searchQuery = spoken
                activeTab = .search
                runSearch(spoken)
            }
        }
    }
}

/// CarTopBar — surfaceContainer, Exit / car icon / "OpenTune Car Auto" / Video / Voice / AI.
struct OTSCarTopBar: View {
    var isCompact: Bool
    var onExit: () -> Void
    var onVoiceSearch: () -> Void
    var onVoiceAi: () -> Void
    var onOpenVideo: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Button(action: onExit) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                    Text("Exit").font(.poppins(14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(OTTheme.primaryContainer).clipShape(Capsule())
            }.buttonStyle(.plain).accessibilityLabel("Exit Car Mode")
            Image(systemName: "car.fill")
                .font(.system(size: 22)).foregroundStyle(OTTheme.accent)
            Text("OpenTune Car Auto")
                .font(.poppins(16, weight: .bold)).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            tonalButton(icon: "play.rectangle.on.rectangle", label: isCompact ? nil : "Video",
                        action: onOpenVideo)
            tonalButton(icon: "mic.fill", label: isCompact ? nil : "Voice", action: onVoiceSearch)
            Button(action: onVoiceAi) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 16))
                    Text("AI").font(.poppins(14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(OTTheme.accent).clipShape(Capsule())
            }.buttonStyle(.plain).accessibilityLabel("Ask AI")
        }
        .padding(.horizontal, 12).padding(.vertical, isCompact ? 6 : 10)
        .background(OTTheme.surfaceContainer)
    }
    private func tonalButton(icon: String, label: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 16))
                if let label { Text(label).font(.poppins(14)) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(OTTheme.primaryContainer).clipShape(Capsule())
        }.buttonStyle(.plain)
    }
}

/// CarNowPlayingPane — surfaceContainerHigh card 20dp, video 16:9 or art+title,
/// seek slider + times, car-safe transport (shuffle/prev/play/next/like/repeat).
struct OTSCarNowPlayingPane: View {
    var isCompactHeight: Bool
    var title: String
    var artist: String
    var artworkUrl: String?
    var isPlaying: Bool
    var currentPosMs: Int64
    var durationMs: Int64
    var shuffleEnabled: Bool
    var repeatMode: Int
    var showVideo: Bool
    var activeVideoId: String?
    var videoPlayer: (String) -> AnyView
    var onToggleVideo: () -> Void
    var onFullscreenVideo: () -> Void
    var onSeek: (Int64) -> Void
    var onPlayPause: () -> Void
    var onPrevious: () -> Void
    var onNext: () -> Void
    var onShuffle: () -> Void
    var onRepeat: () -> Void
    var onLike: () -> Void

    var body: some View {
        VStack(spacing: isCompactHeight ? 6 : 10) {
            if showVideo, let activeVideoId, !activeVideoId.isEmpty {
                ZStack(alignment: .topTrailing) {
                    videoPlayer(activeVideoId)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .background(Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    HStack(spacing: 6) {
                        smallTonal("Fullscreen", action: onFullscreenVideo)
                        smallTonal("Audio", action: onToggleVideo)
                    }
                    .padding(6)
                }
            } else {
                HStack(spacing: 12) {
                    OTS2Artwork(url: artworkUrl, size: isCompactHeight ? 72 : 96,
                                cornerRadius: 14)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.poppins(isCompactHeight ? 16 : 22, weight: .bold))
                            .lineLimit(2)
                        Text(artist)
                            .font(.poppins(14))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .lineLimit(1)
                        Spacer().frame(height: 4)
                        Button(action: onToggleVideo) {
                            HStack(spacing: 6) {
                                Image(systemName: "play.rectangle.on.rectangle")
                                    .font(.system(size: 14))
                                Text("Watch Video").font(.poppins(12))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .background(OTTheme.primaryContainer).clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            VStack(spacing: 2) {
                Slider(value: Binding(
                    get: {
                        let safe = max(durationMs, 1)
                        return min(max(Double(currentPosMs) / Double(safe), 0), 1)
                    },
                    set: { fraction in
                        onSeek(Int64(fraction * Double(max(durationMs, 1))))
                    }), in: 0...1)
                .tint(OTTheme.accent)
                HStack {
                    Text(ots2TimeString(currentPosMs))
                    Spacer()
                    Text(ots2TimeString(durationMs))
                }
                .font(.poppins(11)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
            HStack {
                iconButton("shuffle", size: 44, iconSize: 20,
                           tint: shuffleEnabled ? OTTheme.accent : OTTheme.onSurfaceVariant,
                           label: "Shuffle", action: onShuffle)
                Spacer()
                filledButton("backward.fill", size: isCompactHeight ? 48 : 56, iconSize: 28,
                             bg: OTTheme.primaryContainer, fg: .white,
                             label: "Previous", action: onPrevious)
                Spacer()
                filledButton(isPlaying ? "pause.fill" : "play.fill",
                             size: isCompactHeight ? 58 : 68, iconSize: 34,
                             bg: OTTheme.accent, fg: .white,
                             label: isPlaying ? "Pause" : "Play", action: onPlayPause)
                Spacer()
                filledButton("forward.fill", size: isCompactHeight ? 48 : 56, iconSize: 28,
                             bg: OTTheme.primaryContainer, fg: .white,
                             label: "Next", action: onNext)
                Spacer()
                iconButton("heart", size: 44, iconSize: 20, tint: .white,
                           label: "Like", action: onLike)
                Spacer()
                iconButton(repeatMode == 1 ? "repeat.1" : "repeat", size: 44, iconSize: 20,
                           tint: repeatMode != 0 ? OTTheme.accent : OTTheme.onSurfaceVariant,
                           label: "Repeat", action: onRepeat)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(isCompactHeight ? 10 : 14)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func smallTonal(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.poppins(12)).foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(OTTheme.primaryContainer.opacity(0.9)).clipShape(Capsule())
        }.buttonStyle(.plain)
    }
    private func iconButton(_ icon: String, size: CGFloat, iconSize: CGFloat,
                            tint: Color, label: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: iconSize * 0.8))
                .foregroundStyle(tint).frame(width: size, height: size)
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
    private func filledButton(_ icon: String, size: CGFloat, iconSize: CGFloat,
                              bg: Color, fg: Color, label: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: iconSize * 0.8, weight: .semibold))
                .foregroundStyle(fg).frame(width: size, height: size)
                .background(bg).clipShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// CarBrowserPane — surfaceContainer card 20dp, scrolling tab chips, tab bodies.
struct OTSCarBrowserPane<AiContent: View>: View {
    var tabs: [OTSCarTab]
    var activeTab: OTSCarTab
    var onSelectTab: (OTSCarTab) -> Void
    @Binding var searchQuery: String
    var searchFilter: OTSCarSearchFilter
    var onSearchFilterChange: (OTSCarSearchFilter) -> Void
    var isSearching: Bool
    var onRunSearch: () -> Void
    var onVoiceSearch: () -> Void
    var songResults: [OTSCarSong]
    var videoResults: [OTSCarSong]
    var playlistResults: [OTSCarPlaylist]
    var allSongs: [OTSCarSong]
    var likedSongs: [OTSCarSong]
    var recentSongs: [OTSCarSong]
    var playlists: [OTSCarPlaylist]
    var selectedPlaylist: OTSCarPlaylist?
    var selectedPlaylistSongs: [OTSCarSong]
    var selectedOnlinePlaylist: OTSCarPlaylist?
    var selectedOnlinePlaylistSongs: [OTSCarSong]
    var videoMatches: [OTSCarSong]
    var isVideoLoading: Bool
    var onPlayLocalSong: ([OTSCarSong], Int, String) -> Void
    var onPlayOnlineSong: (OTSCarSong) -> Void
    var onPlayVideo: (String, String) -> Void
    var onSelectLocalPlaylist: (OTSCarPlaylist) -> Void
    var onSelectOnlinePlaylist: (OTSCarPlaylist) -> Void
    var onBackFromPlaylist: () -> Void
    @ViewBuilder var aiContent: () -> AiContent

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tabs) { tab in
                        OTS2Chip(label: tab.rawValue, selected: activeTab == tab,
                                 systemImage: tab.systemImage) {
                            onSelectTab(tab)
                        }
                    }
                }
            }
            Group {
                switch activeTab {
                case .home: homeTab
                case .search: searchTab
                case .songs: songsTab
                case .playlists: playlistsTab
                case .video: videoTab
                case .ai: aiContent()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(12)
        .background(OTTheme.surfaceContainer)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private var homeTab: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if !likedSongs.isEmpty {
                    HStack {
                        Text("Quick Picks & Liked").font(.poppins(16, weight: .bold))
                        Spacer()
                        OTS2Button(title: "Play All", filled: false) {
                            onPlayLocalSong(likedSongs, 0, "Liked Songs")
                        }
                    }
                    ForEach(Array(likedSongs.prefix(12).enumerated()), id: \.element.id) { idx, song in
                        OTSCarSongRow(song: song,
                                      onPlay: { onPlayLocalSong(likedSongs, idx, "Liked Songs") },
                                      onVideo: { onPlayVideo(song.id, song.title) })
                    }
                }
                if !recentSongs.isEmpty {
                    Text("Recently Played").font(.poppins(16, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                    ForEach(Array(recentSongs.prefix(12).enumerated()), id: \.element.id) { idx, song in
                        OTSCarSongRow(song: song,
                                      onPlay: { onPlayLocalSong(recentSongs, idx, "Recent History") },
                                      onVideo: { onPlayVideo(song.id, song.title) })
                    }
                }
                if likedSongs.isEmpty && recentSongs.isEmpty {
                    Text("Search for songs, browse playlists, or ask OpenTune AI to start playing.")
                        .font(.poppins(16)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var searchTab: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                OTS2Field(placeholder: "Search songs, videos, playlists...",
                          text: $searchQuery, onSubmit: onRunSearch)
                Button(action: onVoiceSearch) {
                    Image(systemName: "mic.fill").font(.system(size: 18))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(OTTheme.primaryContainer).clipShape(Capsule())
                }.buttonStyle(.plain).accessibilityLabel("Voice Search")
                OTS2Button(title: "Go", action: onRunSearch)
            }
            HStack(spacing: 8) {
                ForEach(OTSCarSearchFilter.allCases) { filter in
                    OTS2Chip(label: filter.rawValue, selected: searchFilter == filter) {
                        onSearchFilterChange(filter)
                    }
                }
                Spacer()
            }
            if isSearching {
                ProgressView().tint(OTTheme.accent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        switch searchFilter {
                        case .songs:
                            ForEach(songResults) { item in
                                OTSCarSongRow(song: item,
                                              onPlay: { onPlayOnlineSong(item) },
                                              onVideo: { onPlayVideo(item.id, item.title) })
                            }
                        case .videos:
                            ForEach(videoResults) { item in
                                OTSCarSongRow(song: item,
                                              onPlay: { onPlayVideo(item.id, item.title) },
                                              onVideo: { onPlayVideo(item.id, item.title) })
                            }
                        case .playlists:
                            ForEach(playlistResults) { playlist in
                                OTSCarPlaylistRow(title: playlist.name,
                                                  subtitle: playlist.author ?? "YouTube Playlist",
                                                  thumbnail: playlist.thumbnailUrl) {
                                    onSelectOnlinePlaylist(playlist)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var songsTab: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                HStack {
                    Text("All Songs (\(allSongs.count))").font(.poppins(16, weight: .bold))
                    Spacer()
                    if !allSongs.isEmpty {
                        OTS2Button(title: "Shuffle All") {
                            onPlayLocalSong(allSongs.shuffled(), 0, "All Songs Shuffle")
                        }
                    }
                }
                ForEach(Array(allSongs.enumerated()), id: \.element.id) { idx, song in
                    OTSCarSongRow(song: song,
                                  onPlay: { onPlayLocalSong(allSongs, idx, "All Songs") },
                                  onVideo: { onPlayVideo(song.id, song.title) })
                }
            }
        }
    }

    @ViewBuilder
    private var playlistsTab: some View {
        if let selectedPlaylist {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    OTS2Button(title: "Back", filled: false, action: onBackFromPlaylist)
                    Text(selectedPlaylist.name).font(.poppins(16, weight: .bold))
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    if !selectedPlaylistSongs.isEmpty {
                        OTS2Button(title: "Play All") {
                            onPlayLocalSong(selectedPlaylistSongs, 0, selectedPlaylist.name)
                        }
                    }
                }
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(selectedPlaylistSongs.enumerated()), id: \.element.id) { idx, song in
                            OTSCarSongRow(song: song,
                                          onPlay: { onPlayLocalSong(selectedPlaylistSongs, idx, selectedPlaylist.name) },
                                          onVideo: { onPlayVideo(song.id, song.title) })
                        }
                    }
                }
            }
        } else if let selectedOnlinePlaylist {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    OTS2Button(title: "Back", filled: false, action: onBackFromPlaylist)
                    Text(selectedOnlinePlaylist.name).font(.poppins(16, weight: .bold))
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    if let first = selectedOnlinePlaylistSongs.first {
                        OTS2Button(title: "Play") { onPlayOnlineSong(first) }
                    }
                }
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(selectedOnlinePlaylistSongs) { item in
                            OTSCarSongRow(song: item,
                                          onPlay: { onPlayOnlineSong(item) },
                                          onVideo: { onPlayVideo(item.id, item.title) })
                        }
                    }
                }
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    OTSCarPlaylistRow(title: "Liked Songs",
                                      subtitle: "\(likedSongs.count) songs",
                                      thumbnail: likedSongs.first?.thumbnailUrl) {
                        onPlayLocalSong(likedSongs, 0, "Liked Songs")
                    }
                    ForEach(playlists) { playlist in
                        OTSCarPlaylistRow(title: playlist.name,
                                          subtitle: "\(playlist.songCount) songs",
                                          thumbnail: playlist.thumbnailUrl) {
                            onSelectLocalPlaylist(playlist)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var videoTab: some View {
        if isVideoLoading {
            ProgressView().tint(OTTheme.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    Text("Music Videos").font(.poppins(16, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(videoMatches) { item in
                        OTSCarSongRow(song: item,
                                      onPlay: { onPlayVideo(item.id, item.title) },
                                      onVideo: { onPlayVideo(item.id, item.title) })
                    }
                }
            }
        }
    }
}

/// CarAiPane — surfaceContainerHigh card 20dp, quick prompts, messages, ask row.
struct OTSCarAiPane: View {
    var messages: [OTSAiMessage]
    @Binding var prompt: String
    var isBusy: Bool
    var onSend: (String) -> Void
    var onVoiceAi: () -> Void
    var onPlaySuggestion: (String, String) -> Void

    private let quickPrompts = ["Play driving mix", "Play chill hits",
                                "Play upbeat workout", "Explain this song"]

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").foregroundStyle(OTTheme.accent)
                    Text("OpenTune AI").font(.poppins(16, weight: .bold))
                }
                Spacer()
                Button(action: onVoiceAi) {
                    HStack(spacing: 4) {
                        Image(systemName: "mic.fill").font(.system(size: 16))
                        Text("Speak").font(.poppins(14))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(OTTheme.primaryContainer).clipShape(Capsule())
                }.buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(quickPrompts, id: \.self) { quick in
                        OTS2Chip(label: quick) { onSend(quick) }
                    }
                }
            }
            ScrollView {
                LazyVStack(spacing: 8) {
                    if messages.isEmpty {
                        Text("Tap Speak or pick a quick prompt to play music or ask about the current track.")
                            .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(messages) { msg in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(msg.content).font(.poppins(14))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(Array(msg.tracks.prefix(4))) { track in
                                Button {
                                    onPlaySuggestion(track.title, track.artist)
                                } label: {
                                    Text("Play: \(track.title) - \(track.artist)")
                                        .font(.poppins(13)).lineLimit(1)
                                        .foregroundStyle(.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(OTTheme.primaryContainer)
                                        .clipShape(Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .background(msg.role == "user" ? OTTheme.primaryContainer
                                                       : OTTheme.surfaceContainer)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 6) {
                OTS2Field(placeholder: "Ask AI to play...", text: $prompt) {
                    onSend(prompt)
                }
                OTS2Button(title: isBusy ? "..." : "Ask",
                           enabled: !isBusy && !prompt.trimmingCharacters(in: .whitespaces).isEmpty) {
                    onSend(prompt)
                }
            }
        }
        .padding(12)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }
}

/// CarLocalSongRow / CarOnlineSongRow — identical layout: 48dp art 10dp,
/// titleSmall semibold + bodySmall artist, video icon button; surface 14dp.
struct OTSCarSongRow: View {
    var song: OTSCarSong
    var onPlay: () -> Void
    var onVideo: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            OTS2Artwork(url: song.thumbnailUrl, size: 48, cornerRadius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title).font(.poppins(14, weight: .semibold)).lineLimit(1)
                Text(song.artist).font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onVideo) {
                Image(systemName: "play.rectangle.on.rectangle")
                    .font(.system(size: 20)).foregroundStyle(.white)
                    .frame(width: 44, height: 44)
            }.buttonStyle(.plain).accessibilityLabel("Play Video")
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
    }
}

/// CarPlaylistRow — 52dp art 10dp, titleSmall bold + bodySmall subtitle.
struct OTSCarPlaylistRow: View {
    var title: String
    var subtitle: String
    var thumbnail: String?
    var onClick: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            OTS2Artwork(url: thumbnail, size: 52, cornerRadius: 10,
                        fallbackIcon: "list.bullet.rectangle")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppins(14, weight: .bold)).lineLimit(1)
                Text(subtitle).font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10).padding(.vertical, 10)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onTapGesture(perform: onClick)
    }
}

// ScreensA part 3 — Album / Home / HomeComponents / Artist(+Albums/Items/Songs)
// Fragment: no imports (host file imports SwiftUI+Foundation). iOS 17.
// Literal replica: bg #050507, accent #ED5564 (OTTheme), Poppins, edge-to-edge.
// Nav/player/DB/menus/downloads/share are injected closures/bindings.
// iOS limits captioned inline: MediaStore cover save -> Photos via host closure;
// ExoPlayer download service -> host; Canvas video bg -> host AVPlayer layer;
// Android BackHandler/long-press-back -> dismiss/backToMain closures;
// Palette color extraction -> host injects gradientColors; Toast/Snackbar -> toast text.

enum OTS3ItemKind: String, Hashable { case song, album, artist, playlist }

struct OTS3Item: Identifiable, Hashable {
    var id: String
    var kind: OTS3ItemKind = .song
    var title: String
    var subtitle: String = ""
    var artworkURL: String? = nil
    var explicit: Bool = false
    var durationSec: Int = 0
    var albumId: String? = nil
    var artistNames: [String] = []
    var year: Int? = nil
    var playlistId: String? = nil
    var inLibrary: Bool = false
    var downloaded: Bool = false
    var endpointId: String? = nil // WatchEndpoint video/playlist id override
}

struct OTS3ArtistRef: Identifiable, Hashable { var id: String; var name: String }

struct OTS3Section: Identifiable, Hashable {
    var id: String { title + "|" + (endpointBrowseId ?? "") }
    var title: String
    var label: String? = nil
    var thumbnailURL: String? = nil
    var thumbnailIsArtist: Bool = false
    var endpointBrowseId: String? = nil
    var moreBrowseId: String? = nil
    var moreParams: String? = nil
    var items: [OTS3Item] = []
}

enum OTS3DownloadState: Hashable { case stopped, downloading, completed }
enum OTS3AlbumState: Hashable { case loading, content, empty, error(notFound: Bool) }

func ots3Distinct(_ items: [OTS3Item]) -> [OTS3Item] {
    var seen = Set<String>(); return items.filter { seen.insert($0.id + $0.kind.rawValue).inserted }
}
func ots3Time(_ totalSec: Int) -> String { // makeTimeString
    let h = totalSec / 3600, m = (totalSec % 3600) / 60, s = totalSec % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}
func ots3SongsLabel(_ n: Int) -> String { n == 1 ? "1 song" : "\(n) songs" } // R.plurals.n_song
func ots3AlbumsLabel(_ n: Int) -> String { n == 1 ? "1 album" : "\(n) albums" }

struct OTS3ScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}
extension View {
    func ots3TrackScroll() -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: OTS3ScrollOffsetKey.self, value: -g.frame(in: .named("ots3scroll")).minY)
        })
    }
}

struct OTS3Artwork: View {
    var url: String?; var corner: CGFloat = OTTheme.thumbnailCornerRadius
    var circle: Bool = false; var placeholderIcon: String = "music.note"
    var body: some View {
        ZStack {
            OTTheme.surfaceContainerHigh
            if let url, let u = URL(string: url) {
                AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: {
                    Image(systemName: placeholderIcon).foregroundStyle(OTTheme.onSurfaceVariant)
                }
            } else {
                Image(systemName: placeholderIcon).foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .clipped()
        .clipShape(circle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: corner)))
    }
}

struct OTS3PressStyle: ButtonStyle { // M3 Expressive morph/squash on press
    var scale: CGFloat = 0.88
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.35, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

struct OTS3NavTitle: View { // NavigationTitle: optional label + thumbnail + chevron
    var title: String; var label: String? = nil
    var thumbnailURL: String? = nil; var thumbnailIsArtist: Bool = false
    var onTap: (() -> Void)? = nil
    var body: some View {
        Button { onTap?() } label: {
            HStack(spacing: 12) {
                if let thumbnailURL {
                    OTS3Artwork(url: thumbnailURL, circle: thumbnailIsArtist, placeholderIcon: "person.fill")
                        .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize)
                }
                VStack(alignment: .leading, spacing: 1) {
                    if let label { Text(label).font(.poppins(12, weight: .medium)).foregroundStyle(OTTheme.onSurfaceVariant) }
                    Text(title).font(.poppins(20, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                }
                Spacer()
                if onTap != nil { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(OTTheme.onSurfaceVariant) }
            }
            .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(onTap == nil)
    }
}

struct OTS3GridCard: View { // YouTubeGridItem / Song|Album|ArtistGridItem, 128 thumb
    var item: OTS3Item; var isActive: Bool = false; var isPlaying: Bool = false
    var width: CGFloat = 144; var fillWidth: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                OTS3Artwork(url: item.artworkURL, corner: OTTheme.gridThumbnailCornerRadius,
                            circle: item.kind == .artist,
                            placeholderIcon: item.kind == .artist ? "person.fill" : item.kind == .album ? "opticaldisc.fill" : "music.note")
                    .frame(height: OTTheme.gridThumbnailHeight)
                if isActive { // playing indicator badge
                    Image(systemName: isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                        .font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(OTTheme.accent, in: Circle()).padding(6)
                }
            }
            Text(item.title).font(.poppins(14, weight: .medium)).foregroundStyle(.white).lineLimit(2)
            if !item.subtitle.isEmpty {
                Text(item.subtitle).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(2)
            }
        }
        .frame(width: fillWidth ? nil : width, alignment: .leading)
        .frame(maxWidth: fillWidth ? .infinity : nil, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct OTS3ListRow: View { // SongListItem / YouTubeListItem, 64dp, 48 thumb
    var item: OTS3Item; var albumIndex: Int? = nil
    var isActive: Bool = false; var isPlaying: Bool = false
    var showInLibraryIcon: Bool = false; var isSelected: Bool = false
    var onMenu: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 12) {
            if let albumIndex {
                Text("\(albumIndex)").font(.poppins(14, weight: .medium))
                    .foregroundStyle(isActive ? OTTheme.accent : OTTheme.onSurfaceVariant)
                    .frame(width: 28)
            } else {
                ZStack {
                    OTS3Artwork(url: item.artworkURL, circle: item.kind == .artist,
                                placeholderIcon: item.kind == .artist ? "person.fill" : "music.note")
                        .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize)
                    if isActive {
                        Color.black.opacity(0.45).clipShape(RoundedRectangle(cornerRadius: OTTheme.thumbnailCornerRadius))
                        Image(systemName: isPlaying ? "speaker.wave.2.fill" : "play.fill")
                            .foregroundStyle(OTTheme.accent).font(.system(size: 16, weight: .bold))
                    }
                }
                .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(item.title).font(.poppins(15, weight: .medium))
                        .foregroundStyle(isActive ? OTTheme.accent : .white).lineLimit(1)
                    if item.explicit {
                        Text("E").font(.poppins(9, weight: .bold)).foregroundStyle(OTTheme.background)
                            .frame(width: 14, height: 14).background(OTTheme.onSurfaceVariant, in: RoundedRectangle(cornerRadius: 3))
                    }
                    if showInLibraryIcon && item.inLibrary {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(OTTheme.accent)
                    }
                    if item.downloaded {
                        Image(systemName: "arrow.down.circle.fill").font(.system(size: 12)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }
                if !item.subtitle.isEmpty {
                    Text(item.subtitle).font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if item.durationSec > 0 {
                Text(ots3Time(item.durationSec)).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
            if let onMenu {
                Button(action: onMenu) {
                    Image(systemName: "ellipsis").rotationEffect(.degrees(90))
                        .foregroundStyle(OTTheme.onSurfaceVariant).frame(width: 36, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(OTTheme.accent) }
        }
        .frame(minHeight: OTTheme.listItemHeight)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
    }
}

struct OTS3ShimmerBox: View {
    var height: CGFloat; var width: CGFloat? = nil; var corner: CGFloat = 12
    @State private var phase = false
    var body: some View {
        RoundedRectangle(cornerRadius: corner).fill(Color.white.opacity(phase ? 0.16 : 0.07))
            .frame(width: width, height: height)
            .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { phase = true } }
    }
}
struct OTS3ListPlaceholder: View {
    var body: some View {
        HStack(spacing: 12) {
            OTS3ShimmerBox(height: 48, width: 48, corner: 10)
            VStack(alignment: .leading, spacing: 7) {
                OTS3ShimmerBox(height: 15, width: 190); OTS3ShimmerBox(height: 13, width: 120)
            }
            Spacer()
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }
}
struct OTS3GridPlaceholder: View {
    var fillWidth: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            OTS3ShimmerBox(height: OTTheme.gridThumbnailHeight, corner: OTTheme.gridThumbnailCornerRadius)
            OTS3ShimmerBox(height: 15, width: 110); OTS3ShimmerBox(height: 13, width: 80)
        }.frame(width: fillWidth ? nil : 144).padding(.horizontal, 6)
    }
}

struct OTS3TopBar: View { // transparent TopAppBar overlay, edge-to-edge
    var title: String = ""; var showTitle: Bool = true
    var backIcon: String = "chevron.left"; var tint: Color = .white
    var background: Color = .clear
    var onBack: () -> Void = {}; var onBackLongPress: () -> Void = {}
    var actions: AnyView = AnyView(EmptyView())
    var body: some View {
        HStack(spacing: 2) {
            Button(action: onBack) {
                Image(systemName: backIcon).font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(tint).frame(width: 46, height: 46).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in onBackLongPress() })
            if showTitle && !title.isEmpty {
                Text(title).font(.poppins(19, weight: .semibold)).foregroundStyle(tint).lineLimit(1)
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
            }
            Spacer()
            actions
        }
        .padding(.horizontal, 6)
        .background(background)
        .animation(.easeInOut(duration: 0.18), value: showTitle)
    }
}
func ots3BarButton(_ icon: String, tint: Color = .white, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundStyle(tint)
            .frame(width: 44, height: 46).contentShape(Rectangle())
    }.buttonStyle(.plain)
}

// MARK: - AlbumScreen.kt

struct OTS3AlbumData: Hashable {
    var id: String; var title: String; var artworkURL: String? = nil
    var artists: [OTS3ArtistRef] = []; var year: Int? = nil
    var songs: [OTS3Item] = []; var isLiked: Bool = false; var playlistId: String? = nil
}
struct OTS3AudioFormat: Hashable { var codec: String; var bitrateKbps: Int; var sampleRateHz: Int? = nil }

struct OTAlbumVinylDisc: View { // VinylDisc: grooves + cover label, spins 8s/rev
    var artworkURL: String?; var spinning: Bool
    @State private var rotation: Double = 0
    var body: some View {
        ZStack {
            Circle().fill(Color.white.opacity(0.92))
            Canvas { ctx, size in
                let r = min(size.width, size.height) / 2
                var groove = r * 0.42
                while groove < r * 0.97 {
                    ctx.stroke(Path(ellipseIn: CGRect(x: size.width/2-groove, y: size.height/2-groove, width: groove*2, height: groove*2)),
                               with: .color(OTTheme.background.opacity(0.12)), lineWidth: 1)
                    groove += r * 0.036
                }
                ctx.stroke(Path(ellipseIn: CGRect(x: 1, y: 1, width: size.width-2, height: size.height-2)),
                           with: .color(OTTheme.background.opacity(0.18)), lineWidth: 2)
            }
            LinearGradient(colors: [.white.opacity(0.20), .clear, .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(Circle())
            OTS3Artwork(url: artworkURL, circle: true, placeholderIcon: "opticaldisc.fill")
                .frame(width: 214 * 0.38, height: 214 * 0.38)
            Circle().fill(OTTheme.background).frame(width: 7, height: 7)
        }
        .frame(width: 214, height: 214)
        .rotationEffect(.degrees(rotation))
        .onAppear { updateSpin() }.onChange(of: spinning) { _, _ in updateSpin() }
    }
    private func updateSpin() {
        if spinning {
            withAnimation(.linear(duration: 8).repeatForever(autoreverses: false)) { rotation += 360 }
        } else {
            withAnimation(.easeOut(duration: 0.4)) { rotation = rotation.truncatingRemainder(dividingBy: 360) }
        }
    }
}

struct OTAlbumExpressiveIconButton: View { // 52dp tonal, corner morphs on press
    var icon: String; var container: Color = OTTheme.surfaceContainerHigh
    var content: Color = OTTheme.onSurfaceVariant; var spinning: Bool = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Group {
                if spinning { ProgressView().tint(OTTheme.accent) }
                else { Image(systemName: icon).font(.system(size: 21, weight: .medium)) }
            }
            .foregroundStyle(content).frame(width: 52, height: 52)
            .background(container, in: RoundedRectangle(cornerRadius: 26))
        }.buttonStyle(OTS3PressStyle(scale: 0.9))
    }
}

struct OTAlbumInfoChip: View {
    var icon: String; var text: String; var container: Color; var content: Color
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
            Text(text).font(.poppins(13, weight: .medium)).lineLimit(1)
        }
        .foregroundStyle(content).padding(.horizontal, 12).padding(.vertical, 8)
        .background(container, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct OTAlbumStateCard: View { // StateMessageCard
    var title: String; var desc: String; var icon: String
    var container: Color = OTTheme.surfaceContainer; var content: Color = .white
    var actionTitle: String? = nil; var action: () -> Void = {}
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 30)).foregroundStyle(content)
                .frame(width: 64, height: 64).background(content.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
            Spacer().frame(height: 4)
            Text(title).font(.poppins(21, weight: .semibold)).foregroundStyle(content).multilineTextAlignment(.center)
            Text(desc).font(.poppins(14)).foregroundStyle(content.opacity(0.8)).multilineTextAlignment(.center)
            if let actionTitle {
                Button(actionTitle, action: action).font(.poppins(14, weight: .semibold))
                    .foregroundStyle(.white).padding(.horizontal, 22).padding(.vertical, 10)
                    .background(OTTheme.accent, in: Capsule()).padding(.top, 8)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 32)
        .frame(maxWidth: .infinity)
        .background(container, in: RoundedRectangle(cornerRadius: 28))
        .padding(.horizontal, 16).padding(.vertical, 16)
    }
}

struct OTAlbumAboutCard: View { // "Acerca del álbum", 4 lines -> expand
    var text: String
    @State private var expanded = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Acerca del álbum").font(.poppins(16, weight: .semibold)).foregroundStyle(OTTheme.accent)
            Text(text).font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                .lineLimit(expanded ? nil : 4)
            if text.count > 180 || expanded {
                Text(expanded ? "Ver menos" : "Ver más").font(.poppins(13, weight: .semibold)).foregroundStyle(OTTheme.accent)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainer, in: RoundedRectangle(cornerRadius: 24))
        .padding(.horizontal, 16).padding(.vertical, 8)
        .onTapGesture { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { expanded.toggle() } }
    }
}

struct OTAlbumAudioFormatBadges: View {
    var format: OTS3AudioFormat
    var body: some View {
        let codec = format.codec.lowercased()
        let label = codec.contains("opus") ? "OPUS" : codec.contains("mp4a") ? "AAC"
            : codec.contains("flac") ? "FLAC" : codec.contains("vorbis") ? "VORBIS"
            : String(format.codec.split(separator: ".").first ?? "").uppercased()
        var labels: [String] = []
        if !label.isEmpty { labels.append(label) }
        if format.bitrateKbps > 0 { labels.append("\(format.bitrateKbps) kbps") }
        if let hz = format.sampleRateHz, hz > 0 {
            let khz = Double(hz) / 1000
            labels.append(khz == khz.rounded() ? "\(Int(khz)) kHz" : String(format: "%.1f kHz", khz))
        }
        return HStack(spacing: 6) {
            ForEach(labels, id: \.self) { l in
                Text(l).font(.poppins(11, weight: .semibold)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(OTTheme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}

struct OTAlbumCoverQualitySheet: View { // QualitySelectionDialog 512/768/1024
    @Binding var isPresented: Bool
    var onQualitySelected: (Int) -> Void
    @State private var selected = 1024
    private let options: [(Int, String, String)] = [(512, "Baja", "~50 KB"), (768, "Media", "~100 KB"), (1024, "Alta", "~200 KB")]
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "arrow.down.to.line").font(.system(size: 22)).foregroundStyle(OTTheme.accent)
            Text("Guardar carátula").font(.poppins(22, weight: .semibold)).foregroundStyle(.white)
            Text("Elige una resolución. La imagen se guarda en Pictures/OpenTune.") // iOS: host saves to Photos
                .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 4)
            ForEach(options, id: \.0) { opt in
                let sel = selected == opt.0
                Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { selected = opt.0 } } label: {
                    HStack(spacing: 12) {
                        Text("\(opt.0)").font(.poppins(12, weight: .bold))
                            .foregroundStyle(sel ? .white : OTTheme.onSurfaceVariant)
                            .frame(width: 44, height: 44)
                            .background(sel ? OTTheme.accent : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(opt.1).font(.poppins(15, weight: .semibold)).foregroundStyle(.white)
                            Text("\(opt.0) × \(opt.0) · \(opt.2)").font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                        }
                        Spacer()
                        if sel { Image(systemName: "checkmark").foregroundStyle(OTTheme.accent).font(.system(size: 16, weight: .bold)) }
                    }
                    .padding(12)
                    .background(sel ? OTTheme.primaryContainer : OTTheme.surfaceContainerHigh,
                                in: RoundedRectangle(cornerRadius: sel ? 28 : 16))
                    .overlay(RoundedRectangle(cornerRadius: sel ? 28 : 16).stroke(sel ? OTTheme.accent : .clear, lineWidth: 2))
                }.buttonStyle(.plain)
            }
            HStack {
                Spacer()
                Button("Cancel") { isPresented = false }.font(.poppins(14, weight: .medium)).foregroundStyle(OTTheme.accent)
                Button("Download") { onQualitySelected(selected); isPresented = false }
                    .font(.poppins(14, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 20).padding(.vertical, 10).background(OTTheme.accent, in: Capsule())
            }.padding(.top, 6)
        }
        .padding(22).background(OTTheme.surfaceContainerHigh)
        .presentationDetents([.medium]).presentationDragIndicator(.visible)
    }
}

struct OTAlbumScreenView: View {
    var album: OTS3AlbumData? = nil
    var state: OTS3AlbumState = .loading
    var otherVersions: [OTS3Item] = []
    var about: String? = nil
    var hideExplicit: Bool = false
    var isPlaying: Bool = false
    var currentSongId: String? = nil
    var currentAlbumId: String? = nil
    var currentFormat: OTS3AudioFormat? = nil
    var downloadState: OTS3DownloadState = .stopped
    var bottomInset: CGFloat = 150 // player-aware insets
    @Binding var toast: String?
    var onBack: () -> Void = {}; var onBackToMain: () -> Void = {}
    var onArtist: (String) -> Void = { _ in }
    var onToggleLike: () -> Void = {}
    var onPlay: () -> Void = {}; var onShuffle: () -> Void = {}
    var onToggleDownload: () -> Void = {}
    var onAlbumMenu: () -> Void = {}
    var onSongTap: (OTS3Item, Int) -> Void = { _, _ in } // real album index
    var onTogglePlayPause: () -> Void = {}
    var onSongMenu: (OTS3Item) -> Void = { _ in }
    var onSelectionMenu: ([OTS3Item]) -> Void = { _ in }
    var onOtherVersion: (OTS3Item) -> Void = { _ in }
    var onOtherVersionMenu: (OTS3Item) -> Void = { _ in }
    var onDownloadCover: (Int) -> Void = { _ in } // host: Photos (no MediaStore on iOS)
    var onRetry: () -> Void = {}

    @State private var selection = false
    @State private var selectedIds: Set<String> = []
    @State private var searching = false
    @State private var query = ""
    @State private var showQuality = false
    @State private var downloadingCover = false
    @State private var revealed = false
    @State private var scrollOffset: CGFloat = 0
    @FocusState private var searchFocused: Bool

    private var wrapped: [OTS3Item] {
        (album?.songs ?? []).filter { !hideExplicit || !$0.explicit }
    }
    private var visible: [(index: Int, song: OTS3Item)] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return wrapped.enumerated().compactMap { i, s in
            (q.isEmpty || s.title.lowercased().contains(q) || s.artistNames.contains { $0.lowercased().contains(q) })
                ? (i, s) : nil
        }
    }
    private var showContent: Bool { album != nil && (!(album?.songs.isEmpty ?? true) || state == .content) }
    private var heroProgress: CGFloat { min(max(scrollOffset / 640, 0), 1) }

    var body: some View {
        ZStack(alignment: .top) {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 0) {
                    Color.clear.frame(height: 1).ots3TrackScroll()
                    if showContent, let album { content(album) } else { stateContent }
                    Color.clear.frame(height: bottomInset)
                }
            }
            .coordinateSpace(name: "ots3scroll")
            .onPreferenceChange(OTS3ScrollOffsetKey.self) { scrollOffset = $0 }
            topBar
            if let toast {
                Text(toast).font(.poppins(13, weight: .medium)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(OTTheme.surfaceContainerHigh, in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, bottomInset + 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $showQuality) {
            OTAlbumCoverQualitySheet(isPresented: $showQuality) { q in
                downloadingCover = true
                onDownloadCover(q)
                downloadingCover = false
            }
        }
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.62)) { revealed = true } }
    }

    @ViewBuilder private func content(_ album: OTS3AlbumData) -> some View {
        // Hero: sleeve 236 + vinyl peek 54, parallax/fade on scroll
        VStack(spacing: 0) {
            Spacer().frame(height: 72)
            ZStack(alignment: .leading) {
                OTAlbumVinylDisc(artworkURL: album.artworkURL,
                                 spinning: currentAlbumId == album.id && isPlaying)
                    .offset(x: (236 - 214) + 54 * (revealed ? 1 : 0)).opacity(revealed ? 1 : 0)
                ZStack {
                    OTS3Artwork(url: album.artworkURL, corner: 30, placeholderIcon: "opticaldisc.fill")
                    LinearGradient(colors: [.white.opacity(0.16), .clear, .clear, .black.opacity(0.12)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                .frame(width: 236, height: 236).clipShape(RoundedRectangle(cornerRadius: 30))
                .shadow(color: .black.opacity(0.52), radius: 20, y: 10)
                .scaleEffect(revealed ? 1 : 0.92).rotationEffect(.degrees(revealed ? 0 : -5))
            }
            .frame(width: 290, height: 236)
            .offset(y: -heroProgress * 48).scaleEffect(1 - heroProgress * 0.08)
            .opacity(1 - heroProgress * 0.85)
            Spacer().frame(height: 24)
            Text(album.title).font(.poppins(28, weight: .heavy)).foregroundStyle(.white)
                .multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, 24)
            Spacer().frame(height: 8)
            // Clickable artist names (LinkAnnotation)
            HStack(spacing: 0) {
                ForEach(Array(album.artists.enumerated()), id: \.element.id) { i, a in
                    Button(a.name) { onArtist(a.id) }
                        .font(.poppins(16, weight: .medium)).foregroundStyle(OTTheme.accent)
                    if i != album.artists.count - 1 { Text(", ").foregroundStyle(OTTheme.accent) }
                }
            }.padding(.horizontal, 32)
            Spacer().frame(height: 16)
            HStack(spacing: 8) {
                if let y = album.year {
                    OTAlbumInfoChip(icon: "calendar", text: "\(y)", container: OTTheme.primaryContainer, content: .white)
                }
                OTAlbumInfoChip(icon: "music.note", text: ots3SongsLabel(wrapped.count),
                                container: OTTheme.surfaceContainerHigh, content: OTTheme.onSurfaceVariant)
                let total = album.songs.reduce(0) { $0 + $1.durationSec }
                if total > 0 {
                    OTAlbumInfoChip(icon: "timer", text: ots3Time(total),
                                    container: OTTheme.surfaceContainerHigh, content: OTTheme.onSurfaceVariant)
                }
            }.padding(.horizontal, 16)
            if currentAlbumId == album.id, let f = currentFormat {
                Spacer().frame(height: 10); OTAlbumAudioFormatBadges(format: f)
            }
            Spacer().frame(height: 18)
            // Actions: like | Play pill | shuffle | download | more
            HStack(spacing: 10) {
                OTAlbumExpressiveIconButton(icon: album.isLiked ? "heart.fill" : "heart",
                    container: album.isLiked ? OTTheme.accent.opacity(0.28) : OTTheme.surfaceContainerHigh,
                    content: album.isLiked ? OTTheme.accent : OTTheme.onSurfaceVariant) { onToggleLike() }
                Button(action: onPlay) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill").font(.system(size: 18))
                        Text("Play").font(.poppins(14, weight: .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52)
                    .background(OTTheme.accent, in: RoundedRectangle(cornerRadius: 26))
                }.buttonStyle(OTS3PressStyle(scale: 0.96))
                OTAlbumExpressiveIconButton(icon: "shuffle", container: OTTheme.surfaceContainerHigh,
                                            content: .white) { onShuffle() }
                OTAlbumExpressiveIconButton(
                    icon: downloadState == .completed ? "arrow.down.circle.fill" : "arrow.down.to.line",
                    container: downloadState == .completed ? OTTheme.primaryContainer : OTTheme.surfaceContainerHigh,
                    content: downloadState == .completed ? OTTheme.accent : OTTheme.onSurfaceVariant,
                    spinning: downloadState == .downloading) { onToggleDownload() }
                OTAlbumExpressiveIconButton(icon: "ellipsis") { onAlbumMenu() }
            }.padding(.horizontal, 16)
            Spacer().frame(height: 12)
        }
        if let about, !about.isEmpty, !searching { OTAlbumAboutCard(text: about) }
        OTS3NavTitle(title: "Songs")
        if searching {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(OTTheme.onSurfaceVariant)
                TextField("Buscar en este álbum", text: $query)
                    .font(.poppins(15)).foregroundStyle(.white).focused($searchFocused)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(OTTheme.onSurfaceVariant) }
                }
            }
            .padding(.horizontal, 16).frame(height: 52)
            .background(OTTheme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 16).padding(.vertical, 8)
            .onAppear { searchFocused = true }
        }
        if wrapped.isEmpty {
            OTAlbumStateCard(title: "Empty album", desc: "This album has no songs", icon: "opticaldisc.fill")
        } else if visible.isEmpty {
            OTAlbumStateCard(title: "Sin resultados", desc: "Nada coincide con “\(query.trimmingCharacters(in: .whitespaces))”", icon: "magnifyingglass")
        } else {
            // Segmented list: outer 24 / inner 6 corners, 2dp gaps
            ForEach(Array(visible.enumerated()), id: \.element.song.id) { pos, entry in
                let last = visible.count - 1
                let shape = UnevenRoundedRectangle(
                    topLeadingRadius: pos == 0 ? 24 : 6, bottomLeadingRadius: pos == last ? 24 : 6,
                    bottomTrailingRadius: pos == last ? 24 : 6, topTrailingRadius: pos == 0 ? 24 : 6)
                OTS3ListRow(item: entry.song, albumIndex: entry.index + 1,
                            isActive: entry.song.id == currentSongId, isPlaying: isPlaying,
                            showInLibraryIcon: true,
                            isSelected: selection && selectedIds.contains(entry.song.id),
                            onMenu: { onSongMenu(entry.song) })
                    .background(selection && selectedIds.contains(entry.song.id)
                                ? OTTheme.primaryContainer : OTTheme.surfaceContainer, in: shape)
                    .padding(.horizontal, 16).padding(.bottom, pos == last ? 0 : 2)
                    .onTapGesture {
                        if selection {
                            if selectedIds.contains(entry.song.id) { selectedIds.remove(entry.song.id) }
                            else { selectedIds.insert(entry.song.id) }
                        } else if entry.song.id == currentSongId { onTogglePlayPause() }
                        else { onSongTap(entry.song, album.songs.firstIndex { $0.id == entry.song.id } ?? 0) }
                    }
                    .onLongPressGesture {
                        selection = true; selectedIds = [entry.song.id]
                    }
                    .contextMenu { Button("Song menu", systemImage: "ellipsis") { onSongMenu(entry.song) } }
            }
            if !searching {
                let total = album.songs.reduce(0) { $0 + $1.durationSec }
                Text(([ots3SongsLabel(wrapped.count)] + (total > 0 ? [ots3Time(total)] : [])).joined(separator: " • "))
                    .font(.poppins(12, weight: .medium)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 28).padding(.top, 16).padding(.bottom, 8)
            }
        }
        if !otherVersions.isEmpty {
            OTS3NavTitle(title: "Other versions")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 4) {
                    ForEach(ots3Distinct(otherVersions)) { item in
                        OTS3GridCard(item: item, isActive: currentAlbumId == item.id, isPlaying: isPlaying)
                            .onTapGesture { onOtherVersion(item) }
                            .onLongPressGesture { onOtherVersionMenu(item) }
                            .contextMenu { Button("Album menu", systemImage: "ellipsis") { onOtherVersionMenu(item) } }
                    }
                }.padding(.horizontal, 16)
            }
        }
    }

    @ViewBuilder private var stateContent: some View {
        switch state {
        case .loading, .content: // shimmer hero + 6 rows
            VStack(spacing: 0) {
                Spacer().frame(height: 72)
                OTS3ShimmerBox(height: 240, width: 240, corner: 28).padding(.top, 8).padding(.bottom, 20)
                OTS3ShimmerBox(height: 28, width: 220); Spacer().frame(height: 8)
                OTS3ShimmerBox(height: 20, width: 150); Spacer().frame(height: 16)
                HStack(spacing: 18) { ForEach(0..<3, id: \.self) { _ in OTS3ShimmerBox(height: 32, width: 70, corner: 14) } }
                Spacer().frame(height: 24)
                HStack(spacing: 12) {
                    OTS3ShimmerBox(height: 52, width: 52, corner: 26)
                    OTS3ShimmerBox(height: 52, corner: 26)
                    OTS3ShimmerBox(height: 52, width: 52, corner: 26)
                }.padding(.horizontal, 24)
                Spacer().frame(height: 24)
            }
            ForEach(0..<6, id: \.self) { _ in OTS3ListPlaceholder() }
        case .empty:
            Spacer().frame(height: 72)
            OTAlbumStateCard(title: "Empty album", desc: "This album has no songs", icon: "opticaldisc.fill")
        case .error(let notFound):
            Spacer().frame(height: 72)
            OTAlbumStateCard(title: notFound ? "Album not found" : "Unknown error",
                             desc: notFound ? "This album could not be found" : "Unknown error",
                             icon: "xmark",
                             container: notFound ? OTTheme.surfaceContainer : OTTheme.accent.opacity(0.25),
                             content: notFound ? .white : OTTheme.accent,
                             actionTitle: "Retry") { onRetry() }
        }
    }

    private var topBar: some View {
        OTS3TopBar(title: selection ? ots3SongsLabel(selectedIds.count) : (album?.title ?? ""),
                   showTitle: selection || scrollOffset > 420,
                   backIcon: selection ? "xmark" : "chevron.left",
                   onBack: { if selection { selection = false; selectedIds = [] } else { onBack() } },
                   onBackLongPress: { if !selection { onBackToMain() } },
                   actions: AnyView(HStack(spacing: 0) {
                       if !wrapped.isEmpty {
                           ots3BarButton(searching ? "xmark" : "magnifyingglass") {
                               searching.toggle(); if !searching { query = "" }
                           }
                       }
                       if downloadingCover { ProgressView().tint(OTTheme.accent).frame(width: 44, height: 46) }
                       else { ots3BarButton("arrow.down.to.line") { showQuality = true } }
                       if selection {
                           ots3BarButton(selectedIds.count == wrapped.count ? "minus.square" : "checkmark.square") {
                               selectedIds = selectedIds.count == wrapped.count ? [] : Set(wrapped.map(\.id))
                           }
                           ots3BarButton("ellipsis") {
                               onSelectionMenu(wrapped.filter { selectedIds.contains($0.id) })
                               selection = false
                           }
                       }
                   }))
    }
}

// MARK: - HomeScreen.kt

struct OTS3HomeChip: Identifiable, Hashable { var id: String; var title: String }
struct OTS3HeroPlaylist: Identifiable, Hashable {
    var id: String; var title: String; var route: String; var thumbnails: [String] = []
}
struct OTS3Similar: Identifiable, Hashable {
    var id: String { titleItem.id + titleItem.title }
    var titleItem: OTS3Item; var items: [OTS3Item] = []
}

struct OTHomeScreenView: View {
    var chips: [OTS3HomeChip] = []
    @Binding var selectedChip: OTS3HomeChip?
    var heroPlaylists: [OTS3HeroPlaylist] = []
    var quickPicks: [OTS3Item] = []
    var speedDial: [OTS3Item] = []
    var keepListening: [OTS3Item] = []
    var accountName: String? = nil; var accountImageURL: String? = nil
    var accountPlaylists: [OTS3Item] = []
    var forgottenFavorites: [OTS3Item] = []
    var similar: [OTS3Similar] = []
    var sections: [OTS3Section] = []
    var hasContinuation: Bool = false
    var isLoading: Bool = false
    var disableBlur: Bool = false
    var showCategoryChips: Bool = true
    var isPlaying: Bool = false
    var currentSongId: String? = nil; var currentAlbumId: String? = nil
    var bottomInset: CGFloat = 150
    @Binding var scrollToTop: Bool
    var onChipToggle: (OTS3HomeChip) -> Void = { _ in }
    var onRefresh: () async -> Void = {}
    var onLoadMore: () -> Void = {}
    var onHeroPlaylist: (OTS3HeroPlaylist) -> Void = { _ in }
    var onSongRadio: (OTS3Item) -> Void = { _ in }       // YouTubeQueue.radio
    var onSongQueue: (OTS3Item) -> Void = { _ in }       // YouTubeQueue(endpoint)
    var onTogglePlayPause: () -> Void = {}
    var onSpeedDialQueue: ([OTS3Item], Int) -> Void = { _, _ in } // ListQueue "Speed dial"
    var onItem: (OTS3Item) -> Void = { _ in }            // album/artist/playlist nav
    var onSongMenu: (OTS3Item) -> Void = { _ in }
    var onItemMenu: (OTS3Item) -> Void = { _ in }
    var onAccount: () -> Void = {}
    var onSimilarTitle: (OTS3Item) -> Void = { _ in }
    var onSectionTitle: (OTS3Section) -> Void = { _ in } // browse/<id> or mood_and_genres
    var onOpenLibrary: () -> Void = {}
    var onRetry: () -> Void = {}

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                OTTheme.background.ignoresSafeArea()
                if !disableBlur { meshGradient(height: geo.size.height * 0.7) }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            Color.clear.frame(height: 1).id("ots3homeTop")
                            if showCategoryChips && !chips.isEmpty {
                                OTHomeChipsRow(chips: chips, selected: selectedChip, onToggle: onChipToggle)
                            }
                            if !heroPlaylists.isEmpty {
                                OTHomeHeroPlaylistsCarousel(playlists: heroPlaylists, onTap: onHeroPlaylist)
                            }
                            if !quickPicks.isEmpty { // (NavigationTitle "Quick picks" commented out in Android)
                                OTHomeQuickPicksSection(songs: quickPicks, isPlaying: isPlaying,
                                    currentSongId: currentSongId, onSong: { s in
                                        if s.id == currentSongId { onTogglePlayPause() } else { onSongRadio(s) }
                                    }, onMenu: onSongMenu)
                            }
                            if !speedDial.isEmpty {
                                OTS3NavTitle(title: "Speed dial")
                                OTHomeSpeedDialSection(songs: speedDial, isPlaying: isPlaying,
                                    currentSongId: currentSongId,
                                    onPlayQueue: { onSpeedDialQueue(ots3Distinct(Array(speedDial.prefix(24))), $0) },
                                    onTogglePlayPause: onTogglePlayPause, onMenu: onSongMenu)
                            }
                            if !keepListening.isEmpty {
                                OTS3NavTitle(title: "Keep listening")
                                OTHomeKeepListeningSection(items: keepListening, isPlaying: isPlaying,
                                    currentSongId: currentSongId, currentAlbumId: currentAlbumId,
                                    onSong: { s in if s.id == currentSongId { onTogglePlayPause() } else { onSongRadio(s) } },
                                    onItem: onItem, onSongMenu: onSongMenu, onItemMenu: onItemMenu)
                            }
                            if !accountPlaylists.isEmpty { // AccountPlaylistsContainer
                                OTHomeAccountPlaylistsTitle(accountName: accountName ?? "",
                                                            accountImageURL: accountImageURL, onTap: onAccount)
                                OTHomeItemRow(items: accountPlaylists, isPlaying: isPlaying,
                                    currentSongId: currentSongId, currentAlbumId: currentAlbumId,
                                    onSong: onSongQueue, onItem: onItem, onMenu: onItemMenu)
                            }
                            if !forgottenFavorites.isEmpty {
                                OTS3NavTitle(title: "Forgotten favorites")
                                OTHomeForgottenFavoritesSection(songs: forgottenFavorites,
                                    itemWidth: geo.size.width * (geo.size.width * 0.475 >= 320 ? 0.475 : 0.9),
                                    isPlaying: isPlaying, currentSongId: currentSongId,
                                    onSong: { s in if s.id == currentSongId { onTogglePlayPause() } else { onSongRadio(s) } },
                                    onMenu: onSongMenu)
                            }
                            ForEach(similar) { rec in // SimilarRecommendationsContainer
                                OTHomeSimilarTitle(rec: rec) { onSimilarTitle(rec.titleItem) }
                                OTHomeItemRow(items: rec.items, isPlaying: isPlaying,
                                    currentSongId: currentSongId, currentAlbumId: currentAlbumId,
                                    onSong: onSongQueue, onItem: onItem, onMenu: onItemMenu)
                            }
                            ForEach(sections) { section in
                                OTS3NavTitle(title: section.title, label: section.label,
                                             thumbnailURL: section.thumbnailURL,
                                             thumbnailIsArtist: section.thumbnailIsArtist,
                                             onTap: section.endpointBrowseId == nil ? nil : { onSectionTitle(section) })
                                OTHomeItemRow(items: section.items, isPlaying: isPlaying,
                                    currentSongId: currentSongId, currentAlbumId: currentAlbumId,
                                    onSong: onSongQueue, onItem: onItem, onMenu: onItemMenu)
                            }
                            if isLoading || (hasContinuation && !sections.isEmpty) {
                                OTHomeLoadingShimmer().onAppear { onLoadMore() }
                            } else if sections.isEmpty && quickPicks.isEmpty && forgottenFavorites.isEmpty
                                        && keepListening.isEmpty && speedDial.isEmpty {
                                offlineCard
                            }
                            Color.clear.frame(height: bottomInset)
                                .onAppear { if hasContinuation { onLoadMore() } } // last-3 pagination
                        }
                    }
                    .refreshable { await onRefresh() } // pullToRefresh + Indicator
                    .onChange(of: scrollToTop) { _, v in
                        if v { withAnimation { proxy.scrollTo("ots3homeTop", anchor: .top) }; scrollToTop = false }
                    }
                }
            }
        }
        .onChange(of: showCategoryChips) { _, show in
            if !show, let c = selectedChip { onChipToggle(c) }
        }
    }

    private func meshGradient(height: CGFloat) -> some View { // 5 radial blobs + fade
        ZStack {
            RadialGradient(colors: [OTTheme.accent.opacity(0.38), OTTheme.accent.opacity(0.24), OTTheme.accent.opacity(0.14), OTTheme.accent.opacity(0.06), .clear],
                           center: UnitPoint(x: 0.15, y: 0.1), startRadius: 0, endRadius: 220)
            RadialGradient(colors: [Color.purple.opacity(0.34), Color.purple.opacity(0.2), Color.purple.opacity(0.11), .clear],
                           center: UnitPoint(x: 0.85, y: 0.2), startRadius: 0, endRadius: 260)
            RadialGradient(colors: [Color.orange.opacity(0.30), Color.orange.opacity(0.17), Color.orange.opacity(0.09), .clear],
                           center: UnitPoint(x: 0.3, y: 0.45), startRadius: 0, endRadius: 240)
            RadialGradient(colors: [OTTheme.primaryContainer.opacity(0.9), OTTheme.primaryContainer.opacity(0.5), .clear],
                           center: UnitPoint(x: 0.7, y: 0.5), startRadius: 0, endRadius: 280)
            RadialGradient(colors: [OTTheme.surfaceContainerHigh.opacity(0.8), .clear],
                           center: UnitPoint(x: 0.5, y: 0.75), startRadius: 0, endRadius: 320)
            LinearGradient(colors: [.clear, .clear, OTTheme.background.opacity(0.22), OTTheme.background.opacity(0.55), OTTheme.background],
                           startPoint: UnitPoint(x: 0.5, y: 0.4), endPoint: .bottom)
        }
        .frame(height: height).frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea().allowsHitTesting(false)
    }

    private var offlineCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You're offline").font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
            Text("Home feed needs internet, but your downloaded songs, local playlists, and offline voice commands still work.")
                .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
            HStack(spacing: 8) {
                Button("Open Library", action: onOpenLibrary)
                    .font(.poppins(14, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 18).padding(.vertical, 10).background(OTTheme.accent, in: Capsule())
                Button("Retry", action: onRetry)
                    .font(.poppins(14, weight: .semibold)).foregroundStyle(OTTheme.accent)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .overlay(Capsule().stroke(OTTheme.outline))
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16).padding(.vertical, 24)
    }
}

// MARK: - HomeScreenComponents.kt

struct OTHomeChipsRow: View { // ChipsRow (category chips)
    var chips: [OTS3HomeChip]; var selected: OTS3HomeChip?
    var onToggle: (OTS3HomeChip) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(chips) { chip in
                    let sel = chip == selected
                    Button { onToggle(chip) } label: {
                        Text(chip.title).font(.poppins(13, weight: .medium))
                            .foregroundStyle(sel ? .white : OTTheme.onSurfaceVariant)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(sel ? OTTheme.accent : OTTheme.surfaceContainerHigh, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 16).padding(.vertical, 10)
        }
    }
}

struct OTHomeHeroPlaylistsCarousel: View { // 216dp cards, 2x2 / 2 / 1 / icon thumbs
    var playlists: [OTS3HeroPlaylist]; var onTap: (OTS3HeroPlaylist) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(playlists) { item in
                    ZStack(alignment: .bottomLeading) {
                        thumbs(item.thumbnails)
                        LinearGradient(stops: [.init(color: .clear, location: 0.45),
                                               .init(color: .black.opacity(0.78), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                        Text(item.title).font(.poppins(16, weight: .bold)).foregroundStyle(.white)
                            .lineLimit(1).padding(.horizontal, 14).padding(.vertical, 12)
                    }
                    .frame(width: 216, height: 216)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .onTapGesture { onTap(item) }
                }
            }.padding(.horizontal, 16)
        }.padding(.top, 6).padding(.bottom, 14)
    }
    @ViewBuilder private func thumbs(_ t: [String]) -> some View {
        if t.count >= 4 {
            VStack(spacing: 0) {
                HStack(spacing: 0) { cell(t[0]); cell(t[1]) }
                HStack(spacing: 0) { cell(t[2]); cell(t[3]) }
            }
        } else if t.count >= 2 {
            HStack(spacing: 0) { cell(t[0]); cell(t[1]) }
        } else if t.count == 1 {
            cell(t[0])
        } else {
            ZStack { OTTheme.surfaceContainerHigh
                Image(systemName: "music.note").font(.system(size: 48)).foregroundStyle(OTTheme.onSurfaceVariant) }
        }
    }
    private func cell(_ url: String) -> some View {
        OTS3Artwork(url: url, corner: 0).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct OTHomeQuickPicksSection: View { // HorizontalCenteredHeroCarousel 250x290
    var songs: [OTS3Item]; var isPlaying: Bool; var currentSongId: String?
    var onSong: (OTS3Item) -> Void; var onMenu: (OTS3Item) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(ots3Distinct(songs)) { song in
                    ZStack(alignment: .bottomLeading) {
                        OTS3Artwork(url: song.artworkURL, corner: 28)
                        LinearGradient(colors: [.clear, .clear, .black.opacity(0.7)],
                                       startPoint: .top, endPoint: .bottom)
                        if song.id == currentSongId && isPlaying {
                            Image(systemName: "speaker.wave.2.fill").font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white).frame(width: 32, height: 32)
                                .background(OTTheme.accent, in: Circle())
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(12)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.title).font(.poppins(16, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                            Text(song.artistNames.isEmpty ? song.subtitle : song.artistNames.joined(separator: ", "))
                                .font(.poppins(14)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                        }.padding(16)
                    }
                    .frame(width: 250, height: 290)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                    .overlay(RoundedRectangle(cornerRadius: 28).stroke(OTTheme.outline.opacity(0.6)))
                    .scrollTransition { content, phase in // hero carousel shrink off-center
                        content.scaleEffect(phase.isIdentity ? 1 : 0.92).opacity(phase.isIdentity ? 1 : 0.75)
                    }
                    .onTapGesture { onSong(song) }
                    .onLongPressGesture { onMenu(song) }
                    .contextMenu { Button("Song menu", systemImage: "ellipsis") { onMenu(song) } }
                }
            }.padding(.horizontal, 16).scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
    }
}

struct OTHomeSpeedDialSection: View { // <=24, 130 tiles, <=3 rows, random tile, dots
    var songs: [OTS3Item]; var isPlaying: Bool; var currentSongId: String?
    var onPlayQueue: (Int) -> Void; var onTogglePlayPause: () -> Void; var onMenu: (OTS3Item) -> Void
    @State private var firstVisible = 0
    private var distinct: [OTS3Item] { Array(ots3Distinct(songs).prefix(24)) }
    var body: some View {
        let rows = min(3, distinct.count + 1)
        let columns = Array(repeating: GridItem(.fixed(130), spacing: 10), count: max(rows, 1))
        // LazyHorizontalGrid == transposed: columns of `rows` tiles
        let pages = max(1, Int(ceil(Double(distinct.count) / 8)))
        let dots = min(3, pages)
        let currentPage = min(firstVisible / 8, pages - 1)
        let selectedDot = pages <= 3 ? currentPage
            : min(Int(Double(currentPage) / Double(max(pages - 1, 1)) * Double(dots - 1)), dots - 1)
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: columns, spacing: 10) {
                    ForEach(Array(distinct.enumerated()), id: \.element.id) { idx, song in
                        ZStack(alignment: .bottomLeading) {
                            OTS3Artwork(url: song.artworkURL, corner: 16)
                            LinearGradient(colors: [.clear, .clear, .black.opacity(0.7)],
                                           startPoint: .top, endPoint: .bottom)
                            Text(song.title).font(.poppins(16, weight: .medium)).foregroundStyle(.white)
                                .lineLimit(1).padding(.horizontal, 12).padding(.vertical, 10)
                            if song.id == currentSongId && isPlaying {
                                Image(systemName: "speaker.wave.2.fill").font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white).padding(6).background(OTTheme.accent, in: Circle())
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(10)
                            }
                        }
                        .frame(width: 130, height: 130).clipShape(RoundedRectangle(cornerRadius: 16))
                        .onTapGesture { if song.id == currentSongId { onTogglePlayPause() } else { onPlayQueue(idx) } }
                        .onLongPressGesture { onMenu(song) }
                        .contextMenu { Button("Song menu", systemImage: "ellipsis") { onMenu(song) } }
                        .onAppear { firstVisible = idx }
                    }
                    // speed_dial_random casino tile
                    ZStack {
                        OTTheme.surfaceContainerHigh
                        Image(systemName: "dice.fill").font(.system(size: 34)).foregroundStyle(.white)
                    }
                    .frame(width: 130, height: 130).clipShape(RoundedRectangle(cornerRadius: 16))
                    .onTapGesture { if !distinct.isEmpty { onPlayQueue(Int.random(in: 0..<distinct.count)) } }
                    .accessibilityLabel("Random")
                }.padding(.horizontal, 16)
            }
            .frame(height: CGFloat(rows) * 130 + CGFloat(max(rows - 1, 0)) * 10)
            if dots > 1 {
                HStack(spacing: 8) {
                    ForEach(0..<dots, id: \.self) { i in
                        Circle().fill(i == selectedDot ? OTTheme.accent : OTTheme.onSurfaceVariant.opacity(0.35))
                            .frame(width: i == selectedDot ? 8 : 6, height: i == selectedDot ? 8 : 6)
                    }
                }.padding(.top, 12)
            }
        }
    }
}

struct OTHomeKeepListeningSection: View { // LocalGridItem rows: >6 ? 2 : 1 (playlists hidden)
    var items: [OTS3Item]; var isPlaying: Bool
    var currentSongId: String?; var currentAlbumId: String?
    var onSong: (OTS3Item) -> Void; var onItem: (OTS3Item) -> Void
    var onSongMenu: (OTS3Item) -> Void; var onItemMenu: (OTS3Item) -> Void
    var body: some View {
        let shown = items.filter { $0.kind != .playlist }
        let rows = items.count > 6 ? 2 : 1
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: Array(repeating: GridItem(.fixed(196), spacing: 4), count: rows), spacing: 4) {
                ForEach(shown) { item in
                    OTS3GridCard(item: item,
                                 isActive: item.kind == .song ? item.id == currentSongId : item.id == currentAlbumId,
                                 isPlaying: isPlaying)
                        .onTapGesture { if item.kind == .song { onSong(item) } else { onItem(item) } }
                        .onLongPressGesture { if item.kind == .song { onSongMenu(item) } else { onItemMenu(item) } }
                        .contextMenu { Button("Menu", systemImage: "ellipsis") {
                            if item.kind == .song { onSongMenu(item) } else { onItemMenu(item) } } }
                }
            }.padding(.horizontal, 12)
        }.frame(height: CGFloat(rows) * 200)
    }
}

struct OTHomeForgottenFavoritesSection: View { // <=4 rows of SongListItem, snap paging
    var songs: [OTS3Item]; var itemWidth: CGFloat; var isPlaying: Bool; var currentSongId: String?
    var onSong: (OTS3Item) -> Void; var onMenu: (OTS3Item) -> Void
    var body: some View {
        let rows = min(4, songs.count)
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: Array(repeating: GridItem(.fixed(OTTheme.listItemHeight), spacing: 0), count: max(rows, 1)), spacing: 0) {
                ForEach(ots3Distinct(songs)) { song in
                    OTS3ListRow(item: song, isActive: song.id == currentSongId, isPlaying: isPlaying,
                                showInLibraryIcon: true, onMenu: { onMenu(song) })
                        .frame(width: itemWidth)
                        .onTapGesture { onSong(song) }
                        .onLongPressGesture { onMenu(song) }
                        .contextMenu { Button("Song menu", systemImage: "ellipsis") { onMenu(song) } }
                }
            }.padding(.horizontal, 4).scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .frame(height: CGFloat(max(rows, 1)) * OTTheme.listItemHeight)
    }
}

struct OTHomeItemRow: View { // AccountPlaylists / Similar / HomePageSection LazyRow
    var items: [OTS3Item]; var isPlaying: Bool
    var currentSongId: String?; var currentAlbumId: String?
    var onSong: (OTS3Item) -> Void; var onItem: (OTS3Item) -> Void; var onMenu: (OTS3Item) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 4) {
                ForEach(ots3Distinct(items)) { item in
                    OTS3GridCard(item: item, isActive: item.id == currentSongId || item.id == currentAlbumId,
                                 isPlaying: isPlaying)
                        .onTapGesture { if item.kind == .song { onSong(item) } else { onItem(item) } }
                        .onLongPressGesture { onMenu(item) }
                        .contextMenu { Button("Menu", systemImage: "ellipsis") { onMenu(item) } }
                }
            }.padding(.horizontal, 12)
        }
    }
}

struct OTHomeAccountPlaylistsTitle: View {
    var accountName: String; var accountImageURL: String?; var onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                OTS3Artwork(url: accountImageURL, circle: true, placeholderIcon: "person.fill")
                    .frame(width: OTTheme.listThumbnailSize, height: OTTheme.listThumbnailSize)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Your YouTube playlists").font(.poppins(12, weight: .medium)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Text(accountName).font(.poppins(20, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(OTTheme.onSurfaceVariant)
            }.padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 10).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct OTHomeSimilarTitle: View {
    var rec: OTHomeSimilarAlias; var onTap: () -> Void
    var body: some View {
        OTS3NavTitle(title: rec.titleItem.title, label: "Similar to",
                     thumbnailURL: rec.titleItem.artworkURL,
                     thumbnailIsArtist: rec.titleItem.kind == .artist, onTap: onTap)
    }
}
typealias OTHomeSimilarAlias = OTS3Similar

struct OTHomeLoadingShimmer: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            OTS3ShimmerBox(height: 36, width: 250).padding(12)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 4) { ForEach(0..<4, id: \.self) { _ in OTS3GridPlaceholder() } }
                    .padding(.horizontal, 12)
            }
        }
    }
}

// MARK: - artist/ArtistScreen.kt

enum OTS3VideoBgState: Hashable { case loading, empty, success(String), error(String) }
enum OTS3ReleaseKind: Hashable { case album, single, ep }
struct OTS3LatestRelease: Hashable {
    var id: String; var title: String; var year: Int?; var kind: OTS3ReleaseKind?
    var thumbnail: String?; var isLocal: Bool; var playlistId: String?
}

enum OTS3ArtistLogic { // buildLatestRelease + helpers, ported 1:1
    static let nonReleaseKeywords = ["featured", "appears", "aparece", "destacado", "colaborac", "collab",
                                     "playlist", "mix", "radio", "similar", "video", "live", "en vivo", "fans"]
    static func kind(fromSectionTitle t: String) -> OTS3ReleaseKind? {
        let s = t.lowercased()
        if s.contains("single") || s.contains("sencillo") { return .single }
        if s.range(of: #"\beps?\b"#, options: .regularExpression) != nil { return .ep }
        if s.contains("album") || s.contains("álbum") { return .album }
        return nil
    }
    static func isNonRelease(_ t: String) -> Bool {
        let s = t.lowercased(); return nonReleaseKeywords.contains { s.contains($0) }
    }
    static func latestRelease(sections: [OTS3Section], libraryAlbums: [OTS3Item], showLocal: Bool) -> OTS3LatestRelease? {
        if showLocal {
            guard let a = libraryAlbums.max(by: { ($0.year ?? Int.min) < ($1.year ?? Int.min) }) else { return nil }
            return OTS3LatestRelease(id: a.id, title: a.title, year: a.year, kind: nil,
                                     thumbnail: a.artworkURL, isLocal: true, playlistId: a.playlistId)
        }
        var candidates: [(item: OTS3Item, kind: OTS3ReleaseKind?, s: Int, i: Int)] = []
        for (si, section) in sections.enumerated() where !isNonRelease(section.title) {
            let k = kind(fromSectionTitle: section.title)
            for (ii, item) in section.items.filter({ $0.kind == .album }).enumerated() {
                candidates.append((item, k, si, ii))
            }
        }
        candidates.sort {
            if ($0.item.year ?? Int.min) != ($1.item.year ?? Int.min) { return ($0.item.year ?? Int.min) > ($1.item.year ?? Int.min) }
            if $0.s != $1.s { return $0.s < $1.s }
            return $0.i < $1.i
        }
        guard let best = candidates.first else { return nil }
        return OTS3LatestRelease(id: best.item.id, title: best.item.title, year: best.item.year,
                                 kind: best.kind, thumbnail: best.item.artworkURL,
                                 isLocal: false, playlistId: best.item.playlistId)
    }
}

struct OTArtistSquircleButton: View { // ExpressiveSquircleIconButton 54dp r22 bounce
    var icon: String; var container: Color = OTTheme.surfaceContainerHigh
    var content: Color = .white; var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundStyle(content)
                .frame(width: 54, height: 54)
                .background(container, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(OTTheme.outline.opacity(0.35)))
                .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
        }.buttonStyle(OTS3PressStyle(scale: 0.88))
    }
}

struct OTArtistStatCard: View { // ExpressiveStatCard bento
    var value: String; var label: String
    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.poppins(21, weight: .heavy)).foregroundStyle(OTTheme.accent)
            Text(label).font(.poppins(12, weight: .medium)).foregroundStyle(OTTheme.onSurfaceVariant)
        }
        .padding(.vertical, 12).padding(.horizontal, 16).frame(maxWidth: .infinity)
        .background(OTTheme.surfaceContainerHigh.opacity(0.7), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct OTArtistLatestReleaseCard: View {
    var release: OTS3LatestRelease; var onOpen: () -> Void; var onPlay: () -> Void
    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                OTS3Artwork(url: release.thumbnail, corner: 22, placeholderIcon: "opticaldisc.fill")
                    .frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 12)).foregroundStyle(OTTheme.accent)
                        Text("Latest release").font(.poppins(11, weight: .bold)).tracking(0.6)
                            .foregroundStyle(OTTheme.accent).lineLimit(1)
                    }
                    Text(release.title).font(.poppins(16, weight: .bold)).foregroundStyle(.white).lineLimit(2)
                    let typeLabel: String? = switch release.kind {
                        case .album: "Albums"; case .single: "Singles"; case .ep: "EP"; case nil: nil
                    }
                    let meta = [release.year.map(String.init), typeLabel].compactMap { $0 }.joined(separator: " · ")
                    if !meta.isEmpty {
                        Text(meta).font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Button(action: onPlay) {
                    Image(systemName: "play.fill").font(.system(size: 20)).foregroundStyle(.white)
                        .frame(width: 52, height: 52).background(OTTheme.accent, in: Circle())
                }.buttonStyle(OTS3PressStyle(scale: 0.86))
            }
            .padding(12)
            .background(OTTheme.surfaceContainerHigh.opacity(0.75), in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(OTTheme.outline.opacity(0.25)))
        }.buttonStyle(OTS3PressStyle(scale: 0.975))
    }
}

struct OTArtistScreenView: View {
    var artistId: String
    var name: String? = nil; var thumbnailURL: String? = nil
    var monthlyListeners: String? = nil; var subscriberCount: String? = nil
    var description: String? = nil
    var sections: [OTS3Section] = []              // remote ArtistPage.sections
    var hasRemotePage: Bool = false
    var librarySongs: [OTS3Item] = []; var libraryAlbums: [OTS3Item] = []
    var isLocalArtist: Bool = false; var isSubscribed: Bool = false
    var hasPlayEndpoint: Bool = false; var hasShuffleEndpoint: Bool = false; var hasRadioEndpoint: Bool = false
    var shareLink: String? = nil
    var hideExplicit: Bool = false; var disableBlur: Bool = false
    var gradientColors: [Color] = []              // host: Palette extraction equivalent
    var videoBackground: OTS3VideoBgState = .empty // host renders AVPlayer canvas behind (iOS)
    var isPlaying: Bool = false; var currentSongId: String? = nil; var currentAlbumId: String? = nil
    var bottomInset: CGFloat = 150
    @Binding var showLocal: Bool
    @Binding var toast: String?
    var onBack: () -> Void = {}; var onBackToMain: () -> Void = {}
    var onCopyLink: (String) -> Void = { _ in }; var onShare: (String) -> Void = { _ in }
    var onPlayAll: () -> Void = {}; var onShuffle: () -> Void = {}; var onRadio: () -> Void = {}
    var onToggleSubscribe: () -> Void = {}
    var onOpenAlbum: (String) -> Void = { _ in }
    var onPlayRelease: (OTS3LatestRelease) -> Void = { _ in }
    var onLocalSong: (OTS3Item, Int) -> Void = { _, _ in }
    var onTogglePlayPause: () -> Void = {}
    var onSongMenu: (OTS3Item) -> Void = { _ in }
    var onItemMenu: (OTS3Item) -> Void = { _ in }
    var onRemoteSong: (OTS3Item) -> Void = { _ in }
    var onItem: (OTS3Item) -> Void = { _ in }
    var onSectionMore: (OTS3Section) -> Void = { _ in } // artist/<id>/items?browseId&params
    var onAllSongs: () -> Void = {}; var onAllAlbums: () -> Void = {}
    var onFetchRemote: () -> Void = {}

    @State private var descExpanded = false
    @State private var scrollOffset: CGFloat = 0
    private var transparentBar: Bool { scrollOffset < 120 }
    private var gradientAlpha: CGFloat { min(max(1 - scrollOffset / 800, 0), 1) }

    var body: some View {
        ZStack(alignment: .top) {
            OTTheme.background.ignoresSafeArea()
            if case .success = videoBackground {
                // iOS: host injects looping AVPlayerLayer (CanvasArtworkPlayer equivalent)
                // behind this view; 0.55 surface scrim below matches Android overlay.
                OTS3Artwork(url: thumbnailURL, corner: 0, placeholderIcon: "person.fill")
                    .ignoresSafeArea().blur(radius: 40).opacity(0.8)
            }
            OTTheme.background.opacity(0.55).ignoresSafeArea()
            if !disableBlur && !gradientColors.isEmpty && gradientAlpha > 0 { mesh }
            ScrollView {
                LazyVStack(spacing: 0) {
                    Color.clear.frame(height: 1).ots3TrackScroll()
                    if !hasRemotePage && !showLocal { shimmer } else { header; content }
                    Spacer().frame(height: 20)
                    Color.clear.frame(height: bottomInset)
                }
            }
            .coordinateSpace(name: "ots3scroll")
            .onPreferenceChange(OTS3ScrollOffsetKey.self) { scrollOffset = $0 }
            topBar
            // HideOnScrollFAB local/remote toggle (approx: fades after deep scroll)
            if !librarySongs.isEmpty && !isLocalArtist {
                Button {
                    showLocal.toggle()
                    if !showLocal && !hasRemotePage { onFetchRemote() }
                } label: {
                    Image(systemName: showLocal ? "globe" : "music.note.list")
                        .font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                        .frame(width: 56, height: 56).background(OTTheme.accent, in: RoundedRectangle(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
                }
                .buttonStyle(OTS3PressStyle(scale: 0.9))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 16).padding(.bottom, bottomInset + 8)
                .opacity(scrollOffset > 1400 ? 0.35 : 1)
            }
            if let toast {
                Text(toast).font(.poppins(13, weight: .medium)).foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(OTTheme.surfaceContainerHigh, in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, bottomInset + 8)
            }
        }
        .onChange(of: isLocalArtist) { _, v in showLocal = v }
    }

    private var mesh: some View {
        let c = gradientColors
        return ZStack {
            RadialGradient(colors: [c[0].opacity(gradientAlpha * 0.75), c[0].opacity(0.40), .clear],
                           center: UnitPoint(x: 0.5, y: 0.18), startRadius: 0, endRadius: 300)
            if c.count >= 3 {
                RadialGradient(colors: [c[1].opacity(gradientAlpha * 0.55), c[1].opacity(0.28), .clear],
                               center: UnitPoint(x: 0.15, y: 0.35), startRadius: 0, endRadius: 260)
                RadialGradient(colors: [c[2].opacity(gradientAlpha * 0.50), c[2].opacity(0.24), .clear],
                               center: UnitPoint(x: 0.85, y: 0.42), startRadius: 0, endRadius: 260)
                RadialGradient(colors: [(c.count > 3 ? c[3] : c[0]).opacity(gradientAlpha * 0.32), .clear],
                               center: UnitPoint(x: 0.35, y: 0.65), startRadius: 0, endRadius: 320)
            }
            LinearGradient(colors: [.clear, .clear, OTTheme.background.opacity(gradientAlpha * 0.25),
                                    OTTheme.background.opacity(gradientAlpha * 0.65), OTTheme.background],
                           startPoint: UnitPoint(x: 0.5, y: 0.38), endPoint: .bottom)
        }
        .frame(height: 560).frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea().allowsHitTesting(false)
    }

    private var shimmer: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 72)
            OTS3ShimmerBox(height: 210, width: 210, corner: 44).padding(.top, 12)
            Spacer().frame(height: 24)
            OTS3ShimmerBox(height: 36, width: 210); Spacer().frame(height: 16)
            HStack(spacing: 12) {
                OTS3ShimmerBox(height: 54, width: 54, corner: 22)
                OTS3ShimmerBox(height: 54, corner: 27)
                OTS3ShimmerBox(height: 54, width: 54, corner: 22)
            }.padding(.horizontal, 24)
            Spacer().frame(height: 32)
            ForEach(0..<5, id: \.self) { _ in OTS3ListPlaceholder() }
        }
    }

    @ViewBuilder private var header: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 72)
            OTS3Artwork(url: thumbnailURL, corner: 48, placeholderIcon: "person.fill")
                .frame(width: 210, height: 210)
                .overlay(RoundedRectangle(cornerRadius: 48).stroke(OTTheme.outline.opacity(0.35), lineWidth: 1.5))
                .shadow(color: OTTheme.accent.opacity(0.45), radius: 16, y: 8)
                .padding(.top, 10).padding(.bottom, 18)
            Text(name ?? "Unknown artist").font(.poppins(28, weight: .heavy)).tracking(-0.5)
                .foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, 24)
            let meta = [monthlyListeners.flatMap { $0.isEmpty ? nil : "\($0) monthly listeners" },
                        subscriberCount.flatMap { $0.isEmpty ? nil : "\($0) subscribers" }]
                .compactMap { $0 }
            if !meta.isEmpty {
                Text(meta.joined(separator: "  ·  ")).font(.poppins(14, weight: .medium))
                    .foregroundStyle(OTTheme.onSurfaceVariant).multilineTextAlignment(.center)
                    .lineLimit(2).padding(.top, 8).padding(.horizontal, 24)
            }
            if let description, !description.isEmpty {
                VStack(spacing: 0) {
                    Text(!descExpanded && description.count > 110
                         ? String(description.prefix(110)).trimmingCharacters(in: .whitespaces) + "…"
                         : description)
                        .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                        .multilineTextAlignment(.center).lineLimit(descExpanded ? nil : 2).lineSpacing(5)
                    if description.count > 110 {
                        Text(descExpanded ? "Show less" : "More").font(.poppins(12, weight: .bold))
                            .foregroundStyle(OTTheme.accent).padding(.top, 6)
                    }
                }
                .padding(14).frame(maxWidth: .infinity)
                .background(OTTheme.surfaceContainerHigh.opacity(0.7), in: RoundedRectangle(cornerRadius: 28))
                .overlay(RoundedRectangle(cornerRadius: 28).stroke(OTTheme.outline.opacity(0.25)))
                .padding(.horizontal, 20).padding(.vertical, 10)
                .onTapGesture { withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { descExpanded.toggle() } }
            }
            if let release = OTS3ArtistLogic.latestRelease(sections: sections, libraryAlbums: libraryAlbums, showLocal: showLocal) {
                OTArtistLatestReleaseCard(release: release,
                    onOpen: { onOpenAlbum(release.id) },
                    onPlay: { // remote+playlistId -> queue, else open album
                        if !release.isLocal && release.playlistId != nil { onPlayRelease(release) }
                        else { onOpenAlbum(release.id) }
                    })
                    .padding(.horizontal, 20).padding(.vertical, 10)
            }
            // Stats row
            let songSections = sections.filter { $0.items.contains { $0.kind == .song } }
            let songCount = showLocal ? librarySongs.count
                : Set(songSections.flatMap(\.items).filter { $0.kind == .song }.map(\.id)).count
            let hasMoreSongs = !showLocal && songSections.contains { $0.moreBrowseId != nil }
            let albumSections = sections.filter { $0.items.contains { $0.kind == .album } }
            let albumCount = showLocal ? libraryAlbums.count
                : Set(albumSections.flatMap(\.items).filter { $0.kind == .album }.map(\.id)).count
            let hasMoreAlbums = !showLocal && albumSections.contains { $0.moreBrowseId != nil }
            if songCount > 0 || albumCount > 0 {
                HStack(spacing: 12) {
                    if songCount > 0 { OTArtistStatCard(value: hasMoreSongs ? "\(songCount)+" : "\(songCount)", label: "Songs") }
                    if albumCount > 0 { OTArtistStatCard(value: hasMoreAlbums ? "\(albumCount)+" : "\(albumCount)", label: "Albums") }
                }.padding(.vertical, 10).padding(.horizontal, 20)
            }
            // Actions: Play all pill, then subscribe/shuffle/radio squircles
            VStack(spacing: 12) {
                Button(action: onPlayAll) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill").font(.system(size: 19))
                        Text("Play all").font(.poppins(16, weight: .bold)).lineLimit(1)
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 54)
                    .background(OTTheme.accent, in: RoundedRectangle(cornerRadius: 27))
                    .shadow(color: OTTheme.accent.opacity(0.5), radius: 6, y: 3)
                }
                .buttonStyle(OTS3PressStyle(scale: 0.97))
                .disabled(showLocal ? librarySongs.isEmpty : !hasPlayEndpoint)
                .opacity((showLocal ? librarySongs.isEmpty : !hasPlayEndpoint) ? 0.45 : 1)
                HStack(spacing: 12) {
                    OTArtistSquircleButton(icon: isSubscribed ? "checkmark" : "plus",
                        container: isSubscribed ? OTTheme.primaryContainer : OTTheme.surfaceContainerHigh,
                        content: isSubscribed ? OTTheme.accent : .white) { onToggleSubscribe() }
                    OTArtistSquircleButton(icon: "shuffle") { onShuffle() }
                    if !showLocal && hasRadioEndpoint {
                        OTArtistSquircleButton(icon: "dot.radiowaves.left.and.right") { onRadio() }
                    }
                }
            }.padding(.horizontal, 20).padding(.vertical, 10)
            Spacer().frame(height: 16)
        }
    }

    @ViewBuilder private var content: some View {
        if showLocal {
            let songs = librarySongs.filter { !hideExplicit || !$0.explicit }
            if !librarySongs.isEmpty {
                OTS3NavTitle(title: "Songs", onTap: onAllSongs)
                ForEach(Array(songs.prefix(5).enumerated()), id: \.element.id) { idx, song in
                    OTS3ListRow(item: song, isActive: song.id == currentSongId, isPlaying: isPlaying,
                                showInLibraryIcon: true, onMenu: { onSongMenu(song) })
                        .onTapGesture { if song.id == currentSongId { onTogglePlayPause() } else { onLocalSong(song, idx) } }
                        .onLongPressGesture { onSongMenu(song) }
                        .contextMenu { Button("Song menu", systemImage: "ellipsis") { onSongMenu(song) } }
                }
                if songs.count > 5 {
                    Button(action: onAllSongs) {
                        Text("View all").font(.poppins(14, weight: .bold)).foregroundStyle(OTTheme.accent)
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(OTTheme.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 8)
                }
            }
            if !libraryAlbums.isEmpty {
                OTS3NavTitle(title: "Albums", onTap: onAllAlbums)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 8) {
                        ForEach(libraryAlbums.filter { !hideExplicit || !$0.explicit }) { album in
                            OTS3GridCard(item: album, isActive: currentAlbumId == album.id, isPlaying: isPlaying)
                                .onTapGesture { onOpenAlbum(album.id) }
                                .onLongPressGesture { onItemMenu(album) }
                                .contextMenu { Button("Album menu", systemImage: "ellipsis") { onItemMenu(album) } }
                        }
                    }.padding(.horizontal, 12)
                }
            }
        } else {
            ForEach(sections) { section in
                if !section.items.isEmpty {
                    OTS3NavTitle(title: section.title,
                                 onTap: section.moreBrowseId == nil ? nil : { onSectionMore(section) })
                }
                if section.items.first?.kind == .song && section.items.first?.albumId != nil {
                    ForEach(ots3Distinct(section.items)) { song in
                        OTS3ListRow(item: song, isActive: currentSongId == song.id, isPlaying: isPlaying,
                                    onMenu: { onSongMenu(song) })
                            .onTapGesture { if song.id == currentSongId { onTogglePlayPause() } else { onRemoteSong(song) } }
                            .onLongPressGesture { onSongMenu(song) }
                            .contextMenu { Button("Song menu", systemImage: "ellipsis") { onSongMenu(song) } }
                    }
                } else if !section.items.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 8) {
                            ForEach(ots3Distinct(section.items)) { item in
                                OTS3GridCard(item: item,
                                             isActive: item.kind == .song ? currentSongId == item.id
                                                 : item.kind == .album ? currentAlbumId == item.id : false,
                                             isPlaying: isPlaying)
                                    .onTapGesture { if item.kind == .song { onRemoteSong(item) } else { onItem(item) } }
                                    .onLongPressGesture { onItemMenu(item) }
                                    .contextMenu { Button("Menu", systemImage: "ellipsis") { onItemMenu(item) } }
                            }
                        }.padding(.horizontal, 12)
                    }
                }
            }
        }
    }

    private var topBar: some View {
        OTS3TopBar(title: name ?? "", showTitle: !transparentBar,
                   tint: transparentBar ? .white : .white,
                   background: transparentBar ? .clear : OTTheme.surfaceContainer,
                   onBack: onBack, onBackLongPress: onBackToMain,
                   actions: AnyView(HStack(spacing: 0) {
                       ots3BarButton("link") { if let shareLink { onCopyLink(shareLink) } }
                       ots3BarButton("square.and.arrow.up") {
                           onShare(shareLink ?? "https://music.youtube.com/channel/\(artistId)")
                       }
                   }))
        .background(transparentBar
            ? AnyView(LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))
            : AnyView(Color.clear)) // appBarScrim
    }
}

// MARK: - artist/ArtistAlbumsScreen.kt

struct OTArtistAlbumsScreenView: View {
    var artistName: String = ""
    var albums: [OTS3Item] = []
    var isPlaying: Bool = false; var currentAlbumId: String? = nil
    var bottomInset: CGFloat = 150
    var onBack: () -> Void = {}; var onBackToMain: () -> Void = {}
    var onAlbum: (OTS3Item) -> Void = { _ in }; var onAlbumMenu: (OTS3Item) -> Void = { _ in }
    // Android keeps (unused) select-mode state + BackHandler; mirrored for parity.
    @State private var inSelectMode = false
    @State private var selection: [String] = []
    var body: some View {
        ZStack(alignment: .top) {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 0) {
                    Spacer().frame(height: 56)
                    HStack {
                        Spacer()
                        Text(ots3AlbumsLabel(albums.count)).font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }.padding(.horizontal, 16)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: OTTheme.gridThumbnailHeight + 24), spacing: 8)],
                              spacing: 12) {
                        ForEach(ots3Distinct(albums)) { album in
                            OTS3GridCard(item: album, isActive: album.id == currentAlbumId,
                                         isPlaying: isPlaying, fillWidth: true)
                                .onTapGesture { onAlbum(album) }
                                .onLongPressGesture { onAlbumMenu(album) }
                                .contextMenu { Button("Album menu", systemImage: "ellipsis") { onAlbumMenu(album) } }
                        }
                    }.padding(.horizontal, 12).padding(.top, 8)
                    Color.clear.frame(height: bottomInset)
                }
            }
            OTS3TopBar(title: artistName,
                       onBack: { if inSelectMode { inSelectMode = false; selection = [] } else { onBack() } },
                       onBackLongPress: onBackToMain)
        }
    }
}

// MARK: - artist/ArtistItemsScreen.kt

struct OTArtistItemsScreenView: View {
    var title: String = ""
    var items: [OTS3Item]? = nil // nil = loading shimmer
    var hasContinuation: Bool = false
    var isPlaying: Bool = false; var currentSongId: String? = nil; var currentAlbumId: String? = nil
    var bottomInset: CGFloat = 150
    var onBack: () -> Void = {}; var onBackToMain: () -> Void = {}
    var onLoadMore: () -> Void = {}
    var onSongListQueue: ([OTS3Item], Int) -> Void = { _, _ in } // ListQueue(title, songs, start)
    var onSongQueue: (OTS3Item) -> Void = { _ in }               // grid: YouTubeQueue(endpoint)
    var onTogglePlayPause: () -> Void = {}
    var onPlayAll: ([OTS3Item]) -> Void = { _ in }; var onShuffleAll: ([OTS3Item]) -> Void = { _ in }
    var onItem: (OTS3Item) -> Void = { _ in }; var onItemMenu: (OTS3Item) -> Void = { _ in }

    var body: some View {
        ZStack(alignment: .top) {
            OTTheme.background.ignoresSafeArea()
            Group {
                if items == nil {
                    ScrollView { LazyVStack(spacing: 0) {
                        Spacer().frame(height: 56)
                        ForEach(0..<8, id: \.self) { _ in OTS3ListPlaceholder() }
                    } }
                } else if items?.first?.kind == .song {
                    ScrollView { LazyVStack(spacing: 0) {
                        Spacer().frame(height: 56)
                        ForEach(ots3Distinct(items ?? [])) { item in
                            OTS3ListRow(item: item,
                                        isActive: item.kind == .song ? currentSongId == item.id
                                            : item.kind == .album ? currentAlbumId == item.id : false,
                                        isPlaying: isPlaying, onMenu: { onItemMenu(item) })
                                .onTapGesture { tapList(item) }
                                .contextMenu { Button("Menu", systemImage: "ellipsis") { onItemMenu(item) } }
                        }
                        if hasContinuation {
                            ForEach(0..<3, id: \.self) { _ in OTS3ListPlaceholder() }
                                .onAppear { onLoadMore() }
                        }
                        Color.clear.frame(height: bottomInset)
                    } }
                } else {
                    ScrollView { LazyVStack(spacing: 0) {
                        Spacer().frame(height: 56)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: OTTheme.gridThumbnailHeight + 24), spacing: 8)],
                                  spacing: 12) {
                            ForEach(ots3Distinct(items ?? [])) { item in
                                OTS3GridCard(item: item,
                                             isActive: item.kind == .song ? currentSongId == item.id
                                                 : item.kind == .album ? currentAlbumId == item.id : false,
                                             isPlaying: isPlaying, fillWidth: true)
                                    .onTapGesture { if item.kind == .song { onSongQueue(item) } else { onItem(item) } }
                                    .onLongPressGesture { onItemMenu(item) }
                                    .contextMenu { Button("Menu", systemImage: "ellipsis") { onItemMenu(item) } }
                            }
                            if hasContinuation {
                                OTS3GridPlaceholder(fillWidth: true).onAppear { onLoadMore() }
                            }
                        }.padding(.horizontal, 12)
                        Color.clear.frame(height: bottomInset)
                    } }
                }
            }
            OTS3TopBar(title: title, onBack: onBack, onBackLongPress: onBackToMain,
                       actions: AnyView(HStack(spacing: 0) {
                           let songs = (items ?? []).filter { $0.kind == .song }
                           if !songs.isEmpty {
                               ots3BarButton("play.fill") { onPlayAll(songs) }
                               ots3BarButton("shuffle") { onShuffleAll(songs.shuffled()) }
                           }
                       }))
        }
    }
    private func tapList(_ item: OTS3Item) {
        if item.kind == .song {
            if item.id == currentSongId { onTogglePlayPause() }
            else {
                let songs = (items ?? []).filter { $0.kind == .song }
                onSongListQueue(songs, max(songs.firstIndex { $0.id == item.id } ?? 0, 0))
            }
        } else { onItem(item) }
    }
}

// MARK: - artist/ArtistSongsScreen.kt

enum OTS3ArtistSongSort: String, CaseIterable { case createDate, name, playTime
    var label: String { switch self {
        case .createDate: "Sort by create date"; case .name: "Sort by name"; case .playTime: "Sort by play time" } }
}

struct OTArtistSongsScreenView: View {
    var artistName: String = ""
    var songs: [OTS3Item] = [] // host applies sort prefs; local re-sort for header changes
    var isPlaying: Bool = false; var currentSongId: String? = nil
    var bottomInset: CGFloat = 150
    @Binding var sortType: OTS3ArtistSongSort
    @Binding var sortDescending: Bool
    var onBack: () -> Void = {}; var onBackToMain: () -> Void = {}
    var onSong: ([OTS3Item], Int) -> Void = { _, _ in } // ListQueue "All songs"
    var onTogglePlayPause: () -> Void = {}
    var onSongMenu: (OTS3Item) -> Void = { _ in }
    var onShuffle: ([OTS3Item]) -> Void = { _ in }
    @State private var scrollOffset: CGFloat = 0

    private var sorted: [OTS3Item] {
        let base: [OTS3Item] = switch sortType {
            case .createDate: songs // DB order = create date
            case .name: songs.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            case .playTime: songs.sorted { $0.durationSec < $1.durationSec }
        }
        return sortDescending ? Array(base.reversed()) : base
    }

    var body: some View {
        ZStack(alignment: .top) {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 0) {
                    Color.clear.frame(height: 1).ots3TrackScroll()
                    Spacer().frame(height: 56)
                    HStack(spacing: 8) { // SortHeader + count
                        Menu {
                            ForEach(OTS3ArtistSongSort.allCases, id: \.self) { t in
                                Button { sortType = t } label: {
                                    Label(t.label, systemImage: sortType == t ? "checkmark" : "circle")
                                }
                            }
                            Divider()
                            Button { sortDescending.toggle() } label: {
                                Label(sortDescending ? "Descending" : "Ascending",
                                      systemImage: sortDescending ? "arrow.down" : "arrow.up")
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.up.arrow.down").font(.system(size: 13, weight: .semibold))
                                Text(sortType.label).font(.poppins(14, weight: .medium))
                                Image(systemName: sortDescending ? "arrow.down" : "arrow.up").font(.system(size: 11, weight: .bold))
                            }
                            .foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 8)
                            .background(OTTheme.surfaceContainerHigh, in: Capsule())
                        }
                        Spacer()
                        Text(ots3SongsLabel(songs.count)).font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }.padding(.horizontal, 16)
                    ForEach(Array(sorted.enumerated()), id: \.element.id) { idx, song in
                        OTS3ListRow(item: song, isActive: song.id == currentSongId, isPlaying: isPlaying,
                                    showInLibraryIcon: true, onMenu: { onSongMenu(song) })
                            .onTapGesture { if song.id == currentSongId { onTogglePlayPause() } else { onSong(sorted, idx) } }
                            .onLongPressGesture { onSongMenu(song) }
                            .contextMenu { Button("Song menu", systemImage: "ellipsis") { onSongMenu(song) } }
                    }
                    Color.clear.frame(height: bottomInset)
                }
            }
            .coordinateSpace(name: "ots3scroll")
            .onPreferenceChange(OTS3ScrollOffsetKey.self) { scrollOffset = $0 }
            OTS3TopBar(title: artistName, onBack: onBack, onBackLongPress: onBackToMain)
            // HideOnScrollFAB shuffle
            Button { onShuffle(songs.shuffled()) } label: {
                Image(systemName: "shuffle").font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 56, height: 56).background(OTTheme.accent, in: RoundedRectangle(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
            }
            .buttonStyle(OTS3PressStyle(scale: 0.9))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.trailing, 16).padding(.bottom, bottomInset + 8)
            .opacity(scrollOffset > 1400 ? 0.35 : 1)
        }
    }
}
