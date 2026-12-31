import SwiftUI
import SwiftData
import UIKit

// Full port of Android ui/component/*.kt + ui/menu/*.kt (missing pieces):
//   Items.kt (ListItem/GridItem/SongListItem/SongGridItem/Artist*/Album*/Playlist*)
//     -> OTItemListRow / OTItemGridCell / OTCompactSongRow / OTItemSubtitle
//   BottomSheet.kt + BottomSheetMenu.kt + BottomSheetPage.kt + NewMenuComponents.kt
//     -> OTBottomSheetMenu / OTMenuAction / OTMenuHeader
//   Dialog.kt -> OTDialogCard ; CreatePlaylistDialog.kt -> CreatePlaylistDialogView
//   AssignTagsDialog.kt + TagsManagementDialog.kt + TagChip.kt
//     -> AssignTagsDialogView / TagsManagementDialogView / OTTagChip
//   ArtistSeparatorsDialog.kt -> ArtistSeparatorsDialogView
//   LanguageSelector.kt -> LanguageSelectorView
//   ChipsRow.kt -> OTChipsRowFull ; GridMenu.kt -> OTGridMenu
//   SearchBar.kt -> OTSearchBarFull (suggestions UI)
//   shimmer/* -> OTShimmerListPlaceholder / OTShimmerGridPlaceholder
//   EmptyPlaceholder.kt -> OTEmptyStateFull ; SortHeader.kt -> OTSortHeaderFull
//   LiquidGlass.kt -> View.otLiquidGlass() ; DragDrop.kt -> OTDragHandle
//   Preference.kt (skim) -> OTPreferenceRow / OTPreferenceSwitchRow
//   menu/AlbumMenu.kt -> AlbumMenuView ; menu/ArtistMenu.kt -> ArtistMenuView
//   menu/PlaylistMenu.kt -> PlaylistMenuView
//   menu/YouTubeAlbumMenu.kt -> YouTubeAlbumMenuView
//   menu/YouTubeArtistMenu.kt -> YouTubeArtistMenuView
//   menu/YouTubePlaylistMenu.kt -> YouTubePlaylistMenuView
//   menu/YouTubeSongMenu.kt -> YouTubeSongMenuView
//   menu/AddToPlaylistDialog.kt -> AddToPlaylistFullView
//   menu/AddToPlaylistDialogOnline.kt -> AddToPlaylistOnlineView
//   menu/ImportPlaylistDialog.kt -> ImportPlaylistDialogView
//   menu/SelectionSongsMenu.kt -> SelectionSongsMenuView
//   menu/LyricsMenu.kt (skim) -> LyricsMenuFullView
// Dark #050507, accent #ED5564, Poppins, radius 10/24 (OTTheme).

// MARK: - Shared helpers

enum OTMenuToast {
    @MainActor static func show(_ message: String) {
        NotificationCenter.default.post(name: .otMenuToast, object: message)
    }
}

extension Notification.Name {
    static let otMenuToast = Notification.Name("otMenuToast")
}

/// Toast overlay (Android Toast.makeText equivalent used all over ui/menu).
struct OTToastOverlay: ViewModifier {
    @State private var message: String?
    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let message {
                    Text(message)
                        .font(.poppinsScaled(13, weight: .medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(OTTheme.surfaceContainerHigh.opacity(0.95))
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .padding(.horizontal, 20)
                        .padding(.bottom, 110)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .otMenuToast)) { note in
                guard let text = note.object as? String else { return }
                withAnimation { message = text }
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    withAnimation { if message == text { message = nil } }
                }
            }
    }
}

extension View {
    func otToast() -> some View { modifier(OTToastOverlay()) }

    /// LiquidGlass.kt: glass pill/card with blur + hairline outline.
    func otLiquidGlass(cornerRadius: CGFloat = 24) -> some View {
        self
            .background(.ultraThinMaterial.opacity(0.85))
            .background(OTTheme.surfaceContainer.opacity(0.72))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius)
                .stroke(OTTheme.outline.opacity(0.5), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.4), radius: 14, y: 5)
    }
}

/// DragDrop.kt drag handle.
struct OTDragHandle: View {
    var body: some View {
        Capsule().fill(Color.white.opacity(0.35))
            .frame(width: 36, height: 4)
            .padding(.vertical, 8)
    }
}

// MARK: - Items.kt variants

enum OTItemSubtitle {
    static func text(for item: YTItem) -> String {
        switch item {
        case .song(let s):
            var parts = ["Song"]
            if !s.artistNames.isEmpty { parts.append(s.artistNames) }
            if !s.durationText.isEmpty { parts.append(s.durationText) }
            return parts.joined(separator: " • ")
        case .album(let a):
            var parts = ["Album"]
            if let year = a.year { parts.append(String(year)) }
            let artists = a.artists.map(\.name).joined(separator: ", ")
            if !artists.isEmpty { parts.append(artists) }
            return parts.joined(separator: " • ")
        case .artist(let a):
            return a.subscriberCountText.map { "Artist • \($0)" } ?? "Artist"
        case .playlist(let p):
            var parts = ["Playlist"]
            if let author = p.author?.name { parts.append(author) }
            if let count = p.songCountText { parts.append(count) }
            return parts.joined(separator: " • ")
        }
    }
}

