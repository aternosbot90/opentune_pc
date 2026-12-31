import SwiftUI
import SwiftData

// Line-by-line port of the Android home / explore / charts / mood / browse /
// new-release / auto-playlist screens. Kotlin -> Swift mapping:
//   ui/screens/HomeScreen.kt            -> HomeFullView (mesh gradient, chips,
//                                          hero, quick picks, speed dial, keep
//                                          listening, account playlists,
//                                          forgotten favorites, similar
//                                          recommendations, home sections,
//                                          offline card, pull-to-refresh)
//   ui/screens/HomeScreenComponents.kt  -> QuickPicksFullSection (hero carousel
//                                          250x290), SpeedDialFullSection
//                                          (130 tiles, 3 rows, casino tile,
//                                          page dots), KeepListeningFullSection
//                                          (128 grid, 1-2 rows),
//                                          ForgottenFavoritesFullSection
//                                          (4-row list grid),
//                                          HomeHeroPlaylistsFullCarousel
//                                          (216 cards, 2x2 collage),
//                                          AccountPlaylistsFullSection,
//                                          SimilarRecommendationsFullSection,
//                                          HomePageSectionFullTitle/Content,
//                                          HomeLoadingFullShimmer
//   ui/screens/ExploreScreen.kt         -> ExploreFullView (charts shelves,
//                                          new release albums, top music
//                                          videos, mood & genres 4-row grid)
//   ui/screens/ChartsScreen.kt          -> ChartsFullView (ranked 4-row grids)
//   ui/screens/NewReleaseScreen.kt      -> NewReleaseFullView (highlights,
//                                          albums, singles)
//   ui/screens/MoodAndGenresScreen.kt   -> MoodAndGenresFullView +
//                                          MoodAndGenresFullButton (108 high,
//                                          stripeColor gradient, expressive
//                                          corners 32/10, EXP badge, chevron)
//   ui/screens/BrowseScreen.kt          -> BrowseFullView (adaptive grid,
//                                          min cell 128+24)
//   ui/screens/playlist/TopPlaylistScreen.kt   -> TopPlaylistFullView
//   ui/screens/playlist/AutoPlaylistScreen.kt  -> AutoPlaylistFullView
//                                          (liked / downloaded)
//   ui/screens/playlist/CachePlaylistScreen.kt -> CachePlaylistFullView
//   ui/screens/playlist/PlaylistSuggestionSection.kt
//                                       -> PlaylistSuggestionsFullSection
//   viewmodels/HomeViewModel.kt         -> local-section queries below
//                                          (quickPicks / speedDial /
//                                          keepListening / forgottenFavorites /
//                                          similarRecommendations / hero)
//   viewmodels/ExploreViewModel.kt      -> new-release favourite-artist sort
//   viewmodels/ChartsViewModel.kt       -> charts load + continuation
//   viewmodels/BrowseViewModel.kt       -> browsePage flatten
//   ui/component/ChipsRow.kt            -> HomeCategoryChipsRow
//   ui/component/NavigationTitle.kt     -> OTNavigationTitle (label + title +
//                                          thumbnail + chevron "more")
//   ui/component/Items.kt               -> OTGridItemFull (128 thumb, radius 8),
//                                          OTListItemFull (64 row, 48 thumb,
//                                          radius 10), OTRankedSongRow
// Look: edge-to-edge #050507 (OTTheme.background), accent #ED5564, Poppins.

// MARK: - Shared bits (NavigationTitle.kt / ChipsRow.kt / Items.kt)

// Responsive helpers (SE 375pt -> Pro Max 430pt, portrait + landscape):
// visual size stays Android-sized, hit area grows to the 44pt minimum.
extension View {
    func otMinTapTarget() -> some View {
        frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
    }
}

/// Artwork that fills whatever frame it is given (AsyncImage scaledToFill,
/// same placeholder as ArtworkView) instead of a fixed square size.
struct OTArtworkFill: View {
    var url: URL?
    var cornerRadius: CGFloat = OTTheme.gridThumbnailCornerRadius
    var body: some View {
        Color.clear
            .overlay {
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
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
    }
}

struct OTNavigationTitle: View {
    var title: String
    var label: String? = nil
    var thumbnailURL: URL? = nil
    var circularThumbnail: Bool = false
    var subtitle: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            if let thumbnailURL {
                ArtworkView(url: thumbnailURL, size: OTTheme.listThumbnailSize,
                            cornerRadius: circularThumbnail
                                ? OTTheme.listThumbnailSize / 2
                                : OTTheme.thumbnailCornerRadius)
            }
            VStack(alignment: .leading, spacing: 1) {
                if let label {
                    Text(label.uppercased())
                        .font(.poppins(11, weight: .semibold))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Text(title)
                    .font(.poppins(20, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2).minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle).font(.poppins(12))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(OTTheme.onSurfaceVariant)
        }
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 10)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

/// Plain section title without the chevron (NavigationTitle onClick = null).
struct OTSectionTitle: View {
    var title: String
    var label: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let label {
                Text(label.uppercased())
                    .font(.poppins(11, weight: .semibold))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Text(title).font(.poppins(20, weight: .bold))
                .foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 20)
        .padding(.bottom, 10)
    }
}

struct HomeChip: Identifiable, Hashable {
    var title: String
    var browseId: String?
    var params: String?
    var deselectBrowseId: String?
    var deselectParams: String?
    var id: String { title + (browseId ?? "") + (params ?? "") }
}

/// ChipsRow.kt: horizontally scrolling filter chips, selected = accent.
struct HomeCategoryChipsRow: View {
    var chips: [HomeChip]
    @Binding var selected: HomeChip?
    var onSelect: (HomeChip?) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips) { chip in
                    let isSelected = selected?.id == chip.id
                    Button {
                        let next = isSelected ? nil : chip
                        selected = next
                        onSelect(next)
                    } label: {
                        Text(chip.title)
                            .font(.poppins(13, weight: .medium))
                            .foregroundStyle(isSelected ? .white : OTTheme.onSurfaceVariant)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(isSelected ? OTTheme.accent : OTTheme.surfaceContainerHigh)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .otMinTapTarget()
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
        }
    }
}

/// Items.kt YouTubeGridItem / SongGridItem: 128 thumb, radius 8 (artist = circle).
struct OTGridItemFull: View {
    var item: YTItem
    /// nil = fill the grid cell / container width (adaptive grids);
    /// a value = fixed carousel card width.
    var width: CGFloat? = OTTheme.gridThumbnailHeight
    @ObservedObject private var player = PlayerEngine.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                if let width {
                    ArtworkView(url: item.thumbnailURL, size: width,
                                cornerRadius: isArtist ? width / 2
                                    : OTTheme.gridThumbnailCornerRadius)
                } else {
                    OTArtworkFill(url: item.thumbnailURL,
                                  cornerRadius: isArtist ? 999
                                      : OTTheme.gridThumbnailCornerRadius)
                        .aspectRatio(1, contentMode: .fit)
                }
                if isActive && player.isPlaying {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(OTTheme.accent)
                        .clipShape(Circle())
                        .padding(6)
                }
            }
            Text(item.title)
                .font(.poppins(14, weight: .medium))
                .foregroundStyle(isActive ? OTTheme.accent : .white)
                .lineLimit(2).minimumScaleFactor(0.9)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(subtitle)
                .font(.poppins(12))
                .foregroundStyle(OTTheme.onSurfaceVariant)
                .lineLimit(1).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: width, alignment: .leading)
        .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }

    private var isArtist: Bool { if case .artist = item { return true }; return false }
    private var isActive: Bool {
        guard let current = player.currentSong else { return false }
        return item.id == "s-" + current.id || item.id == "a-" + (current.album?.id ?? "")
    }
    private var subtitle: String {
        switch item {
        case .song(let s): return s.artistNames
        case .album(let a):
            return ([a.year.map(String.init)].compactMap { $0 } + a.artists.map(\.name))
                .joined(separator: " • ")
        case .artist(let a): return a.subscriberCountText ?? "Artist"
        case .playlist(let p): return p.author?.name ?? p.songCountText ?? "Playlist"
        }
    }
}

/// Items.kt YouTubeListItem / SongListItem: 64 high, 48 thumb, radius 10.
struct OTListItemFull: View {
    var song: SongItem
    var rank: Int? = nil
    @ScaledMetric private var rowHeight: CGFloat = 64 // OTTheme.listItemHeight
    @ObservedObject private var player = PlayerEngine.shared
    @Environment(\.modelContext) private var context

    var body: some View {
        HStack(spacing: 12) {
            if let rank {
                Text("\(rank)")
                    .font(.poppins(16, weight: .bold))
                    .foregroundStyle(rank <= 3 ? OTTheme.accent : OTTheme.onSurfaceVariant)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minWidth: 28)
            }
            ArtworkView(url: song.thumbnailURL, size: OTTheme.listThumbnailSize,
                        cornerRadius: OTTheme.thumbnailCornerRadius)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if song.explicit {
                        Text("E").font(.poppins(9, weight: .bold))
                            .padding(.horizontal, 3)
                            .background(Color.white.opacity(0.25))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    Text(song.title)
                        .font(.poppins(15, weight: .medium))
                        .foregroundStyle(isActive ? OTTheme.accent : .white)
                        .lineLimit(1).minimumScaleFactor(0.9)
                }
                Text(song.artistNames)
                    .font(.poppins(13))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)
            Spacer(minLength: 0)
            if isActive && player.isPlaying {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 13)).foregroundStyle(OTTheme.accent)
            }
            Menu {
                Button { Task { await player.playRadio(from: song) } } label: {
                    Label("Play radio", systemImage: "dot.radiowaves.left.and.right")
                }
                Button { player.playNext(song) } label: {
                    Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                Button { player.addToQueue(song) } label: {
                    Label("Add to queue", systemImage: "text.append")
                }
                Button { LibraryStore.toggleLike(song: song, context: context) } label: {
                    Label("Like", systemImage: "heart")
                }
                Button { Task { await DownloadManager.shared.download(song) } } label: {
                    Label("Download", systemImage: "arrow.down.circle")
                }
                ShareLink(item: URL(string: "https://music.youtube.com/watch?v=\(song.id)")!) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .otMinTapTarget()
            }
        }
        .frame(minHeight: rowHeight)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
    }

    private var isActive: Bool { player.currentSong?.id == song.id }
}

