import SwiftUI
import SwiftData

// Mirrors ui/screens/AlbumScreen.kt, ArtistScreen.kt, OnlinePlaylistScreen.kt.

struct AlbumView: View {
    var browseId: String
    var title: String
    @Environment(\.modelContext) private var context
    @State private var page: AlbumPage?
    @State private var error: String?

    var body: some View {
        List {
            if let page {
                Section {
                    VStack(spacing: 10) {
                        ArtworkView(url: page.album.thumbnailURL, size: 220, cornerRadius: 14)
                        Text(page.album.title).font(.title2.bold()).multilineTextAlignment(.center)
                        Text(([page.album.year.map(String.init)].compactMap { $0 }
                              + page.album.artists.map(\.name)).joined(separator: " • "))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 16) {
                            Button {
                                Task { await PlayerEngine.shared.play(songs: page.songs) }
                            } label: { Label("Play", systemImage: "play.fill") }
                                .buttonStyle(.borderedProminent)
                            Button {
                                Task { await PlayerEngine.shared.play(songs: page.songs, shuffle: true) }
                            } label: { Label("Shuffle", systemImage: "shuffle") }
                                .buttonStyle(.bordered)
                            Button {
                                bookmark(page)
                            } label: { Image(systemName: "bookmark") }
                                .buttonStyle(.bordered)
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
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { page = try await InnerTube.shared.album(browseId: browseId) }
            catch { self.error = error.localizedDescription }
        }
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
    @State private var page: ArtistPage?
    @State private var error: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                if let page {
                    VStack(spacing: 10) {
                        ArtworkView(url: page.artist.thumbnailURL, size: 180, cornerRadius: 90)
                        Text(page.artist.name).font(.title2.bold())
                        Button {
                            bookmark(page)
                        } label: { Label("Follow", systemImage: "person.badge.plus") }
                            .buttonStyle(.borderedProminent)
                        if let description = page.description {
                            Text(description).font(.subheadline).foregroundStyle(.secondary)
                                .lineLimit(4).padding(.horizontal)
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
    @State private var page: PlaylistPage?
    @State private var error: String?

    var body: some View {
        List {
            if let page {
                Section {
                    VStack(spacing: 10) {
                        ArtworkView(url: page.playlist.thumbnailURL, size: 220, cornerRadius: 14)
                        Text(page.playlist.title).font(.title2.bold()).multilineTextAlignment(.center)
                        Text("\(page.songs.count) songs").foregroundStyle(.secondary)
                        HStack(spacing: 16) {
                            Button {
                                Task { await PlayerEngine.shared.play(songs: page.songs) }
                            } label: { Label("Play", systemImage: "play.fill") }
                                .buttonStyle(.borderedProminent)
                            Button {
                                Task { await PlayerEngine.shared.play(songs: page.songs, shuffle: true) }
                            } label: { Label("Shuffle", systemImage: "shuffle") }
                                .buttonStyle(.bordered)
                            Button { bookmark(page) } label: { Image(systemName: "bookmark") }
                                .buttonStyle(.bordered)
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
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { page = try await InnerTube.shared.playlist(browseId: browseId) }
            catch { self.error = error.localizedDescription }
        }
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
