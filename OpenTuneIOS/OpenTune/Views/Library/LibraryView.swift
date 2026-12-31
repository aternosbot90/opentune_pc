import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// Mirrors ui/screens/LibraryScreen.kt + LibrarySongs/Albums/Artists/Playlists +
// HistoryScreen.kt + StatsScreen.kt + LocalSongsScreen.kt + DownloadQueueScreen.kt.

struct LibraryView: View {
    @State private var filter: LibraryFilter = .songs
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        VStack(spacing: 0) {
            // Segmented labels truncate at accessibility sizes on SE;
            // fall back to a menu picker there.
            if dynamicTypeSize >= .accessibility1 {
                Picker("Filter", selection: $filter) {
                    ForEach(LibraryFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44, alignment: .leading)
                .padding(.horizontal, 16).padding(.vertical, 8)
            } else {
                Picker("Filter", selection: $filter) {
                    ForEach(LibraryFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(minHeight: 44)
                .padding(.horizontal, 16).padding(.vertical, 8)
            }
            switch filter {
            case .songs: LibrarySongsView()
            case .albums: LibraryAlbumsView()
            case .artists: LibraryArtistsView()
            case .playlists: LibraryPlaylistsView()
            }
        }
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    NavigationLink { HistoryView() } label: { Label("History", systemImage: "clock") }
                    NavigationLink { StatsView() } label: { Label("Stats", systemImage: "chart.bar") }
                    NavigationLink { DownloadQueueView() } label: { Label("Downloads", systemImage: "arrow.down.circle") }
                    NavigationLink { LocalSongsView() } label: { Label("Local files", systemImage: "folder") }
                    NavigationLink { MusicTogetherView() } label: { Label("Music Together", systemImage: "person.2.wave.2") }
                    NavigationLink { MusicRecognitionView() } label: { Label("Recognize music", systemImage: "waveform.badge.magnifyingglass") }
                    NavigationLink { CarModeView() } label: { Label("Car mode", systemImage: "car") }
                    NavigationLink { AlwaysOnDisplayView() } label: { Label("Always-on display", systemImage: "moon") }
                    NavigationLink { EqualizerView() } label: { Label("Equalizer", systemImage: "slider.vertical.3") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
    }
}

struct LibrarySongsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SongEntity.title) private var songs: [SongEntity]
    @State private var likedOnly = false

    private var visible: [SongEntity] {
        songs.filter { $0.inLibrary != nil && (!likedOnly || $0.liked) }
    }

    var body: some View {
        List {
            Toggle("Liked only", isOn: $likedOnly)
            if visible.isEmpty {
                EmptyPlaceholder(title: "No songs yet",
                                 message: "Like a song or add it to your library and it will show up here.")
            }
            ForEach(visible) { entity in
                let song = entity.toSongItem(artists: LibraryStore.artists(forSong: entity.id, context: context))
                SongRow(song: song, showAlbum: true)
                    .onTapGesture {
                        let all = visible.map {
                            $0.toSongItem(artists: LibraryStore.artists(forSong: $0.id, context: context))
                        }
                        Task {
                            await PlayerEngine.shared.play(
                                songs: all,
                                startIndex: all.firstIndex { $0.id == song.id } ?? 0)
                        }
                    }
            }
        }
        .listStyle(.plain)
    }
}

struct LibraryAlbumsView: View {
    @Query(sort: \AlbumEntity.title) private var albums: [AlbumEntity]
    var body: some View {
        List {
            if albums.isEmpty {
                EmptyPlaceholder(icon: "opticaldisc", title: "No albums yet")
            }
            ForEach(albums) { album in
                NavigationLink { AlbumView(browseId: album.id, title: album.title) } label: {
                    HStack(spacing: 12) {
                        ArtworkView(url: album.thumbnailUrl.flatMap(URL.init(string:)))
                        VStack(alignment: .leading) {
                            Text(album.title).lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            if let year = album.year {
                                Text(String(year)).font(.subheadline).foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                    }
                }
            }
        }
        .listStyle(.plain)
    }
}

struct LibraryArtistsView: View {
    @Query(sort: \ArtistEntity.name) private var artists: [ArtistEntity]
    var body: some View {
        List {
            if artists.isEmpty {
                EmptyPlaceholder(icon: "person", title: "No artists yet")
            }
            ForEach(artists) { artist in
                NavigationLink { ArtistView(browseId: artist.id, name: artist.name) } label: {
                    HStack(spacing: 12) {
                        ArtworkView(url: artist.thumbnailUrl.flatMap(URL.init(string:)), cornerRadius: 28)
                        Text(artist.name).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .layoutPriority(1)
                    }
                }
            }
        }
        .listStyle(.plain)
    }
}

struct LibraryPlaylistsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PlaylistEntity.name) private var playlists: [PlaylistEntity]
    @State private var newName = ""
    @State private var showCreate = false

