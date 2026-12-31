import SwiftUI
import SwiftData

// Mirrors ui/screens/AlbumScreen.kt, ArtistScreen.kt, OnlinePlaylistScreen.kt.

struct AlbumView: View {
    var browseId: String
    var title: String
    @Environment(\.modelContext) private var context
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var page: AlbumPage?
    @State private var error: String?

    // 220pt portrait (SE 375 -> Pro Max 430 both fit); smaller in landscape
    // (compact height) so title + actions stay reachable without scrolling.
    private var artworkSize: CGFloat { verticalSizeClass == .compact ? 144 : 220 }

    var body: some View {
        List {
            if let page {
                Section {
                    VStack(spacing: 10) {
                        ArtworkView(url: page.album.thumbnailURL, size: artworkSize, cornerRadius: 14)
                        Text(page.album.title).font(.title2.bold()).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(([page.album.year.map(String.init)].compactMap { $0 }
                              + page.album.artists.map(\.name)).joined(separator: " • "))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        // Stacks vertically when Play/Shuffle/bookmark no
                        // longer fit side by side (SE + large Dynamic Type).
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) { headerButtons(page) }
                            VStack(spacing: 10) { headerButtons(page) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                }
                Section {
                    ForEach(Array(page.songs.enumerated()), id: \.element.id) { index, song in
                        SongRow(song: song)
                            .onTapGesture {
                                Task { await PlayerEngine.shared.play(songs: page.songs, startIndex: index) }
                            }
                    }
                }
                if let description = page.description {
                    Section("About") { Text(description).font(.subheadline) }
                }
            } else if let error {
                EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load album", message: error)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .listStyle(.plain)
        .otBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { page = try await InnerTube.shared.album(browseId: browseId) }
            catch { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder
    private func headerButtons(_ page: AlbumPage) -> some View {
        Button {
            Task { await PlayerEngine.shared.play(songs: page.songs) }
        } label: { Label("Play", systemImage: "play.fill") }
            .buttonStyle(.borderedProminent)
            .controlSize(.large) // >= 44pt tap target
        Button {
            Task { await PlayerEngine.shared.play(songs: page.songs, shuffle: true) }
        } label: { Label("Shuffle", systemImage: "shuffle") }
            .buttonStyle(.bordered)
            .controlSize(.large)
        Button {
            bookmark(page)
        } label: {
            Image(systemName: "bookmark")
                .frame(minWidth: 32, minHeight: 32)
        }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityLabel("Bookmark album")
    }

    private func bookmark(_ page: AlbumPage) {
        let id = page.album.id
        let existing = try? context.fetch(FetchDescriptor<AlbumEntity>(
            predicate: #Predicate { $0.id == id })).first
        if existing == nil {
            context.insert(AlbumEntity(
                id: id, title: page.album.title, year: page.album.year,
                thumbnailUrl: page.album.thumbnailURL?.absoluteString,
                songCount: page.songs.count, bookmarkedAt: .now))
            try? context.save()
        }
    }
}

struct ArtistView: View {
    var browseId: String
    var name: String
    @Environment(\.modelContext) private var context
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var page: ArtistPage?
    @State private var error: String?

    private var artworkSize: CGFloat { verticalSizeClass == .compact ? 112 : 180 }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if let page {
                    VStack(spacing: 10) {
                        ArtworkView(url: page.artist.thumbnailURL, size: artworkSize,
                                    cornerRadius: artworkSize / 2)
                        Text(page.artist.name).font(.title2.bold())
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal)
                        Button {
                            bookmark(page)
                        } label: { Label("Follow", systemImage: "person.badge.plus") }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large) // >= 44pt tap target
                        if let description = page.description {
                            Text(description).font(.subheadline).foregroundStyle(.secondary)
                                // No 4-line clip at large Dynamic Type,
                                // where 4 lines hold far less text.
                                .lineLimit(dynamicTypeSize >= .xxLarge ? nil : 4)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 640)
                                .padding(.horizontal)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    ForEach(page.sections) { SectionCarousel(section: $0) }
                } else if let error {
                    EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load artist", message: error)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                }
            }
            .padding(.vertical)
        }
        .otBackground()
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { page = try await InnerTube.shared.artist(browseId: browseId) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func bookmark(_ page: ArtistPage) {
        let id = page.artist.id
        let existing = try? context.fetch(FetchDescriptor<ArtistEntity>(
            predicate: #Predicate { $0.id == id })).first
        if let existing {
            existing.bookmarkedAt = .now
        } else {
            context.insert(ArtistEntity(
                id: id, name: page.artist.name,
                thumbnailUrl: page.artist.thumbnailURL?.absoluteString,
                channelId: id, bookmarkedAt: .now))
        }
        try? context.save()
    }
}

struct PlaylistView: View {
    var browseId: String
    var title: String
    @Environment(\.modelContext) private var context
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var page: PlaylistPage?
    @State private var error: String?

    private var artworkSize: CGFloat { verticalSizeClass == .compact ? 144 : 220 }

    var body: some View {
        List {
            if let page {
                Section {
                    VStack(spacing: 10) {
                        ArtworkView(url: page.playlist.thumbnailURL, size: artworkSize, cornerRadius: 14)
                        Text(page.playlist.title).font(.title2.bold()).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(page.songs.count) songs").foregroundStyle(.secondary)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) { headerButtons(page) }
                            VStack(spacing: 10) { headerButtons(page) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .listRowSeparator(.hidden)
                }
                Section {
                    ForEach(Array(page.songs.enumerated()), id: \.element.id) { index, song in
                        SongRow(song: song, showAlbum: true)
                            .onTapGesture {
                                Task { await PlayerEngine.shared.play(songs: page.songs, startIndex: index) }
                            }
                    }
                }
            } else if let error {
                EmptyPlaceholder(icon: "wifi.slash", title: "Couldn't load playlist", message: error)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .listStyle(.plain)
        .otBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { page = try await InnerTube.shared.playlist(browseId: browseId) }
            catch { self.error = error.localizedDescription }
        }
    }

    @ViewBuilder
    private func headerButtons(_ page: PlaylistPage) -> some View {
        Button {
            Task { await PlayerEngine.shared.play(songs: page.songs) }
        } label: { Label("Play", systemImage: "play.fill") }
            .buttonStyle(.borderedProminent)
            .controlSize(.large) // >= 44pt tap target
        Button {
            Task { await PlayerEngine.shared.play(songs: page.songs, shuffle: true) }
        } label: { Label("Shuffle", systemImage: "shuffle") }
            .buttonStyle(.bordered)
            .controlSize(.large)
        Button {
            Task { for song in page.songs { await DownloadManager.shared.download(song) } }
        } label: {
            Image(systemName: "arrow.down.circle")
                .frame(minWidth: 32, minHeight: 32)
        }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityLabel("Download playlist")
        Button { bookmark(page) } label: {
            Image(systemName: "bookmark")
                .frame(minWidth: 32, minHeight: 32)
        }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityLabel("Bookmark playlist")
    }

    private func bookmark(_ page: PlaylistPage) {
        let id = page.playlist.id
        let existing = try? context.fetch(FetchDescriptor<PlaylistEntity>(
            predicate: #Predicate { $0.id == id })).first
        if existing == nil {
            context.insert(PlaylistEntity(
                id: id, name: page.playlist.title, browseId: id,
                thumbnailUrl: page.playlist.thumbnailURL?.absoluteString,
                isEditable: false, bookmarkedAt: .now,
                remoteSongCount: page.songs.count))
            try? context.save()
        }
    }
}
