import SwiftUI
import AVKit

struct NowPlayingView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss

    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared

    @State private var isDraggingSlider = false
    @State private var dragValue: Double = 0
    @State private var showQueue = false
    @State private var showLyrics = false
    @State private var showComments = false
    @State private var showCarMode = false
    @State private var showAOD = false
    @State private var seekFeedback: String?

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            if let song = player.currentSong {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 12) {
                        topBar(song)
                        songVideoSwitch

                        if player.isVideoMode {
                            VideoPlayer(player: player.player)
                                .frame(maxWidth: .infinity)
                                .frame(height: min(260, UIScreen.main.bounds.height * 0.32))
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .padding(.horizontal, 20)
                        } else {
                            artworkStage(song)
                        }

                        if player.showAiOverlay, let explanation = player.aiExplanation {
                            HStack(spacing: 10) {
                                Image(systemName: "sparkles")
                                    .foregroundColor(palette.primaryAccent)
                                Text(explanation)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(palette.textPrimary)
                                    .lineLimit(3)
                            }
                            .padding(12)
                            .frostedCard(palette, cornerRadius: 14)
                            .padding(.horizontal, 20)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }

                        if let err = player.playbackError, !err.isEmpty {
                            Text(err)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.red)
                                .padding(.horizontal, 16)
                        }

                        trackInfoRow(song)
                        seekBar
                        transportControls
                        aiBestPartRow(song)
                        actionPills
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 18)
                }
                .background(
                    GeometryReader { geo in
                        ZStack {
                            SongArtworkView(url: song.highResThumbnailURL, cornerRadius: 0)
                                .frame(width: geo.size.width, height: geo.size.height)
                                .clipped()
                                .blur(radius: settings.disableBlur ? 0 : 75)
                                .opacity(palette.isDark ? 0.34 : 0.16)

                            LinearGradient(
                                colors: [palette.background.opacity(0.45), palette.background.opacity(0.95)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                )
            }
        }
        .sheet(isPresented: $showQueue) { QueueView(palette: palette) }
        .sheet(isPresented: $showLyrics) { LyricsView(palette: palette) }
        .sheet(isPresented: $showComments) {
            if let id = player.currentSong?.id {
                CommentsView(palette: palette, videoId: id)
            }
        }
        .fullScreenCover(isPresented: $showCarMode) { CarModeView(palette: palette) }
        .fullScreenCover(isPresented: $showAOD) { AlwaysOnDisplayView(palette: palette) }
    }

    private func topBar(_ song: SongItem) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(palette.textPrimary)
                    .frame(width: 38, height: 38)
                    .frostedCard(palette, cornerRadius: 19)
            }
            .buttonStyle(.plain)

            Spacer()

            VStack(spacing: 2) {
                Text("NOW PLAYING")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1)
                    .foregroundColor(palette.textSecondary)
                Text(song.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                Task { await player.downloadSong(song) }
            } label: {
                Group {
                    if player.downloadingIds.contains(song.id) {
                        ProgressView().tint(palette.primaryAccent)
                    } else {
                        Image(systemName: player.isDownloaded(song) ? "checkmark.circle.fill" : "arrow.down.to.line")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(player.isDownloaded(song) ? palette.primaryAccent : palette.textPrimary)
                    }
                }
                .frame(width: 38, height: 38)
                .frostedCard(palette, cornerRadius: 19)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }

    private var songVideoSwitch: some View {
        HStack(spacing: 4) {
            Button {
                if player.isVideoMode { Task { await player.toggleVideoMode() } }
            } label: {
                Text("Song")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(!player.isVideoMode ? .white : palette.textSecondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(!player.isVideoMode ? palette.primaryAccent : Color.clear))
            }
            .buttonStyle(.plain)

            Button {
                if !player.isVideoMode { Task { await player.toggleVideoMode() } }
            } label: {
                Text("Video")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(player.isVideoMode ? .white : palette.textSecondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(player.isVideoMode ? palette.primaryAccent : Color.clear))
            }
            .buttonStyle(.plain)
        }
        .padding(4)
        .frostedCard(palette, cornerRadius: 24)
    }

    private func artworkStage(_ song: SongItem) -> some View {
        let sec = Int(settings.seekSeconds)
        let artSize = min(285, UIScreen.main.bounds.width - 72, UIScreen.main.bounds.height * 0.34)
        return ZStack {
            if settings.coverAnim, let animURL = player.animatedCoverURL {
                LoopingCoverVideoView(url: animURL)
                    .frame(width: artSize, height: artSize)
                    .clipShape(RoundedRectangle(cornerRadius: palette.cornerRadius, style: .continuous))
                    .shadow(color: Color.black.opacity(0.45), radius: 22, y: 10)
            } else {
                SongArtworkView(url: song.highResThumbnailURL, cornerRadius: palette.cornerRadius)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(width: artSize, height: artSize)
                    .scaleEffect(settings.coverAnim && player.isPlaying ? 1.0 : 0.94)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: player.isPlaying)
                    .shadow(color: Color.black.opacity(0.45), radius: 22, y: 10)
            }

            HStack(spacing: 0) {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        player.seekBy(-settings.seekSeconds)
                        flashSeek("-\(sec)s")
                    }
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        player.seekBy(settings.seekSeconds)
                        flashSeek("+\(sec)s")
                    }
            }
            .frame(width: artSize, height: artSize)

            if let seekFeedback {
                Text(seekFeedback)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.7)))
            }
        }
        .padding(.horizontal, 24)
    }

    private func trackInfoRow(_ song: SongItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.system(size: 15))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                player.toggleLike(song)
            } label: {
                Image(systemName: player.isLiked(song) ? "heart.fill" : "heart")
                    .font(.system(size: 20))
                    .foregroundColor(player.isLiked(song) ? palette.primaryAccent : palette.textPrimary)
                    .frame(width: 40, height: 40)
                    .frostedCard(palette, cornerRadius: 20)
            }
            .buttonStyle(.plain)

            Menu {
                if !player.playlists.isEmpty {
                    Menu("Add to Playlist") {
                        ForEach(player.playlists) { pl in
                            Button(pl.name) { player.addSong(song, toPlaylist: pl.id) }
                        }
                    }
                }
                Button("Download Offline") { Task { await player.downloadSong(song) } }
                ShareLink(item: URL(string: "https://music.youtube.com/watch?v=\(song.id)")!) {
                    Label("Share Song", systemImage: "square.and.arrow.up")
                }
                Button("Car Mode") { showCarMode = true }
                Button("Always-On Display") { showAOD = true }
                Menu(player.sleepTimerMinutesRemaining > 0 ? "Sleep Timer (\(player.sleepTimerMinutesRemaining)m)" : "Sleep Timer") {
                    Button("15 minutes") { player.setSleepTimer(minutes: 15) }
                    Button("30 minutes") { player.setSleepTimer(minutes: 30) }
                    Button("45 minutes") { player.setSleepTimer(minutes: 45) }
                    Button("60 minutes") { player.setSleepTimer(minutes: 60) }
                    if player.sleepTimerMinutesRemaining > 0 {
                        Button("Turn Off", role: .destructive) { player.setSleepTimer(minutes: 0) }
                    }
                }
                Menu("Speed (\(String(format: "%.2fx", settings.playbackSpeed)))") {
                    ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { sp in
                        Button(String(format: "%.2fx", sp)) {
                            settings.playbackSpeed = sp
                            player.applyPlaybackSpeed(sp)
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18))
                    .foregroundColor(palette.textPrimary)
                    .frame(width: 40, height: 40)
                    .frostedCard(palette, cornerRadius: 20)
            }
        }
        .padding(.horizontal, 24)
    }

    private var seekBar: some View {
        let total = max(player.duration, 1)
        let displayed = isDraggingSlider ? dragValue : player.currentTime

        return VStack(spacing: 6) {
            WavySeekBar(
                value: Binding(
                    get: { displayed },
                    set: { newVal in
                        isDraggingSlider = true
                        dragValue = newVal
                    }
                ),
                total: total,
                isPlaying: player.isPlaying,
                isWavy: settings.sliderStyle == .wavy,
                accentColor: palette.primaryAccent,
                trackColor: palette.border
            ) {
                player.seek(to: dragValue)
                isDraggingSlider = false
            }
            .frame(height: 28)

            HStack {
                Text(formatTime(displayed))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(palette.textSecondary)
                Spacer()
                if settings.showCodecBadge {
                    HStack(spacing: 6) {
                        Text(settings.audioQuality == .low ? "AAC LOW" : "OPUS HQ")
                        if let views = player.currentViewCountText, !views.isEmpty {
                            Text("• \(views)")
                        }
                    }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(palette.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceElevated))
                }
                Spacer()
                Text(formatTime(total))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundColor(palette.textSecondary)
            }
        }
        .padding(.horizontal, 24)
    }

    private var transportControls: some View {
        HStack(spacing: 24) {
            Button {
                player.shuffleEnabled.toggle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(player.shuffleEnabled ? palette.primaryAccent : palette.textSecondary)
            }
            .buttonStyle(.plain)

            Button {
                Task { await player.previous() }
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 26))
                    .foregroundColor(palette.textPrimary)
            }
            .buttonStyle(.plain)

            Button {
                player.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(palette.primaryAccent)
                        .frame(width: 66, height: 66)
                    if player.isLoading {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
            }
            .buttonStyle(.plain)

            Button {
                Task { await player.next() }
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 26))
                    .foregroundColor(palette.textPrimary)
            }
            .buttonStyle(.plain)

            Button {
                switch player.repeatMode {
                case .off: player.repeatMode = .all
                case .all: player.repeatMode = .one
                case .one: player.repeatMode = .off
                }
            } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(player.repeatMode == .off ? palette.textSecondary : palette.primaryAccent)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
    }

    private func aiBestPartRow(_ song: SongItem) -> some View {
        HStack(spacing: 10) {
            Button {
                player.triggerAiExplain()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text("AI Explain")
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Capsule().fill(palette.primaryAccent))
            }
            .buttonStyle(.plain)

            Button {
                let hookTime = max(15, (player.duration > 30 ? player.duration * 0.35 : 30))
                player.seek(to: hookTime)
                flashSeek("Best Part")
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                    Text("Best Part")
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(palette.primaryAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Capsule().fill(palette.primaryAccent.opacity(0.16)))
                .overlay(Capsule().stroke(palette.primaryAccent.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
    }

    private var actionPills: some View {
        HStack(spacing: 8) {
            pillButton(icon: "list.bullet", title: "Queue") { showQueue = true }
            pillButton(icon: "text.bubble", title: "Comments") { showComments = true }
            pillButton(icon: "quote.bubble", title: "Lyrics") { showLyrics = true }
        }
        .padding(.horizontal, 18)
    }

    private func pillButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundColor(palette.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .frostedCard(palette, cornerRadius: 20)
        }
        .buttonStyle(.plain)
    }

    private func flashSeek(_ label: String) {
        seekFeedback = label
        Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            seekFeedback = nil
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct WavySeekBar: View {
    @Binding var value: Double
    let total: Double
    let isPlaying: Bool
    let isWavy: Bool
    let accentColor: Color
    let trackColor: Color
    let onCommit: () -> Void

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width)
            let progress = CGFloat(min(1, max(0, value / max(total, 1))))
            let activeX = width * progress

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying || !isWavy)) { timeline in
                let phase = (isPlaying && isWavy) ? timeline.date.timeIntervalSinceReferenceDate * 4.2 : 0
                Canvas { ctx, size in
                    let midY = size.height / 2
                    var bgPath = Path()
                    bgPath.move(to: CGPoint(x: activeX, y: midY))
                    bgPath.addLine(to: CGPoint(x: size.width, y: midY))
                    ctx.stroke(bgPath, with: .color(trackColor), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))

                    var wavePath = Path()
                    if isWavy {
                        var x: CGFloat = 0
                        while x <= activeX {
                            let amp: CGFloat = isPlaying ? 3.2 : 1.0
                            let y = midY + sin((x * 0.14) - CGFloat(phase)) * amp
                            if x == 0 { wavePath.move(to: CGPoint(x: x, y: y)) }
                            else { wavePath.addLine(to: CGPoint(x: x, y: y)) }
                            x += 2
                        }
                    } else {
                        wavePath.move(to: CGPoint(x: 0, y: midY))
                        wavePath.addLine(to: CGPoint(x: activeX, y: midY))
                    }
                    ctx.stroke(wavePath, with: .color(accentColor), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))

                    let thumbRect = CGRect(x: max(0, min(size.width - 14, activeX - 7)), y: midY - 7, width: 14, height: 14)
                    ctx.fill(Path(ellipseIn: thumbRect), with: .color(.white))
                    ctx.stroke(Path(ellipseIn: thumbRect), with: .color(accentColor), lineWidth: 2.5)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let pct = min(1, max(0, drag.location.x / width))
                        value = Double(pct) * total
                    }
                    .onEnded { drag in
                        let pct = min(1, max(0, drag.location.x / width))
                        value = Double(pct) * total
                        onCommit()
                    }
            )
        }
    }
}

struct LoopingCoverVideoView: View {
    let url: URL
    @State private var looper: AVPlayerLooper?
    @State private var queuePlayer: AVQueuePlayer?

    var body: some View {
        Group {
            if let queuePlayer {
                VideoPlayer(player: queuePlayer)
                    .disabled(true)
            } else {
                Color.black.opacity(0.2)
            }
        }
        .onAppear {
            let item = AVPlayerItem(url: url)
            let qp = AVQueuePlayer(playerItem: item)
            qp.isMuted = true
            let lp = AVPlayerLooper(player: qp, templateItem: item)
            self.queuePlayer = qp
            self.looper = lp
            qp.play()
        }
        .onDisappear {
            queuePlayer?.pause()
            queuePlayer = nil
            looper = nil
        }
    }
}