/// Tap handling shared by every grid/list item (YouTubeGridItemWrapper):
/// song = radio queue (toggle if active), album/artist/playlist = navigate.
struct OTItemTapModifier: ViewModifier {
    var item: YTItem
    func body(content: Content) -> some View {
        switch item {
        case .song(let song):
            content.onTapGesture {
                let player = PlayerEngine.shared
                if player.currentSong?.id == song.id { player.togglePlayPause() }
                else { Task { await player.playRadio(from: song) } }
            }
        case .album(let album):
            NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: { content }
                .buttonStyle(.plain)
        case .artist(let artist):
            NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: { content }
                .buttonStyle(.plain)
        case .playlist(let playlist):
            NavigationLink { PlaylistView(browseId: playlist.id, title: playlist.title) } label: { content }
                .buttonStyle(.plain)
        }
    }
}

extension View {
    func otItemTap(_ item: YTItem) -> some View { modifier(OTItemTapModifier(item: item)) }
}

/// HomeLoadingShimmer / shimmer placeholders.
struct OTShimmerBlock: View {
    var width: CGFloat? = nil
    var height: CGFloat
    var cornerRadius: CGFloat = 8
    @State private var phase = false
    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(OTTheme.surfaceContainerHigh.opacity(phase ? 0.55 : 1))
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    phase = true
                }
            }
    }
}

struct HomeLoadingFullShimmer: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            OTShimmerBlock(height: 36)
                .frame(maxWidth: 250, alignment: .leading)
                .padding(.horizontal, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 8) {
                            OTShimmerBlock(width: OTTheme.gridThumbnailHeight,
                                           height: OTTheme.gridThumbnailHeight)
                            OTShimmerBlock(width: 100, height: 14)
                            OTShimmerBlock(width: 64, height: 12)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollDisabled(true)
        }
        .padding(.vertical, 12)
    }
}

/// M3E mesh-gradient background (HomeScreen.kt drawWithCache, 5 radial blobs).
struct HomeMeshGradientBackground: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height * 0.7
            ZStack {
                OTTheme.background
                blob(color: OTTheme.accent, alpha: 0.38,
                     center: CGPoint(x: w * 0.15, y: h * 0.1), radius: w * 0.55)
                blob(color: Color(red: 0.45, green: 0.35, blue: 0.9), alpha: 0.34,
                     center: CGPoint(x: w * 0.85, y: h * 0.2), radius: w * 0.65)
                blob(color: Color(red: 0.2, green: 0.7, blue: 0.75), alpha: 0.30,
                     center: CGPoint(x: w * 0.3, y: h * 0.45), radius: w * 0.6)
                blob(color: OTTheme.primaryContainer, alpha: 0.9,
                     center: CGPoint(x: w * 0.7, y: h * 0.5), radius: w * 0.7)
                blob(color: OTTheme.accent, alpha: 0.22,
                     center: CGPoint(x: w * 0.5, y: h * 0.75), radius: w * 0.8)
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.4),
                        .init(color: OTTheme.background.opacity(0.55), location: 0.8),
                        .init(color: OTTheme.background, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom)
                    .frame(height: h)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .ignoresSafeArea()
    }

    private func blob(color: Color, alpha: Double, center: CGPoint, radius: CGFloat) -> some View {
        RadialGradient(
            colors: [color.opacity(alpha), color.opacity(alpha * 0.55),
                     color.opacity(alpha * 0.3), .clear],
            center: .center, startRadius: 0, endRadius: radius)
            .frame(width: radius * 2, height: radius * 2)
            .position(center)
    }
}

// MARK: - Home sections (HomeScreenComponents.kt)

