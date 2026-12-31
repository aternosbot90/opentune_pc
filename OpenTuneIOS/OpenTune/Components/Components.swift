import SwiftUI
import SwiftData

// Mirrors ui/component/Items.kt, ChipsRow.kt, EmptyPlaceholder.kt, shimmer/*.

// MARK: - Responsive helpers (SE 375pt ... Pro Max 430pt, landscape, Dynamic Type)

/// Layout values that shrink on small / landscape phones instead of
/// overflowing. Android tokens stay the default at regular widths.
enum OTResponsive {
    /// PlayerHorizontalPadding (32) at >=400pt portrait; 20 on SE-class
    /// widths, 24 in landscape where height, not width, is scarce.
    static func playerPadding(width: CGFloat, landscape: Bool) -> CGFloat {
        if landscape { return 24 }
        return width < 400 ? 20 : OTTheme.playerHorizontalPadding
    }
    /// Square artwork side that never exceeds the width left after padding
    /// nor a fraction of the available height (landscape / short screens).
    static func artworkSide(width: CGFloat, height: CGFloat, padding: CGFloat,
                            maxSide: CGFloat, heightFraction: CGFloat = 0.42) -> CGFloat {
        max(120, min(maxSide, width - padding * 2, height * heightFraction))
    }
}

extension Font {
    /// Poppins that follows Dynamic Type. `Font.poppins` (App/Theme.swift)
    /// uses a fixed size, so text never scaled; `relativeTo:` keeps the
    /// Android point size at the default text size and scales from there.
    static func poppinsScaled(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let style: Font.TextStyle
        if size < 12 { style = .caption }
        else if size < 14 { style = .footnote }
        else if size < 16 { style = .body }
        else if size < 18 { style = .headline }
        else if size < 21 { style = .title3 }
        else if size < 25 { style = .title2 }
        else if size < 29 { style = .title }
        else { style = .largeTitle }
        return .custom("Poppins", size: size, relativeTo: style).weight(weight)
    }
}

// NOTE: `View.otMinTapTarget()` (44x44 hit area) is defined in
// Views/Home/HomeFull.swift — used throughout Player/Components, not
// redefined here to avoid a duplicate-definition compile error.