struct OTExplicitBadge: View {
    var body: some View {
        Text("E").font(.poppinsScaled(9, weight: .bold))
            .padding(.horizontal, 3).padding(.vertical, 1)
            .background(Color.white.opacity(0.25))
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

/// Items.kt ListItem (64pt row, 48 thumb radius 10, artist = circle).
struct OTItemListRow: View {
    var item: YTItem
    var isPlaying: Bool = false
    var trailingText: String?
    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(url: item.thumbnailURL, size: OTTheme.listThumbnailSize,
                        cornerRadius: isArtist ? OTTheme.listThumbnailSize / 2
                                               : OTTheme.thumbnailCornerRadius)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if isExplicit { OTExplicitBadge().fixedSize() }
                    Text(item.title).font(.poppinsScaled(15, weight: .medium)).lineLimit(1)
                        .foregroundStyle(isPlaying ? OTTheme.accent : .white)
                }
                Text(OTItemSubtitle.text(for: item))
                    .font(.poppinsScaled(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                    .lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            if isPlaying {
                Image(systemName: "waveform").foregroundStyle(OTTheme.accent)
                    .fixedSize()
            }
            if let trailingText {
                Text(trailingText).font(.poppinsScaled(12)).foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .padding(.vertical, 6)
        // minHeight, not height: row grows with Dynamic Type.
        .frame(minHeight: OTTheme.listItemHeight)
        .contentShape(Rectangle())
    }
    private var isArtist: Bool { if case .artist = item { return true }; return false }
    private var isExplicit: Bool {
        switch item {
        case .song(let s): return s.explicit
        case .album(let a): return a.explicit
        default: return false
        }
    }
}

/// Items.kt GridItem (128 thumb, radius 8, artist = circle).
struct OTItemGridCell: View {
    var item: YTItem
    var width: CGFloat = OTTheme.gridThumbnailHeight
    /// In a LazyVGrid the artwork fills the adaptive column (128 fixed
    /// overflowed 123pt Pro Max columns and wasted 164pt SE columns).
    /// Set false for fixed-width carousel use.
    var fillsColumn: Bool = true
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if fillsColumn {
                ArtworkView(url: item.thumbnailURL, size: width,
                            cornerRadius: isArtist ? 999
                                                   : OTTheme.gridThumbnailCornerRadius,
                            fillsWidth: true)
            } else {
                ArtworkView(url: item.thumbnailURL, size: width,
                            cornerRadius: isArtist ? width / 2
                                                   : OTTheme.gridThumbnailCornerRadius)
            }
            HStack(spacing: 4) {
                if isExplicit { OTExplicitBadge().fixedSize() }
                Text(item.title).font(.poppinsScaled(14, weight: .medium))
                    .lineLimit(2, reservesSpace: true)
                    .foregroundStyle(.white)
            }
            Text(OTItemSubtitle.text(for: item))
                .font(.poppinsScaled(12)).foregroundStyle(OTTheme.onSurfaceVariant)
                .lineLimit(1)
        }
        .frame(maxWidth: fillsColumn ? .infinity : width, alignment: .leading)
    }
    private var isArtist: Bool { if case .artist = item { return true }; return false }
    private var isExplicit: Bool {
        switch item {
        case .song(let s): return s.explicit
        case .album(let a): return a.explicit
        default: return false
        }
    }
}

/// Compact song row (Items.kt dense variant / queue & quick-picks rows).
struct OTCompactSongRow: View {
    var song: SongItem
    var index: Int?
    var isPlaying: Bool = false
    var body: some View {
        HStack(spacing: 10) {
            if let index {
                Text("\(index + 1)").font(.poppinsScaled(13, weight: .medium))
                    .foregroundStyle(isPlaying ? OTTheme.accent : .secondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minWidth: 24)
            }
            ArtworkView(url: song.thumbnailURL, size: 40,
                        cornerRadius: OTTheme.gridThumbnailCornerRadius)
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title).font(.poppinsScaled(14, weight: .medium)).lineLimit(1)
                    .foregroundStyle(isPlaying ? OTTheme.accent : .white)
                Text(song.artistNames).font(.poppinsScaled(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            if !song.durationText.isEmpty {
                Text(song.durationText).font(.poppinsScaled(12)).foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// Navigation/tap wrapper for any YTItem with long-press menu sheet.
struct OTItemRowWithMenu: View {
    var item: YTItem
    @State private var showMenu = false
    var body: some View {
        Group {
            switch item {
            case .song(let song):
                OTItemListRow(item: item)
                    .onTapGesture { Task { await PlayerEngine.shared.playRadio(from: song) } }
            case .album(let album):
                NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: {
                    OTItemListRow(item: item)
                }.buttonStyle(.plain)
            case .artist(let artist):
                NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: {
                    OTItemListRow(item: item)
                }.buttonStyle(.plain)
            case .playlist(let playlist):
                NavigationLink { PlaylistView(browseId: playlist.id, title: playlist.title) } label: {
                    OTItemListRow(item: item)
                }.buttonStyle(.plain)
            }
        }
        .onLongPressGesture { showMenu = true }
        .sheet(isPresented: $showMenu) { OTItemMenuSheet(item: item) }
    }
}

struct OTItemMenuSheet: View {
    var item: YTItem
    var body: some View {
        switch item {
        case .song(let song): YouTubeSongMenuView(song: song)
        case .album(let album): YouTubeAlbumMenuView(album: album)
        case .artist(let artist): YouTubeArtistMenuView(artist: artist)
        case .playlist(let playlist): YouTubePlaylistMenuView(playlist: playlist)
        }
    }
}

// MARK: - BottomSheetMenu.kt

struct OTMenuAction: Identifiable {
    var id = UUID()
    var title: String
    var icon: String
    var destructive: Bool = false
    var action: () -> Void
}

struct OTMenuHeader: View {
    var title: String
    var subtitle: String = ""
    var thumbnailURL: URL?
    var isArtist: Bool = false
    var body: some View {
        HStack(spacing: 14) {
            ArtworkView(url: thumbnailURL, size: 64,
                        cornerRadius: isArtist ? 32 : OTTheme.thumbnailCornerRadius)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.poppinsScaled(17, weight: .semibold))
                    .foregroundStyle(.white).lineLimit(2)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.poppinsScaled(13))
                        .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }
}

/// Bottom-sheet menu scaffold: drag handle, header, action rows, dark sheet.
struct OTBottomSheetMenu: View {
    var header: OTMenuHeader?
    var actions: [OTMenuAction]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            OTDragHandle()
            if let header {
                header
                Divider().overlay(OTTheme.outline.opacity(0.4))
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(actions) { action in
                        Button {
                            dismiss()
                            action.action()
                        } label: {
                            HStack(spacing: 16) {
                                Image(systemName: action.icon)
                                    .font(.system(size: 18))
                                    .frame(width: 26)
                                Text(action.title).font(.poppinsScaled(15))
                                    .lineLimit(2).multilineTextAlignment(.leading)
                                    .layoutPriority(1)
                                Spacer(minLength: 8)
                            }
                            .foregroundStyle(action.destructive ? Color.red : .white)
                            .padding(.horizontal, 20).padding(.vertical, 10)
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(OTTheme.surfaceContainer)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(24)
    }
}

/// GridMenu.kt: icon grid used in player/more menus.
struct OTGridMenu: View {
    var actions: [OTMenuAction]
    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .body) private var cellMinimum: CGFloat = 84
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: min(cellMinimum, 120)),
                                     spacing: 12)], spacing: 12) {
            ForEach(actions) { action in
                Button {
                    dismiss()
                    action.action()
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: action.icon).font(.system(size: 22))
                        Text(action.title).font(.poppinsScaled(11, weight: .medium))
                            .lineLimit(2).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(action.destructive ? Color.red : .white)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity).frame(minHeight: 84)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
    }
}

// MARK: - ChipsRow.kt / SortHeader.kt / Preference.kt

struct OTChipsRowFull: View {
    var titles: [String]
    @Binding var selected: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(titles, id: \.self) { title in
                    let isSelected = selected == title
                    Button { selected = title } label: {
                        Text(title).font(.poppinsScaled(13, weight: .medium))
                            .lineLimit(1)
                            .foregroundStyle(isSelected ? .white : OTTheme.onSurfaceVariant)
                            .padding(.horizontal, 14).frame(minHeight: 40)
                            .background(isSelected ? OTTheme.accent : OTTheme.surfaceContainerHigh)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

struct OTSortHeaderFull: View {
    var options: [String]
    @Binding var sortBy: String
    @Binding var descending: Bool
    @Binding var isGrid: Bool
    var body: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(options, id: \.self) { option in
                    Button {
                        sortBy = option
                    } label: {
                        Label(option, systemImage: sortBy == option ? "checkmark" : "")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down").fixedSize()
                    Text(sortBy).font(.poppinsScaled(13, weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(OTTheme.surfaceContainerHigh).clipShape(Capsule())
            }
            Button { descending.toggle() } label: {
                Image(systemName: descending ? "arrow.down" : "arrow.up")
                    .foregroundStyle(.white)
                    .otMinTapTarget()
                    .background(OTTheme.surfaceContainerHigh).clipShape(Circle())
            }
            Spacer(minLength: 8)
            Button { isGrid.toggle() } label: {
                Image(systemName: isGrid ? "list.bullet" : "square.grid.2x2")
                    .foregroundStyle(.white)
                    .otMinTapTarget()
                    .background(OTTheme.surfaceContainerHigh).clipShape(Circle())
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
}

struct OTPreferenceRow: View {
    var icon: String
    var title: String
    var subtitle: String = ""
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 18))
                .foregroundStyle(OTTheme.onSurfaceVariant).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppinsScaled(15)).foregroundStyle(.white)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.poppinsScaled(12)).foregroundStyle(.secondary)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                .fixedSize()
        }
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

struct OTPreferenceSwitchRow: View {
    var icon: String
    var title: String
    var subtitle: String = ""
    @Binding var isOn: Bool
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 18))
                .foregroundStyle(OTTheme.onSurfaceVariant).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.poppinsScaled(15)).foregroundStyle(.white)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.poppinsScaled(12)).foregroundStyle(.secondary)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn).labelsHidden().tint(OTTheme.accent)
                .frame(minHeight: 44)
        }
        .padding(.vertical, 6)
        .frame(minHeight: 52)
    }
}