/// QuickPicksSection: HorizontalCenteredHeroCarousel, maxItemWidth 250,
/// height 290, gradient + title/artist bottom-left, volume badge when active.
struct QuickPicksFullSection: View {
    var songs: [SongItem]
    @ObservedObject private var player = PlayerEngine.shared
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// 290 portrait (Android), shorter in landscape so the hero does not
    /// swallow the whole compact-height viewport.
    private var cardHeight: CGFloat { verticalSizeClass == .compact ? 216 : 290 }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(distinct) { song in
                    heroCard(song)
                        // ~66% of screen: 248 SE / 284 Pro Max, capped landscape.
                        .containerRelativeFrame(.horizontal) { length, _ in
                            min(300, max(220, length * 0.66))
                        }
                        .scrollTransition { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                                .opacity(phase.isIdentity ? 1 : 0.75)
                        }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 16)
        }
        .scrollTargetBehavior(.viewAligned)
        .frame(height: cardHeight)
    }

    private var distinct: [SongItem] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }

    private func heroCard(_ song: SongItem) -> some View {
        let isActive = player.currentSong?.id == song.id
        return ZStack(alignment: .bottomLeading) {
            OTArtworkFill(url: song.thumbnailURL, cornerRadius: 0)
            LinearGradient(colors: [.clear, .clear, .black.opacity(0.7)],
                           startPoint: .top, endPoint: .bottom)
            if isActive && player.isPlaying {
                VStack {
                    HStack {
                        Spacer()
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(OTTheme.accent)
                            .clipShape(Circle())
                            .padding(12)
                    }
                    Spacer()
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.poppins(16, weight: .semibold))
                    .foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                Text(song.artistNames)
                    .font(.poppins(14))
                    .foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .frame(height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay(RoundedRectangle(cornerRadius: 28)
            .stroke(OTTheme.outline.opacity(0.5), lineWidth: 1))
        .onTapGesture {
            if isActive { player.togglePlayPause() }
            else { Task { await player.playRadio(from: song) } }
        }
    }
}

/// SpeedDialSection: 130 tiles, up to 3 rows, casino random tile, page dots.
struct SpeedDialFullSection: View {
    var songs: [SongItem]
    @ObservedObject private var player = PlayerEngine.shared
    @State private var page = 0

    private let spacing: CGFloat = 10
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// 130 portrait (SE + Pro Max, Android size), 150 landscape-regular.
    private var tileSize: CGFloat { horizontalSizeClass == .regular ? 150 : 130 }

    var body: some View {
        let distinct = Array(distinctSongs.prefix(24))
        let maxRows = verticalSizeClass == .compact ? 2 : 3
        let rowCount = max(1, min(maxRows, distinct.count + 1))
        let gridHeight = tileSize * CGFloat(rowCount) + spacing * CGFloat(rowCount - 1)
        let pages = max(1, Int(ceil(Double(distinct.count) / 8.0)))

        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(
                    rows: Array(repeating: GridItem(.fixed(tileSize), spacing: spacing),
                                count: rowCount),
                    spacing: spacing
                ) {
                    ForEach(Array(distinct.enumerated()), id: \.element.id) { index, song in
                        tile(song, index: index, all: distinct, tileSize: tileSize)
                    }
                    // speed_dial_random casino tile
                    Button {
                        if !distinct.isEmpty {
                            playQueue(distinct, start: Int.random(in: 0..<distinct.count))
                        }
                    } label: {
                        Image(systemName: "dice.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .frame(width: tileSize, height: tileSize)
                            .background(OTTheme.primaryContainer)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }
            .frame(height: gridHeight)

            if pages > 1 {
                HStack(spacing: 8) {
                    ForEach(0..<min(3, pages), id: \.self) { index in
                        Circle()
                            .fill(index == min(page, min(3, pages) - 1)
                                  ? OTTheme.accent
                                  : OTTheme.onSurfaceVariant.opacity(0.35))
                            .frame(width: index == page ? 8 : 6,
                                   height: index == page ? 8 : 6)
                    }
                }
                .padding(.top, 12)
            }
        }
    }

    private var distinctSongs: [SongItem] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }

    private func playQueue(_ all: [SongItem], start: Int) {
        Task { await player.play(songs: all, startIndex: start) }
    }

    private func tile(_ song: SongItem, index: Int, all: [SongItem],
                      tileSize: CGFloat) -> some View {
        let isActive = player.currentSong?.id == song.id
        return ZStack(alignment: .bottomLeading) {
            ArtworkView(url: song.thumbnailURL, size: tileSize, cornerRadius: 16)
            LinearGradient(colors: [.clear, .clear, .black.opacity(0.7)],
                           startPoint: .top, endPoint: .bottom)
            Text(song.title)
                .font(.poppins(15, weight: .medium))
                .foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 10)
            if isActive && player.isPlaying {
                VStack {
                    HStack {
                        Spacer()
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                            .padding(7)
                            .background(OTTheme.accent)
                            .clipShape(Circle())
                            .padding(10)
                    }
                    Spacer()
                }
            }
        }
        .frame(width: tileSize, height: tileSize)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .onTapGesture {
            if isActive { player.togglePlayPause() }
            else { playQueue(all, start: index) }
        }
    }
}

/// KeepListeningSection: horizontal grid, 128 thumbs, 2 rows when > 6 items.
struct KeepListeningFullSection: View {
    var items: [YTItem]
    @ScaledMetric private var textHeight: CGFloat = 58
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        // 128 portrait (Android), 148 landscape-regular.
        let itemWidth: CGFloat = horizontalSizeClass == .regular ? 148 : 128
        let rows = items.count > 6 ? 2 : 1
        let cellHeight = itemWidth + textHeight
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(
                rows: Array(repeating: GridItem(.fixed(cellHeight), spacing: 12),
                            count: rows),
                spacing: 12
            ) {
                ForEach(items) { item in
                    OTGridItemFull(item: item, width: itemWidth).otItemTap(item)
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: cellHeight * CGFloat(rows) + (rows > 1 ? 12 : 0))
    }
}

/// ForgottenFavoritesSection: 4-row horizontal list grid, snap scrolling.
struct ForgottenFavoritesFullSection: View {
    var songs: [SongItem]
    @ScaledMetric private var rowHeight: CGFloat = 64 // OTTheme.listItemHeight

    var body: some View {
        GeometryReader { geo in
            let factor: CGFloat = geo.size.width * 0.475 >= 320 ? 0.475 : 0.9
            let itemWidth = min(420, geo.size.width * factor)
            let rows = max(1, min(4, songs.count))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(
                    rows: Array(repeating: GridItem(.fixed(rowHeight), spacing: 0),
                                count: rows),
                    spacing: 0
                ) {
                    ForEach(distinct) { song in
                        OTListItemFull(song: song)
                            .frame(width: itemWidth)
                            .onTapGesture { tap(song) }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
        .frame(height: rowHeight * CGFloat(max(1, min(4, songs.count))))
    }

    private var distinct: [SongItem] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }

    private func tap(_ song: SongItem) {
        let player = PlayerEngine.shared
        if player.currentSong?.id == song.id { player.togglePlayPause() }
        else { Task { await player.playRadio(from: song) } }
    }
}

struct HomeHeroPlaylist: Identifiable {
    var id: String
    var title: String
    var thumbnails: [URL]
    var kind: Kind
    enum Kind {
        case local(PlaylistEntity)
        case liked
        case online(PlaylistItem)
    }
}

/// HomeHeroPlaylistsCarousel: 216 cards, radius 24, 2x2 / 2 / 1 collage.
struct HomeHeroPlaylistsFullCarousel: View {
    var playlists: [HomeHeroPlaylist]
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// 216 portrait (Android); smaller in landscape-compact height.
    private var cardSize: CGFloat {
        if verticalSizeClass == .compact { return 180 }
        return horizontalSizeClass == .regular ? 240 : 216
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(playlists) { item in
                    destination(item) { card(item) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder
    private func destination<Content: View>(
        _ item: HomeHeroPlaylist, @ViewBuilder content: () -> Content
    ) -> some View {
        switch item.kind {
        case .local(let playlist):
            NavigationLink { LocalPlaylistView(playlist: playlist) } label: { content() }
                .buttonStyle(.plain)
        case .liked:
            NavigationLink { AutoPlaylistFullView(kind: .liked) } label: { content() }
                .buttonStyle(.plain)
        case .online(let playlist):
            NavigationLink { PlaylistView(browseId: playlist.id, title: playlist.title) } label: {
                content()
            }
            .buttonStyle(.plain)
        }
    }

    private func card(_ item: HomeHeroPlaylist) -> some View {
        ZStack(alignment: .bottomLeading) {
            collage(item.thumbnails)
                .frame(width: cardSize, height: cardSize)
                .background(OTTheme.surfaceContainerHigh)
            LinearGradient(
                stops: [.init(color: .clear, location: 0.45),
                        .init(color: .black.opacity(0.78), location: 1)],
                startPoint: .top, endPoint: .bottom)
            Text(item.title)
                .font(.poppins(16, weight: .bold))
                .foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 12)
        }
        .frame(width: cardSize, height: cardSize)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    @ViewBuilder
    private func collage(_ thumbs: [URL]) -> some View {
        if thumbs.count >= 4 {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ArtworkView(url: thumbs[0], size: cardSize / 2, cornerRadius: 0)
                    ArtworkView(url: thumbs[1], size: cardSize / 2, cornerRadius: 0)
                }
                HStack(spacing: 0) {
                    ArtworkView(url: thumbs[2], size: cardSize / 2, cornerRadius: 0)
                    ArtworkView(url: thumbs[3], size: cardSize / 2, cornerRadius: 0)
                }
            }
        } else if thumbs.count >= 2 {
            HStack(spacing: 0) {
                ArtworkView(url: thumbs[0], size: cardSize, cornerRadius: 0)
                    .frame(width: cardSize / 2).clipped()
                ArtworkView(url: thumbs[1], size: cardSize, cornerRadius: 0)
                    .frame(width: cardSize / 2).clipped()
            }
        } else if thumbs.count == 1 {
            ArtworkView(url: thumbs[0], size: cardSize, cornerRadius: 0)
        } else {
            Image(systemName: "music.note")
                .font(.system(size: 56))
                .foregroundStyle(OTTheme.onSurfaceVariant)
                .frame(width: cardSize, height: cardSize)
        }
    }
}

/// HomePageSectionContent / AccountPlaylistsSection / SimilarRecommendations:
/// LazyRow of 128 grid items.
struct HomeSectionRowFull: View {
    var items: [YTItem]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(items) { item in
                    OTGridItemFull(item: item, width: nil).otItemTap(item)
                        // 128 SE / 146 Pro Max, capped in landscape.
                        .containerRelativeFrame(.horizontal) { length, _ in
                            min(148, max(112, length * 0.34))
                        }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

/// Ranked 4-row list grid (ChartsScreen / ExploreScreen chart shelves).
struct ChartShelfFull: View {
    var songs: [SongItem]
    @ScaledMetric private var rowHeight: CGFloat = 64 // OTTheme.listItemHeight

    private var rows: Int { max(1, min(4, distinct.count)) }

    var body: some View {
        GeometryReader { geo in
            let factor: CGFloat = geo.size.width * 0.475 >= 320 ? 0.475 : 0.9
            let itemWidth = min(420, geo.size.width * factor)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(
                    rows: Array(repeating: GridItem(.fixed(rowHeight), spacing: 0),
                                count: rows),
                    spacing: 0
                ) {
                    ForEach(Array(distinct.enumerated()), id: \.element.id) { index, song in
                        OTListItemFull(song: song, rank: index + 1)
                            .frame(width: itemWidth)
                            .onTapGesture { tap(song) }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
        }
        .frame(height: rowHeight * CGFloat(rows))
    }

    private var distinct: [SongItem] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }

    private func tap(_ song: SongItem) {
        let player = PlayerEngine.shared
        if player.currentSong?.id == song.id { player.togglePlayPause() }
        else { Task { await player.playRadio(from: song) } }
    }
}

// MARK: - Home (HomeScreen.kt + HomeViewModel.kt)

struct SimilarRecommendationFull: Identifiable {
    var id = UUID()
    var title: String
    var thumbnailURL: URL?
    var circularThumbnail: Bool
    var items: [YTItem]
}

struct HomeFullView: View {
    @Environment(\.modelContext) private var context
    @Query private var allSongs: [SongEntity]
    @Query private var allArtists: [ArtistEntity]
    @Query private var allAlbums: [AlbumEntity]
    @Query private var allPlaylists: [PlaylistEntity]
    @Query private var playlistMaps: [PlaylistSongMap]
    @Query(sort: \EventEntity.timestamp, order: .reverse) private var events: [EventEntity]

    @AppStorage("showHomeCategoryChips") private var showChips = true
    @AppStorage(PrefKey.disableBlur) private var disableBlur = false
    @AppStorage(PrefKey.hideExplicit) private var hideExplicit = false
    @AppStorage(PrefKey.innertubeCookie) private var cookie = ""
    @AppStorage(PrefKey.accountName) private var accountName = "Guest"
    @AppStorage(PrefKey.accountThumbnail) private var accountThumbnail = ""

    @State private var chips: [HomeChip] = []
    @State private var selectedChip: HomeChip?
    @State private var sections: [HomeSection] = []
    @State private var continuation: String?
    @State private var accountPlaylists: [PlaylistItem] = []
    @State private var similar: [SimilarRecommendationFull] = []
    @State private var isLoading = false
    @State private var loadFailed = false

    var body: some View {
        ZStack {
            if disableBlur { OTTheme.background.ignoresSafeArea() }
            else { HomeMeshGradientBackground() }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if showChips && !chips.isEmpty {
                        HomeCategoryChipsRow(chips: chips, selected: $selectedChip) { chip in
                            Task { await toggleChip(chip) }
                        }
                    }

                    if !heroPlaylists.isEmpty {
                        HomeHeroPlaylistsFullCarousel(playlists: heroPlaylists)
                    }

                    if !quickPicks.isEmpty {
                        QuickPicksFullSection(songs: quickPicks)
                    }

                    if !speedDialSongs.isEmpty {
                        OTSectionTitle(title: "Speed dial")
                        SpeedDialFullSection(songs: speedDialSongs)
                    }

                    if !keepListening.isEmpty {
                        OTSectionTitle(title: "Keep listening")
                        KeepListeningFullSection(items: keepListening)
                    }

                    if !accountPlaylists.isEmpty {
                        NavigationLink { AccountSettingsView() } label: {
                            OTNavigationTitle(
                                title: accountName.isEmpty ? "Guest" : accountName,
                                label: "Your YouTube playlists",
                                thumbnailURL: URL(string: accountThumbnail),
                                circularThumbnail: true)
                        }
                        .buttonStyle(.plain)
                        HomeSectionRowFull(items: accountPlaylists.map { .playlist($0) })
                    }

                    if !forgottenFavorites.isEmpty {
                        OTSectionTitle(title: "Forgotten favorites")
                        ForgottenFavoritesFullSection(songs: forgottenFavorites)
                    }

                    ForEach(similar) { recommendation in
                        OTNavigationTitle(
                            title: recommendation.title,
                            label: "Similar to",
                            thumbnailURL: recommendation.thumbnailURL,
                            circularThumbnail: recommendation.circularThumbnail)
                        HomeSectionRowFull(items: recommendation.items)
                    }

                    ForEach(sections) { section in
                        sectionHeader(section)
                        HomeSectionRowFull(items: section.items)
                            .onAppear {
                                if section.id == sections.last?.id {
                                    Task { await loadMore() }
                                }
                            }
                    }

                    if isLoading || continuation != nil {
                        HomeLoadingFullShimmer()
                    } else if sections.isEmpty && quickPicks.isEmpty
                                && forgottenFavorites.isEmpty && keepListening.isEmpty
                                && speedDialSongs.isEmpty {
                        offlineCard
                    }

                    Color.clear.frame(height: 8)
                }
            }
            .refreshable { await refresh() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { AiAssistantView() } label: {
                    Image(systemName: "sparkles").foregroundStyle(.white)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView() } label: {
                    Image(systemName: "gearshape").foregroundStyle(.white)
                }
            }
        }
        .task { if sections.isEmpty && chips.isEmpty { await refresh() } }
    }

    @ViewBuilder
    private func sectionHeader(_ section: HomeSection) -> some View {
        if let browseId = section.browseId {
            if browseId == "FEmusic_moods_and_genres" {
                NavigationLink { MoodAndGenresFullView() } label: {
                    OTNavigationTitle(title: section.title)
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink {
                    BrowseFullView(browseId: browseId, params: section.params,
                                   title: section.title)
                } label: {
                    OTNavigationTitle(title: section.title)
                }
                .buttonStyle(.plain)
            }
        } else {
            OTSectionTitle(title: section.title)
        }
    }

    private var offlineCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You're offline")
                .font(.poppins(16, weight: .semibold)).foregroundStyle(.white)
            Text("Home feed needs internet, but your downloaded songs, local playlists, and offline voice commands still work.")
                .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button("Retry") { Task { await refresh() } }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(OTTheme.accent)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OTTheme.surfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 16)
        .padding(.vertical, 24)
    }

    // MARK: HomeViewModel local queries (DatabaseDao equivalents)

    private func songItem(_ entity: SongEntity) -> SongItem {
        entity.toSongItem(artists: LibraryStore.artists(forSong: entity.id, context: context))
    }

    /// playTime per song inside a window (mostPlayedSongs / quickPicks DAO).
    private func playTimeBySong(since: Date) -> [String: Int64] {
        var totals: [String: Int64] = [:]
        for event in events where event.timestamp > since {
            totals[event.songId, default: 0] += event.playTime
        }
        return totals
    }

    private var twoWeeksAgo: Date { Date().addingTimeInterval(-86400 * 14) }

    /// database.quickPicks().shuffled().take(20); falls back to liked/library
    /// so a fresh install still shows the hero carousel.
    private var quickPicks: [SongItem] {
        let totals = playTimeBySong(since: twoWeeksAgo)
        let played = allSongs.filter { totals[$0.id] != nil }
        let pool = played.isEmpty
            ? allSongs.filter { $0.liked || $0.inLibrary != nil }
            : played
        return pool.shuffled().prefix(20).map(songItem)
    }

    /// SpeedDialSongIdsKey ("speedDialSongIds", comma separated, max 24).
    private var speedDialSongs: [SongItem] {
        let ids = Prefs.string("speedDialSongIds")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        let unique = ids.filter { seen.insert($0).inserted }.prefix(24)
        let byId = Dictionary(uniqueKeysWithValues: allSongs.map { ($0.id, $0) })
        return unique.compactMap { byId[$0] }.map(songItem)
    }

    /// mostPlayedSongs(limit 15, offset 5).take(10) + mostPlayedAlbums(8,2)
    /// .take(5) + mostPlayedArtists.take(5), shuffled.
    private var keepListening: [YTItem] {
        let totals = playTimeBySong(since: twoWeeksAgo)
        let rankedSongs = allSongs
            .filter { totals[$0.id] != nil }
            .sorted { (totals[$0.id] ?? 0) > (totals[$1.id] ?? 0) }
        let songs = Array(rankedSongs.dropFirst(5).prefix(15)).shuffled().prefix(10)

        var albumTime: [String: Int64] = [:]
        for song in rankedSongs {
            if let albumId = song.albumId {
                albumTime[albumId, default: 0] += totals[song.id] ?? 0
            }
        }
        let albums = allAlbums
            .filter { albumTime[$0.id] != nil && $0.thumbnailUrl != nil }
            .sorted { (albumTime[$0.id] ?? 0) > (albumTime[$1.id] ?? 0) }
            .dropFirst(2).prefix(8).shuffled().prefix(5)

        let artistIds = Set(rankedSongs.flatMap { song in
            LibraryStore.artists(forSong: song.id, context: context).compactMap(\.id)
        })
        let artists = allArtists
            .filter { artistIds.contains($0.id) && $0.thumbnailUrl != nil }
            .shuffled().prefix(5)

        var items: [YTItem] = songs.map { .song(songItem($0)) }
        items += albums.map {
            .album(AlbumItem(id: $0.id, title: $0.title, artists: [], year: $0.year,
                             thumbnailURL: $0.thumbnailUrl.flatMap(URL.init(string:)),
                             explicit: $0.explicit))
        }
        items += artists.map {
            .artist(ArtistItem(id: $0.id, name: $0.name,
                               thumbnailURL: $0.thumbnailUrl.flatMap(URL.init(string:))))
        }
        return items.shuffled()
    }

    /// database.forgottenFavorites(): liked/library songs not played in 2 weeks.
    private var forgottenFavorites: [SongItem] {
        let recent = Set(events.filter { $0.timestamp > twoWeeksAgo }.map(\.songId))
        return allSongs
            .filter { ($0.liked || $0.inLibrary != nil) && !recent.contains($0.id) }
            .shuffled().prefix(20).map(songItem)
    }

    /// homeHeroPlaylists combine(): local playlists + Liked + account, take 12.
    private var heroPlaylists: [HomeHeroPlaylist] {
        var result: [HomeHeroPlaylist] = []
        var seen = Set<String>()
        let songsById = Dictionary(uniqueKeysWithValues: allSongs.map { ($0.id, $0) })

        for playlist in allPlaylists {
            let maps = playlistMaps
                .filter { $0.playlistId == playlist.id }
                .sorted { $0.position < $1.position }
            var thumbs: [URL] = []
            if let own = playlist.thumbnailUrl.flatMap(URL.init(string:)) { thumbs.append(own) }
            for map in maps {
                if let url = songsById[map.songId]?.thumbnailUrl.flatMap(URL.init(string:)),
                   !thumbs.contains(url) {
                    thumbs.append(url)
                }
                if thumbs.count >= 4 { break }
            }
            guard !thumbs.isEmpty || !maps.isEmpty else { continue }
            seen.insert(playlist.browseId ?? playlist.id)
            result.append(HomeHeroPlaylist(
                id: playlist.id, title: playlist.name,
                thumbnails: Array(thumbs.prefix(4)), kind: .local(playlist)))
        }

        let liked = allSongs.filter(\.liked)
        if !liked.isEmpty {
            var thumbs: [URL] = []
            for song in liked {
                if let url = song.thumbnailUrl.flatMap(URL.init(string:)),
                   !thumbs.contains(url) {
                    thumbs.append(url)
                }
                if thumbs.count >= 4 { break }
            }
            result.append(HomeHeroPlaylist(
                id: "liked", title: "Liked Songs", thumbnails: thumbs, kind: .liked))
        }

        for item in accountPlaylists where !seen.contains(item.id) {
            guard let thumb = item.thumbnailURL else { continue }
            seen.insert(item.id)
            result.append(HomeHeroPlaylist(
                id: item.id, title: item.title, thumbnails: [thumb], kind: .online(item)))
        }
        return Array(result.prefix(12))
    }

    // MARK: Loading (HomeViewModel.load / toggleChip / loadMore / refresh)

    private func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        loadFailed = false
        async let homeTask: Void = loadHome(params: selectedChip?.params)
        async let accountTask: Void = loadAccountPlaylists()
        _ = await (homeTask, accountTask)
        isLoading = false
        await loadSimilarRecommendations()
    }

    /// Chips + sections + more-endpoints come from the raw browse response
    /// (HomePage.fromChipCloudChipRenderer / Section endpoint), which the
    /// basic home() parser drops.
    private func loadHome(params: String?) async {
        do {
            var body: JSON = ["browseId": "FEmusic_home"]
            if let params { body["params"] = params }
            let json = try await InnerTube.shared.post("browse", body: body)
            if params == nil {
                chips = parseChips(json)
                    .filter { !$0.title.lowercased().contains("podcasts") }
            }
            sections = parseHomeSections(json)
            continuation = InnerTube.shared.continuationToken(in: json)
        } catch {
            loadFailed = true
            if sections.isEmpty {
                // Fall back to the basic parser so the feed still renders.
                if let basic = try? await InnerTube.shared.home() { sections = basic }
            }
        }
    }

    private func toggleChip(_ chip: HomeChip?) async {
        // HomeViewModel.toggleChip: select -> chip endpoint, deselect -> home.
        isLoading = true
        await loadHome(params: chip?.params ?? chip?.deselectParams)
        isLoading = false
    }

    private func loadMore() async {
        guard let token = continuation, !isLoading else { return }
        isLoading = true
        if let page = try? await InnerTube.shared.homeContinuation(token) {
            let existing = Set(sections.map(\.title))
            sections += page.sections.filter { !existing.contains($0.title) }
            continuation = page.continuation
        } else {
            continuation = nil
        }
        isLoading = false
    }

    private func loadAccountPlaylists() async {
        guard !cookie.isEmpty else { accountPlaylists = []; return }
        if let page = try? await InnerTube.shared.libraryPlaylists() {
            accountPlaylists = page.items.compactMap {
                if case .playlist(let p) = $0 { return p }; return nil
            }
        }
        if let info = try? await InnerTube.shared.accountInfo() {
            accountName = info.name
            accountThumbnail = info.thumbnailURL?.absoluteString ?? accountThumbnail
        }
    }

    /// loadSimilarRecommendations(): 3 most-played artists' last sections +
    /// 2 most-played songs' radio, shuffled.
    private func loadSimilarRecommendations() async {
        let totals = playTimeBySong(since: twoWeeksAgo)
        let ranked = allSongs
            .filter { totals[$0.id] != nil }
            .sorted { (totals[$0.id] ?? 0) > (totals[$1.id] ?? 0) }
        var result: [SimilarRecommendationFull] = []

        var artistIds: [String] = []
        for song in ranked {
            for artist in LibraryStore.artists(forSong: song.id, context: context) {
                if let id = artist.id, !artistIds.contains(id) { artistIds.append(id) }
            }
        }
        for artistId in Array(artistIds.prefix(10)).shuffled().prefix(3) {
            guard let page = try? await InnerTube.shared.artist(browseId: artistId)
            else { continue }
            var items: [YTItem] = []
            if page.sections.count >= 2 {
                items += page.sections[page.sections.count - 2].items
            }
            if let last = page.sections.last { items += last.items }
            items = filterExplicit(items).shuffled()
            if !items.isEmpty {
                result.append(SimilarRecommendationFull(
                    title: page.artist.name, thumbnailURL: page.artist.thumbnailURL,
                    circularThumbnail: true, items: items))
            }
        }

        for song in Array(ranked.prefix(10)).shuffled().prefix(2) {
            guard let related = try? await InnerTube.shared.next(videoId: song.id),
                  !related.isEmpty else { continue }
            let items = filterExplicit(related.map { YTItem.song($0) }).shuffled()
            result.append(SimilarRecommendationFull(
                title: song.title,
                thumbnailURL: song.thumbnailUrl.flatMap(URL.init(string:)),
                circularThumbnail: false, items: Array(items.prefix(20))))
        }
        similar = result.shuffled()
    }

    private func filterExplicit(_ items: [YTItem]) -> [YTItem] {
        guard hideExplicit else { return items }
        return items.filter {
            if case .song(let s) = $0 { return !s.explicit }
            return true
        }
    }

    // MARK: Raw home parsing (chips + section more-endpoints)

    private func parseChips(_ json: JSON) -> [HomeChip] {
        var result: [HomeChip] = []
        for renderer in JSONWalk.collect(json, key: "chipCloudChipRenderer") {
            let title = JSONWalk.runsText(renderer["text"])
            guard !title.isEmpty else { continue }
            let endpoint = JSONWalk.dict(
                JSONWalk.dict(renderer["navigationEndpoint"])?["browseEndpoint"])
            let deselect = JSONWalk.dict(
                JSONWalk.dict(renderer["onDeselectedCommand"])?["browseEndpoint"])
            result.append(HomeChip(
                title: title,
                browseId: JSONWalk.str(endpoint?["browseId"]),
                params: JSONWalk.str(endpoint?["params"]),
                deselectBrowseId: JSONWalk.str(deselect?["browseId"]),
                deselectParams: JSONWalk.str(deselect?["params"])))
        }
        return result
    }

    private func parseHomeSections(_ json: JSON) -> [HomeSection] {
        var result: [HomeSection] = []
        for shelf in JSONWalk.collect(json, key: "musicCarouselShelfRenderer")
            + JSONWalk.collect(json, key: "musicShelfRenderer") {
            let header = JSONWalk.first(shelf, key: "musicCarouselShelfBasicHeaderRenderer")
            let title = JSONWalk.runsText(header?["title"])
                .ifEmpty(JSONWalk.runsText(shelf["title"]))
            let items = filterExplicit(InnerTube.shared.parseItems(shelf["contents"] ?? shelf))
            guard !items.isEmpty else { continue }
            // moreContentButton -> browse endpoint ("more" navigation)
            var browseId: String?
            var params: String?
            if let header,
               let button = JSONWalk.first(header, key: "moreContentButton"),
               let endpoint = JSONWalk.dict(JSONWalk.dict(
                   JSONWalk.dict(button["buttonRenderer"])?["navigationEndpoint"])?["browseEndpoint"]) {
                browseId = JSONWalk.str(endpoint["browseId"])
                params = JSONWalk.str(endpoint["params"])
            }
            result.append(HomeSection(
                title: title.isEmpty ? "Music" : title, items: items,
                browseId: browseId, params: params))
        }
        return result
    }
}

// MARK: - Explore (ExploreScreen.kt + ExploreViewModel.kt)

struct ExploreFullView: View {
    @Environment(\.modelContext) private var context
    @Query private var allArtists: [ArtistEntity]
    @AppStorage(PrefKey.hideExplicit) private var hideExplicit = false

    @State private var chartSections: [HomeSection] = []
    @State private var newReleaseAlbums: [AlbumItem] = []
    @State private var moodItems: [MoodGenreItem] = []
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isLoading && chartSections.isEmpty {
                        HomeLoadingFullShimmer()
                        HomeLoadingFullShimmer()
                    } else if let error, chartSections.isEmpty {
                        EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load",
                                         message: error)
                        Button("Retry") { Task { await load() } }
                            .buttonStyle(.borderedProminent).controlSize(.large).tint(OTTheme.accent)
                            .frame(maxWidth: .infinity)
                    } else {
                        ForEach(chartSections.filter { $0.title != "Top music videos" }) { section in
                            OTSectionTitle(title: section.title == "Trending"
                                           ? "Trending" : section.title)
                            ChartShelfFull(songs: songs(in: section))
                        }

                        if !newReleaseAlbums.isEmpty {
                            NavigationLink { NewReleaseFullView() } label: {
                                OTNavigationTitle(title: "New release albums")
                            }
                            .buttonStyle(.plain)
                            HomeSectionRowFull(items: newReleaseAlbums.map { .album($0) })
                        }

                        if let topVideos = chartSections.first(where: {
                            $0.title == "Top music videos"
                        }) {
                            OTSectionTitle(title: "Top music videos")
                            HomeSectionRowFull(items: topVideos.items)
                        }

                        if !moodItems.isEmpty {
                            NavigationLink { MoodAndGenresFullView() } label: {
                                OTNavigationTitle(title: "Moods & genres")
                            }
                            .buttonStyle(.plain)
                            moodGrid
                        }
                    }
                    Color.clear.frame(height: 8)
                }
            }
            .refreshable { await load() }
        }
        .navigationTitle("Explore")
        .task { if chartSections.isEmpty { await load() } }
    }

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric private var moodHeight: CGFloat = 108

    /// Explore mood grid: 4 rows portrait (2 landscape-compact), 180-wide
    /// buttons (200 landscape-regular), 6 padding.
    private var moodGrid: some View {
        let rows = verticalSizeClass == .compact ? 2 : 4
        return ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(
                rows: Array(repeating: GridItem(.fixed(moodHeight), spacing: 12),
                            count: rows),
                spacing: 12
            ) {
                ForEach(moodItems) { item in
                    NavigationLink {
                        BrowseFullView(browseId: item.browseId, params: item.params,
                                       title: item.title)
                    } label: {
                        MoodAndGenresFullButton(item: item)
                            .frame(width: horizontalSizeClass == .regular ? 200 : 180)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
        }
        .frame(height: (moodHeight + 12) * CGFloat(rows) + 12)
    }

    private func songs(in section: HomeSection) -> [SongItem] {
        section.items.compactMap { if case .song(let s) = $0 { return s }; return nil }
    }

    private func load() async {
        isLoading = true
        error = nil
        do {
            async let chartsTask = InnerTube.shared.charts()
            async let albumsTask = InnerTube.shared.newReleaseAlbums()
            async let moodTask = InnerTube.shared.moodAndGenresFull()
            chartSections = try await chartsTask
            newReleaseAlbums = sortByFavouriteArtists(try await albumsTask)
            moodItems = (try? await moodTask)?.flatMap(\.items) ?? []
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    /// ExploreViewModel: favourite (bookmarked) artists first, then by play time.
    private func sortByFavouriteArtists(_ albums: [AlbumItem]) -> [AlbumItem] {
        var favouriteIndex: [String: Int] = [:]
        var artistIndex: [String: Int] = [:]
        var fav = 0
        for (index, artist) in allArtists.enumerated() {
            artistIndex[artist.id] = index
            if artist.bookmarkedAt != nil {
                favouriteIndex[artist.id] = fav
                fav += 1
            }
        }
        let filtered = hideExplicit ? albums.filter { !$0.explicit } : albums
        return filtered.sorted { a, b in
            func key(_ album: AlbumItem) -> Int {
                let ids = album.artists.compactMap(\.id)
                for id in ids {
                    if let f = favouriteIndex[id] { return f }
                }
                for id in ids {
                    if let i = artistIndex[id] { return 1000 + i }
                }
                return Int.max
            }
            return key(a) < key(b)
        }
    }
}

// MARK: - Charts (ChartsScreen.kt + ChartsViewModel.kt)

struct ChartsFullView: View {
    @State private var sections: [HomeSection] = []
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var error: String?

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isLoading && sections.isEmpty {
                        HomeLoadingFullShimmer()
                        HomeLoadingFullShimmer()
                    } else if let error, sections.isEmpty {
                        EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load charts",
                                         message: error)
                        Button("Retry") { Task { await loadCharts() } }
                            .buttonStyle(.borderedProminent).controlSize(.large).tint(OTTheme.accent)
                            .frame(maxWidth: .infinity)
                    } else {
                        ForEach(sections.filter { $0.title != "Top music videos" }) { section in
                            OTSectionTitle(title: section.title)
                            ChartShelfFull(songs: songs(in: section))
                        }
                        if let topVideos = sections.first(where: {
                            $0.title == "Top music videos"
                        }) {
                            OTSectionTitle(title: "Top music videos")
                            HomeSectionRowFull(items: topVideos.items)
                        }
                        if continuation != nil {
                            Button {
                                Task { await loadMore() }
                            } label: {
                                if isLoading { ProgressView() }
                                else { Text("Load more").font(.poppins(14, weight: .medium)) }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.vertical, 16)
                        }
                    }
                    Color.clear.frame(height: 8)
                }
            }
            .refreshable { await loadCharts() }
        }
        .navigationTitle("Charts")
        .task { if sections.isEmpty { await loadCharts() } }
    }

    private func songs(in section: HomeSection) -> [SongItem] {
        section.items.compactMap { if case .song(let s) = $0 { return s }; return nil }
    }

    private func loadCharts() async {
        isLoading = true
        error = nil
        do {
            let json = try await InnerTube.shared.browse(browseId: "FEmusic_charts")
            sections = InnerTube.shared.parseSections(json)
            continuation = InnerTube.shared.continuationToken(in: json)
        } catch {
            self.error = "Failed to load charts: \(error.localizedDescription)"
        }
        isLoading = false
    }

    private func loadMore() async {
        guard let token = continuation, !isLoading else { return }
        isLoading = true
        if let json = try? await InnerTube.shared.browseContinuation(token) {
            sections += InnerTube.shared.parseSections(json)
            continuation = InnerTube.shared.continuationToken(in: json)
        } else {
            error = "Failed to load more"
            continuation = nil
        }
        isLoading = false
    }
}

