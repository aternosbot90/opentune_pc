import SwiftUI
import SwiftData

// Mirrors ui/player/MiniPlayer.kt, Player.kt, Queue.kt, LyricsScreen.kt.

struct MiniPlayerView: View {
    @ObservedObject var player = PlayerEngine.shared
    @State private var showPlayer = false
    @State private var dragOffsetY: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var artworkSize: CGFloat = 46
    @AppStorage(PrefKey.customThemeColor) private var customThemeColor = ""
    @AppStorage(PrefKey.darkMode) private var darkMode = "AUTO"
    @AppStorage(PrefKey.pureBlack) private var pureBlack = false
    @AppStorage(PrefKey.enableLiquidGlass) private var liquidGlass = false
    @Environment(\.colorScheme) private var systemScheme

    private var isLight: Bool {
        darkMode == "OFF" || (darkMode == "AUTO" && systemScheme == .light)
    }
    private var accent: Color { OTTheme.accentColor(for: customThemeColor) }

    var body: some View {
        if let song = player.currentSong {
            VStack(spacing: 0) {
                ProgressView(value: player.duration > 0 ? player.currentTime / player.duration : 0)
                    .progressViewStyle(.linear)
                    .tint(accent)
                HStack(spacing: 8) {
                    ArtworkView(url: song.thumbnailURL, size: min(artworkSize, 56))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(song.title).font(.subheadline.weight(.medium)).lineLimit(1)
                        Text(song.artistNames).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .layoutPriority(1)   // truncates; controls never squeezed
                    Spacer(minLength: 4)
                    if player.isBuffering {
                        ProgressView().frame(width: 20)
                    }
                    Button { player.togglePlayPause() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3).otMinTapTarget()
                    }
                    Button { Task { await player.next() } } label: {
                        Image(systemName: "forward.fill").font(.title3).otMinTapTarget()
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }
            // minHeight: bar grows at large Dynamic Type instead of clipping.
            .frame(minHeight: OTTheme.miniPlayerHeight)
            .background(liquidGlass ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(.ultraThinMaterial.opacity(0.9)))
            .background(
                isLight
                    ? Color(.secondarySystemBackground).opacity(liquidGlass ? 0.5 : 0.9)
                    : (pureBlack ? Color.black.opacity(liquidGlass ? 0.45 : 0.88) : OTTheme.surfaceContainerHigh.opacity(liquidGlass ? 0.4 : 0.8))
            )
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16)
                .stroke(liquidGlass ? Color.white.opacity(0.35) : OTTheme.outline.opacity(0.5),
                        lineWidth: liquidGlass ? 0.8 : 0.5))
            .shadow(color: .black.opacity(0.4), radius: 14, y: 5)
            .offset(y: max(0, dragOffsetY))
            .opacity(max(0.25, 1.0 - Double(max(0, dragOffsetY)) / 120.0))
            .contentShape(Rectangle())
            .onTapGesture { showPlayer = true }
            .gesture(
                DragGesture(minimumDistance: 14, coordinateSpace: .local)
                    .onChanged { value in
                        if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                            dragOffsetY = value.translation.height
                        }
                    }
                    .onEnded { value in
                        if value.translation.height > 44 || value.predictedEndTranslation.height > 80 {
                            withAnimation(.easeOut(duration: 0.2)) {
                                dragOffsetY = 120
                            }
                            player.clearQueue()
                            dragOffsetY = 0
                        } else {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                dragOffsetY = 0
                            }
                        }
                    }
            )
            .sheet(isPresented: $showPlayer) {
                // Full player is intentionally full-height (not a peek sheet).
                PlayerFullView().presentationDetents([.large])
            }
        }
    }
}