// MARK: - shimmer/* + EmptyPlaceholder.kt

struct OTShimmerPlaceholderBlock: View {
    var width: CGFloat?
    var height: CGFloat
    var cornerRadius: CGFloat = 8
    @State private var phase: CGFloat = -1
    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(OTTheme.surfaceContainerHigh)
            .frame(maxWidth: width ?? .infinity, minHeight: height, maxHeight: height)
            .overlay(
                LinearGradient(colors: [.clear, Color.white.opacity(0.08), .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .offset(x: phase * 220)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            )
            .clipped()
            .onAppear {
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}

struct OTShimmerListPlaceholder: View {
    var rows: Int = 8
    var body: some View {
        VStack(spacing: 14) {
            ForEach(0..<rows, id: \.self) { _ in
                HStack(spacing: 12) {
                    OTShimmerPlaceholderBlock(width: 48, height: 48, cornerRadius: 10)
                        .frame(width: 48)
                    VStack(alignment: .leading, spacing: 6) {
                        OTShimmerPlaceholderBlock(width: 180, height: 14)
                        OTShimmerPlaceholderBlock(width: 120, height: 12)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
    }
}

struct OTShimmerGridPlaceholder: View {
    var count: Int = 6
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 14)], spacing: 18) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 6) {
                    // Square block fills the adaptive column.
                    Color.clear.aspectRatio(1, contentMode: .fit)
                        .overlay {
                            OTShimmerPlaceholderBlock(width: nil, height: 400,
                                                      cornerRadius: 8)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    OTShimmerPlaceholderBlock(width: 110, height: 14)
                    OTShimmerPlaceholderBlock(width: 80, height: 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
    }
}

struct OTEmptyStateFull: View {
    var icon: String = "music.note"
    var title: String
    var message: String = ""
    var actionTitle: String?
    var action: (() -> Void)?
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 48))
                .foregroundStyle(OTTheme.onSurfaceVariant)
            Text(title).font(.poppinsScaled(17, weight: .semibold)).foregroundStyle(.white)
                .multilineTextAlignment(.center)
            if !message.isEmpty {
                Text(message).font(.poppinsScaled(13)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.poppinsScaled(14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20).frame(minHeight: 44)
                    .background(OTTheme.accent).clipShape(Capsule())
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Dialog.kt / CreatePlaylistDialog.kt

struct OTDialogCard<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    var body: some View {
        // Scrolls in landscape / at accessibility sizes instead of the
        // card overflowing the screen height; centred when it fits.
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer(minLength: 20)
                    VStack(alignment: .leading, spacing: 16) {
                        Text(title).font(.poppinsScaled(19, weight: .semibold))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                        content
                    }
                    .padding(22)
                    .frame(maxWidth: 560, alignment: .leading)
                    .background(OTTheme.surfaceContainerHigh)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .padding(.horizontal, 20)
                    Spacer(minLength: 20)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geo.size.height)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.55).ignoresSafeArea())
    }
}

struct CreatePlaylistDialogView: View {
    var initialSongs: [SongItem] = []
    var onCreate: ((PlaylistEntity) -> Void)?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var alsoOnline = false
    @State private var privacy = "PRIVATE"
    @State private var creating = false

    var body: some View {
        OTDialogCard(title: "Create playlist") {
            TextField("Playlist name", text: $name)
                .font(.poppinsScaled(15)).foregroundStyle(.white)
                .padding(12)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            Toggle("Also create on YouTube Music", isOn: $alsoOnline)
                .font(.poppinsScaled(14)).foregroundStyle(.white).tint(OTTheme.accent)
            if alsoOnline {
                Picker("Privacy", selection: $privacy) {
                    Text("Private").tag("PRIVATE")
                    Text("Public").tag("PUBLIC")
                    Text("Unlisted").tag("UNLISTED")
                }
                .pickerStyle(.segmented)
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button("Cancel") { dismiss() }
                    .font(.poppinsScaled(14, weight: .medium)).foregroundStyle(.secondary)
                    .frame(minHeight: 44)
                Button(creating ? "Creating…" : "Create") { Task { await create() } }
                    .font(.poppinsScaled(14, weight: .semibold)).foregroundStyle(OTTheme.accent)
                    .lineLimit(1)
                    .frame(minHeight: 44)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || creating)
                    .padding(.leading, 10)
            }
        }
        .presentationBackground(.clear)
    }

    private func create() async {
        creating = true
        let playlist = PlaylistEntity(name: name.trimmingCharacters(in: .whitespaces))
        context.insert(playlist)
        for (index, song) in initialSongs.enumerated() {
            _ = LibraryStore.upsert(song: song, context: context, inLibrary: true)
            context.insert(PlaylistSongMap(playlistId: playlist.id,
                                           songId: song.id, position: index))
        }
        if playlist.thumbnailUrl == nil {
            playlist.thumbnailUrl = initialSongs.first?.thumbnailURL?.absoluteString
        }
        try? context.save()
        if !initialSongs.isEmpty {
            Task { @MainActor in
                for song in initialSongs { await DownloadManager.shared.download(song) }
            }
        }
        if alsoOnline {
            if let onlineId = try? await InnerTube.shared.createPlaylist(
                title: playlist.name, privacyStatus: privacy,
                videoIds: initialSongs.map(\.id)) {
                playlist.browseId = "VL" + onlineId
                try? context.save()
            }
        }
        creating = false
        onCreate?(playlist)
        OTMenuToast.show("Playlist created")
        dismiss()
    }
}

// MARK: - AssignTagsDialog.kt / TagsManagementDialog.kt / TagChip.kt

struct OTTagChip: View {
    var name: String
    var selected: Bool = false
    var onTap: (() -> Void)?
    var body: some View {
        Button { onTap?() } label: {
            HStack(spacing: 5) {
                Image(systemName: "tag.fill").font(.system(size: 10)).fixedSize()
                Text(name).font(.poppinsScaled(12, weight: .medium)).lineLimit(1)
                if selected { Image(systemName: "checkmark").font(.system(size: 10)).fixedSize() }
            }
            .foregroundStyle(selected ? .white : OTTheme.onSurfaceVariant)
            .padding(.horizontal, 11).frame(minHeight: 38)
            .frame(maxWidth: 280, alignment: .leading)
            .background(selected ? OTTheme.accent : OTTheme.surfaceContainerHigh)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Tag assignment is stored in UserDefaults (playlistId -> [tagId]) since the
/// SwiftData schema has TagEntity but no playlist-tag join entity yet.
enum OTPlaylistTags {
    static func tagIds(for playlistId: String) -> [String] {
        UserDefaults.standard.stringArray(forKey: "playlistTags.\(playlistId)") ?? []
    }
    static func setTagIds(_ ids: [String], for playlistId: String) {
        UserDefaults.standard.set(ids, forKey: "playlistTags.\(playlistId)")
    }
}

struct AssignTagsDialogView: View {
    var playlist: PlaylistEntity
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TagEntity.name) private var tags: [TagEntity]
    @State private var selected: Set<String> = []
    @State private var newTag = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Tags for \(playlist.name)") {
                    if tags.isEmpty {
                        Text("No tags yet — create one below.")
                            .font(.poppinsScaled(13)).foregroundStyle(.secondary)
                    }
                    ForEach(tags) { tag in
                        Button {
                            if selected.contains(tag.id) { selected.remove(tag.id) }
                            else { selected.insert(tag.id) }
                        } label: {
                            HStack {
                                OTTagChip(name: tag.name, selected: selected.contains(tag.id))
                                Spacer()
                                if selected.contains(tag.id) {
                                    Image(systemName: "checkmark").foregroundStyle(OTTheme.accent)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section("New tag") {
                    HStack {
                        TextField("Tag name", text: $newTag).font(.poppinsScaled(14))
                        Button("Add") {
                            let trimmed = newTag.trimmingCharacters(in: .whitespaces)
                            guard !trimmed.isEmpty else { return }
                            let tag = TagEntity(name: trimmed)
                            context.insert(tag)
                            try? context.save()
                            selected.insert(tag.id)
                            newTag = ""
                        }
                        .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Assign tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        OTPlaylistTags.setTagIds(Array(selected), for: playlist.id)
                        OTMenuToast.show("Tags saved")
                        dismiss()
                    }
                }
            }
            .onAppear { selected = Set(OTPlaylistTags.tagIds(for: playlist.id)) }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

struct TagsManagementDialogView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TagEntity.name) private var tags: [TagEntity]
    @State private var newTag = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New tag", text: $newTag).font(.poppinsScaled(14))
                        Button("Create") {
                            let trimmed = newTag.trimmingCharacters(in: .whitespaces)
                            guard !trimmed.isEmpty else { return }
                            context.insert(TagEntity(name: trimmed))
                            try? context.save()
                            newTag = ""
                        }
                        .disabled(newTag.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("All tags") {
                    if tags.isEmpty {
                        OTEmptyStateFull(icon: "tag", title: "No tags",
                                         message: "Tags help organize your playlists.")
                    }
                    ForEach(tags) { tag in
                        OTTagChip(name: tag.name)
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(tags[i]) }
                        try? context.save()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Manage tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - ArtistSeparatorsDialog.kt

struct ArtistSeparatorsDialogView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var separators: [String] = []
    @State private var newSymbol = ""
    private let defaults = [",", "&", "feat.", "ft.", "x", "/", "•"]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Symbols used to split multiple artists in song titles.")
                        .font(.poppinsScaled(13)).foregroundStyle(.secondary)
                }
                Section("Separators") {
                    ForEach(separators, id: \.self) { symbol in
                        HStack {
                            Text(symbol.isEmpty ? "(space)" : symbol).font(.poppinsScaled(15))
                            Spacer()
                            Button(role: .destructive) {
                                separators.removeAll { $0 == symbol }
                            } label: { Image(systemName: "trash") }
                        }
                    }
                    HStack {
                        TextField("New symbol", text: $newSymbol).font(.poppinsScaled(14))
                        Button("Add") {
                            let trimmed = newSymbol.trimmingCharacters(in: .whitespaces)
                            guard !trimmed.isEmpty, !separators.contains(trimmed) else { return }
                            separators.append(trimmed)
                            newSymbol = ""
                        }
                    }
                    Button("Reset to defaults") { separators = defaults }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Artist separators")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        UserDefaults.standard.set(separators.joined(separator: "|"),
                                                  forKey: "artistSeparators")
                        OTMenuToast.show("Separators saved")
                        dismiss()
                    }
                }
            }
            .onAppear {
                let saved = Prefs.string("artistSeparators")
                separators = saved.isEmpty ? defaults
                    : saved.split(separator: "|").map(String.init)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - LanguageSelector.kt

struct LanguageSelectorView: View {
    var title: String = "Language"
    var preferenceKey: String = PrefKey.contentLanguage
    @Environment(\.dismiss) private var dismiss
    @State private var selected = ""
    @State private var search = ""

    private let languages: [(code: String, name: String)] = [
        ("en", "English"), ("hi", "Hindi"), ("bn", "Bengali"), ("ta", "Tamil"),
        ("te", "Telugu"), ("mr", "Marathi"), ("gu", "Gujarati"), ("kn", "Kannada"),
        ("ml", "Malayalam"), ("pa", "Punjabi"), ("ur", "Urdu"), ("es", "Spanish"),
        ("fr", "French"), ("de", "German"), ("pt", "Portuguese"), ("ru", "Russian"),
        ("ja", "Japanese"), ("ko", "Korean"), ("zh-CN", "Chinese (Simplified)"),
        ("ar", "Arabic"), ("it", "Italian"), ("nl", "Dutch"), ("tr", "Turkish"),
        ("pl", "Polish"), ("id", "Indonesian"), ("vi", "Vietnamese"), ("th", "Thai"),
    ]

    var body: some View {
        NavigationStack {
            List(filtered, id: \.code) { language in
                Button {
                    selected = language.code
                    UserDefaults.standard.set(language.code, forKey: preferenceKey)
                    OTMenuToast.show("Language: \(language.name)")
                    dismiss()
                } label: {
                    HStack(spacing: 8) {
                        Text(language.name).font(.poppinsScaled(15)).foregroundStyle(.white)
                            .lineLimit(1).layoutPriority(1)
                        Spacer(minLength: 8)
                        Text(language.code).font(.poppinsScaled(12)).foregroundStyle(.secondary)
                            .fixedSize()
                        if selected == language.code {
                            Image(systemName: "checkmark").foregroundStyle(OTTheme.accent)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .searchable(text: $search, prompt: "Search language")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear { selected = Prefs.string(preferenceKey, "en") }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var filtered: [(code: String, name: String)] {
        search.isEmpty ? languages
            : languages.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }
}

// MARK: - SearchBar.kt (with suggestions UI)

struct OTSearchBarFull: View {
    @Binding var query: String
    var placeholder: String = "Search songs, albums, artists…"
    var onSubmit: (String) -> Void
    @State private var suggestions: [String] = []
    @State private var suggestionTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                TextField(placeholder, text: $query)
                    .font(.poppinsScaled(15)).foregroundStyle(.white)
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit { submit(query) }
                if !query.isEmpty {
                    Button {
                        query = ""
                        suggestions = []
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            .otMinTapTarget()
                    }
                }
            }
            .padding(.leading, 16).padding(.trailing, 4)
            .frame(minHeight: 52)
            .background(OTTheme.surfaceContainerHigh)
            .clipShape(Capsule())
            .padding(.horizontal, 16)

            if focused && !suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button { submit(suggestion) } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(.secondary).fixedSize()
                                Text(suggestion).font(.poppinsScaled(14))
                                    .foregroundStyle(.white).lineLimit(1)
                                    .layoutPriority(1)
                                Spacer(minLength: 8)
                                Button {
                                    query = suggestion
                                } label: {
                                    Image(systemName: "arrow.up.left")
                                        .foregroundStyle(.secondary)
                                        .otMinTapTarget()
                                }
                            }
                            .padding(.leading, 20).padding(.trailing, 6)
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16).padding(.top, 8)
            }
        }
        .onChange(of: query) { _, newValue in
            suggestionTask?.cancel()
            guard !newValue.trimmingCharacters(in: .whitespaces).isEmpty else {
                suggestions = []
                return
            }
            suggestionTask = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                suggestions = (try? await InnerTube.shared.searchSuggestions(query: newValue)) ?? []
            }
        }
    }

    private func submit(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        query = trimmed
        suggestions = []
        focused = false
        onSubmit(trimmed)
    }
}

// MARK: - Menu helpers (shared by ui/menu/*)

@MainActor enum OTMenuActions {
    static func playSongs(_ songs: [SongItem], shuffle: Bool = false) {
        guard !songs.isEmpty else { OTMenuToast.show("No songs"); return }
        Task { await PlayerEngine.shared.play(songs: songs, shuffle: shuffle) }
    }
    static func playNext(_ songs: [SongItem]) {
        songs.reversed().forEach { PlayerEngine.shared.playNext($0) }
        OTMenuToast.show("Playing next")
    }
    static func addToQueue(_ songs: [SongItem]) {
        songs.forEach { PlayerEngine.shared.addToQueue($0) }
        OTMenuToast.show("Added to queue")
    }
    static func downloadAll(_ songs: [SongItem]) {
        Task {
            for song in songs { await DownloadManager.shared.download(song) }
        }
        OTMenuToast.show("Downloading \(songs.count) songs")
    }
    static func shareURL(_ urlString: String) -> URL {
        URL(string: urlString) ?? URL(string: "https://music.youtube.com")!
    }
    static func bookmarkAlbum(_ album: AlbumItem, context: ModelContext) {
        let id = album.id
        let existing = try? context.fetch(FetchDescriptor<AlbumEntity>(
            predicate: #Predicate { $0.id == id })).first
        if let existing {
            existing.bookmarkedAt = existing.bookmarkedAt == nil ? .now : nil
            OTMenuToast.show(existing.bookmarkedAt == nil ? "Removed from library" : "Added to library")
        } else {
            context.insert(AlbumEntity(id: id, title: album.title, year: album.year,
                                       thumbnailUrl: album.thumbnailURL?.absoluteString,
                                       bookmarkedAt: .now))
            OTMenuToast.show("Added to library")
        }
        try? context.save()
    }
    static func bookmarkArtist(_ artist: ArtistItem, context: ModelContext) {
        let id = artist.id
        let existing = try? context.fetch(FetchDescriptor<ArtistEntity>(
            predicate: #Predicate { $0.id == id })).first
        if let existing {
            existing.bookmarkedAt = existing.bookmarkedAt == nil ? .now : nil
            OTMenuToast.show(existing.bookmarkedAt == nil ? "Unfollowed" : "Following")
        } else {
            context.insert(ArtistEntity(id: id, name: artist.name,
                                        thumbnailUrl: artist.thumbnailURL?.absoluteString,
                                        channelId: id, bookmarkedAt: .now))
            OTMenuToast.show("Following")
        }
        try? context.save()
    }
    static func bookmarkPlaylist(_ playlist: PlaylistItem, context: ModelContext) {
        let id = playlist.id
        let existing = try? context.fetch(FetchDescriptor<PlaylistEntity>(
            predicate: #Predicate { $0.id == id })).first
        if let existing {
            existing.bookmarkedAt = existing.bookmarkedAt == nil ? .now : nil
            OTMenuToast.show(existing.bookmarkedAt == nil ? "Removed from library" : "Added to library")
        } else {
            context.insert(PlaylistEntity(id: id, name: playlist.title, browseId: id,
                                          thumbnailUrl: playlist.thumbnailURL?.absoluteString,
                                          isEditable: false, bookmarkedAt: .now))
            OTMenuToast.show("Added to library")
        }
        try? context.save()
    }
}

// MARK: - menu/AlbumMenu.kt + YouTubeAlbumMenu.kt

struct AlbumMenuView: View {
    var album: AlbumItem
    var songs: [SongItem] = []
    @Environment(\.modelContext) private var context
    @State private var loadedSongs: [SongItem] = []
    @State private var showAddToPlaylist = false

    private var effectiveSongs: [SongItem] { songs.isEmpty ? loadedSongs : songs }

    var body: some View {
        OTBottomSheetMenu(
            header: OTMenuHeader(
                title: album.title,
                subtitle: OTItemSubtitle.text(for: .album(album)),
                thumbnailURL: album.thumbnailURL),
            actions: [
                OTMenuAction(title: "Play", icon: "play.fill") {
                    withSongs { OTMenuActions.playSongs($0) }
                },
                OTMenuAction(title: "Shuffle", icon: "shuffle") {
                    withSongs { OTMenuActions.playSongs($0, shuffle: true) }
                },
                OTMenuAction(title: "Play next", icon: "text.line.first.and.arrowtriangle.forward") {
                    withSongs { OTMenuActions.playNext($0) }
                },
                OTMenuAction(title: "Add to queue", icon: "text.append") {
                    withSongs { OTMenuActions.addToQueue($0) }
                },
                OTMenuAction(title: "Add to playlist", icon: "music.note.list") {
                    showAddToPlaylist = true
                },
                OTMenuAction(title: "Download", icon: "arrow.down.circle") {
                    withSongs { OTMenuActions.downloadAll($0) }
                },
                OTMenuAction(title: "Add to library", icon: "bookmark") {
                    OTMenuActions.bookmarkAlbum(album, context: context)
                },
                OTMenuAction(title: "Share", icon: "square.and.arrow.up") {
                    OTMenuToast.show("https://music.youtube.com/browse/\(album.id)")
                },
            ])
        .sheet(isPresented: $showAddToPlaylist) {
            AddToPlaylistFullView(songs: effectiveSongs)
        }
        .task {
            if songs.isEmpty, let page = try? await InnerTube.shared.album(browseId: album.id) {
                loadedSongs = page.songs
            }
        }
    }

    private func withSongs(_ action: @escaping ([SongItem]) -> Void) {
        if !effectiveSongs.isEmpty { action(effectiveSongs); return }
        Task {
            if let page = try? await InnerTube.shared.album(browseId: album.id) {
                action(page.songs)
            } else { OTMenuToast.show("Couldn't load album") }
        }
    }
}

struct YouTubeAlbumMenuView: View {
    var album: AlbumItem
    var body: some View { AlbumMenuView(album: album) }
}

// MARK: - menu/ArtistMenu.kt + YouTubeArtistMenu.kt

struct ArtistMenuView: View {
    var artist: ArtistItem
    @Environment(\.modelContext) private var context
    @State private var subscribed = false

    var body: some View {
        OTBottomSheetMenu(
            header: OTMenuHeader(
                title: artist.name,
                subtitle: OTItemSubtitle.text(for: .artist(artist)),
                thumbnailURL: artist.thumbnailURL, isArtist: true),
            actions: [
                OTMenuAction(title: subscribed ? "Unsubscribe" : "Subscribe",
                             icon: subscribed ? "bell.slash" : "bell") {
                    subscribed.toggle()
                    Task {
                        try? await InnerTube.shared.subscribeChannel(
                            channelId: artist.id, subscribe: subscribed)
                    }
                    OTMenuActions.bookmarkArtist(artist, context: context)
                },
                OTMenuAction(title: "Play radio", icon: "dot.radiowaves.left.and.right") {
                    Task {
                        if let page = try? await InnerTube.shared.artist(browseId: artist.id),
                           let first = page.sections.flatMap(\.items).first,
                           case .song(let song) = first {
                            await PlayerEngine.shared.playRadio(from: song)
                        } else { OTMenuToast.show("No songs found") }
                    }
                },
                OTMenuAction(title: "Shuffle play", icon: "shuffle") {
                    Task {
                        if let page = try? await InnerTube.shared.artist(browseId: artist.id) {
                            let songs = page.sections.flatMap(\.items).compactMap {
                                item -> SongItem? in
                                if case .song(let s) = item { return s }
                                return nil
                            }
                            OTMenuActions.playSongs(songs, shuffle: true)
                        }
                    }
                },
                OTMenuAction(title: "Share", icon: "square.and.arrow.up") {
                    OTMenuToast.show("https://music.youtube.com/channel/\(artist.id)")
                },
            ])
    }
}

struct YouTubeArtistMenuView: View {
    var artist: ArtistItem
    var body: some View { ArtistMenuView(artist: artist) }
}

// MARK: - menu/PlaylistMenu.kt + YouTubePlaylistMenu.kt

struct PlaylistMenuView: View {
    var playlist: PlaylistItem
    var songs: [SongItem] = []
    @Environment(\.modelContext) private var context
    @State private var loadedSongs: [SongItem] = []
    @State private var showAddToPlaylist = false
    @State private var showRename = false
    @State private var newName = ""

    private var effectiveSongs: [SongItem] { songs.isEmpty ? loadedSongs : songs }
    private var isOnline: Bool {
        playlist.id.hasPrefix("VL") || playlist.id.hasPrefix("PL") || playlist.id.hasPrefix("RD")
    }

    var body: some View {
        OTBottomSheetMenu(
            header: OTMenuHeader(
                title: playlist.title,
                subtitle: OTItemSubtitle.text(for: .playlist(playlist)),
                thumbnailURL: playlist.thumbnailURL),
            actions: actions)
        .sheet(isPresented: $showAddToPlaylist) {
            AddToPlaylistFullView(songs: effectiveSongs)
        }
        .alert("Rename playlist", isPresented: $showRename) {
            TextField("Name", text: $newName)
            Button("Rename") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                Task {
                    try? await InnerTube.shared.renamePlaylist(
                        playlistId: playlist.id, name: name)
                    OTMenuToast.show("Renamed")
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .task {
            if songs.isEmpty, isOnline,
               let page = try? await InnerTube.shared.playlist(browseId: playlist.id) {
                loadedSongs = page.songs
            }
        }
    }

    private var actions: [OTMenuAction] {
        var list: [OTMenuAction] = [
            OTMenuAction(title: "Play", icon: "play.fill") {
                withSongs { OTMenuActions.playSongs($0) }
            },
            OTMenuAction(title: "Shuffle", icon: "shuffle") {
                withSongs { OTMenuActions.playSongs($0, shuffle: true) }
            },
            OTMenuAction(title: "Play next", icon: "text.line.first.and.arrowtriangle.forward") {
                withSongs { OTMenuActions.playNext($0) }
            },
            OTMenuAction(title: "Add to queue", icon: "text.append") {
                withSongs { OTMenuActions.addToQueue($0) }
            },
            OTMenuAction(title: "Add to playlist", icon: "music.note.list") {
                showAddToPlaylist = true
            },
            OTMenuAction(title: "Download", icon: "arrow.down.circle") {
                withSongs { OTMenuActions.downloadAll($0) }
            },
            OTMenuAction(title: "Add to library", icon: "bookmark") {
                OTMenuActions.bookmarkPlaylist(playlist, context: context)
            },
            OTMenuAction(title: "Like playlist", icon: "heart") {
                Task {
                    try? await InnerTube.shared.likePlaylist(
                        playlistId: playlist.id, like: true)
                    OTMenuToast.show("Liked")
                }
            },
            OTMenuAction(title: "Share", icon: "square.and.arrow.up") {
                let id = playlist.id.hasPrefix("VL") ? String(playlist.id.dropFirst(2)) : playlist.id
                OTMenuToast.show("https://music.youtube.com/playlist?list=\(id)")
            },
        ]
        if playlist.isEditable {
            list.append(OTMenuAction(title: "Rename", icon: "pencil") {
                newName = playlist.title
                showRename = true
            })
            list.append(OTMenuAction(title: "Delete playlist", icon: "trash",
                                     destructive: true) {
                Task {
                    try? await InnerTube.shared.deletePlaylist(playlistId: playlist.id)
                    OTMenuToast.show("Playlist deleted")
                }
            })
        }
        return list
    }

    private func withSongs(_ action: @escaping ([SongItem]) -> Void) {
        if !effectiveSongs.isEmpty { action(effectiveSongs); return }
        Task {
            if let page = try? await InnerTube.shared.playlist(browseId: playlist.id) {
                action(page.songs)
            } else { OTMenuToast.show("Couldn't load playlist") }
        }
    }
}

struct YouTubePlaylistMenuView: View {
    var playlist: PlaylistItem
    var body: some View { PlaylistMenuView(playlist: playlist) }
}

// MARK: - menu/YouTubeSongMenu.kt (SongMenuView exists in PlayerExtras)

struct YouTubeSongMenuView: View {
    var song: SongItem
    @Environment(\.modelContext) private var context
    @State private var showAddToPlaylist = false
    @State private var showLyricsMenu = false

    var body: some View {
        OTBottomSheetMenu(
            header: OTMenuHeader(
                title: song.title,
                subtitle: OTItemSubtitle.text(for: .song(song)),
                thumbnailURL: song.thumbnailURL),
            actions: [
                OTMenuAction(title: "Play radio", icon: "dot.radiowaves.left.and.right") {
                    Task { await PlayerEngine.shared.playRadio(from: song) }
                },
                OTMenuAction(title: "Play next", icon: "text.line.first.and.arrowtriangle.forward") {
                    PlayerEngine.shared.playNext(song)
                    OTMenuToast.show("Playing next")
                },
                OTMenuAction(title: "Add to queue", icon: "text.append") {
                    PlayerEngine.shared.addToQueue(song)
                    OTMenuToast.show("Added to queue")
                },
                OTMenuAction(title: "Like", icon: "heart") {
                    LibraryStore.toggleLike(song: song, context: context)
                    Task { try? await InnerTube.shared.likeVideo(videoId: song.id, like: true) }
                },
                OTMenuAction(title: "Dislike", icon: "hand.thumbsdown") {
                    Task { try? await InnerTube.shared.dislikeVideo(videoId: song.id) }
                    OTMenuToast.show("Disliked")
                },
                OTMenuAction(title: "Add to playlist", icon: "music.note.list") {
                    showAddToPlaylist = true
                },
                OTMenuAction(title: "Add to library", icon: "bookmark") {
                    _ = LibraryStore.upsert(song: song, context: context, inLibrary: true)
                    OTMenuToast.show("Added to library")
                },
                OTMenuAction(title: "Download", icon: "arrow.down.circle") {
                    Task { await DownloadManager.shared.download(song) }
                    OTMenuToast.show("Downloading")
                },
                OTMenuAction(title: "Lyrics", icon: "text.quote") {
                    showLyricsMenu = true
                },
                OTMenuAction(title: "Share", icon: "square.and.arrow.up") {
                    OTMenuToast.show("https://music.youtube.com/watch?v=\(song.id)")
                },
            ])
        .sheet(isPresented: $showAddToPlaylist) {
            AddToPlaylistFullView(songs: [song])
        }
        .sheet(isPresented: $showLyricsMenu) {
            LyricsMenuFullView(song: song)
        }
    }
}

// MARK: - menu/AddToPlaylistDialog.kt

struct AddToPlaylistFullView: View {
    var songs: [SongItem]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PlaylistEntity.name) private var playlists: [PlaylistEntity]
    @State private var showCreate = false
    @State private var showOnline = false
    @State private var search = ""

    private var editable: [PlaylistEntity] {
        playlists.filter {
            $0.isEditable && (search.isEmpty
                || $0.name.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showCreate = true } label: {
                        Label("Create playlist", systemImage: "plus")
                            .font(.poppinsScaled(15))
                    }
                    Button { showOnline = true } label: {
                        Label("YouTube Music playlists", systemImage: "cloud")
                            .font(.poppinsScaled(15))
                    }
                }
                Section("Your playlists") {
                    if editable.isEmpty {
                        Text("No playlists yet").font(.poppinsScaled(13))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(editable) { playlist in
                        Button { add(to: playlist) } label: {
                            HStack(spacing: 12) {
                                ArtworkView(url: playlist.thumbnailUrl.flatMap(URL.init(string:)),
                                            size: 48, cornerRadius: 10)
                                Text(playlist.name).font(.poppinsScaled(15))
                                    .foregroundStyle(.white).lineLimit(1)
                                    .layoutPriority(1)
                                Spacer(minLength: 8)
                                Text("\(songCount(playlist))")
                                    .font(.poppinsScaled(12)).foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .searchable(text: $search, prompt: "Search playlists")
            .navigationTitle("Add to playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showCreate) {
                CreatePlaylistDialogView(initialSongs: songs) { _ in dismiss() }
            }
            .sheet(isPresented: $showOnline) {
                AddToPlaylistOnlineView(songs: songs)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func songCount(_ playlist: PlaylistEntity) -> Int {
        let pid = playlist.id
        return (try? context.fetchCount(FetchDescriptor<PlaylistSongMap>(
            predicate: #Predicate { $0.playlistId == pid }))) ?? 0
    }

    private func add(to playlist: PlaylistEntity) {
        let pid = playlist.id
        var position = songCount(playlist)
        for song in songs {
            _ = LibraryStore.upsert(song: song, context: context, inLibrary: true)
            let sid = song.id
            let existing = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
                predicate: #Predicate { $0.playlistId == pid && $0.songId == sid }))) ?? []
            if existing.isEmpty {
                context.insert(PlaylistSongMap(playlistId: pid, songId: sid,
                                               position: position))
                position += 1
            }
        }
        if playlist.thumbnailUrl == nil {
            playlist.thumbnailUrl = songs.first?.thumbnailURL?.absoluteString
        }
        try? context.save()
        Task { @MainActor in
            for song in songs { await DownloadManager.shared.download(song) }
        }
        // Mirror to YouTube Music when this playlist is synced online.
        if let browseId = playlist.browseId {
            Task {
                for song in songs {
                    _ = try? await InnerTube.shared.addToPlaylist(
                        playlistId: browseId, videoId: song.id)
                }
            }
        }
        OTMenuToast.show(songs.count == 1
            ? "Added to \(playlist.name)"
            : "Added \(songs.count) songs to \(playlist.name)")
        dismiss()
    }
}

// MARK: - menu/AddToPlaylistDialogOnline.kt

struct AddToPlaylistOnlineView: View {
    var songs: [SongItem]
    @Environment(\.dismiss) private var dismiss
    @State private var playlists: [PlaylistItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var showCreate = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showCreate = true } label: {
                        Label("Create online playlist", systemImage: "plus")
                            .font(.poppinsScaled(15))
                    }
                }
                if loading {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else if let error {
                    OTEmptyStateFull(icon: "person.crop.circle.badge.exclamationmark",
                                     title: "Couldn't load playlists",
                                     message: error + "\nSign in from Settings → Account first.")
                } else if playlists.isEmpty {
                    OTEmptyStateFull(icon: "music.note.list", title: "No online playlists")
                }
                ForEach(playlists) { playlist in
                    Button { Task { await add(to: playlist) } } label: {
                        OTItemListRow(item: .playlist(playlist))
                    }
                    .buttonStyle(.plain)
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Add to playlist (online)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showCreate) {
                CreatePlaylistDialogView(initialSongs: songs) { _ in dismiss() }
            }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func load() async {
        loading = true
        do {
            let page = try await InnerTube.shared.libraryPlaylists()
            playlists = page.items.compactMap {
                if case .playlist(let p) = $0 { return p }
                return nil
            }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func add(to playlist: PlaylistItem) async {
        do {
            for song in songs {
                _ = try await InnerTube.shared.addToPlaylist(
                    playlistId: playlist.id, videoId: song.id)
            }
            OTMenuToast.show("Added to \(playlist.title)")
            dismiss()
        } catch {
            OTMenuToast.show("Failed: \(error.localizedDescription)")
        }
    }
}

// MARK: - menu/ImportPlaylistDialog.kt

enum OTPlaylistImport {
    /// Parse a YouTube/YouTube Music playlist URL or raw id into a browseId.
    static func browseId(from input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let comps = URLComponents(string: trimmed),
           let list = comps.queryItems?.first(where: { $0.name == "list" })?.value,
           !list.isEmpty {
            return list.hasPrefix("VL") ? list : "VL" + list
        }
        // Raw ids: PL…, OLAK…, RD…, UU…, FL…, VL…
        let idPattern = #"^(VL)?[A-Za-z0-9_-]{10,}$"#
        if trimmed.range(of: idPattern, options: .regularExpression) != nil {
            return trimmed.hasPrefix("VL") ? trimmed : "VL" + trimmed
        }
        return nil
    }
}

struct ImportPlaylistDialogView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var importing = false
    @State private var error: String?
    @State private var imported: PlaylistPage?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Playlist URL or ID", text: $input, axis: .vertical)
                        .font(.poppinsScaled(14))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Text("Paste a YouTube Music / YouTube playlist link, e.g. music.youtube.com/playlist?list=PL…")
                        .font(.poppinsScaled(12)).foregroundStyle(.secondary)
                }
                if let error {
                    Section { Text(error).font(.poppinsScaled(13)).foregroundStyle(.red) }
                }
                Section {
                    Button(importing ? "Importing…" : "Import") {
                        Task { await importPlaylist() }
                    }
                    .font(.poppinsScaled(15, weight: .semibold))
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || importing)
                }
                if let imported {
                    Section("Imported") {
                        OTItemListRow(item: .playlist(imported.playlist),
                                      trailingText: "\(imported.songs.count) songs")
                        NavigationLink {
                            PlaylistView(browseId: imported.playlist.id,
                                         title: imported.playlist.title)
                        } label: {
                            Label("Open playlist", systemImage: "music.note.list")
                        }
                        Button {
                            OTMenuActions.playSongs(imported.songs)
                            dismiss()
                        } label: {
                            Label("Play", systemImage: "play.fill")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Import playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func importPlaylist() async {
        guard let browseId = OTPlaylistImport.browseId(from: input) else {
            error = "Ye valid playlist URL/ID nahi lag raha."
            return
        }
        importing = true
        error = nil
        do {
            let page = try await InnerTube.shared.playlist(browseId: browseId)
            imported = page
            // Save as bookmarked online playlist (Android import behaviour).
            OTMenuActions.bookmarkPlaylist(
                PlaylistItem(id: page.playlist.id, title: page.playlist.title,
                             thumbnailURL: page.playlist.thumbnailURL),
                context: context)
            OTMenuToast.show("Imported \(page.songs.count) songs")
        } catch {
            self.error = error.localizedDescription
        }
        importing = false
    }
}

// MARK: - menu/SelectionSongsMenu.kt

struct SelectionSongsMenuView: View {
    var songs: [SongItem]
    var onRemoveFromLibrary: (() -> Void)?
    @Environment(\.modelContext) private var context
    @State private var showAddToPlaylist = false

    var body: some View {
        OTBottomSheetMenu(
            header: OTMenuHeader(
                title: "\(songs.count) songs selected",
                subtitle: songs.prefix(3).map(\.title).joined(separator: ", "),
                thumbnailURL: songs.first?.thumbnailURL),
            actions: actions)
        .sheet(isPresented: $showAddToPlaylist) {
            AddToPlaylistFullView(songs: songs)
        }
    }

    private var actions: [OTMenuAction] {
        var list: [OTMenuAction] = [
            OTMenuAction(title: "Play", icon: "play.fill") {
                OTMenuActions.playSongs(songs)
            },
            OTMenuAction(title: "Shuffle", icon: "shuffle") {
                OTMenuActions.playSongs(songs, shuffle: true)
            },
            OTMenuAction(title: "Play next", icon: "text.line.first.and.arrowtriangle.forward") {
                OTMenuActions.playNext(songs)
            },
            OTMenuAction(title: "Add to queue", icon: "text.append") {
                OTMenuActions.addToQueue(songs)
            },
            OTMenuAction(title: "Add to playlist", icon: "music.note.list") {
                showAddToPlaylist = true
            },
            OTMenuAction(title: "Like all", icon: "heart") {
                for song in songs {
                    let entity = LibraryStore.upsert(song: song, context: context,
                                                     inLibrary: true)
                    entity.liked = true
                    entity.likedDate = .now
                }
                try? context.save()
                OTMenuToast.show("Liked \(songs.count) songs")
            },
            OTMenuAction(title: "Add to library", icon: "bookmark") {
                for song in songs {
                    _ = LibraryStore.upsert(song: song, context: context, inLibrary: true)
                }
                OTMenuToast.show("Added to library")
            },
            OTMenuAction(title: "Download all", icon: "arrow.down.circle") {
                OTMenuActions.downloadAll(songs)
            },
            OTMenuAction(title: "Remove downloads", icon: "trash", destructive: true) {
                for song in songs { DownloadManager.shared.delete(song.id) }
                OTMenuToast.show("Downloads removed")
            },
        ]
        if let onRemoveFromLibrary {
            list.append(OTMenuAction(title: "Remove from library", icon: "bookmark.slash",
                                     destructive: true) {
                onRemoveFromLibrary()
            })
        }
        return list
    }
}

// MARK: - menu/LyricsMenu.kt (skim port)

struct LyricsMenuFullView: View {
    var song: SongItem
    @Environment(\.modelContext) private var context
    @State private var lines: [LyricsLine] = []
    @State private var loading = true
    @State private var hinglish = false
    @State private var showShareCard = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                OTMenuHeader(title: song.title,
                             subtitle: song.artistNames,
                             thumbnailURL: song.thumbnailURL)
                Divider().overlay(OTTheme.outline.opacity(0.4))
                if loading {
                    OTShimmerListPlaceholder(rows: 6)
                    Spacer()
                } else if lines.isEmpty {
                    OTEmptyStateFull(icon: "text.quote", title: "No lyrics found",
                                     message: "Providers: LRCLIB, KuGou, SimpMusic, BetterLyrics.")
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(lines) { line in
                                Text(display(line))
                                    .font(.poppinsScaled(16, weight: .medium))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.horizontal, 20).padding(.vertical, 16)
                    }
                }
            }
            .background(OTTheme.background)
            .navigationTitle("Lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle("Hinglish", isOn: $hinglish)
                        Button {
                            showShareCard = true
                        } label: { Label("Share lyrics card", systemImage: "photo") }
                        Button {
                            copyLyrics()
                        } label: { Label("Copy lyrics", systemImage: "doc.on.doc") }
                        Button {
                            Task { await reload(clearCache: true) }
                        } label: { Label("Refetch lyrics", systemImage: "arrow.clockwise") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(isPresented: $showShareCard) {
                LyricsShareCardView(song: song, lines: lines.map(\.text))
            }
            .task { await reload(clearCache: false) }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func display(_ line: LyricsLine) -> String {
        hinglish ? HinglishTransliterator.transliterate(line.text) : line.text
    }

    private func copyLyrics() {
        UIPasteboard.general.string = lines.map(\.text).joined(separator: "\n")
        OTMenuToast.show("Lyrics copied")
    }

    private func reload(clearCache: Bool) async {
        loading = true
        if clearCache {
            let id = song.id
            let cached = (try? context.fetch(FetchDescriptor<LyricsEntity>(
                predicate: #Predicate { $0.id == id }))) ?? []
            cached.forEach { context.delete($0) }
            try? context.save()
        }
        lines = await LyricsHelper.fetch(for: song)
        loading = false
    }
}