struct ArtworkView: View {
    var url: URL?
    var size: CGFloat = 56
    var cornerRadius: CGFloat = 8
    /// Grid cells: fill the (adaptive) column width, square, instead of a
    /// fixed `size` that overflows narrow columns / wastes wide ones.
    var fillsWidth: Bool = false
    var body: some View {
        if fillsWidth {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { artwork }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        } else {
            artwork
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
    }
    private var artwork: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    Color.secondary.opacity(0.2)
                    Image(systemName: "music.note").foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct SongRow: View {
    var song: SongItem
    var showAlbum: Bool = false
    var isPlaying: Bool = false
    @Environment(\.modelContext) private var context
    @State private var showAddToPlaylist = false

    var body: some View {
        HStack(spacing: 12) {
            ArtworkView(url: song.thumbnailURL)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if song.explicit {
                        Text("E").font(.caption2.bold())
                            .padding(.horizontal, 3).background(.secondary.opacity(0.3))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                            .fixedSize()
                    }
                    Text(song.title).lineLimit(1)
                        .foregroundStyle(isPlaying ? Color.accentColor : .primary)
                }
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .layoutPriority(1)   // title truncates; duration/menu keep size
            Spacer(minLength: 8)
            if !song.durationText.isEmpty {
                Text(song.durationText).font(.caption).foregroundStyle(.secondary)
                    .fixedSize()
            }
            Menu {
                Button { Task { await PlayerEngine.shared.playRadio(from: song) } } label: {
                    Label("Play radio", systemImage: "dot.radiowaves.left.and.right")
                }
                Button { PlayerEngine.shared.playNext(song) } label: {
                    Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                Button { PlayerEngine.shared.addToQueue(song) } label: {
                    Label("Add to queue", systemImage: "text.append")
                }
                Button { LibraryStore.toggleLike(song: song, context: context) } label: {
                    Label("Like", systemImage: "heart")
                }
                Button { showAddToPlaylist = true } label: {
                    Label("Add to playlist", systemImage: "music.note.list")
                }
                Button { Task { await DownloadManager.shared.download(song) } } label: {
                    Label("Download", systemImage: "arrow.down.circle")
                }
                if let album = song.album, let albumId = album.id {
                    NavigationLink { AlbumView(browseId: albumId, title: album.name) } label: {
                        Label("Go to album", systemImage: "opticaldisc")
                    }
                }
                if let artist = song.artists.first, let artistId = artist.id {
                    NavigationLink { ArtistView(browseId: artistId, name: artist.name) } label: {
                        Label("Go to artist", systemImage: "person")
                    }
                }
                ShareLink(item: URL(string: "https://music.youtube.com/watch?v=\(song.id)")!) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(.secondary)
                    .otMinTapTarget()
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 56)   // grows with Dynamic Type, never clips
        .contentShape(Rectangle())
        .sheet(isPresented: $showAddToPlaylist) { AddToPlaylistView(song: song) }
    }

    private var subtitle: String {
        var parts = [song.artistNames]
        if showAlbum, let album = song.album?.name, !album.isEmpty { parts.append(album) }
        return parts.filter { !$0.isEmpty }.joined(separator: " • ")
    }
}

struct ItemCard: View {
    var item: YTItem
    var width: CGFloat = 150
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ArtworkView(url: item.thumbnailURL, size: width,
                        cornerRadius: isArtist ? width / 2 : 10)
            Text(item.title).font(.subheadline.weight(.medium))
                .lineLimit(2, reservesSpace: true)
            Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(width: width, alignment: .leading)
    }
    private var isArtist: Bool { if case .artist = item { return true }; return false }
    private var subtitle: String {
        switch item {
        case .song(let s): return s.artistNames
        case .album(let a): return ([a.year.map(String.init)].compactMap { $0 } + a.artists.map(\.name)).joined(separator: " • ")
        case .artist: return "Artist"
        case .playlist(let p): return p.author?.name ?? "Playlist"
        }
    }
}

/// Navigation destination wrapper so any YTItem can be pushed/tapped uniformly.
struct ItemDestination: View {
    var item: YTItem
    var body: some View {
        switch item {
        case .song(let song):
            SongRow(song: song)
                .onTapGesture { Task { await PlayerEngine.shared.playRadio(from: song) } }
        case .album(let album):
            NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: {
                HStack(spacing: 12) {
                    ArtworkView(url: album.thumbnailURL)
                    VStack(alignment: .leading) {
                        Text(album.title).lineLimit(1)
                        Text("Album • \(album.artists.map(\.name).joined(separator: ", "))")
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        case .artist(let artist):
            NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: {
                HStack(spacing: 12) {
                    ArtworkView(url: artist.thumbnailURL, cornerRadius: 28)
                    VStack(alignment: .leading) {
                        Text(artist.name).lineLimit(1)
                        Text("Artist").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        case .playlist(let playlist):
            NavigationLink { PlaylistView(browseId: playlist.id, title: playlist.title) } label: {
                HStack(spacing: 12) {
                    ArtworkView(url: playlist.thumbnailURL)
                    VStack(alignment: .leading) {
                        Text(playlist.title).lineLimit(1)
                        Text("Playlist\(playlist.author.map { " • \($0.name)" } ?? "")")
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

struct SectionCarousel: View {
    var section: HomeSection
    @ScaledMetric(relativeTo: .body) private var cardWidth: CGFloat = 150
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(section.title).font(.title3.bold()).padding(.horizontal)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(section.items) { item in
                        cardLink(item)
                    }
                }
                .padding(.horizontal)
            }
        }
    }

    @ViewBuilder private func cardLink(_ item: YTItem) -> some View {
        switch item {
        case .song(let song):
            Button { Task { await PlayerEngine.shared.playRadio(from: song) } } label: {
                ItemCard(item: item, width: min(cardWidth, 190))
            }.buttonStyle(.plain)
        case .album(let album):
            NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: {
                ItemCard(item: item, width: min(cardWidth, 190))
            }.buttonStyle(.plain)
        case .artist(let artist):
            NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: {
                ItemCard(item: item, width: min(cardWidth, 190))
            }.buttonStyle(.plain)
        case .playlist(let playlist):
            NavigationLink { PlaylistView(browseId: playlist.id, title: playlist.title) } label: {
                ItemCard(item: item, width: min(cardWidth, 190))
            }.buttonStyle(.plain)
        }
    }
}

struct EmptyPlaceholder: View {
    var icon: String = "music.note"
    var title: String
    var message: String = ""
    @ScaledMetric(relativeTo: .largeTitle) private var iconSize: CGFloat = 44
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: min(iconSize, 64)))
                .foregroundStyle(.secondary)
            Text(title).font(.headline).multilineTextAlignment(.center)
            if !message.isEmpty {
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }
}

struct AddToPlaylistView: View {
    var song: SongItem
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PlaylistEntity.name) private var playlists: [PlaylistEntity]
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("New playlist") {
                    HStack {
                        TextField("Playlist name", text: $newName)
                        Button("Create") {
                            let playlist = PlaylistEntity(name: newName)
                            context.insert(playlist)
                            add(to: playlist)
                        }
                        .frame(minHeight: 44)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("Your playlists") {
                    ForEach(playlists.filter(\.isEditable)) { playlist in
                        Button(playlist.name) { add(to: playlist) }
                            .frame(minHeight: 44)
                    }
                }
            }
            .navigationTitle("Add to playlist")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func add(to playlist: PlaylistEntity) {
        _ = LibraryStore.upsert(song: song, context: context, inLibrary: true)
        let pid = playlist.id
        let existing = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
            predicate: #Predicate { $0.playlistId == pid }))) ?? []
        context.insert(PlaylistSongMap(playlistId: pid, songId: song.id, position: existing.count))
        if playlist.thumbnailUrl == nil {
            playlist.thumbnailUrl = song.thumbnailURL?.absoluteString
        }
        try? context.save()
        Task { @MainActor in await DownloadManager.shared.download(song) }
        dismiss()
    }
}