// MARK: - Mood & genres (MoodAndGenresScreen.kt)

enum OTGridPosition { case left, right, single }

struct MoodAndGenresFullButton: View {
    var item: MoodGenreItem
    var position: OTGridPosition = .single
    @ScaledMetric private var height: CGFloat = 108

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [light, base, dark],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(colors: [.white.opacity(0.22), .clear],
                           startPoint: .topLeading, endPoint: .center)

            // EXP badge, top-left
            VStack {
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "music.note").font(.system(size: 11))
                        Text("EXP").font(.poppins(9, weight: .heavy))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.white.opacity(0.18))
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: 18, bottomLeadingRadius: 6,
                        bottomTrailingRadius: 18, topTrailingRadius: 6))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.14))
                        .clipShape(Circle())
                }
                .padding(.top, 12).padding(.horizontal, 12)
                Spacer()
            }

            Text(item.title)
                .font(.poppins(16, weight: .heavy))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                .lineLimit(2).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 14)
        }
        .frame(minHeight: height)
        .clipShape(shape)
        .overlay(shape.stroke(OTTheme.outline.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
    }

    private var shape: UnevenRoundedRectangle {
        switch position {
        case .left:
            return UnevenRoundedRectangle(
                topLeadingRadius: 32, bottomLeadingRadius: 32,
                bottomTrailingRadius: 10, topTrailingRadius: 10)
        case .right:
            return UnevenRoundedRectangle(
                topLeadingRadius: 10, bottomLeadingRadius: 10,
                bottomTrailingRadius: 32, topTrailingRadius: 32)
        case .single:
            return UnevenRoundedRectangle(cornerRadii: .init(topLeading: 32, bottomLeading: 32, bottomTrailing: 32, topTrailing: 32))
        }
    }

    // stripeColor is ARGB (MusicNavigationButtonRenderer.solid.leftStripeColor)
    private var rgb: (r: Double, g: Double, b: Double) {
        let value = UInt64(bitPattern: item.stripeColor)
        if value == 0 { return (0xED / 255, 0x55 / 255, 0x64 / 255) } // accent fallback
        return (Double((value >> 16) & 0xFF) / 255,
                Double((value >> 8) & 0xFF) / 255,
                Double(value & 0xFF) / 255)
    }
    private var base: Color { Color(red: rgb.r, green: rgb.g, blue: rgb.b) }
    private var light: Color {
        Color(red: min(rgb.r + 0.28, 1), green: min(rgb.g + 0.22, 1),
              blue: min(rgb.b + 0.18, 1))
    }
    private var dark: Color {
        Color(red: rgb.r * 0.55, green: rgb.g * 0.55, blue: rgb.b * 0.55)
    }
}

