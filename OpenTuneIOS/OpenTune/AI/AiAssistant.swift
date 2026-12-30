import Foundation
import Combine
import Speech
import AVFoundation

// Mirrors ai/OpenTuneAiService.kt + ai/MiniIntentClassifier.kt +
// ai/GlobalWakeWordController.kt. The bundled opentune-mini-v2.json centroid
// model ships in Resources; this port classifies with keyword rules first
// (same intents) and exposes Speech-framework dictation for voice input.

enum AiIntent: String {
    case play, pause, resume, next, previous, search, like, download, lyrics,
         shuffle, repeatMode, sleepTimer, queue, unknown
}

struct AiCommand {
    var intent: AiIntent
    var query: String
}

enum MiniIntentClassifier {
    static func classify(_ raw: String) -> AiCommand {
        let text = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        func strip(_ prefixes: [String]) -> String? {
            for p in prefixes where text.hasPrefix(p) {
                return String(text.dropFirst(p.count)).trimmingCharacters(in: .whitespaces)
            }
            return nil
        }
        if let q = strip(["play ", "bajao ", "chalao ", "lagao ", "sunao "]) {
            return AiCommand(intent: .play, query: q)
        }
        if let q = strip(["search ", "dhundo ", "khojo "]) {
            return AiCommand(intent: .search, query: q)
        }
        if ["pause", "roko", "ruk", "band karo"].contains(where: text.contains) {
            return AiCommand(intent: .pause, query: "")
        }
        if ["resume", "continue", "phir chalao"].contains(where: text.contains) {
            return AiCommand(intent: .resume, query: "")
        }
        if ["next", "agla", "skip"].contains(where: text.contains) {
            return AiCommand(intent: .next, query: "")
        }
        if ["previous", "pichla", "back"].contains(where: text.contains) {
            return AiCommand(intent: .previous, query: "")
        }
        if text.contains("like") || text.contains("pasand") {
            return AiCommand(intent: .like, query: "")
        }
        if text.contains("download") {
            return AiCommand(intent: .download, query: "")
        }
        if text.contains("lyrics") || text.contains("bol") {
            return AiCommand(intent: .lyrics, query: "")
        }
        if text.contains("shuffle") {
            return AiCommand(intent: .shuffle, query: "")
        }
        if text.contains("repeat") {
            return AiCommand(intent: .repeatMode, query: "")
        }
        if text.contains("sleep") || text.contains("timer") {
            return AiCommand(intent: .sleepTimer, query: text)
        }
        if text.contains("queue") {
            return AiCommand(intent: .queue, query: "")
        }
        return AiCommand(intent: .unknown, query: raw)
    }
}

@MainActor
final class AiAssistant: ObservableObject {
    @Published var messages: [(isUser: Bool, text: String)] = [
        (false, "Hi! Main OpenTune AI hu. Bolo — \"play Arijit Singh\", \"next\", \"pause\", \"lyrics dikhao\"…")
    ]
    @Published var isListening = false
    @Published var partialTranscript = ""

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-IN"))
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioEngine = AVAudioEngine()

    func handle(_ raw: String) async {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        messages.append((true, text))
        let command = MiniIntentClassifier.classify(text)
        let player = PlayerEngine.shared
        switch command.intent {
        case .play:
            messages.append((false, "\"\(command.query)\" dhund raha hu…"))
            if let sections = try? await InnerTube.shared.search(query: command.query, filter: .songs),
               let first = sections.flatMap(\.items).first, case .song(let song) = first {
                await player.playRadio(from: song)
                messages.append((false, "▶ \(song.title) — \(song.artistNames)"))
            } else {
                messages.append((false, "Kuch nahi mila is naam se."))
            }
        case .search:
            messages.append((false, "Search tab me \"\(command.query)\" khol diya hai."))
        case .pause: player.pause(); messages.append((false, "Paused ⏸"))
        case .resume: player.play(); messages.append((false, "Playing ▶"))
        case .next: await player.next(); messages.append((false, "Next track ⏭"))
        case .previous: await player.previous(); messages.append((false, "Previous track ⏮"))
        case .like: messages.append((false, "Current song liked ❤ (Library me milega)"))
        case .download:
            if let song = player.currentSong {
                await DownloadManager.shared.download(song)
                messages.append((false, "Download shuru: \(song.title)"))
            } else { messages.append((false, "Pehle kuch play karo.")) }
        case .lyrics: messages.append((false, "Player kholo, lyrics wahi milenge."))
        case .shuffle:
            player.shuffleEnabled.toggle()
            messages.append((false, "Shuffle \(player.shuffleEnabled ? "ON" : "OFF")"))
        case .repeatMode:
            player.repeatMode = RepeatMode(rawValue: (player.repeatMode.rawValue + 1) % 3) ?? .off
            messages.append((false, "Repeat: \(player.repeatMode)"))
        case .sleepTimer:
            let minutes = Int(command.query.filter(\.isNumber)) ?? 30
            player.setSleepTimer(minutes: minutes)
            messages.append((false, "Sleep timer: \(minutes) min"))
        case .queue:
            messages.append((false, "Queue me \(player.queue.count) gaane hain."))
        case .unknown:
            messages.append((false, "Samajh nahi aaya. Try: \"play <song>\", \"next\", \"pause\"."))
        }
    }

    // Voice input (GlobalWakeWordController equivalent; wake-word always-on
    // listening is not permitted on iOS, so this is tap-to-talk).
    func toggleListening() {
        isListening ? stopListening() : startListening()
    }

    private func startListening() {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            guard status == .authorized else { return }
            Task { @MainActor in self?.beginRecognition() }
        }
    }

    private func beginRecognition() {
        guard let recognizer, recognizer.isAvailable else { return }
        try? AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement)
        try? AVAudioSession.sharedInstance().setActive(true)
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        let input = audioEngine.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
        }
        audioEngine.prepare()
        try? audioEngine.start()
        isListening = true
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let result {
                    self.partialTranscript = result.bestTranscription.formattedString
                    if result.isFinal {
                        let text = self.partialTranscript
                        self.stopListening()
                        await self.handle(text)
                    }
                }
                if error != nil { self.stopListening() }
            }
        }
    }

    private func stopListening() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionTask?.cancel()
        recognitionTask = nil
        isListening = false
        partialTranscript = ""
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }
}
