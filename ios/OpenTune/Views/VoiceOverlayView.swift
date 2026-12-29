import SwiftUI
import Speech
import AVFoundation

struct VoiceOverlayView: View {
    let palette: OpenTunePalette
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var player = AudioPlayerManager.shared
    @ObservedObject private var settings = SettingsStore.shared

    @State private var transcript = "Listening..."
    @State private var isListening = false
    @State private var statusText = "Tap the mic and say a song, artist, or command"
    @State private var results: [SongItem] = []

    @State private var audioEngine = AVAudioEngine()
    @State private var recognitionTask: SFSpeechRecognitionTask?
    @State private var request: SFSpeechAudioBufferRecognitionRequest?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer()

                Button {
                    if isListening { stopListening() } else { startListening() }
                } label: {
                    ZStack {
                        Circle()
                            .fill(palette.primaryAccent.opacity(isListening ? 0.25 : 0.14))
                            .frame(width: 120, height: 120)
                        Circle()
                            .fill(palette.primaryAccent)
                            .frame(width: 82, height: 82)
                        Image(systemName: isListening ? "waveform" : "mic.fill")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .buttonStyle(.plain)

                Text(transcript)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Text(statusText)
                    .font(.system(size: 13))
                    .foregroundColor(palette.textSecondary)

                if !results.isEmpty {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(results) { song in
                                SongRowView(song: song, palette: palette, isCurrent: player.currentSong?.id == song.id) {
                                    Task {
                                        await player.play(song: song, queue: results)
                                        dismiss()
                                    }
                                }
                            }
                        }
                    }
                }

                Spacer()
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Voice Assistant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        stopListening()
                        dismiss()
                    }
                }
            }
            .onDisappear { stopListening() }
        }
    }

    private func startListening() {
        SFSpeechRecognizer.requestAuthorization { auth in
            DispatchQueue.main.async {
                guard auth == .authorized else {
                    statusText = "Enable Speech Recognition in iOS Settings."
                    return
                }
                beginRecognition()
            }
        }
    }

    private func beginRecognition() {
        stopListening()
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            statusText = "Speech recognizer unavailable."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            self.request = req

            let input = audioEngine.inputNode
            let fmt = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { buffer, _ in
                req.append(buffer)
            }

            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
            statusText = "Speak now..."

            recognitionTask = recognizer.recognitionTask(with: req) { result, err in
                if let result {
                    let text = result.bestTranscription.formattedString
                    self.transcript = text
                    if result.isFinal {
                        self.handleCommand(text)
                    }
                }
                if err != nil {
                    self.stopListening()
                }
            }
        } catch {
            statusText = "Mic error: \(error.localizedDescription)"
        }
    }

    private func stopListening() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognitionTask?.cancel()
        isListening = false
    }

    private func handleCommand(_ text: String) {
        stopListening()
        let lower = text.lowercased()
        if lower.contains("pause") || lower == "stop" {
            player.pause()
            statusText = "Paused playback"
            return
        }
        if lower.contains("next") || lower.contains("skip") {
            Task { await player.next() }
            statusText = "Skipped to next track"
            return
        }
        if lower.contains("previous") || lower.contains("back") {
            Task { await player.previous() }
            statusText = "Playing previous track"
            return
        }
        let clean = lower.replacingOccurrences(of: "play ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            statusText = "Searching \"\(clean)\"..."
            let hits = (try? await OpenTuneAPI.shared.search(query: clean, type: .song, gl: settings.contentCountry, hl: settings.contentLang)) ?? []
            self.results = hits
            if let first = hits.first {
                await player.play(song: first, queue: hits)
                statusText = "Playing \(first.title)"
            } else {
                statusText = "No matching songs found"
            }
        }
    }
}