struct MoodAndGenresFullView: View {
    @ScaledMetric private var moodHeight: CGFloat = 108
    @State private var sections: [MoodGenreSection] = []
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    OTSectionTitle(title: "Moods & genres")
                    if isLoading && sections.isEmpty {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 160, maximum: 230), spacing: 8)],
                            spacing: 8
                        ) {
                            ForEach(0..<12, id: \.self) { _ in
                                OTShimmerBlock(height: moodHeight, cornerRadius: 32)
                            }
                        }
                        .padding(.horizontal, 8)
                    } else if let error, sections.isEmpty {
                        EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load",
                                         message: error)
                        Button("Retry") { Task { await load() } }
                            .buttonStyle(.borderedProminent).controlSize(.large).tint(OTTheme.accent)
                            .frame(maxWidth: .infinity)
                    } else {
                        ForEach(sections) { section in
                            if sections.count > 1 {
                                OTSectionTitle(title: section.title)
                            }
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 160, maximum: 230), spacing: 8)],
                                spacing: 8
                            ) {
                                ForEach(Array(section.items.enumerated()),
                                        id: \.element.id) { index, item in
                                    NavigationLink {
                                        BrowseFullView(browseId: item.browseId,
                                                       params: item.params,
                                                       title: item.title)
                                    } label: {
                                        MoodAndGenresFullButton(
                                            item: item,
                                            position: position(index: index,
                                                               total: section.items.count))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 8)
                        }
                    }
                    Color.clear.frame(height: 8)
                }
            }
            .refreshable { await load() }
        }
        .navigationTitle("Moods & genres")
        .navigationBarTitleDisplayMode(.inline)
        .task { if sections.isEmpty { await load() } }
    }

    private func position(index: Int, total: Int) -> OTGridPosition {
        if total == 1 { return .single }
        if index % 2 == 0 { return index == total - 1 ? .single : .left }
        return .right
    }

    private func load() async {
        isLoading = true
        error = nil
        do { sections = try await InnerTube.shared.moodAndGenresFull() }
        catch { self.error = error.localizedDescription }
        isLoading = false
    }
}