struct PlayerView: View {
    @ObservedObject var player = PlayerEngine.shared
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0   // 0 player, 1 lyrics, 2 queue
    @State private var lyrics: [LyricsLine] = []
    @State private var lyricsLoading = false
    @State private var hinglish = false
    @State private var scrubbing: Double?

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Picker("", selection: $tab) {
                    Text("Player").tag(0)
                    Text("Lyrics").tag(1)
                    Text("Queue").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if tab == 1 {
                    lyricsView
                } else if tab == 2 {
                    QueueView()
                } else {
                    playerBody
                }
            }
            .navigationTitle(player.currentSong?.album?.name ?? "Now playing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "chevron.down") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if let song = player.currentSong {
                            Button { LibraryStore.toggleLike(song: song, context: context) } label: {
                                Label("Like", systemImage: "heart")
                            }
                            Button { Task { await DownloadManager.shared.download(song) } } label: {
                                Label("Download", systemImage: "arrow.down.circle")
                            }
                            ShareLink(item: URL(string: "https://music.youtube.com/watch?v=\(song.id)")!) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                        }
                        Menu("Sleep timer") {
                            ForEach([5, 10, 15, 30, 45, 60], id: \.self) { minutes in
                                Button("\(minutes) min") { player.setSleepTimer(minutes: minutes) }
                            }
                            Button("Off") { player.setSleepTimer(minutes: nil) }
                        }
                        Menu("Speed") {
                            ForEach([Float(0.5), 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                                Button("\(rate, specifier: "%.2f")x") { player.setRate(rate) }
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .task(id: player.currentSong?.id) { await loadLyrics() }
    }

    @ViewBuilder private var playerBody: some View {
        if let song = player.currentSong {
            GeometryReader { geo in
                let landscape = geo.size.width > geo.size.height
                let pad = OTResponsive.playerPadding(width: geo.size.width,
                                                     landscape: landscape)
                let side = OTResponsive.artworkSide(
                    width: geo.size.width, height: geo.size.height,
                    padding: pad, maxSide: landscape ? 280 : 300,
                    heightFraction: landscape ? 0.72 : 0.42)
                // Scrollable so landscape / accessibility text sizes can
                // never push controls off-screen.
                ScrollView(showsIndicators: false) {
                    Group {
                        if landscape {
                            HStack(alignment: .center, spacing: 24) {
                                ArtworkView(url: song.thumbnailURL, size: side,
                                            cornerRadius: 16)
                                    .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                                controlsColumn(song: song, availableWidth: geo.size.width - side - pad * 2 - 24)
                            }
                        } else {
                            VStack(spacing: 18) {
                                ArtworkView(url: song.thumbnailURL, size: side,
                                            cornerRadius: 16)
                                    .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
                                controlsColumn(song: song, availableWidth: geo.size.width - pad * 2)
                            }
                        }
                    }
                    .padding(.horizontal, pad)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geo.size.height)
                }
            }
        } else {
            EmptyPlaceholder(title: "Nothing playing")
            Spacer()
        }
    }

    @ViewBuilder private func controlsColumn(song: SongItem,
                                             availableWidth: CGFloat) -> some View {
        // 72pt play button + four 44pt targets; spacing absorbs the rest
        // (34 on Pro Max, ~20 on SE) instead of overflowing.
        let controlSpacing = min(34, max(8, (availableWidth - 248) / 4))
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text(song.title).font(.title3.bold()).multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.8)
                Text(song.artistNames).foregroundStyle(.secondary)
                    .lineLimit(1).multilineTextAlignment(.center)
            }
            if let error = player.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 4) {
                Slider(
                    value: Binding(
                        get: { scrubbing ?? player.currentTime },
                        set: { scrubbing = $0 }),
                    in: 0...max(player.duration, 1),
                    onEditingChanged: { editing in
                        if !editing, let value = scrubbing {
                            player.seek(to: value)
                            scrubbing = nil
                        }
                    })
                    .frame(minHeight: 44)
                HStack {
                    Text(format(scrubbing ?? player.currentTime)).fixedSize()
                    Spacer(minLength: 8)
                    if let end = player.sleepTimerEnd {
                        Text(end, style: .timer).font(.caption).lineLimit(1)
                        Spacer(minLength: 8)
                    }
                    Text(format(player.duration)).fixedSize()
                }
                .font(.caption).foregroundStyle(.secondary)
            }

            HStack(spacing: controlSpacing) {
                Button { player.shuffleEnabled.toggle() } label: {
                    Image(systemName: "shuffle")
                        .foregroundStyle(player.shuffleEnabled ? Color.accentColor : .secondary)
                        .otMinTapTarget()
                }
                Button { Task { await player.previous() } } label: {
                    Image(systemName: "backward.fill").font(.title).otMinTapTarget()
                }
                Button { player.togglePlayPause() } label: {
                    ZStack {
                        Circle().fill(Color.accentColor).frame(width: 72, height: 72)
                        if player.isBuffering {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.title).foregroundStyle(.white)
                        }
                    }
                }
                Button { Task { await player.next() } } label: {
                    Image(systemName: "forward.fill").font(.title).otMinTapTarget()
                }
                Button {
                    player.repeatMode = RepeatMode(rawValue: (player.repeatMode.rawValue + 1) % 3) ?? .off
                } label: {
                    Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                        .foregroundStyle(player.repeatMode == .off ? .secondary : Color.accentColor)
                        .otMinTapTarget()
                }
            }
            .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var lyricsView: some View {
        VStack {
            if lyrics.contains(where: { HinglishTransliterator.containsDevanagari($0.text) }) {
                Toggle("Hinglish", isOn: $hinglish)
                    .frame(minHeight: 44).padding(.horizontal, 20)
            }
            if lyricsLoading {
                ProgressView().frame(maxHeight: .infinity)
            } else if lyrics.isEmpty {
                EmptyPlaceholder(icon: "text.quote", title: "No lyrics found")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(lyrics) { line in
                                Text(displayText(line))
                                    .font(.title3.weight(isCurrent(line) ? .bold : .regular))
                                    .foregroundStyle(isCurrent(line) ? .primary : .secondary)
                                    .id(line.id)
                                    .onTapGesture {
                                        if let time = line.time { player.seek(to: time) }
                                    }
                            }
                        }
                        .padding(.horizontal, 20).padding(.vertical, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: currentLineId) { _, id in
                        if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                    }
                }
            }
        }
    }

    private func displayText(_ line: LyricsLine) -> String {
        hinglish ? HinglishTransliterator.transliterate(line.text) : line.text
    }

    private var currentLineId: UUID? {
        lyrics.last { ($0.time ?? .infinity) <= player.currentTime }?.id
    }
    private func isCurrent(_ line: LyricsLine) -> Bool { line.id == currentLineId }

    private func loadLyrics() async {
        guard let song = player.currentSong else { lyrics = []; return }
        lyricsLoading = true
        lyrics = await LyricsHelper.fetch(for: song)
        lyricsLoading = false
    }

    private func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct QueueView: View {
    @ObservedObject var player = PlayerEngine.shared
    var body: some View {
        List {
            ForEach(Array(player.queue.enumerated()), id: \.offset) { index, song in
                SongRow(song: song, isPlaying: index == player.currentIndex)
                    .onTapGesture {
                        Task { await player.play(songs: player.queue, startIndex: index) }
                    }
            }
            .onDelete { offsets in
                for i in offsets { player.removeFromQueue(at: i) }
            }
            .onMove { source, destination in
                if let from = source.first {
                    player.moveInQueue(from: from, to: destination > from ? destination - 1 : destination)
                }
            }
        }
        .listStyle(.plain)
        .toolbar { EditButton() }
    }
}
