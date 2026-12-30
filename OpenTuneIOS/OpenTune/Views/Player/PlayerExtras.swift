import SwiftUI
import SwiftData
import UIKit

// Line-by-line feature port (same dark look: bg #050507, accent #ED5564,
// radius 10/24, Poppins) of:
//   ui/menu/PlayerMenu.kt (Equalizer section) + playback/EqualizerModels.kt
//       -> EqualizerView
//   ui/menu/SongMenu.kt (+ PlayerMenu.kt actions)
//       -> SongMenuView
//   ui/screens/CarModeScreen.kt
//       -> CarModeView
//   ui/screens/AlwaysOnDisplayScreen.kt
//       -> AlwaysOnDisplayView
//   ui/screens/musicrecognition/MusicRecognitionScreen.kt
//       -> MusicRecognitionView (native ShazamKit via MusicRecognizer)
//   ui/component/Lyrics.kt + ui/menu/LyricsMenu.kt + LyricsCardLayouts.kt
//       -> LyricsShareCardView
//   ui/component/WidgetSettings.kt
//       -> WidgetSettingsView (settings stored; WidgetKit extension is a
//          separate target, see note in the view)
// iOS-impossible / limited items are called out in captions inside each view.

// MARK: - 1. Equalizer (PlayerMenu.kt EqSection + EqualizerModels.kt)

/// EqProfile from EqualizerModels.kt (bandLevelsMb in millibels, -1500...1500).
struct EqProfile: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var bandCenterFreqHz: [Int] = []
    var bandLevelsMb: [Int] = []
    var outputGainMb: Int = 0
    var bassBoostStrength: Int = 0
    var virtualizerStrength: Int = 0
}

enum EqualizerStore {
    // Same DataStore key names as constants/PreferenceKeys.kt.
    static let bandFreqHz = [60, 230, 910, 3600, 14000]   // Android 5-band EQ centers
    static let minMb = -1500
    static let maxMb = 1500

    /// Android AudioEffect system presets (EqCapabilities.systemPresets).
    static let systemPresets: [EqProfile] = [
        EqProfile(id: "system:0", name: "Normal", bandLevelsMb: [0, 0, 0, 0, 0]),
        EqProfile(id: "system:1", name: "Classical", bandLevelsMb: [300, 0, 0, 400, 400]),
        EqProfile(id: "system:2", name: "Dance", bandLevelsMb: [600, 0, 200, 400, 100]),
        EqProfile(id: "flat", name: "Flat", bandLevelsMb: [0, 0, 0, 0, 0]),
        EqProfile(id: "system:3", name: "Folk", bandLevelsMb: [300, 0, 0, 200, -100]),
        EqProfile(id: "system:4", name: "Heavy Metal", bandLevelsMb: [400, 100, 900, 300, 0]),
        EqProfile(id: "system:5", name: "Hip Hop", bandLevelsMb: [500, 300, 0, 100, 300]),
        EqProfile(id: "system:6", name: "Jazz", bandLevelsMb: [400, 200, -200, 200, 500]),
        EqProfile(id: "system:7", name: "Pop", bandLevelsMb: [-100, 200, 500, 100, -200]),
        EqProfile(id: "system:8", name: "Rock", bandLevelsMb: [500, 300, -100, 300, 500]),
        EqProfile(id: "system:9", name: "Bass Boost", bandLevelsMb: [800, 500, 0, 0, 0]),
        EqProfile(id: "system:10", name: "Treble Boost", bandLevelsMb: [0, 0, 0, 500, 800]),
    ]

    static func loadBands() -> [Int] {
        let raw = UserDefaults.standard.string(forKey: "equalizerBandLevelsMb") ?? ""
        let values = raw.split(separator: ",").compactMap { Int($0) }
        return values.count == bandFreqHz.count ? values : [Int](repeating: 0, count: bandFreqHz.count)
    }
    static func saveBands(_ bands: [Int]) {
        UserDefaults.standard.set(bands.map(String.init).joined(separator: ","),
                                  forKey: "equalizerBandLevelsMb")
    }
    static func loadCustomProfiles() -> [EqProfile] {
        guard let data = UserDefaults.standard.data(forKey: "equalizerCustomProfilesJson"),
              let profiles = try? JSONDecoder().decode([EqProfile].self, from: data)
        else { return [] }
        return profiles
    }
    static func saveCustomProfiles(_ profiles: [EqProfile]) {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: "equalizerCustomProfilesJson")
        }
    }
}