// MARK: - Browse (BrowseScreen.kt + BrowseViewModel.kt)

struct BrowseFullView: View {
    var browseId: String
    var params: String? = nil
    var title: String = ""

    @State private var items: [YTItem] = []
    @State private var pageTitle: String?
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                if isLoading && items.isEmpty {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 140, maximum: 200),
                                           spacing: 12)],
                        spacing: 16
                    ) {
                        ForEach(0..<8, id: \.self) { _ in
                            VStack(alignment: .leading, spacing: 8) {
                                OTShimmerBlock(height: OTTheme.gridThumbnailHeight)
                                OTShimmerBlock(width: 100, height: 14)
                                OTShimmerBlock(width: 64, height: 12)
                            }
                        }
                    }
                    .padding(16)
                } else if let error, items.isEmpty {
                    EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load",
                                     message: error)
                    Button("Retry") { Task { await load() } }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .tint(OTTheme.accent)
                        .frame(maxWidth: .infinity)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 140, maximum: 200),
                                           spacing: 12)],
                        spacing: 16
                    ) {
                        ForEach(distinct) { item in
                            OTGridItemFull(item: item, width: nil).otItemTap(item)
                        }
                    }
                    .padding(16)
                }
            }
            .refreshable { await load() }
        }
        .navigationTitle(pageTitle ?? title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if items.isEmpty { await load() } }
    }

    private var distinct: [YTItem] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }

    private func load() async {
        isLoading = true
        error = nil
        do {
            let page = try await InnerTube.shared.browsePage(browseId: browseId, params: params)
            pageTitle = page.title
            items = page.sections.flatMap(\.items)
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - New releases (NewReleaseScreen.kt)

struct NewReleaseFullView: View {
    @State private var albums: [AlbumItem] = []
    @State private var sections: [HomeSection] = []
    @State private var isLoading = true
    @State private var error: String?

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isLoading && albums.isEmpty && sections.isEmpty {
                        HomeLoadingFullShimmer()
                        HomeLoadingFullShimmer()
                    } else if let error, albums.isEmpty && sections.isEmpty {
                        EmptyPlaceholder(icon: "exclamationmark.triangle",
                                         title: "Something went wrong", message: error)
                        Button("Retry") { Task { await load() } }
                            .buttonStyle(.borderedProminent).controlSize(.large).tint(OTTheme.accent)
                            .frame(maxWidth: .infinity)
                    } else {
                        if !albums.isEmpty {
                            OTSectionTitle(title: "Albums")
                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(alignment: .top, spacing: 12) {
                                    ForEach(albums) { album in
                                        OTGridItemFull(item: .album(album), width: nil)
                                            .otItemTap(.album(album))
                                            .containerRelativeFrame(.horizontal) { length, _ in
                                                min(160, max(128, length * 0.38))
                                            }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                        ForEach(sections) { section in
                            OTSectionTitle(title: section.title)
                            HomeSectionRowFull(items: section.items)
                        }
                    }
                    Color.clear.frame(height: 8)
                }
            }
            .refreshable { await load() }
        }
        .navigationTitle("New release albums")
        .task { if albums.isEmpty && sections.isEmpty { await load() } }
    }

    private func load() async {
        isLoading = true
        error = nil
        do {
            async let albumsTask = InnerTube.shared.newReleaseAlbums()
            async let sectionsTask = InnerTube.shared.newReleases()
            albums = try await albumsTask
            sections = (try? await sectionsTask) ?? []
            // Drop shelves that only repeat the album row.
            sections = sections.filter { section in
                !section.items.allSatisfy {
                    if case .album = $0 { return true }; return false
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }
}

// MARK: - Playlist screens (Top/Auto/Cache + suggestions)

/// Shared playlist header: big artwork collage, Play + Shuffle (Android
/// Top/Auto/Cache screens share this layout).
struct OTPlaylistHeaderFull: View {
    var title: String
    var subtitle: String
    var thumbnails: [URL]
    var onPlay: () -> Void
    var onShuffle: () -> Void
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// 220 portrait (Android); 160 in landscape-compact height.
    private var artworkSize: CGFloat { verticalSizeClass == .compact ? 160 : 220 }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                if thumbnails.count >= 4 {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            ArtworkView(url: thumbnails[0], size: artworkSize / 2, cornerRadius: 0)
                            ArtworkView(url: thumbnails[1], size: artworkSize / 2, cornerRadius: 0)
                        }
                        HStack(spacing: 0) {
                            ArtworkView(url: thumbnails[2], size: artworkSize / 2, cornerRadius: 0)
                            ArtworkView(url: thumbnails[3], size: artworkSize / 2, cornerRadius: 0)
                        }
                    }
                } else {
                    ArtworkView(url: thumbnails.first, size: artworkSize, cornerRadius: 0)
                }
            }
            .frame(width: artworkSize, height: artworkSize)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.45), radius: 16, y: 8)

            VStack(spacing: 4) {
                Text(title).font(.poppins(22, weight: .bold))
                    .foregroundStyle(.white).multilineTextAlignment(.center)
                    .lineLimit(3).minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle).font(.poppins(13))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .multilineTextAlignment(.center).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)

            HStack(spacing: 12) {
                Button(action: onPlay) {
                    Label("Play", systemImage: "play.fill")
                        .font(.poppins(15, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(OTTheme.accent).foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                }
                Button(action: onShuffle) {
                    Label("Shuffle", systemImage: "shuffle")
                        .font(.poppins(15, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(OTTheme.surfaceContainerHigh)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .frame(maxWidth: 560)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }
}

enum OTSongSortFull: String, CaseIterable, Identifiable {
    case createDate = "Create date"
    case name = "Name"
    case artist = "Artist"
    case playTime = "Play time"
    var id: String { rawValue }
}

/// SortHeader.kt equivalent: sort type menu + descending toggle + search.
struct OTSortSearchHeaderFull: View {
    @Binding var sort: OTSongSortFull
    @Binding var descending: Bool
    @Binding var query: String

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Menu {
                    ForEach(OTSongSortFull.allCases) { option in
                        Button {
                            sort = option
                        } label: {
                            Label(option.rawValue,
                                  systemImage: sort == option ? "checkmark" : "")
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(sort.rawValue).font(.poppins(13, weight: .medium))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                    .otMinTapTarget()
                }
                Button { descending.toggle() } label: {
                    Image(systemName: descending ? "arrow.down" : "arrow.up")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(OTTheme.onSurfaceVariant)
                        .otMinTapTarget()
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                TextField("Search", text: $query)
                    .font(.poppins(14))
                    .foregroundStyle(.white)
                    .autocorrectionDisabled()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                            .otMinTapTarget()
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

extension Array where Element == SongItem {
    func otSorted(by sort: OTSongSortFull, descending: Bool,
                  entities: [String: SongEntity]) -> [SongItem] {
        let sorted: [SongItem]
        switch sort {
        case .createDate:
            sorted = self.sorted {
                (entities[$0.id]?.inLibrary ?? entities[$0.id]?.likedDate ?? .distantPast)
                    < (entities[$1.id]?.inLibrary ?? entities[$1.id]?.likedDate ?? .distantPast)
            }
        case .name:
            sorted = self.sorted { $0.title.lowercased() < $1.title.lowercased() }
        case .artist:
            sorted = self.sorted { $0.artistNames.lowercased() < $1.artistNames.lowercased() }
        case .playTime:
            sorted = self.sorted {
                (entities[$0.id]?.totalPlayTime ?? 0) < (entities[$1.id]?.totalPlayTime ?? 0)
            }
        }
        return descending ? sorted.reversed() : sorted
    }

    func otFiltered(query: String) -> [SongItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return self }
        return filter {
            $0.title.lowercased().contains(q) || $0.artistNames.lowercased().contains(q)
        }
    }
}

/// TopPlaylistScreen.kt + TopPlaylistViewModel (MyTopFilter periods).
struct TopPlaylistFullView: View {
    var maxSize: Int = 50
    @Environment(\.modelContext) private var context
    @Query private var allSongs: [SongEntity]
    @Query private var events: [EventEntity]
    @State private var period: MyTopFilterFull = .allTime
    @State private var query = ""

    enum MyTopFilterFull: String, CaseIterable, Identifiable {
        case allTime = "All time"
        case day = "Past 24 hours"
        case week = "Past week"
        case month = "Past month"
        case year = "Past year"
        var id: String { rawValue }
        var since: Date {
            switch self {
            case .allTime: return .distantPast
            case .day: return Date().addingTimeInterval(-86400)
            case .week: return Date().addingTimeInterval(-86400 * 7)
            case .month: return Date().addingTimeInterval(-86400 * 30)
            case .year: return Date().addingTimeInterval(-86400 * 365)
            }
        }
    }

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    OTPlaylistHeaderFull(
                        title: "My Top \(maxSize)",
                        subtitle: "\(songs.count) songs",
                        thumbnails: Array(songs.compactMap(\.thumbnailURL).prefix(4)),
                        onPlay: { play(shuffle: false) },
                        onShuffle: { play(shuffle: true) })

                    // SortHeader (period filter)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(MyTopFilterFull.allCases) { option in
                                Button { period = option } label: {
                                    Text(option.rawValue)
                                        .font(.poppins(13, weight: .medium))
                                        .foregroundStyle(period == option
                                                         ? .white : OTTheme.onSurfaceVariant)
                                        .padding(.horizontal, 14).padding(.vertical, 8)
                                        .background(period == option
                                                    ? OTTheme.accent
                                                    : OTTheme.surfaceContainerHigh)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .otMinTapTarget()
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .padding(.vertical, 2)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                        TextField("Search", text: $query)
                            .font(.poppins(14)).foregroundStyle(.white)
                            .autocorrectionDisabled()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 16)

                    if songs.isEmpty {
                        EmptyPlaceholder(icon: "chart.bar", title: "Playlist is empty",
                                         message: "Play some songs and your top tracks will show up here.")
                    }
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, song in
                        OTListItemFull(song: song, rank: index + 1)
                            .onTapGesture {
                                Task {
                                    await PlayerEngine.shared.play(
                                        songs: visible, startIndex: index)
                                }
                            }
                    }
                    Color.clear.frame(height: 8)
                }
            }
        }
        .navigationTitle("My Top \(maxSize)")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// database.mostPlayedSongs(period.toTimeMillis(), top)
    private var songs: [SongItem] {
        var totals: [String: Int64] = [:]
        for event in events where event.timestamp > period.since {
            totals[event.songId, default: 0] += event.playTime
        }
        return allSongs
            .filter { totals[$0.id] != nil }
            .sorted { (totals[$0.id] ?? 0) > (totals[$1.id] ?? 0) }
            .prefix(maxSize)
            .map { $0.toSongItem(artists: LibraryStore.artists(forSong: $0.id, context: context)) }
    }

    private var visible: [SongItem] { songs.otFiltered(query: query) }

    private func play(shuffle: Bool) {
        Task { await PlayerEngine.shared.play(songs: songs, shuffle: shuffle) }
    }
}

/// AutoPlaylistScreen.kt + AutoPlaylistViewModel ("liked" / "downloaded").
struct AutoPlaylistFullView: View {
    enum Kind { case liked, downloaded }
    var kind: Kind

    @Environment(\.modelContext) private var context
    @Query private var allSongs: [SongEntity]
    @ObservedObject private var downloads = DownloadManager.shared
    @AppStorage(PrefKey.hideExplicit) private var hideExplicit = false
    @State private var sort: OTSongSortFull = .createDate
    @State private var descending = true
    @State private var query = ""
    @State private var isRefreshing = false

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    OTPlaylistHeaderFull(
                        title: kind == .liked ? "Liked" : "Offline",
                        subtitle: "\(songs.count) songs",
                        thumbnails: Array(songs.compactMap(\.thumbnailURL).prefix(4)),
                        onPlay: { play(shuffle: false) },
                        onShuffle: { play(shuffle: true) })

                    OTSortSearchHeaderFull(sort: $sort, descending: $descending, query: $query)

                    if songs.isEmpty {
                        EmptyPlaceholder(
                            icon: kind == .liked ? "heart" : "arrow.down.circle",
                            title: "Playlist is empty")
                    }
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, song in
                        OTListItemFull(song: song)
                            .onTapGesture {
                                Task {
                                    await PlayerEngine.shared.play(
                                        songs: visible, startIndex: index)
                                }
                            }
                            .contextMenu {
                                if kind == .downloaded {
                                    Button(role: .destructive) {
                                        downloads.delete(song.id)
                                    } label: {
                                        Label("Remove download", systemImage: "trash")
                                    }
                                }
                            }
                    }
                    Color.clear.frame(height: 8)
                }
            }
            .refreshable { await refresh() }
        }
        .navigationTitle(kind == .liked ? "Liked" : "Offline")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { downloads.refresh() }
    }

    private var songs: [SongItem] {
        let entities = Dictionary(uniqueKeysWithValues: allSongs.map { ($0.id, $0) })
        var pool: [SongEntity]
        switch kind {
        case .liked:
            pool = allSongs.filter(\.liked)
        case .downloaded:
            pool = allSongs.filter { downloads.downloadedIds.contains($0.id) || $0.isDownloaded }
        }
        if hideExplicit { pool = pool.filter { !$0.explicit } }
        let items = pool.map {
            $0.toSongItem(artists: LibraryStore.artists(forSong: $0.id, context: context))
        }
        return items.otSorted(by: sort, descending: descending, entities: entities)
    }

    private var visible: [SongItem] { songs.otFiltered(query: query) }

    private func play(shuffle: Bool) {
        Task { await PlayerEngine.shared.play(songs: songs, shuffle: shuffle) }
    }

    /// AutoPlaylistViewModel.refresh(): syncLikedSongs for "liked".
    private func refresh() async {
        guard kind == .liked, !isRefreshing else { return }
        isRefreshing = true
        if let page = try? await InnerTube.shared.likedSongs() {
            for song in page.songs {
                let entity = LibraryStore.upsert(song: song, context: context, inLibrary: true)
                entity.liked = true
                if entity.likedDate == nil { entity.likedDate = .now }
            }
            try? context.save()
        }
        isRefreshing = false
    }
}