    var body: some View {
        List {
            Button { showCreate = true } label: {
                Label("Create playlist", systemImage: "plus")
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            ForEach(playlists) { playlist in
                NavigationLink { LocalPlaylistView(playlist: playlist) } label: {
                    HStack(spacing: 12) {
                        ArtworkView(url: playlist.thumbnailUrl.flatMap(URL.init(string:)))
                        Text(playlist.name).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .layoutPriority(1)
                    }
                }
            }
            .onDelete { offsets in
                for i in offsets {
                    let playlist = playlists[i]
                    let pid = playlist.id
                    let maps = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
                        predicate: #Predicate { $0.playlistId == pid }))) ?? []
                    maps.forEach { context.delete($0) }
                    context.delete(playlist)
                }
                try? context.save()
            }
        }
        .listStyle(.plain)
        .alert("New playlist", isPresented: $showCreate) {
            TextField("Name", text: $newName)
            Button("Create") {
                guard !newName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                context.insert(PlaylistEntity(name: newName))
                try? context.save()
                newName = ""
            }
            Button("Cancel", role: .cancel) { newName = "" }
        }
    }
}

struct LocalPlaylistView: View {
    var playlist: PlaylistEntity
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var songs: [SongItem] = []

    var body: some View {
        List {
            if !songs.isEmpty {
                HStack(spacing: 12) {
                    Button {
                        Task { await PlayerEngine.shared.play(songs: songs) }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.borderedProminent)
                    Button {
                        Task { await PlayerEngine.shared.play(songs: songs, shuffle: true) }
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.bordered)
                }
                .listRowSeparator(.hidden)
            }
            if songs.isEmpty {
                EmptyPlaceholder(icon: "music.note.list", title: "Empty playlist",
                                 message: "Add songs from any song's menu.")
            }
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                SongRow(song: song, showAlbum: true)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Task { await PlayerEngine.shared.play(songs: songs, startIndex: index) }
                    }
            }
            .onDelete { offsets in
                for i in offsets {
                    let pid = playlist.id, sid = songs[i].id
                    let maps = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
                        predicate: #Predicate { $0.playlistId == pid && $0.songId == sid }))) ?? []
                    maps.forEach { context.delete($0) }
                }
                try? context.save()
                reload()
            }
        }
        .listStyle(.plain)
        .otBackground()
        .contentMargins(.bottom, 24, for: .scrollContent)
        .navigationTitle(playlist.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if !songs.isEmpty {
                        Button {
                            Task { await PlayerEngine.shared.play(songs: songs) }
                        } label: { Label("Play all", systemImage: "play.fill") }
                        Button {
                            for s in songs { PlayerEngine.shared.addToQueue(s) }
                        } label: { Label("Add to queue", systemImage: "text.append") }
                        Button {
                            Task { for s in songs { await DownloadManager.shared.download(s) } }
                        } label: { Label("Download all", systemImage: "arrow.down.circle") }
                    }
                    Button(role: .destructive) {
                        let pid = playlist.id
                        let maps = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
                            predicate: #Predicate { $0.playlistId == pid }))) ?? []
                        maps.forEach { context.delete($0) }
                        context.delete(playlist)
                        try? context.save()
                        dismiss()
                    } label: { Label("Delete playlist", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .task { reload() }
    }

    private func reload() {
        let pid = playlist.id
        let maps = ((try? context.fetch(FetchDescriptor<PlaylistSongMap>(
            predicate: #Predicate { $0.playlistId == pid }))) ?? [])
            .sorted { $0.position < $1.position }
        songs = maps.compactMap { map in
            let sid = map.songId
            let entity = try? context.fetch(FetchDescriptor<SongEntity>(
                predicate: #Predicate { $0.id == sid })).first
            return entity?.toSongItem(artists: LibraryStore.artists(forSong: sid, context: context))
        }
    }
}

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \EventEntity.timestamp, order: .reverse) private var events: [EventEntity]

    var body: some View {
        List {
            if events.isEmpty {
                EmptyPlaceholder(icon: "clock", title: "No history yet")
            }
            ForEach(events.prefix(200)) { event in
                if let song = songItem(for: event.songId) {
                    SongRow(song: song)
                        .onTapGesture { Task { await PlayerEngine.shared.playRadio(from: song) } }
                }
            }
        }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Clear") {
                    events.forEach { context.delete($0) }
                    try? context.save()
                }
            }
        }
    }

    private func songItem(for id: String) -> SongItem? {
        let entity = try? context.fetch(FetchDescriptor<SongEntity>(
            predicate: #Predicate { $0.id == id })).first
        return entity?.toSongItem(artists: LibraryStore.artists(forSong: id, context: context))
    }
}

struct StatsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SongEntity.totalPlayTime, order: .reverse) private var songs: [SongEntity]
    @Query private var events: [EventEntity]

    var body: some View {
        List {
            Section("Overview") {
                LabeledContent("Songs in library", value: "\(songs.filter { $0.inLibrary != nil }.count)")
                LabeledContent("Total plays", value: "\(events.count)")
                LabeledContent("Listening time",
                               value: "\(songs.reduce(Int64(0)) { $0 + $1.totalPlayTime } / 60000) min")
            }
            Section("Most played") {
                ForEach(songs.filter { $0.totalPlayTime > 0 }.prefix(20)) { entity in
                    let song = entity.toSongItem(
                        artists: LibraryStore.artists(forSong: entity.id, context: context))
                    SongRow(song: song)
                        .onTapGesture { Task { await PlayerEngine.shared.playRadio(from: song) } }
                }
            }
        }
        .navigationTitle("Stats")
    }
}

struct DownloadQueueView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var downloads = DownloadManager.shared

    var body: some View {
        List {
            Section {
                LabeledContent("Downloaded", value: "\(downloads.downloadedIds.count) songs")
                LabeledContent("Size",
                               value: ByteCountFormatter.string(
                                   fromByteCount: downloads.totalSizeBytes, countStyle: .file))
            }
            if !downloads.downloading.isEmpty {
                Section("Downloading") {
                    ForEach(Array(downloads.downloading.keys), id: \.self) { id in
                        VStack(alignment: .leading) {
                            Text(songTitle(id)).lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            ProgressView(value: downloads.downloading[id] ?? 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            Section("Downloaded songs") {
                ForEach(Array(downloads.downloadedIds).sorted(), id: \.self) { id in
                    if let song = songItem(id) {
                        SongRow(song: song)
                            .onTapGesture { Task { await PlayerEngine.shared.play(songs: [song]) } }
                    } else {
                        Text(id).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .onDelete { offsets in
                    for i in offsets {
                        downloads.delete(Array(downloads.downloadedIds).sorted()[i])
                    }
                }
            }
        }
        .navigationTitle("Downloads")
        .onAppear { downloads.refresh() }
    }

    private func songItem(_ id: String) -> SongItem? {
        let entity = try? context.fetch(FetchDescriptor<SongEntity>(
            predicate: #Predicate { $0.id == id })).first
        return entity?.toSongItem(artists: LibraryStore.artists(forSong: id, context: context))
    }
    private func songTitle(_ id: String) -> String { songItem(id)?.title ?? id }
}

struct LocalSongsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SongEntity.title) private var songs: [SongEntity]
    @State private var showImporter = false

    private var localSongs: [SongEntity] { songs.filter { $0.localPath != nil } }

    var body: some View {
        List {
            Button { showImporter = true } label: {
                Label("Import audio files", systemImage: "folder.badge.plus")
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            if localSongs.isEmpty {
                EmptyPlaceholder(icon: "folder", title: "No local files",
                                 message: "iOS doesn't allow scanning the whole device like Android; import files from the Files app.")
            }
            ForEach(localSongs) { entity in
                let song = entity.toSongItem()
                SongRow(song: song)
                    .onTapGesture { Task { await PlayerEngine.shared.play(songs: [song]) } }
            }
        }
        .navigationTitle("Local files")
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("LocalMusic", isDirectory: true)
            try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let dest = docs.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.removeItem(at: dest)
                guard (try? FileManager.default.copyItem(at: url, to: dest)) != nil else { continue }
                let id = "local-\(dest.lastPathComponent)"
                let entity = SongEntity(
                    id: id,
                    title: url.deletingPathExtension().lastPathComponent,
                    inLibrary: .now, localPath: dest.path)
                context.insert(entity)
            }
            try? context.save()
        }
    }
}