struct EqualizerView: View {
    @AppStorage(PrefKey.equalizerEnabled) private var enabled = false
    @AppStorage("equalizerOutputGainEnabled") private var outputGainEnabled = false
    @AppStorage("equalizerOutputGainMb") private var outputGainMb = 0
    @AppStorage("equalizerBassBoostEnabled") private var bassBoostEnabled = false
    @AppStorage("equalizerBassBoostStrength") private var bassBoostStrength = 0
    @AppStorage("equalizerVirtualizerEnabled") private var virtualizerEnabled = false
    @AppStorage("equalizerVirtualizerStrength") private var virtualizerStrength = 0
    @AppStorage("equalizerSelectedProfileId") private var selectedProfileId = "flat"

    @State private var bands: [Int] = EqualizerStore.loadBands()
    @State private var customProfiles: [EqProfile] = EqualizerStore.loadCustomProfiles()
    @State private var newProfileName = ""
    @State private var showSaveProfile = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Toggle(isOn: $enabled) {
                    Text("Equalizer").font(.poppins(16, weight: .semibold))
                }
                .tint(OTTheme.accent)

                // EqSection: Presets (FilterChips in PlayerMenu.kt)
                sectionTitle("Presets")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EqualizerStore.systemPresets + customProfiles) { profile in
                            chip(profile.name, selected: selectedProfileId == profile.id) {
                                apply(profile)
                            }
                        }
                    }
                }
                HStack {
                    Button("Save profile") { showSaveProfile = true }
                        .font(.poppins(13, weight: .medium))
                        .foregroundStyle(OTTheme.accent)
                    Spacer()
                    Button("Reset") {
                        apply(EqProfile(id: "flat", name: "Flat",
                                        bandLevelsMb: [Int](repeating: 0, count: 5)))
                    }
                    .font(.poppins(13, weight: .medium))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
                }

                // EqSection: Bands (vertical sliders, -15 dB ... +15 dB)
                sectionTitle("Bands")
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(Array(EqualizerStore.bandFreqHz.enumerated()), id: \.offset) { index, freq in
                        VStack(spacing: 6) {
                            Text(String(format: "%+.0f", Double(bands[index]) / 100))
                                .font(.poppins(11, weight: .medium))
                                .foregroundStyle(OTTheme.accent)
                            Slider(
                                value: Binding(
                                    get: { Double(bands[index]) },
                                    set: { newValue in
                                        bands[index] = Int(newValue)
                                        selectedProfileId = "manual"
                                        EqualizerStore.saveBands(bands)
                                    }),
                                in: Double(EqualizerStore.minMb)...Double(EqualizerStore.maxMb),
                                step: 100)
                            .tint(OTTheme.accent)
                            .rotationEffect(.degrees(-90))
                            .frame(width: 150, height: 28)
                            .frame(width: 44, height: 150)
                            Text(freq >= 1000 ? "\(freq / 1000)k" : "\(freq)")
                                .font(.poppins(11))
                                .foregroundStyle(OTTheme.onSurfaceVariant)
                            Text("Hz").font(.poppins(9)).foregroundStyle(OTTheme.outline)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 12)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .opacity(enabled ? 1 : 0.45)
                .disabled(!enabled)

                // Output gain / Bass boost / Virtualizer (EqSettings)
                sectionTitle("Effects")
                VStack(spacing: 14) {
                    effectRow(title: "Output gain", isOn: $outputGainEnabled,
                              value: Binding(get: { Double(outputGainMb) },
                                             set: { outputGainMb = Int($0) }),
                              range: -1500...1500, unit: "dB", scale: 100)
                    effectRow(title: "Bass boost", isOn: $bassBoostEnabled,
                              value: Binding(get: { Double(bassBoostStrength) },
                                             set: { bassBoostStrength = Int($0) }),
                              range: 0...1000, unit: "", scale: 10)
                    effectRow(title: "Virtualizer", isOn: $virtualizerEnabled,
                              value: Binding(get: { Double(virtualizerStrength) },
                                             set: { virtualizerStrength = Int($0) }),
                              range: 0...1000, unit: "", scale: 10)
                }
                .padding(16)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 24))

                Text("iOS note: AVPlayer has no system equalizer / bass-boost / virtualizer like Android AudioEffect, and there is no system EQ panel to open. Settings are saved with the same keys as Android and will apply once playback moves to an AVAudioEngine graph; they do not change sound yet.")
                    .font(.poppins(12))
                    .foregroundStyle(OTTheme.onSurfaceVariant)
            }
            .padding(16)
        }
        .background(OTTheme.background)
        .navigationTitle("Equalizer")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Save profile", isPresented: $showSaveProfile) {
            TextField("Profile name", text: $newProfileName)
            Button("Save") {
                let name = newProfileName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                let profile = EqProfile(
                    id: "custom:\(UUID().uuidString)", name: name,
                    bandCenterFreqHz: EqualizerStore.bandFreqHz,
                    bandLevelsMb: bands,
                    outputGainMb: outputGainMb,
                    bassBoostStrength: bassBoostStrength,
                    virtualizerStrength: virtualizerStrength)
                customProfiles.append(profile)
                EqualizerStore.saveCustomProfiles(customProfiles)
                selectedProfileId = profile.id
                newProfileName = ""
            }
            Button("Cancel", role: .cancel) { newProfileName = "" }
        }
    }

    private func apply(_ profile: EqProfile) {
        bands = profile.bandLevelsMb.count == 5
            ? profile.bandLevelsMb : [Int](repeating: 0, count: 5)
        selectedProfileId = profile.id
        EqualizerStore.saveBands(bands)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(.poppins(15, weight: .semibold)).foregroundStyle(.white)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.poppins(13, weight: .medium))
                .foregroundStyle(selected ? .white : OTTheme.onSurfaceVariant)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(selected ? OTTheme.accent : OTTheme.surfaceContainerHigh)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func effectRow(title: String, isOn: Binding<Bool>, value: Binding<Double>,
                           range: ClosedRange<Double>, unit: String, scale: Double) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).font(.poppins(14)).foregroundStyle(.white)
                Spacer()
                Text(unit.isEmpty
                     ? "\(Int(value.wrappedValue / scale))"
                     : String(format: "%+.0f %@", value.wrappedValue / scale, unit))
                    .font(.poppins(12)).foregroundStyle(OTTheme.accent)
                Toggle("", isOn: isOn).labelsHidden().tint(OTTheme.accent)
            }
            Slider(value: value, in: range, step: scale)
                .tint(OTTheme.accent)
                .disabled(!isOn.wrappedValue)
                .opacity(isOn.wrappedValue ? 1 : 0.4)
        }
    }
}