/// CachePlaylistScreen.kt + CachePlaylistViewModel.
/// Android lists ExoPlayer player-cache songs that are fully cached but not
/// downloaded. iOS has no equivalent stream cache, so this lists played
/// (streamed) songs that are not downloaded; removing one clears its local
/// play history entry point only.
struct CachePlaylistFullView: View {
    @Environment(\.modelContext) private var context
    @Query private var allSongs: [SongEntity]
    @ObservedObject private var downloads = DownloadManager.shared
    @AppStorage(PrefKey.hideExplicit) private var hideExplicit = false
    @State private var sort: OTSongSortFull = .createDate
    @State private var descending = true
    @State private var query = ""

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    OTPlaylistHeaderFull(
                        title: "Cached",
                        subtitle: "\(songs.count) songs",
                        thumbnails: Array(songs.compactMap(\.thumbnailURL).prefix(4)),
                        onPlay: { play(shuffle: false) },
                        onShuffle: { play(shuffle: true) })

                    OTSortSearchHeaderFull(sort: $sort, descending: $descending, query: $query)

                    if songs.isEmpty {
                        EmptyPlaceholder(icon: "internaldrive", title: "Playlist is empty",
                                         message: "Songs you stream will appear here.")
                    } else if visible.isEmpty {
                        EmptyPlaceholder(icon: "magnifyingglass", title: "No results found")
                    }
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, song in
                        OTListItemFull(song: song)
                            .onTapGesture {
                                Task {
                                    await PlayerEngine.shared.play(
                                        songs: visible, startIndex: index)
                                }
                            }
                    }
                    Color.clear.frame(height: 8)
                }
            }
        }
        .navigationTitle("Cached")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { downloads.refresh() }
    }

    private var songs: [SongItem] {
        let entities = Dictionary(uniqueKeysWithValues: allSongs.map { ($0.id, $0) })
        var pool = allSongs.filter {
            $0.totalPlayTime > 0
                && !downloads.downloadedIds.contains($0.id)
                && !$0.isDownloaded
                && $0.localPath == nil
        }
        if hideExplicit { pool = pool.filter { !$0.explicit } }
        let items = pool.map {
            $0.toSongItem(artists: LibraryStore.artists(forSong: $0.id, context: context))
        }
        return items.otSorted(by: sort, descending: descending, entities: entities)
    }

    private var visible: [SongItem] { songs.otFiltered(query: query) }

    private func play(shuffle: Bool) {
        Task { await PlayerEngine.shared.play(songs: songs, shuffle: shuffle) }
    }
}

/// PlaylistSuggestionSection.kt: "You might like" with add-to-playlist,
/// duplicate dialog, refresh suggestions.
struct PlaylistSuggestionsFullSection: View {
    var playlist: PlaylistEntity
    var seedSongs: [SongItem]

    @Environment(\.modelContext) private var context
    @Query private var playlistMaps: [PlaylistSongMap]
    @State private var suggestions: [SongItem] = []
    @State private var isLoading = false
    @State private var duplicateSong: SongItem?
    @State private var toast: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isLoading || !suggestions.isEmpty {
                OTSectionTitle(title: "You might like")
                ForEach(suggestions) { song in
                    HStack(spacing: 0) {
                        OTListItemFull(song: song)
                        Button { add(song) } label: {
                            Image(systemName: "text.badge.plus")
                                .font(.system(size: 17))
                                .foregroundStyle(OTTheme.accent)
                                .otMinTapTarget()
                        }
                        .padding(.trailing, 8)
                    }
                    .onTapGesture {
                        let player = PlayerEngine.shared
                        if player.currentSong?.id == song.id {
                            player.togglePlayPause()
                        } else if let index = suggestions.firstIndex(where: { $0.id == song.id }) {
                            Task { await player.play(songs: suggestions, startIndex: index) }
                        }
                    }
                }
                HStack {
                    Spacer()
                    if isLoading {
                        ProgressView().tint(OTTheme.accent)
                    } else {
                        Button {
                            Task { await load() }
                        } label: {
                            Label("Refresh suggestions", systemImage: "arrow.triangle.2.circlepath")
                                .font(.poppins(14, weight: .medium))
                                .foregroundStyle(OTTheme.accent)
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .frame(minHeight: 44)
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 8)
            }
            if let toast {
                Text(toast)
                    .font(.poppins(13))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 16)
                    .transition(.opacity)
            }
        }
        .task { if suggestions.isEmpty { await load() } }
        .alert("Duplicates", isPresented: Binding(
            get: { duplicateSong != nil },
            set: { if !$0 { duplicateSong = nil } }
        )) {
            Button("Cancel", role: .cancel) { duplicateSong = nil }
            Button("Add anyway") {
                if let song = duplicateSong { insert(song) }
                duplicateSong = nil
            }
        } message: {
            Text("This song is already in the playlist. Add it anyway?")
        }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        var collected: [SongItem] = []
        var seen = Set(seedSongs.map(\.id))
        for seed in seedSongs.shuffled().prefix(3) {
            if let related = try? await InnerTube.shared.next(videoId: seed.id) {
                for song in related where seen.insert(song.id).inserted {
                    collected.append(song)
                }
            }
            if collected.count >= 20 { break }
        }
        suggestions = Array(collected.shuffled().prefix(20))
        isLoading = false
    }

    private func add(_ song: SongItem) {
        let isDuplicate = playlistMaps.contains {
            $0.playlistId == playlist.id && $0.songId == song.id
        }
        if isDuplicate { duplicateSong = song }
        else { insert(song) }
    }

    private func insert(_ song: SongItem) {
        _ = LibraryStore.upsert(song: song, context: context, inLibrary: true)
        let position = playlistMaps.filter { $0.playlistId == playlist.id }.count
        context.insert(PlaylistSongMap(
            playlistId: playlist.id, songId: song.id, position: position))
        if playlist.thumbnailUrl == nil {
            playlist.thumbnailUrl = song.thumbnailURL?.absoluteString
        }
        try? context.save()
        suggestions.removeAll { $0.id == song.id }
        withAnimation { toast = "Added to \(playlist.name)" }
        Task {
            try? await Task.sleep(for: .seconds(2))
            withAnimation { toast = nil }
        }
    }
}