// MARK: - 2. Song menu (ui/menu/SongMenu.kt + PlayerMenu.kt)

/// Full SongMenu.kt action list as a bottom sheet. Present with
/// `.sheet { SongMenuView(song: song) }` from any row / player.
struct SongMenuView: View {
    var song: SongItem
    /// Set when opened from a local playlist (enables "Remove from playlist").
    var playlistId: String? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var downloads = DownloadManager.shared

    @State private var showAddToPlaylist = false
    @State private var showEdit = false
    @State private var showDetails = false
    @State private var toast: String?
    @State private var editTitle = ""
    @State private var editArtist = ""
    @State private var isLiked = false
    @State private var inLibrary = false
    @State private var isPinned = false

    private var youtubeURL: URL {
        URL(string: "https://music.youtube.com/watch?v=\(song.id)")!
    }

    var body: some View {
        NavigationStack {
            List {
                // Header (SongMenu top row: thumbnail, title, artist)
                HStack(spacing: 12) {
                    ArtworkView(url: song.thumbnailURL, size: 56,
                                cornerRadius: OTTheme.thumbnailCornerRadius)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).font(.poppins(16, weight: .semibold))
                            .foregroundStyle(.white).lineLimit(2)
                        Text(song.artistNames).font(.poppins(13))
                            .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                    }
                    Spacer()
                    Button { toggleLike() } label: {
                        Image(systemName: isLiked ? "heart.fill" : "heart")
                            .foregroundStyle(isLiked ? OTTheme.accent : OTTheme.onSurfaceVariant)
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                }
                .listRowBackground(OTTheme.background)

                Group {
                    action("Play next", "text.line.first.and.arrowtriangle.forward") {
                        player.playNext(song); close("Added to play next")
                    }
                    action("Add to queue", "text.append") {
                        player.addToQueue(song); close("Added to queue")
                    }
                    action("Start radio", "dot.radiowaves.left.and.right") {
                        dismiss()
                        Task { await player.playRadio(from: song) }
                    }
                    action(inLibrary ? "Remove from library" : "Add to library",
                           inLibrary ? "bookmark.slash" : "bookmark") {
                        toggleLibrary()
                    }
                    action("Add to playlist", "music.note.list") {
                        showAddToPlaylist = true
                    }
                    if playlistId != nil {
                        action("Remove from playlist", "minus.circle", destructive: true) {
                            removeFromPlaylist()
                        }
                    }
                    if downloads.downloadedIds.contains(song.id) {
                        action("Remove download", "trash", destructive: true) {
                            downloads.delete(song.id); close("Download removed")
                        }
                    } else if downloads.downloading[song.id] != nil {
                        HStack {
                            Label("Downloading…", systemImage: "arrow.down.circle")
                                .font(.poppins(15)).foregroundStyle(.white)
                            Spacer()
                            ProgressView(value: downloads.downloading[song.id] ?? 0)
                                .frame(width: 70).tint(OTTheme.accent)
                        }
                    } else {
                        action("Download", "arrow.down.circle") {
                            Task { await downloads.download(song) }
                            close("Downloading")
                        }
                    }
                    if let album = song.album, let albumId = album.id {
                        NavigationLink {
                            AlbumView(browseId: albumId, title: album.name)
                        } label: { rowLabel("View album", "opticaldisc") }
                    }
                    if let artist = song.artists.first, let artistId = artist.id {
                        NavigationLink {
                            ArtistView(browseId: artistId, name: artist.name)
                        } label: { rowLabel("View artist", "person") }
                    }
                    action(isPinned ? "Remove from speed dial" : "Pin to speed dial",
                           isPinned ? "pin.slash" : "pin") {
                        togglePin()
                    }
                    action("Edit song", "pencil") {
                        editTitle = song.title
                        editArtist = song.artistNames
                        showEdit = true
                    }
                    action("Refetch", "arrow.clockwise") {
                        // Android refetches metadata + lyrics; iOS clears the
                        // cached lyrics row so the next open re-downloads them.
                        let sid = song.id
                        let cached = (try? context.fetch(FetchDescriptor<LyricsEntity>(
                            predicate: #Predicate { $0.id == sid }))) ?? []
                        cached.forEach { context.delete($0) }
                        try? context.save()
                        close("Refetching on next play")
                    }
                    action("Copy link", "link") {
                        UIPasteboard.general.string = youtubeURL.absoluteString
                        close("Link copied")
                    }
                    ShareLink(item: youtubeURL) { rowLabel("Share", "square.and.arrow.up") }
                    action("Remove from history", "clock.arrow.circlepath") {
                        let sid = song.id
                        let events = (try? context.fetch(FetchDescriptor<EventEntity>(
                            predicate: #Predicate { $0.songId == sid }))) ?? []
                        events.forEach { context.delete($0) }
                        try? context.save()
                        close("Removed from history")
                    }
                    action("Remove from cache", "internaldrive") {
                        downloads.delete(song.id)
                        close("Cache cleared")
                    }
                    action("Details", "info.circle") { showDetails = true }
                }
                .listRowBackground(OTTheme.background)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(OTTheme.background)
            .navigationTitle("Song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.foregroundStyle(OTTheme.accent)
                }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast).font(.poppins(13, weight: .medium)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(OTTheme.surfaceContainerHigh)
                        .clipShape(Capsule())
                        .padding(.bottom, 20)
                        .transition(.opacity)
                }
            }
            .sheet(isPresented: $showAddToPlaylist) { AddToPlaylistView(song: song) }
            .alert("Edit song", isPresented: $showEdit) {
                TextField("Song title", text: $editTitle)
                TextField("Artist name", text: $editArtist)
                Button("Save") { saveEdit() }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Details", isPresented: $showDetails) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(detailsText)
            }
            .onAppear { loadState() }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var detailsText: String {
        var lines = ["Title: \(song.title)", "Artist: \(song.artistNames)"]
        if let album = song.album?.name, !album.isEmpty { lines.append("Album: \(album)") }
        if !song.durationText.isEmpty { lines.append("Duration: \(song.durationText)") }
        lines.append("Video ID: \(song.id)")
        lines.append("Downloaded: \(downloads.downloadedIds.contains(song.id) ? "Yes" : "No")")
        return lines.joined(separator: "\n")
    }

    private func rowLabel(_ title: String, _ icon: String, destructive: Bool = false) -> some View {
        Label {
            Text(title).font(.poppins(15))
                .foregroundStyle(destructive ? OTTheme.accent : .white)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(destructive ? OTTheme.accent : OTTheme.onSurfaceVariant)
        }
    }

    private func action(_ title: String, _ icon: String, destructive: Bool = false,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) { rowLabel(title, icon, destructive: destructive) }
            .buttonStyle(.plain)
    }

    private func close(_ message: String) {
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { dismiss() }
    }

    private func entity() -> SongEntity? {
        let sid = song.id
        return try? context.fetch(FetchDescriptor<SongEntity>(
            predicate: #Predicate { $0.id == sid })).first
    }

    private func loadState() {
        let e = entity()
        isLiked = e?.liked ?? false
        inLibrary = e?.inLibrary != nil
        let pinned = UserDefaults.standard.stringArray(forKey: "speedDialSongIds") ?? []
        isPinned = pinned.contains(song.id)
    }

    private func toggleLike() {
        LibraryStore.toggleLike(song: song, context: context)
        isLiked.toggle()
        inLibrary = true
    }

    private func toggleLibrary() {
        let e = LibraryStore.upsert(song: song, context: context, inLibrary: !inLibrary)
        e.inLibrary = inLibrary ? nil : .now
        try? context.save()
        inLibrary.toggle()
        close(inLibrary ? "Added to library" : "Removed from library")
    }

    private func removeFromPlaylist() {
        guard let playlistId else { return }
        let sid = song.id
        let maps = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
            predicate: #Predicate { $0.playlistId == playlistId && $0.songId == sid }))) ?? []
        maps.forEach { context.delete($0) }
        try? context.save()
        close("Removed from playlist")
    }

    private func togglePin() {
        var pinned = UserDefaults.standard.stringArray(forKey: "speedDialSongIds") ?? []
        if isPinned { pinned.removeAll { $0 == song.id } } else { pinned.append(song.id) }
        UserDefaults.standard.set(pinned, forKey: "speedDialSongIds")
        isPinned.toggle()
        close(isPinned ? "Pinned to speed dial" : "Removed from speed dial")
    }

    private func saveEdit() {
        let e = LibraryStore.upsert(song: song, context: context, inLibrary: true)
        if !editTitle.trimmingCharacters(in: .whitespaces).isEmpty {
            e.title = editTitle.trimmingCharacters(in: .whitespaces)
        }
        try? context.save()
        close("Song updated")
    }
}

// MARK: - 3. Car mode (ui/screens/CarModeScreen.kt)

/// Big-button driving UI. iOS note: real CarPlay needs an Apple entitlement
/// (com.apple.developer.carplay-audio) granted per-app; this is the in-app
/// car mode, same as Android's CarModeScreen (not Android Auto).
struct CarModeView: View {
    @ObservedObject private var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss
    @State private var showQueue = false

    var body: some View {
        ZStack {
            OTTheme.background.ignoresSafeArea()
            VStack(spacing: 24) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 34)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                    Spacer()
                    Text("Car mode").font(.poppins(18, weight: .semibold)).foregroundStyle(.white)
                    Spacer()
                    Button { showQueue = true } label: {
                        Image(systemName: "list.bullet.circle.fill")
                            .font(.system(size: 34)).foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }

                if let song = player.currentSong {
                    ArtworkView(url: song.thumbnailURL, size: 240, cornerRadius: 24)
                    VStack(spacing: 6) {
                        Text(song.title).font(.poppins(26, weight: .bold))
                            .foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2)
                        Text(song.artistNames).font(.poppins(19))
                            .foregroundStyle(OTTheme.onSurfaceVariant).lineLimit(1)
                    }
                    .padding(.horizontal, 24)

                    ProgressView(value: player.duration > 0
                                 ? player.currentTime / player.duration : 0)
                        .tint(OTTheme.accent)
                        .scaleEffect(y: 2.2)
                        .padding(.horizontal, 32)

                    HStack(spacing: 28) {
                        bigButton("backward.fill", size: 76) {
                            Task { await player.previous() }
                        }
                        Button { player.togglePlayPause() } label: {
                            ZStack {
                                Circle().fill(OTTheme.accent).frame(width: 112, height: 112)
                                if player.isBuffering {
                                    ProgressView().tint(.white).scaleEffect(1.6)
                                } else {
                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 46)).foregroundStyle(.white)
                                }
                            }
                        }
                        bigButton("forward.fill", size: 76) {
                            Task { await player.next() }
                        }
                    }

                    HStack(spacing: 20) {
                        bigButton("gobackward.10", size: 60) {
                            player.seek(to: max(0, player.currentTime - 10))
                        }
                        bigButton("goforward.10", size: 60) {
                            player.seek(to: player.currentTime + 10)
                        }
                        bigButton(player.shuffleEnabled ? "shuffle.circle.fill" : "shuffle",
                                  size: 60,
                                  tint: player.shuffleEnabled ? OTTheme.accent : .white) {
                            player.shuffleEnabled.toggle()
                        }
                        bigButton(player.repeatMode == .one ? "repeat.1" : "repeat",
                                  size: 60,
                                  tint: player.repeatMode == .off ? .white : OTTheme.accent) {
                            player.repeatMode =
                                RepeatMode(rawValue: (player.repeatMode.rawValue + 1) % 3) ?? .off
                        }
                    }
                } else {
                    Spacer()
                    Image(systemName: "car.fill").font(.system(size: 72))
                        .foregroundStyle(OTTheme.outline)
                    Text("Nothing playing").font(.poppins(22, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Play a song first, then come back to car mode.")
                        .font(.poppins(15)).foregroundStyle(OTTheme.onSurfaceVariant)
                    Spacer()
                }
                Spacer(minLength: 0)
            }
            .padding(20)
        }
        .sheet(isPresented: $showQueue) {
            NavigationStack { QueueView() }
                .presentationDetents([.large])
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func bigButton(_ icon: String, size: CGFloat, tint: Color = .white,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(OTTheme.surfaceContainerHigh).frame(width: size, height: size)
                Image(systemName: icon)
                    .font(.system(size: size * 0.38)).foregroundStyle(tint)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. Always-on display (ui/screens/AlwaysOnDisplayScreen.kt)

/// Dim clock + now playing. iOS note: there is no true always-on display API
/// for third-party apps (no AOD entitlement, lock screen is system-owned).
/// This keeps the screen awake at minimum brightness while the app is open;
/// iPhone 14 Pro+ AOD only shows the system lock screen.
struct AlwaysOnDisplayView: View {
    @ObservedObject private var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss
    @State private var savedBrightness: CGFloat = UIScreen.main.brightness
    @State private var offsetTick = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            // Slow pixel-shift (burn-in protection, like Android AOD drift).
            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(spacing: 18) {
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.poppins(76, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.poppins(17))
                        .foregroundStyle(.white.opacity(0.45))
                    if let song = player.currentSong {
                        VStack(spacing: 6) {
                            ArtworkView(url: song.thumbnailURL, size: 120, cornerRadius: 24)
                                .opacity(0.75)
                            Text(song.title).font(.poppins(19, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                            Text(song.artistNames).font(.poppins(15))
                                .foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                            HStack(spacing: 36) {
                                Button { Task { await player.previous() } } label: {
                                    Image(systemName: "backward.fill")
                                        .font(.title2).foregroundStyle(.white.opacity(0.7))
                                }
                                Button { player.togglePlayPause() } label: {
                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.title).foregroundStyle(OTTheme.accent.opacity(0.9))
                                }
                                Button { Task { await player.next() } } label: {
                                    Image(systemName: "forward.fill")
                                        .font(.title2).foregroundStyle(.white.opacity(0.7))
                                }
                            }
                            .padding(.top, 6)
                        }
                        .padding(.top, 24)
                    }
                    Text("Tap anywhere to exit")
                        .font(.poppins(12)).foregroundStyle(.white.opacity(0.25))
                        .padding(.top, 28)
                }
                .offset(x: CGFloat((offsetTick % 5) - 2) * 3,
                        y: CGFloat(((offsetTick / 5) % 5) - 2) * 3)
                .onChange(of: context.date) { _, _ in offsetTick += 1 }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { dismiss() }
        .onAppear {
            savedBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 0.05
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIScreen.main.brightness = savedBrightness
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .statusBarHidden(true)
    }
}

// MARK: - 5. Music recognition (musicrecognition/MusicRecognitionScreen.kt)

struct MusicRecognitionView: View {
    @State private var searching = false
    @State private var status: String?
    #if canImport(ShazamKit)
    @StateObject private var recognizer = MusicRecognizer()
    #endif

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            #if canImport(ShazamKit)
            Button {
                recognizer.isListening ? recognizer.stop() : recognizer.start()
            } label: {
                ZStack {
                    Circle()
                        .fill(recognizer.isListening
                              ? OTTheme.accent.opacity(0.18) : OTTheme.surfaceContainerHigh)
                        .frame(width: 190, height: 190)
                    Circle()
                        .stroke(OTTheme.accent, lineWidth: recognizer.isListening ? 3 : 1.5)
                        .frame(width: 190, height: 190)
                    Image(systemName: recognizer.isListening ? "waveform" : "shazam.logo.fill")
                        .font(.system(size: 74))
                        .foregroundStyle(OTTheme.accent)
                        .symbolEffect(.pulse, isActive: recognizer.isListening)
                }
            }
            .buttonStyle(.plain)

            Text(recognizer.isListening ? "Listening…" : "Tap to listen")
                .font(.poppins(20, weight: .semibold)).foregroundStyle(.white)
            Text("Play music nearby and OpenTune will identify it with Shazam.")
                .font(.poppins(14)).foregroundStyle(OTTheme.onSurfaceVariant)
                .multilineTextAlignment(.center).padding(.horizontal, 36)

            if let result = recognizer.result, !result.isEmpty {
                VStack(spacing: 12) {
                    Text(result).font(.poppins(18, weight: .semibold))
                        .foregroundStyle(.white).multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        Button {
                            Task { await playResult(result) }
                        } label: {
                            Label(searching ? "Searching…" : "Play in OpenTune",
                                  systemImage: "play.fill")
                                .font(.poppins(14, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OTTheme.accent)
                        .disabled(searching)
                        Button("Listen again") { recognizer.start() }
                            .font(.poppins(14, weight: .medium))
                            .foregroundStyle(OTTheme.accent)
                    }
                    if let status {
                        Text(status).font(.poppins(13))
                            .foregroundStyle(OTTheme.onSurfaceVariant)
                    }
                }
                .padding(18)
                .background(OTTheme.surfaceContainer)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .padding(.horizontal, 20)
            }
            #else
            EmptyPlaceholder(icon: "shazam.logo.fill", title: "Music recognition",
                             message: "ShazamKit is not available in this build.")
            #endif
            Spacer()
            Text("iOS note: native ShazamKit needs the ShazamKit capability / MusicKit identifier on the App ID; without it recognition returns no match. Android used a reverse-engineered Shazam signature instead.")
                .font(.poppins(11)).foregroundStyle(OTTheme.outline)
                .multilineTextAlignment(.center).padding(.horizontal, 28)
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OTTheme.background)
        .navigationTitle("Music recognition")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func playResult(_ result: String) async {
        searching = true
        status = nil
        defer { searching = false }
        let query = result.replacingOccurrences(of: " — ", with: " ")
        guard let sections = try? await InnerTube.shared.search(query: query, filter: .songs)
        else {
            status = "Search failed. Check your connection."
            return
        }
        for item in sections.flatMap(\.items) {
            if case .song(let song) = item {
                await PlayerEngine.shared.playRadio(from: song)
                status = "Playing \(song.title)"
                return
            }
        }
        status = "No match found on YouTube Music."
    }
}

// MARK: - 6. Lyrics share card (ui/component/Lyrics.kt, LyricsCardLayouts.kt)

/// Renders selected lyric lines on an artwork-tinted card and shares the PNG
/// (Android: LyricsShareCarouselSheet / LyricsImageCard -> bitmap share).
struct LyricsShareCardView: View {
    var song: SongItem
    var lines: [String]

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<Int>
    @State private var styleIndex = 0
    @State private var shareURL: URL?

    init(song: SongItem, lines: [String]) {
        self.song = song
        self.lines = lines
        _selected = State(initialValue: Set(lines.indices.prefix(4)))
    }

    private var selectedLines: [String] {
        lines.indices.filter { selected.contains($0) }.map { lines[$0] }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    card
                        .frame(width: 340, height: 425)
                        .clipShape(RoundedRectangle(cornerRadius: 24))
                        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)

                    Picker("Style", selection: $styleIndex) {
                        Text("Dark").tag(0)
                        Text("Accent").tag(1)
                        Text("Glass").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Select lines (max 6)")
                            .font(.poppins(14, weight: .semibold)).foregroundStyle(.white)
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            Button {
                                if selected.contains(index) {
                                    selected.remove(index)
                                } else if selected.count < 6 {
                                    selected.insert(index)
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: selected.contains(index)
                                          ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected.contains(index)
                                                         ? OTTheme.accent : OTTheme.outline)
                                    Text(line).font(.poppins(14))
                                        .foregroundStyle(.white).multilineTextAlignment(.leading)
                                    Spacer()
                                }
                                .padding(.vertical, 7)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)

                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Label("Share lyrics card", systemImage: "square.and.arrow.up")
                                .font(.poppins(15, weight: .semibold))
                                .frame(maxWidth: .infinity).padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(OTTheme.accent)
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.vertical, 20)
            }
            .background(OTTheme.background)
            .navigationTitle("Share lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.foregroundStyle(OTTheme.accent)
                }
            }
            .task(id: "\(selected.sorted())-\(styleIndex)") { renderCard() }
        }
        .presentationDetents([.large])
    }

    /// The card itself (also the ImageRenderer source, 4:5 like Android).
    private var card: some View {
        ZStack {
            switch styleIndex {
            case 1:
                LinearGradient(colors: [OTTheme.accent, Color(red: 0.35, green: 0.05, blue: 0.12)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            case 2:
                ZStack {
                    AsyncImage(url: song.thumbnailURL) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else { OTTheme.surfaceContainer }
                    }
                    Color.black.opacity(0.55)
                }
            default:
                OTTheme.surfaceContainer
            }
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    ArtworkView(url: song.thumbnailURL, size: 54, cornerRadius: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).font(.poppins(16, weight: .bold))
                            .foregroundStyle(.white).lineLimit(1)
                        Text(song.artistNames).font(.poppins(13))
                            .foregroundStyle(.white.opacity(0.75)).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "music.note")
                        .foregroundStyle(styleIndex == 1 ? .white : OTTheme.accent)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(selectedLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.poppins(23, weight: .bold))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                Text("OpenTune")
                    .font(.poppins(13, weight: .semibold))
                    .foregroundStyle(styleIndex == 1 ? .white.opacity(0.9) : OTTheme.accent)
            }
            .padding(26)
        }
        .frame(width: 340, height: 425)
    }

    @MainActor private func renderCard() {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        guard let image = renderer.uiImage, let data = image.pngData() else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("opentune-lyrics-\(song.id).png")
        try? data.write(to: url)
        shareURL = url
    }
}

// MARK: - 7. Widget settings (ui/component/WidgetSettings.kt)

/// Android Glance widget options. iOS note: home-screen widgets are a
/// separate WidgetKit extension target with an App Group; these settings are
/// stored with the same keys so the extension can read them once added.
struct WidgetSettingsView: View {
    @AppStorage("widgetBackground") private var background = "blur"
    @AppStorage("widgetCornerRadius") private var cornerRadius = 24.0
    @AppStorage("widgetScrimIntensity") private var scrim = 0.45
    @AppStorage("widgetShowProgressBar") private var showProgress = true
    @ObservedObject private var player = PlayerEngine.shared

    var body: some View {
        Form {
            Section("Preview") {
                HStack(spacing: 12) {
                    ArtworkView(url: player.currentSong?.thumbnailURL, size: 52,
                                cornerRadius: 10)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(player.currentSong?.title ?? "No song playing")
                            .font(.poppins(15, weight: .semibold)).foregroundStyle(.white)
                            .lineLimit(1)
                        Text(player.currentSong?.artistNames ?? "OpenTune")
                            .font(.poppins(13)).foregroundStyle(OTTheme.onSurfaceVariant)
                            .lineLimit(1)
                        if showProgress {
                            ProgressView(value: player.duration > 0
                                         ? player.currentTime / player.duration : 0)
                                .tint(OTTheme.accent)
                        }
                    }
                    Spacer()
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .foregroundStyle(OTTheme.accent).font(.title3)
                }
                .padding(14)
                .background(
                    background == "solid" ? OTTheme.surfaceContainerHigh
                        : background == "dominant" ? OTTheme.accent.opacity(0.35)
                        : OTTheme.surfaceContainer)
                .overlay(Color.black.opacity(scrim * 0.5))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .listRowBackground(OTTheme.background)
            }
            Section("Widget") {
                Picker("Background", selection: $background) {
                    Text("Blur").tag("blur")
                    Text("Dominant color").tag("dominant")
                    Text("Solid").tag("solid")
                }
                VStack(alignment: .leading) {
                    Text("Corner radius: \(Int(cornerRadius))")
                        .font(.poppins(14)).foregroundStyle(.white)
                    Slider(value: $cornerRadius, in: 0...36, step: 2).tint(OTTheme.accent)
                }
                VStack(alignment: .leading) {
                    Text("Scrim intensity: \(Int(scrim * 100))%")
                        .font(.poppins(14)).foregroundStyle(.white)
                    Slider(value: $scrim, in: 0...1).tint(OTTheme.accent)
                }
                Toggle("Show progress bar", isOn: $showProgress).tint(OTTheme.accent)
            }
            Section {
                Text("iOS widgets need a WidgetKit extension target + App Group entitlement; settings above are saved and ready for it. Blur background uses system material in the widget (no live artwork blur like Android Glance).")
                    .font(.poppins(12)).foregroundStyle(OTTheme.onSurfaceVariant)
            }
        }
        .scrollContentBackground(.hidden)
        .background(OTTheme.background)
        .navigationTitle("Widget settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}
