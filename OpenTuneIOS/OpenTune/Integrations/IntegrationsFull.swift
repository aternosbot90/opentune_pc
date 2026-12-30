import Foundation
import SwiftData
import Combine
import MediaPlayer
import Speech
import AVFoundation
import UIKit

// MARK: - Android -> iOS mapping (IntegrationsFull)
// ai/MiniIntentClassifier.kt            -> OTMiniCentroidClassifier (opentune-mini-v2.json
//                                          TF-IDF centroid model, same tokenizer/threshold 0.22)
// ai/OpenTuneAiService.kt               -> OTAiService (config, providers, chat, playlist,
//                                          lyrics analysis, AI DJ, web search, mini model
//                                          download, command executor for every intent)
// ai/GlobalWakeWordController.kt        -> NOT ported: iOS forbids always-on background mic
//                                          listening. Tap-to-talk lives in AiAssistant.swift.
// ai/OfflineSpeechModelManager.kt       -> OTOfflineSpeechModelManager (model file bookkeeping;
//                                          recognition itself uses Apple Speech, on-device)
// ai/MicDeviceManager.kt                -> OTMicDeviceManager (AVAudioSession inputs/routes;
//                                          Android Bluetooth SCO forcing has no iOS equivalent)
// together/TogetherMessages.kt+Models   -> OTTogether* wire types (same SerialName "type" values)
// together/TogetherOnlineApi.kt         -> OTTogetherRelayClient (POST sessions / resolve)
// together/TogetherOnlineEndpoint.kt    -> OTTogetherRelayClient.baseURL() (user relay > cache
//                                          6h TTL > ExhaleServer.txt source list)
// together/TogetherOnlineHost.kt        -> OTTogetherOnlineSession (host + guest over relay WS)
// together/TogetherClient.kt            -> OTTogetherOnlineSession guest path + heartbeat/clock
// together/TogetherClock.kt             -> OTTogetherClock (server offset from pong)
// together/TogetherGuestPlaybackPlanner  -> OTTogetherOnlineSession.applyRoomState (drift seek)
// together-relay/server.mjs             -> protocol spoken by OTTogetherRelayClient/Session
// spotify/SpotifyLibraryRepository.kt   -> OTSpotifyRepository (sync saved tracks/playlists
// spotify/SpotifyLibraryViewModel.kt       into SwiftData, resolve to YouTube songs)
// spotify/SpotifyPlaylistViewModel.kt   -> OTSpotifyRepository.importPlaylist
// spotify/SpotifyDownloadManager.kt     -> OTSpotifyRepository.downloadPlaylist (resolve+download)
// spotify/SpotifyAccountViewModel.kt    -> OTSpotifyRepository.accountState (token presence)
// ui/screens/Discord*.kt, utils/DiscordRPC.kt -> OTDiscordPresenceManager (wires DiscordRPC
//                                          gateway presence to PlayerEngine, same pref keys)
// utils/Updater.kt                      -> OTUpdater (GitHub releases of aternosbot90/opentune_pc
//                                          + R2 update.json nightly; iOS cannot install IPAs
//                                          in-app, so it reports + links instead of installing)
// utils/SyncUtils.kt                    -> OTSyncUtils (liked/library/albums/artists/playlists)
// utils/ScrobbleManager.kt              -> OTScrobbleTimer (delay %/seconds/min-duration rules;
//                                          ListenBrainz/Last.fm senders already in Integrations)
// utils/TranslatorLanguages.kt          -> OTTranslatorLanguages (bundled translator_languages.json)
// utils/LocalMediaScanner.kt            -> NOT ported: iOS has no device-wide media scan;
//                                          Files-app import already exists in LibraryView.
// db/DatabaseDao.kt                     -> OTDaoQueries (most played, recent, quick picks,
//                                          forgotten favorites, speed dial, similar, stats)

// MARK: - Mini centroid classifier (ai/MiniIntentClassifier.kt)

struct OTMiniPrediction {
    var intent: String
    var score: Double
    var actionType: String?
    var actionQuery: String
    var actionName: String
    var actionView: String
    var actionValue: String?     // shuffle bool / repeat mode / mood, stringified
    var actionSeconds: Int?
    var reply: String
}

/// Line-by-line port of MiniIntentClassifier: same tokenizer (words + bigrams +
/// char trigrams "c:xyz"), TF weight (1+ln count)*idf, cosine-ish dot/qNorm,
/// best centroid wins, threshold 0.22.
final class OTMiniCentroidClassifier {
    static let shared = OTMiniCentroidClassifier()
    private var idf: [String: Double] = [:]
    private var centroids: [String: [String: Double]] = [:]
    private var intentMeta: [String: [String: Any]] = [:]
    private(set) var modelName: String = ""
    private(set) var modelVersion: String = ""
    private var loaded = false
    private let lock = NSLock()

    var isLoaded: Bool { lock.lock(); defer { lock.unlock() }; return loaded }

    /// Android prefers a downloaded filesDir/opentune-mini-v2.json over the asset.
    static var downloadedModelURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("opentune-mini-v2.json")
    }

    @discardableResult
    func loadIfNeeded() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if loaded { return true }
        var data: Data?
        let local = Self.downloadedModelURL
        if let attrs = try? FileManager.default.attributesOfItem(atPath: local.path),
           ((attrs[.size] as? Int) ?? 0) > 1024 {
            data = try? Data(contentsOf: local)
        }
        if data == nil, let bundled = Bundle.main.url(forResource: "opentune-mini-v2",
                                                      withExtension: "json") {
            data = try? Data(contentsOf: bundled)
        }
        guard let data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let idfRaw = json["idf"] as? [String: Any],
              let centroidsRaw = json["centroids"] as? [String: Any] else { return false }
        idf = idfRaw.compactMapValues { ($0 as? NSNumber)?.doubleValue }
        centroids = centroidsRaw.compactMapValues { value in
            (value as? [String: Any])?.compactMapValues { ($0 as? NSNumber)?.doubleValue }
        }
        intentMeta = (json["intentMeta"] as? [String: Any])?
            .compactMapValues { $0 as? [String: Any] } ?? [:]
        modelName = json["name"] as? String ?? ""
        modelVersion = json["version"] as? String ?? ""
        loaded = !idf.isEmpty && !centroids.isEmpty
        return loaded
    }

    func invalidate() {
        lock.lock(); defer { lock.unlock() }
        loaded = false; idf = [:]; centroids = [:]; intentMeta = [:]
    }

    static func tokenize(_ text: String) -> [String] {
        let allowed = CharacterSet.alphanumerics.union(.whitespaces)
        let clean = text.lowercased().unicodeScalars
            .map { scalar -> Character in
                // Kotlin keeps Devanagari range \u0900-\u097F
                if allowed.contains(scalar) || (0x0900...0x097F).contains(scalar.value) {
                    return Character(scalar)
                }
                return " "
            }
        let words = String(clean).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var grams: [String] = words
        if words.count > 1 {
            for i in 0..<(words.count - 1) { grams.append("\(words[i])_\(words[i + 1])") }
        }
        let joined = Array(words.joined(separator: " "))
        if joined.count >= 3 {
            for i in 0...(joined.count - 3) {
                grams.append("c:" + String(joined[i..<(i + 3)]))
            }
        }
        return grams
    }

    func predict(_ text: String) -> OTMiniPrediction? {
        guard loadIfNeeded() else { return nil }
        lock.lock()
        let idfSnapshot = idf, centroidsSnapshot = centroids, metaSnapshot = intentMeta
        lock.unlock()

        let tokens = Self.tokenize(text)
        guard !tokens.isEmpty else { return nil }
        var tf: [String: Int] = [:]
        for tok in tokens { tf[tok, default: 0] += 1 }
        var qVec: [String: Double] = [:]
        var qSq = 0.0
        for (tok, count) in tf {
            if let idfWeight = idfSnapshot[tok] {
                let w = (1.0 + log(Double(count))) * idfWeight
                qVec[tok] = w
                qSq += w * w
            }
        }
        let qNorm = qSq > 0 ? sqrt(qSq) : 1.0
        var bestIntent: String?
        var bestScore = -1.0
        for (intent, cVec) in centroidsSnapshot {
            var dot = 0.0
            for (k, v) in qVec {
                if let cv = cVec[k] { dot += v * cv }
            }
            let score = dot / qNorm
            if score > bestScore { bestScore = score; bestIntent = intent }
        }
        guard let intent = bestIntent, bestScore >= 0.22 else { return nil }
        let meta = metaSnapshot[intent]
        let action = meta?["action"] as? [String: Any]
        var value: String?
        if let raw = action?["value"] {
            if let b = raw as? Bool { value = b ? "true" : "false" }
            else { value = "\(raw)" }
        }
        if value == nil, let mood = action?["mood"] as? String { value = mood }
        return OTMiniPrediction(
            intent: intent, score: bestScore,
            actionType: (action?["type"] as? String)?.trimmingCharacters(in: .whitespaces),
            actionQuery: action?["query"] as? String ?? "",
            actionName: action?["name"] as? String ?? "",
            actionView: action?["view"] as? String ?? "",
            actionValue: value,
            actionSeconds: (action?["seconds"] as? NSNumber)?.intValue,
            reply: meta?["reply"] as? String ?? "")
    }
}

// MARK: - AI service (ai/OpenTuneAiService.kt)

struct OTAiConfig: Codable, Equatable {
    var provider: String = "opentune_mini"
    var model: String = "opentune-mini-v1"
    var apiKey: String = ""
}

struct OTAiProviderMeta: Identifiable {
    var id: String
    var displayName: String
    var models: [String]
    var chatCompletionsURL: String?   // OpenAI-compatible endpoint, nil = on-device mini
    var needsApiKey: Bool
}

struct OTAiTrackSuggestion: Identifiable, Hashable {
    var id: String { "\(artist)-\(title)" }
    var title: String
    var artist: String
}

struct OTAiChatResult {
    var reply: String
    var tracks: [OTAiTrackSuggestion] = []
    var prediction: OTMiniPrediction?
    var provider: String = ""
    var model: String = ""
}

enum OTAiService {
    // Same provider table as OpenTuneAiService.kt
    static let providers: [OTAiProviderMeta] = [
        .init(id: "opentune_mini", displayName: "OpenTune Mini (offline)",
              models: ["opentune-mini-v1"], chatCompletionsURL: nil, needsApiKey: false),
        .init(id: "pollinations", displayName: "Pollinations",
              models: ["openai-fast"],
              chatCompletionsURL: "https://text.pollinations.ai/openai", needsApiKey: false),
        .init(id: "groq", displayName: "Groq",
              models: ["llama-3.3-70b-versatile", "llama-3.1-8b-instant", "gemma2-9b-it"],
              chatCompletionsURL: "https://api.groq.com/openai/v1/chat/completions",
              needsApiKey: true),
        .init(id: "gemini", displayName: "Gemini",
              models: ["gemini-3.1-flash-lite-preview", "gemini-3.5-flash-lite", "gemini-4-hydrogen"],
              chatCompletionsURL: "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
              needsApiKey: true),
        .init(id: "openrouter", displayName: "OpenRouter",
              models: [],
              chatCompletionsURL: "https://openrouter.ai/api/v1/chat/completions",
              needsApiKey: true),
    ]

    private static let configKey = "opentune_ai_config"

    static func loadConfig() -> OTAiConfig {
        guard let data = UserDefaults.standard.data(forKey: configKey),
              var config = try? JSONDecoder().decode(OTAiConfig.self, from: data)
        else { return OTAiConfig() }
        // Same migrations as loadConfig() in Kotlin
        if config.provider == "pollinations" && (config.model.isEmpty || config.model == "openai" || config.model == "mistral") {
            config.model = "openai-fast"
        }
        if config.provider == "gemini" && ["", "gemini-1.5-flash", "gemini-2.0-flash",
                                            "gemini-2.5-flash", "gemini-2.5-flash-lite"].contains(config.model) {
            config.model = "gemini-3.1-flash-lite-preview"
        }
        return config
    }

    static func saveConfig(_ config: OTAiConfig) {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
    }

    static func providerMeta(_ id: String) -> OTAiProviderMeta {
        providers.first { $0.id == id } ?? providers[0]
    }

    // MARK: Mini model download (downloadMiniModel / isMiniModelInstalled / deleteMiniModel)

    static var isMiniModelInstalled: Bool {
        FileManager.default.fileExists(atPath: OTMiniCentroidClassifier.downloadedModelURL.path)
            || Bundle.main.url(forResource: "opentune-mini-v2", withExtension: "json") != nil
    }

    static func downloadMiniModel() async throws -> Int {
        let urls = [
            "https://opentunepc-web.vercel.app/models/opentune-mini-v2.json",
            "https://raw.githubusercontent.com/aternosbot90/opentune_pc/main/web/public/models/opentune-mini-v2.json",
        ]
        var lastError: Error = InnerTubeError.parse("Mini model download failed")
        for string in urls {
            do {
                let (data, resp) = try await URLSession.shared.data(from: URL(string: string)!)
                guard (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 1024,
                      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      json["idf"] != nil, json["centroids"] != nil else {
                    throw InnerTubeError.parse("Invalid mini model pack")
                }
                try data.write(to: OTMiniCentroidClassifier.downloadedModelURL)
                OTMiniCentroidClassifier.shared.invalidate()
                return data.count
            } catch { lastError = error }
        }
        throw lastError
    }

    static func deleteMiniModel() {
        try? FileManager.default.removeItem(at: OTMiniCentroidClassifier.downloadedModelURL)
        OTMiniCentroidClassifier.shared.invalidate()
    }

    // MARK: Chat

    /// Mirrors chat(): mini classifier first for instant commands; otherwise the
    /// configured OpenAI-compatible provider; music intent resolves real tracks.
    @MainActor
    static func chat(messages: [(role: String, content: String)],
                     config: OTAiConfig = loadConfig()) async -> OTAiChatResult {
        let lastUser = messages.last { $0.role == "user" }?.content ?? ""
        let prediction = OTMiniCentroidClassifier.shared.predict(lastUser)

        if config.provider == "opentune_mini" || providerMeta(config.provider).chatCompletionsURL == nil {
            if let prediction {
                let reply = await OTAiCommandExecutor.execute(prediction: prediction, rawText: lastUser)
                return OTAiChatResult(reply: reply, prediction: prediction,
                                      provider: config.provider, model: config.model)
            }
            if let query = extractMusicIntentQuery(lastUser, predictedIntent: nil) {
                let songs = await searchSongs(query, limit: 8)
                if let first = songs.first {
                    await PlayerEngine.shared.playRadio(from: first)
                    return OTAiChatResult(
                        reply: "▶ \(first.title) — \(first.artistNames)",
                        tracks: songs.map { .init(title: $0.title, artist: $0.artistNames) },
                        provider: config.provider, model: config.model)
                }
            }
            return OTAiChatResult(
                reply: "I'm OpenTune Mini (Instant Engine). Say or type any command like pause, resume, next, volume 60, or ask any question!",
                provider: config.provider, model: config.model)
        }

        do {
            let system = """
            You are OpenTune AI, a music assistant inside the OpenTune app. \
            Reply ONLY with a JSON object: {"reply": "...", "tracks": [{"title": "...", "artist": "..."}]}. \
            Include 3 to 8 real songs in "tracks" when recommending music or vibes; otherwise set "tracks": [].
            """
            let raw = try await postOpenAICompatible(
                config: config,
                messages: [(role: "system", content: system)] + messages)
            var result = parseChatJSON(raw)
            result.provider = config.provider
            result.model = config.model
            result.prediction = prediction
            return result
        } catch {
            // Kotlin falls back to the mini engine when the provider call fails.
            if let prediction {
                let reply = await OTAiCommandExecutor.execute(prediction: prediction, rawText: lastUser)
                return OTAiChatResult(reply: reply, prediction: prediction,
                                      provider: "opentune_mini", model: config.model)
            }
            return OTAiChatResult(reply: "AI provider error: \(error.localizedDescription)",
                                  provider: config.provider, model: config.model)
        }
    }

    static func testConnection(config: OTAiConfig) async -> Result<String, Error> {
        if providerMeta(config.provider).chatCompletionsURL == nil {
            return OTMiniCentroidClassifier.shared.loadIfNeeded()
                ? .success("OpenTune Mini model ready")
                : .failure(InnerTubeError.parse("Mini model not installed"))
        }
        do {
            let raw = try await postOpenAICompatible(
                config: config,
                messages: [(role: "user", content: "Reply with OK")])
            return .success(raw.isEmpty ? "Connected" : "Connected: \(String(raw.prefix(40)))")
        } catch { return .failure(error) }
    }

    static func listModels(config: OTAiConfig) async -> [String] {
        let meta = providerMeta(config.provider)
        let modelsURL: String?
        switch config.provider {
        case "groq": modelsURL = "https://api.groq.com/openai/v1/models"
        case "openrouter": modelsURL = "https://openrouter.ai/api/v1/models"
        case "pollinations": modelsURL = "https://text.pollinations.ai/models"
        default: modelsURL = nil
        }
        guard let modelsURL, let url = URL(string: modelsURL) else { return meta.models }
        var req = URLRequest(url: url)
        if !config.apiKey.isEmpty {
            req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [Any] else { return meta.models }
        let ids = list.compactMap { ($0 as? [String: Any])?["id"] as? String }
        return ids.isEmpty ? meta.models : ids
    }

    // MARK: Playlist / lyrics / DJ (generatePlaylist, analyzeLyrics, aiDjQueue)

    @MainActor
    static func generatePlaylist(prompt: String, count: Int = 15,
                                 config: OTAiConfig = loadConfig()) async -> OTAiChatResult {
        let result = await chat(messages: [
            (role: "user", content: "Make a playlist of \(count) songs: \(prompt)")
        ], config: config)
        if !result.tracks.isEmpty { return result }
        // Mini fallback: search the prompt directly.
        let songs = await searchSongs(prompt, limit: count)
        return OTAiChatResult(
            reply: songs.isEmpty ? "Kuch nahi mila is vibe ke liye."
                                 : "\(songs.count) gaane mil gaye — play karne ke liye ready.",
            tracks: songs.map { .init(title: $0.title, artist: $0.artistNames) },
            provider: config.provider, model: config.model)
    }

    static func analyzeLyrics(lyrics: String, mode: String,
                              config: OTAiConfig = loadConfig()) async -> String {
        let instruction: String
        switch mode {
        case "meaning": instruction = "Explain the meaning of these lyrics simply."
        case "translate": instruction = "Translate these lyrics to Hinglish (Roman Hindi)."
        case "summary": instruction = "Summarize these lyrics in 3 lines."
        default: instruction = "Analyze these lyrics: theme, mood, notable lines."
        }
        if providerMeta(config.provider).chatCompletionsURL == nil {
            let lines = lyrics.components(separatedBy: .newlines).filter { !$0.isEmpty }
            return "Offline mode: \(lines.count) lines. Cloud AI provider select karo full analysis ke liye."
        }
        let raw = try? await postOpenAICompatible(config: config, messages: [
            (role: "user", content: "\(instruction)\n\n\(String(lyrics.prefix(6000)))")
        ])
        return raw.map { parseChatJSON($0).reply } ?? "Lyrics analysis failed."
    }

    /// AI DJ: queue similar songs after the current one (aiDjQueue).
    @MainActor
    static func aiDjQueue(seed: SongItem, count: Int = 10) async -> [SongItem] {
        var songs = (try? await InnerTube.shared.next(videoId: seed.id,
                                                      playlistId: "RDAMVM\(seed.id)")) ?? []
        if songs.count < count, let artist = seed.artists.first?.name {
            songs += await searchSongs("\(artist) best songs", limit: count)
        }
        var seen = Set<String>([seed.id])
        let unique = songs.filter { seen.insert($0.id).inserted }
        for song in unique.prefix(count) { PlayerEngine.shared.addToQueue(song) }
        return Array(unique.prefix(count))
    }

    // MARK: Web search (webSearch: DuckDuckGo + Wikipedia + wttr.in)

    static func webSearch(query: String) async -> String {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.lowercased().contains("weather") || q.lowercased().contains("mausam") {
            let city = q.replacingOccurrences(of: "weather", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "mausam", with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespaces)
            let encoded = (city.isEmpty ? "Delhi" : city)
                .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "Delhi"
            if let (data, _) = try? await URLSession.shared.data(
                from: URL(string: "https://wttr.in/\(encoded)?format=3")!),
               let text = String(data: data, encoding: .utf8), !text.isEmpty {
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let topic = q.replacingOccurrences(
            of: #"^(?:who is|what is|tell me about|define|about|search|explain|when was|where is)\s+"#,
            with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespaces)
        let cleanTopic = topic.isEmpty ? q : topic
        if let encoded = cleanTopic.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let (data, _) = try? await URLSession.shared.data(
               from: URL(string: "https://api.duckduckgo.com/?q=\(encoded)&format=json&no_html=1")!),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let abstract = json["AbstractText"] as? String, !abstract.isEmpty {
            return abstract
        }
        if let encoded = cleanTopic.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let (data, _) = try? await URLSession.shared.data(
               from: URL(string: "https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=\(encoded)&format=json&srlimit=1")!),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let queryObj = json["query"] as? [String: Any],
           let hits = queryObj["search"] as? [Any],
           let first = hits.first as? [String: Any],
           let snippet = first["snippet"] as? String {
            return snippet.replacingOccurrences(of: "<[^>]+>", with: "",
                                                 options: .regularExpression)
        }
        return "Internet pe kuch clear nahi mila \"\(cleanTopic)\" ke liye."
    }

    // MARK: Helpers

    @MainActor
    static func searchSongs(_ query: String, limit: Int) async -> [SongItem] {
        guard let sections = try? await InnerTube.shared.search(query: query, filter: .songs)
        else { return [] }
        var songs: [SongItem] = []
        for item in sections.flatMap(\.items) {
            if case .song(let song) = item { songs.append(song) }
            if songs.count >= limit { break }
        }
        return songs
    }

    /// extractMusicIntentQuery(): pull the music query out of a conversational ask.
    static func extractMusicIntentQuery(_ raw: String, predictedIntent: String?) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        let musicNouns = ["song", "gaana", "gana", "music", "playlist", "album", "track"]
        let hasMusicNoun = musicNouns.contains { lower.contains($0) }
        let playVerbs = ["play ", "bajao ", "chalao ", "lagao ", "sunao ", "put on ", "queue "]
        for verb in playVerbs where lower.hasPrefix(verb) {
            let query = String(text.dropFirst(verb.count)).trimmingCharacters(in: .whitespaces)
            return query.isEmpty ? nil : query
        }
        if hasMusicNoun || predictedIntent == "play_song" || predictedIntent == "song_search" {
            var query = text
            for filler in ["please", "kuch", "koi", "ek", "a", "the", "song", "gaana", "gana",
                           "music", "play", "bajao", "chalao", "sunao", "lagao", "search",
                           "dhundo", "find", "for me", "mere liye"] {
                query = query.replacingOccurrences(
                    of: "\\b\(filler)\\b", with: " ",
                    options: [.regularExpression, .caseInsensitive])
            }
            query = query.replacingOccurrences(of: "\\s+", with: " ",
                                               options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            return query.isEmpty ? nil : query
        }
        return nil
    }

    static func postOpenAICompatible(config: OTAiConfig,
                                     messages: [(role: String, content: String)]) async throws -> String {
        let meta = providerMeta(config.provider)
        guard let urlString = meta.chatCompletionsURL, let url = URL(string: urlString) else {
            throw InnerTubeError.parse("Provider \(config.provider) has no cloud endpoint")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !config.apiKey.isEmpty {
            req.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        let body: [String: Any] = [
            "model": config.model,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw InnerTubeError.http(http.statusCode)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [Any],
              let first = choices.first as? [String: Any],
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw InnerTubeError.parse("Invalid AI provider response")
        }
        return content
    }

    /// extractJsonObject + parseTracks from Kotlin.
    static func parseChatJSON(_ raw: String) -> OTAiChatResult {
        guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}"),
              start < end,
              let data = String(raw[start...end]).data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return OTAiChatResult(reply: raw.trimmingCharacters(in: .whitespacesAndNewlines)) }
        let tracks = (json["tracks"] as? [Any] ?? []).compactMap { item -> OTAiTrackSuggestion? in
            guard let dict = item as? [String: Any],
                  let title = dict["title"] as? String, !title.isEmpty else { return nil }
            return OTAiTrackSuggestion(title: title, artist: dict["artist"] as? String ?? "")
        }
        return OTAiChatResult(reply: json["reply"] as? String ?? raw, tracks: tracks)
    }
}

// MARK: - AI command executor (every intentMeta action + keyword intents)

@MainActor
enum OTAiCommandExecutor {
    /// Navigation intents surface here; the UI layer can observe this.
    static var onNavigate: ((String) -> Void)?

    static func execute(prediction: OTMiniPrediction, rawText: String,
                        context: ModelContext? = nil) async -> String {
        let player = PlayerEngine.shared
        switch prediction.actionType {
        case "pause":
            player.pause(); return prediction.reply
        case "resume":
            player.play(); return prediction.reply
        case "next":
            await player.next(); return prediction.reply
        case "previous":
            await player.previous(); return prediction.reply
        case "restart":
            player.seek(to: 0); player.play(); return prediction.reply
        case "shuffle":
            player.shuffleEnabled = prediction.actionValue == "true"
            return prediction.reply
        case "repeat":
            switch prediction.actionValue {
            case "one": player.repeatMode = .one
            case "all": player.repeatMode = .all
            default: player.repeatMode = .off
            }
            return prediction.reply
        case "volume_up":
            OTVolumeControl.adjust(by: 0.1); return prediction.reply
        case "volume_down":
            OTVolumeControl.adjust(by: -0.1); return prediction.reply
        case "mute":
            OTVolumeControl.set(0); return prediction.reply
        case "unmute":
            OTVolumeControl.set(0.5); return prediction.reply
        case "like_current":
            guard let song = player.currentSong else { return "Pehle kuch play karo." }
            if let context { LibraryStore.toggleLike(song: song, context: context) }
            Task { try? await InnerTube.shared.likeVideo(videoId: song.id, like: true) }
            return prediction.reply
        case "download_current":
            guard let song = player.currentSong else { return "Pehle kuch play karo." }
            await DownloadManager.shared.download(song)
            return prediction.reply
        case "navigate":
            onNavigate?(prediction.actionView)
            return prediction.reply
        case "seek_forward":
            player.seek(to: player.currentTime + Double(prediction.actionSeconds ?? 15))
            return prediction.reply
        case "seek_backward":
            player.seek(to: max(0, player.currentTime - Double(prediction.actionSeconds ?? 15)))
            return prediction.reply
        case "song_search":
            let query = OTAiService.extractMusicIntentQuery(rawText, predictedIntent: prediction.intent)
                ?? rawText
            let songs = await OTAiService.searchSongs(query, limit: 10)
            guard let first = songs.first else { return "\"\(query)\" ke liye kuch nahi mila." }
            await player.play(songs: songs)
            return "\(prediction.reply) ▶ \(first.title) — \(first.artistNames)"
        case "web_search":
            return await OTAiService.webSearch(query: rawText)
        case "mood":
            let mood = prediction.actionValue ?? "chill"
            let queries = [
                "drive": "driving songs hindi road trip",
                "chill": "chill lofi hindi songs",
                "workout": "workout motivation songs",
                "sad": "sad songs hindi emotional",
            ]
            let songs = await OTAiService.searchSongs(queries[mood] ?? "chill songs", limit: 15)
            guard !songs.isEmpty else { return "Mood mix load nahi hua, net check karo." }
            await player.play(songs: songs, shuffle: true)
            return prediction.reply
        case "auto_fix":
            // Android resets stream/download/feed caches; iOS equivalents:
            URLCache.shared.removeAllCachedResponses()
            DownloadManager.shared.refresh()
            if player.currentSong != nil, !player.isPlaying { player.play() }
            return prediction.reply
        default:
            // play_song / smalltalk / app_knowledge: reply-only or search fallback
            if prediction.intent == "play_song",
               let query = OTAiService.extractMusicIntentQuery(rawText, predictedIntent: prediction.intent) {
                let songs = await OTAiService.searchSongs(query, limit: 10)
                if let first = songs.first {
                    await player.playRadio(from: first)
                    return "▶ \(first.title) — \(first.artistNames)"
                }
                return "\"\(query)\" nahi mila."
            }
            return prediction.reply.isEmpty
                ? "Samajh nahi aaya. Try: \"play <song>\", \"next\", \"pause\"."
                : prediction.reply
        }
    }

    /// Volume by number ("volume 60") — handled before the centroid model on Android.
    static func executeVolumeCommandIfPresent(_ raw: String) -> String? {
        let lower = raw.lowercased()
        guard lower.contains("volume") else { return nil }
        let digits = lower.filter { $0.isNumber }
        guard let percent = Int(digits), (0...100).contains(percent) else { return nil }
        OTVolumeControl.set(Float(percent) / 100)
        return "Volume \(percent)% kar diya."
    }
}

/// System volume via the MPVolumeView slider (only sanctioned iOS route).
@MainActor
enum OTVolumeControl {
    private static let volumeView = MPVolumeView(frame: .zero)

    static var current: Float { AVAudioSession.sharedInstance().outputVolume }

    static func set(_ value: Float) {
        let clamped = min(max(value, 0), 1)
        for subview in volumeView.subviews {
            if let slider = subview as? UISlider {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    slider.value = clamped
                }
                return
            }
        }
    }

    static func adjust(by delta: Float) { set(current + delta) }
}

// MARK: - Offline speech model + mic (ai/OfflineSpeechModelManager.kt, MicDeviceManager.kt)

/// Android downloads a Vosk-style offline model; iOS Speech is on-device for
/// supported locales, so this tracks model/locale readiness instead of files.
enum OTOfflineSpeechModelManager {
    static func isOnDeviceRecognitionAvailable(locale: Locale = Locale(identifier: "en-IN")) -> Bool {
        SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition ?? false
    }

    static func supportedLocales() -> [Locale] {
        Array(SFSpeechRecognizer.supportedLocales())
            .sorted { $0.identifier < $1.identifier }
    }
}

enum OTMicDeviceManager {
    struct InputDevice: Identifiable, Hashable {
        var id: String
        var name: String
        var portType: String
    }

    static func availableInputs() -> [InputDevice] {
        (AVAudioSession.sharedInstance().availableInputs ?? []).map {
            InputDevice(id: $0.uid, name: $0.portName, portType: $0.portType.rawValue)
        }
    }

    static func currentRouteDescription() -> String {
        AVAudioSession.sharedInstance().currentRoute.inputs
            .map(\.portName).joined(separator: ", ")
    }

    @discardableResult
    static func preferInput(uid: String) -> Bool {
        guard let port = AVAudioSession.sharedInstance().availableInputs?
            .first(where: { $0.uid == uid }) else { return false }
        do {
            try AVAudioSession.sharedInstance().setPreferredInput(port)
            return true
        } catch { return false }
    }
}

// MARK: - Together online relay (together/TogetherOnline*.kt + together-relay/server.mjs)

struct OTTogetherTrack: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var artists: [String] = []
    var durationSec: Int = -1
    var thumbnailUrl: String?

    init(song: SongItem) {
        id = song.id; title = song.title
        artists = song.artists.map(\.name)
        durationSec = song.duration ?? -1
        thumbnailUrl = song.thumbnailURL?.absoluteString
    }

    var songItem: SongItem {
        SongItem(id: id, title: title,
                 artists: artists.map { ArtistRef(id: nil, name: $0) },
                 duration: durationSec > 0 ? durationSec : nil,
                 thumbnailURL: thumbnailUrl.flatMap(URL.init(string:)))
    }
}

struct OTTogetherParticipant: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var isHost: Bool = false
    var isPending: Bool = false
    var isConnected: Bool = true
}

struct OTTogetherRoomSettings: Codable, Equatable {
    var allowGuestsToAddTracks: Bool = true
    var allowGuestsToControlPlayback: Bool = false
    var requireHostApprovalToJoin: Bool = false
}

struct OTTogetherRoomState: Codable {
    var sessionId: String
    var hostId: String
    var participants: [OTTogetherParticipant] = []
    var settings: OTTogetherRoomSettings = .init()
    var queue: [OTTogetherTrack] = []
    var queueHash: String = ""
    var currentIndex: Int = 0
    var isPlaying: Bool = false
    var positionMs: Int64 = 0
    var repeatMode: Int = 0
    var shuffleEnabled: Bool = false
    var sentAtElapsedRealtimeMs: Int64 = 0
}

/// TogetherClock.kt: estimate relay clock offset from heartbeat pongs.
final class OTTogetherClock {
    private(set) var offsetMs: Int64 = 0
    private var bestRoundTripMs: Int64 = .max

    func recordPong(clientSentMs: Int64, serverMs: Int64, clientReceivedMs: Int64) {
        let roundTrip = clientReceivedMs - clientSentMs
        guard roundTrip >= 0, roundTrip <= bestRoundTripMs else { return }
        bestRoundTripMs = roundTrip
        offsetMs = serverMs - (clientSentMs + roundTrip / 2)
    }

    func serverNowMs(clientNowMs: Int64) -> Int64 { clientNowMs + offsetMs }
    func reset() { offsetMs = 0; bestRoundTripMs = .max }
}

enum OTTogetherRelayError: LocalizedError {
    case noEndpoint, http(Int, String), invalidResponse
    var errorDescription: String? {
        switch self {
        case .noEndpoint: return "Together relay endpoint not configured"
        case .http(let code, let message): return "Relay error \(code): \(message)"
        case .invalidResponse: return "Invalid relay response"
        }
    }
}

struct OTTogetherSessionGrant {
    var sessionId: String
    var code: String?
    var hostKey: String?
    var guestKey: String
    var wsURL: URL
    var settings: OTTogetherRoomSettings
}

enum OTTogetherRelayClient {
    private static let endpointSourceURL =
        "https://raw.githubusercontent.com/ozyern/Exhale/refs/heads/master/ExhaleServer.txt"
    private static let cacheTTL: TimeInterval = 6 * 60 * 60   // CacheTtlMs

    /// TogetherOnlineEndpoint.normalizedRelayUrlOrNull
    static func normalizedRelayURL(_ raw: String?) -> String? {
        var text = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix("/") { text.removeLast() }
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), url.host != nil else { return nil }
        return text
    }

    /// TogetherOnlineEndpoint.baseUrlOrNull: user relay > 6h cache > source list.
    static func baseURL() async -> String? {
        if let user = normalizedRelayURL(Prefs.string("together_relay_url")) { return user }
        let now = Date().timeIntervalSince1970
        let cached = Prefs.string("together_online_endpoint_cache")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lastChecked = UserDefaults.standard.double(forKey: "together_online_endpoint_last_checked")
        if !cached.isEmpty, now - lastChecked < cacheTTL { return cached }
        if let fetched = await fetchEndpointFromSource() {
            UserDefaults.standard.set(fetched, forKey: "together_online_endpoint_cache")
            UserDefaults.standard.set(now, forKey: "together_online_endpoint_last_checked")
            return fetched
        }
        UserDefaults.standard.set(now, forKey: "together_online_endpoint_last_checked")
        return cached.isEmpty ? nil : cached
    }

    private static func fetchEndpointFromSource() async -> String? {
        guard let url = URL(string: endpointSourceURL),
              let (data, resp) = try? await URLSession.shared.data(from: url),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: .newlines) {
            if let normalized = normalizedRelayURL(line) { return normalized }
        }
        return nil
    }

    private static func postJSON(base: String, path: String,
                                 body: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: base + path) else { throw OTTogetherRelayError.noEndpoint }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let token = Prefs.string("together_relay_token")
        if !token.isEmpty { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw OTTogetherRelayError.http(http.statusCode, json["error"] as? String ?? "")
        }
        return json
    }

    private static func settings(from json: [String: Any]) -> OTTogetherRoomSettings {
        let raw = json["settings"] as? [String: Any] ?? [:]
        return OTTogetherRoomSettings(
            allowGuestsToAddTracks: raw["allowGuestsToAddTracks"] as? Bool ?? true,
            allowGuestsToControlPlayback: raw["allowGuestsToControlPlayback"] as? Bool ?? false,
            requireHostApprovalToJoin: raw["requireHostApprovalToJoin"] as? Bool ?? false)
    }

    /// POST /v1/together/sessions (TogetherOnlineApi.createSession)
    static func createSession(hostDisplayName: String,
                              settings: OTTogetherRoomSettings) async throws -> OTTogetherSessionGrant {
        guard let base = await baseURL() else { throw OTTogetherRelayError.noEndpoint }
        let json = try await postJSON(base: base, path: "/v1/together/sessions", body: [
            "hostDisplayName": hostDisplayName,
            "settings": [
                "allowGuestsToAddTracks": settings.allowGuestsToAddTracks,
                "allowGuestsToControlPlayback": settings.allowGuestsToControlPlayback,
                "requireHostApprovalToJoin": settings.requireHostApprovalToJoin,
            ],
        ])
        guard let sessionId = json["sessionId"] as? String,
              let guestKey = json["guestKey"] as? String,
              let ws = json["wsUrl"] as? String, let wsURL = URL(string: ws)
        else { throw OTTogetherRelayError.invalidResponse }
        return OTTogetherSessionGrant(
            sessionId: sessionId, code: json["code"] as? String,
            hostKey: json["hostKey"] as? String, guestKey: guestKey,
            wsURL: wsURL, settings: self.settings(from: json))
    }

    /// POST /v1/together/sessions/resolve (TogetherOnlineApi.resolveCode)
    static func resolve(code: String) async throws -> OTTogetherSessionGrant {
        guard let base = await baseURL() else { throw OTTogetherRelayError.noEndpoint }
        let json = try await postJSON(base: base, path: "/v1/together/sessions/resolve",
                                      body: ["code": code.uppercased()])
        guard let sessionId = json["sessionId"] as? String,
              let guestKey = json["guestKey"] as? String,
              let ws = json["wsUrl"] as? String, let wsURL = URL(string: ws)
        else { throw OTTogetherRelayError.invalidResponse }
        return OTTogetherSessionGrant(
            sessionId: sessionId, code: code.uppercased(), hostKey: nil,
            guestKey: guestKey, wsURL: wsURL, settings: settings(from: json))
    }
}

/// TogetherOnlineHost.kt + TogetherClient.kt over the relay WebSocket.
/// Wire format: {"type": "<SerialName>", ...fields} — same as TogetherMessages.kt.
@MainActor
final class OTTogetherOnlineSession: ObservableObject {
    enum Role { case host, guest }

    @Published var isConnected = false
    @Published var role: Role?
    @Published var roomCode: String?
    @Published var participants: [OTTogetherParticipant] = []
    @Published var pendingGuests: [OTTogetherParticipant] = []
    @Published var roomState: OTTogetherRoomState?
    @Published var statusText = "Not connected"

    private var socket: URLSessionWebSocketTask?
    private var sessionId = ""
    private var participantId = ""
    private var clientId: String {
        if let existing = UserDefaults.standard.string(forKey: "together_client_id") {
            return existing
        }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: "together_client_id")
        return id
    }
    private let clock = OTTogetherClock()
    private var heartbeatTask: Task<Void, Never>?
    private var stateTask: Task<Void, Never>?
    private var pingCounter: Int64 = 0
    private var startedAt = Date()

    private var elapsedMs: Int64 { Int64(Date().timeIntervalSince(startedAt) * 1000) }

    func hostOnline(displayName: String,
                    settings: OTTogetherRoomSettings = .init()) async {
        do {
            statusText = "Creating room…"
            let grant = try await OTTogetherRelayClient.createSession(
                hostDisplayName: displayName, settings: settings)
            roomCode = grant.code
            try connect(grant: grant, key: grant.hostKey ?? grant.guestKey,
                        displayName: displayName, role: .host)
        } catch {
            statusText = error.localizedDescription
        }
    }

    func joinOnline(code: String, displayName: String) async {
        do {
            statusText = "Joining room…"
            let grant = try await OTTogetherRelayClient.resolve(code: code)
            roomCode = grant.code
            try connect(grant: grant, key: grant.guestKey,
                        displayName: displayName, role: .guest)
        } catch {
            statusText = error.localizedDescription
        }
    }

    private func connect(grant: OTTogetherSessionGrant, key: String,
                         displayName: String, role: Role) throws {
        stop()
        startedAt = Date()
        clock.reset()
        sessionId = grant.sessionId
        self.role = role
        let task = URLSession.shared.webSocketTask(with: grant.wsURL)
        socket = task
        task.resume()
        // client_hello must be the first frame (server.mjs)
        send([
            "type": "client_hello",
            "protocolVersion": 1,
            "sessionId": grant.sessionId,
            "sessionKey": key,
            "clientId": clientId,
            "displayName": displayName,
        ])
        statusText = role == .host ? "Hosting online — code \(grant.code ?? "")" : "Connected"
        Task { await listen() }
        startHeartbeat()
        if role == .host { startStateBroadcast() }
    }

    func stop() {
        heartbeatTask?.cancel(); heartbeatTask = nil
        stateTask?.cancel(); stateTask = nil
        if isConnected {
            send(["type": "client_leave", "sessionId": sessionId,
                  "participantId": participantId])
        }
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        isConnected = false
        role = nil
        participants = []
        pendingGuests = []
        roomState = nil
        statusText = "Not connected"
    }

    // MARK: Host actions

    func approveGuest(_ participant: OTTogetherParticipant, approved: Bool) {
        send(["type": "join_decision", "sessionId": sessionId,
              "participantId": participant.id, "approved": approved])
        pendingGuests.removeAll { $0.id == participant.id }
    }

    func kick(_ participant: OTTogetherParticipant, ban: Bool = false) {
        send(["type": ban ? "ban" : "kick", "sessionId": sessionId,
              "participantId": participant.id])
    }

    func broadcastRoomState() {
        guard role == .host else { return }
        let player = PlayerEngine.shared
        let state = OTTogetherRoomState(
            sessionId: sessionId,
            hostId: participantId,
            participants: participants,
            settings: roomState?.settings ?? .init(),
            queue: player.queue.map(OTTogetherTrack.init(song:)),
            queueHash: player.queue.map(\.id).joined(separator: ",").hashValue.description,
            currentIndex: max(player.currentIndex, 0),
            isPlaying: player.isPlaying,
            positionMs: Int64(player.currentTime * 1000),
            repeatMode: player.repeatMode.rawValue,
            shuffleEnabled: player.shuffleEnabled,
            sentAtElapsedRealtimeMs: clock.serverNowMs(clientNowMs: elapsedMs))
        roomState = state
        guard let data = try? JSONEncoder().encode(state),
              let stateJSON = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }
        send(["type": "room_state", "state": stateJSON])
    }

    // MARK: Guest actions

    func requestControl(_ action: [String: Any]) {
        send(["type": "control_request", "sessionId": sessionId,
              "participantId": participantId, "action": action])
    }

    func requestPlay() { requestControl(["type": "play"]) }
    func requestPause() { requestControl(["type": "pause"]) }
    func requestSkipNext() { requestControl(["type": "skip_next"]) }
    func requestSkipPrevious() { requestControl(["type": "skip_previous"]) }
    func requestSeek(positionMs: Int64) {
        requestControl(["type": "seek_to", "positionMs": positionMs])
    }

    func requestAddTrack(_ song: SongItem, playNext: Bool) {
        guard let data = try? JSONEncoder().encode(OTTogetherTrack(song: song)),
              let trackJSON = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }
        send(["type": "add_track_request", "sessionId": sessionId,
              "participantId": participantId, "track": trackJSON,
              "mode": playNext ? "PLAY_NEXT" : "ADD_TO_QUEUE"])
    }

    // MARK: Wire

    private func send(_ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let text = String(data: data, encoding: .utf8) else { return }
        socket?.send(.string(text)) { _ in }
    }

    private func startHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard let self, !Task.isCancelled else { return }
                self.pingCounter += 1
                self.send(["type": "heartbeat_ping", "sessionId": self.sessionId,
                           "pingId": self.pingCounter,
                           "clientElapsedRealtimeMs": self.elapsedMs])
            }
        }
    }

    private func startStateBroadcast() {
        stateTask?.cancel()
        stateTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.broadcastRoomState()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func listen() async {
        while let socket {
            guard let message = try? await socket.receive() else { break }
            guard case .string(let text) = message,
                  let data = text.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = json["type"] as? String else { continue }
            await handle(type: type, json: json, data: data)
        }
        isConnected = false
        if role != nil { statusText = "Disconnected" }
    }

    private func handle(type: String, json: [String: Any], data: Data) async {
        switch type {
        case "server_welcome":
            participantId = json["participantId"] as? String ?? ""
            isConnected = true
            if (json["isPending"] as? Bool) == true {
                statusText = "Waiting for host approval…"
            }
        case "server_error":
            statusText = json["message"] as? String ?? "Relay error"
        case "room_state":
            if let stateRaw = json["state"],
               let stateData = try? JSONSerialization.data(withJSONObject: stateRaw),
               let state = try? JSONDecoder().decode(OTTogetherRoomState.self, from: stateData) {
                roomState = state
                participants = state.participants
                if role == .guest { await applyRoomState(state) }
            }
        case "join_request":
            if let raw = json["participant"],
               let pData = try? JSONSerialization.data(withJSONObject: raw),
               let participant = try? JSONDecoder().decode(OTTogetherParticipant.self, from: pData),
               !pendingGuests.contains(where: { $0.id == participant.id }) {
                pendingGuests.append(participant)
            }
        case "participant_joined":
            if let raw = json["participant"],
               let pData = try? JSONSerialization.data(withJSONObject: raw),
               let participant = try? JSONDecoder().decode(OTTogetherParticipant.self, from: pData),
               !participants.contains(where: { $0.id == participant.id }) {
                participants.append(participant)
            }
        case "participant_left":
            if let id = json["participantId"] as? String {
                participants.removeAll { $0.id == id }
            }
        case "control_request":
            // Host applies guest control when settings allow it.
            guard role == .host,
                  roomState?.settings.allowGuestsToControlPlayback == true,
                  let action = json["action"] as? [String: Any],
                  let actionType = action["type"] as? String else { return }
            await applyControl(actionType: actionType, action: action)
            broadcastRoomState()
        case "add_track_request":
            guard role == .host,
                  roomState?.settings.allowGuestsToAddTracks != false,
                  let raw = json["track"],
                  let tData = try? JSONSerialization.data(withJSONObject: raw),
                  let track = try? JSONDecoder().decode(OTTogetherTrack.self, from: tData)
            else { return }
            if (json["mode"] as? String) == "PLAY_NEXT" {
                PlayerEngine.shared.playNext(track.songItem)
            } else {
                PlayerEngine.shared.addToQueue(track.songItem)
            }
            broadcastRoomState()
        case "heartbeat_pong":
            if let sent = (json["clientElapsedRealtimeMs"] as? NSNumber)?.int64Value,
               let server = (json["serverElapsedRealtimeMs"] as? NSNumber)?.int64Value {
                clock.recordPong(clientSentMs: sent, serverMs: server,
                                 clientReceivedMs: elapsedMs)
            }
        case "kick", "ban":
            statusText = type == "ban" ? "You were banned from the room"
                                       : "You were removed from the room"
            stop()
        default:
            break
        }
    }

    private func applyControl(actionType: String, action: [String: Any]) async {
        let player = PlayerEngine.shared
        switch actionType {
        case "play": player.play()
        case "pause": player.pause()
        case "skip_next": await player.next()
        case "skip_previous": await player.previous()
        case "seek_to":
            if let ms = (action["positionMs"] as? NSNumber)?.int64Value {
                player.seek(to: Double(ms) / 1000)
            }
        case "seek_to_index":
            if let index = (action["index"] as? NSNumber)?.intValue,
               player.queue.indices.contains(index) {
                await player.play(songs: player.queue, startIndex: index)
            }
        case "set_repeat_mode":
            if let raw = (action["repeatMode"] as? NSNumber)?.intValue {
                player.repeatMode = RepeatMode(rawValue: raw) ?? .off
            }
        case "set_shuffle_enabled":
            player.shuffleEnabled = action["enabled"] as? Bool ?? false
        default: break
        }
    }

    /// TogetherGuestPlaybackPlanner: follow host queue/index, drift-correct >2s
    /// using the relay clock offset.
    private func applyRoomState(_ state: OTTogetherRoomState) async {
        let player = PlayerEngine.shared
        let songs = state.queue.map(\.songItem)
        guard songs.indices.contains(state.currentIndex) else { return }
        let target = songs[state.currentIndex]
        let ageMs = max(0, clock.serverNowMs(clientNowMs: elapsedMs)
                        - state.sentAtElapsedRealtimeMs)
        let targetPosition = Double(state.positionMs + (state.isPlaying ? ageMs : 0)) / 1000

        if player.currentSong?.id != target.id || player.queue.map(\.id) != songs.map(\.id) {
            await player.play(songs: songs, startIndex: state.currentIndex)
            player.seek(to: targetPosition)
        } else if abs(player.currentTime - targetPosition) > 2 {
            player.seek(to: targetPosition)
        }
        player.shuffleEnabled = state.shuffleEnabled
        player.repeatMode = RepeatMode(rawValue: state.repeatMode) ?? .off
        if state.isPlaying { player.play() } else { player.pause() }
    }
}

// MARK: - Spotify repository (spotify/SpotifyLibraryRepository.kt + viewmodels)

@MainActor
final class OTSpotifyRepository: ObservableObject {
    @Published var isSyncing = false
    @Published var lastSyncSummary: String?
    @Published var savedTracks: [SpotifyTrack] = []

    var isConnected: Bool { !SpotifyAPI.accessToken.isEmpty }

    /// SpotifyLibraryRepository.syncLibrary: saved tracks -> SwiftData library.
    func syncLibrary(context: ModelContext, limit: Int = 200) async {
        guard isConnected, !isSyncing else {
            lastSyncSummary = "Spotify token missing — Settings me token dalo."
            return
        }
        isSyncing = true
        defer { isSyncing = false }
        do {
            var tracks: [SpotifyTrack] = []
            var offset = 0
            while tracks.count < limit {
                let page = try await SpotifyAPI.get("me/tracks?limit=50&offset=\(offset)")
                let items = JSONWalk.arr(page["items"])
                    .compactMap { JSONWalk.dict(JSONWalk.dict($0)?["track"]) }
                if items.isEmpty { break }
                tracks += items.compactMap(Self.parseTrack)
                offset += items.count
                if items.count < 50 { break }
            }
            savedTracks = tracks
            var added = 0
            for track in tracks {
                if await importTrack(track, context: context) != nil { added += 1 }
            }
            lastSyncSummary = "Spotify: \(tracks.count) saved tracks, \(added) library me add hue."
        } catch {
            lastSyncSummary = "Spotify sync failed: \(error.localizedDescription)"
        }
    }

    /// SpotifyPlaylistViewModel + import: playlist -> local PlaylistEntity.
    @discardableResult
    func importPlaylist(spotifyPlaylistId: String, name: String,
                        context: ModelContext) async -> PlaylistEntity? {
        guard isConnected else { return nil }
        isSyncing = true
        defer { isSyncing = false }
        guard let tracks = try? await SpotifyAPI.playlistTracks(id: spotifyPlaylistId),
              !tracks.isEmpty else {
            lastSyncSummary = "Spotify playlist load nahi hui."
            return nil
        }
        let playlist = PlaylistEntity(name: name, browseId: "spotify:\(spotifyPlaylistId)",
                                      thumbnailUrl: tracks.first?.imageURL?.absoluteString,
                                      isEditable: true, bookmarkedAt: .now,
                                      remoteSongCount: tracks.count, isAutoSync: true)
        context.insert(playlist)
        var position = 0
        for track in tracks {
            if let song = await importTrack(track, context: context) {
                context.insert(PlaylistSongMap(playlistId: playlist.id,
                                               songId: song.id, position: position))
                position += 1
            }
        }
        try? context.save()
        lastSyncSummary = "\"\(name)\" import ho gayi — \(position)/\(tracks.count) gaane mile."
        return playlist
    }

    /// SpotifyDownloadManager: resolve each track to YouTube, then download.
    func downloadPlaylist(spotifyPlaylistId: String, context: ModelContext) async {
        guard let tracks = try? await SpotifyAPI.playlistTracks(id: spotifyPlaylistId) else {
            lastSyncSummary = "Spotify playlist load nahi hui."
            return
        }
        var queued = 0
        for track in tracks {
            if let song = await importTrack(track, context: context) {
                await DownloadManager.shared.download(song)
                queued += 1
            }
        }
        lastSyncSummary = "\(queued) gaane download queue me gaye."
    }

    /// Resolve + upsert one Spotify track; returns the YouTube SongItem.
    @discardableResult
    func importTrack(_ track: SpotifyTrack, context: ModelContext) async -> SongItem? {
        guard let song = await SpotifyAPI.resolveToYouTube(track) else { return nil }
        LibraryStore.upsert(song: song, context: context, inLibrary: true)
        return song
    }

    static func parseTrack(_ track: JSON) -> SpotifyTrack? {
        guard let id = JSONWalk.str(track["id"]), let name = JSONWalk.str(track["name"])
        else { return nil }
        let artists = JSONWalk.arr(track["artists"])
            .compactMap { JSONWalk.str(JSONWalk.dict($0)?["name"]) }
        let album = JSONWalk.dict(track["album"])
        let image = JSONWalk.arr(album?["images"]).first
            .flatMap { JSONWalk.str(JSONWalk.dict($0)?["url"]) }
        return SpotifyTrack(id: id, name: name, artists: artists,
                            albumName: JSONWalk.str(album?["name"]),
                            durationMs: track["duration_ms"] as? Int,
                            imageURL: image.flatMap(URL.init(string:)))
    }

    /// Accepts a raw ID or an open.spotify.com/playlist/<id> link.
    static func playlistId(from input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = text.range(of: "playlist/") {
            let rest = text[range.upperBound...]
            let id = rest.prefix { $0.isLetter || $0.isNumber }
            return id.isEmpty ? nil : String(id)
        }
        return text.isEmpty ? nil : text
    }
}

// MARK: - Discord presence (utils/DiscordRPC.kt + ui/screens/Discord*.kt)

/// Wires the kizzy gateway client (DiscordRPC in Integrations.swift) to
/// PlayerEngine, honouring the same preference keys as Android DiscordSettings.
@MainActor
final class OTDiscordPresenceManager: ObservableObject {
    static let shared = OTDiscordPresenceManager()
    @Published var isActive = false
    private var cancellables: Set<AnyCancellable> = []
    private var lastSongId: String?
    private var lastPlaying: Bool?

    var isEnabled: Bool { Prefs.bool(PrefKey.enableDiscordRPC) }
    private var token: String { Prefs.string("discordToken") }

    func startIfEnabled() {
        guard isEnabled, !token.isEmpty, !isActive else { return }
        isActive = true
        DiscordRPC.shared.connect(token: token)
        let player = PlayerEngine.shared
        player.$isPlaying
            .combineLatest(player.$currentIndex)
            .debounce(for: .seconds(1), scheduler: RunLoop.main)
            .sink { [weak self] _, _ in
                Task { @MainActor in await self?.pushPresence() }
            }
            .store(in: &cancellables)
        Task { await pushPresence(force: true) }
    }

    func stop() {
        cancellables.removeAll()
        DiscordRPC.shared.disconnect()
        isActive = false
        lastSongId = nil
        lastPlaying = nil
    }

    func pushPresence(force: Bool = false) async {
        guard isActive, let song = PlayerEngine.shared.currentSong else { return }
        let playing = PlayerEngine.shared.isPlaying
        guard force || song.id != lastSongId || playing != lastPlaying else { return }
        lastSongId = song.id
        lastPlaying = playing
        await DiscordRPC.shared.updatePresence(song: song, isPlaying: playing)
    }
}

// MARK: - Updater (utils/Updater.kt)

struct OTReleaseInfo: Identifiable, Hashable {
    var id: String { tagName }
    var tagName: String
    var name: String
    var notes: String
    var htmlURL: URL?
    var publishedAt: Date?
    var isPrerelease: Bool
}

struct OTUpdateInfo {
    var latestVersion: String
    var currentVersion: String
    var isUpdateAvailable: Bool
    var release: OTReleaseInfo?
    var downloadURL: URL?
}

enum OTUpdater {
    static let repoURL = "https://github.com/aternosbot90/opentune_pc"
    private static let releasesAPI = "https://api.github.com/repos/aternosbot90/opentune_pc/releases"
    private static let nightlyJSON = "https://pub-2218e6bbd5b948e1b5d882cf4d92086d.r2.dev/update.json"

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.1.29"
    }

    static func fetchReleases() async throws -> [OTReleaseInfo] {
        var req = URLRequest(url: URL(string: releasesAPI)!)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("OpenTune-iOS", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw InnerTubeError.http(http.statusCode)
        }
        let formatter = ISO8601DateFormatter()
        let list = (try JSONSerialization.jsonObject(with: data) as? [Any]) ?? []
        return list.compactMap { item -> OTReleaseInfo? in
            guard let dict = item as? [String: Any],
                  let tag = dict["tag_name"] as? String else { return nil }
            return OTReleaseInfo(
                tagName: tag,
                name: dict["name"] as? String ?? tag,
                notes: dict["body"] as? String ?? "",
                htmlURL: (dict["html_url"] as? String).flatMap(URL.init(string:)),
                publishedAt: (dict["published_at"] as? String).flatMap(formatter.date(from:)),
                isPrerelease: dict["prerelease"] as? Bool ?? false)
        }
    }

    /// Updater.getLatestReleaseInfo + isNewerVersion (semver compare).
    /// iOS cannot sideload-install from inside the app: caller shows the
    /// release page / AltStore source instead of Android's APK installer.
    static func checkForUpdate() async -> Result<OTUpdateInfo, Error> {
        do {
            let releases = try await fetchReleases()
            let latest = releases
                .filter { !$0.isPrerelease }
                .max { isNewerVersion(latest: $1.tagName, current: $0.tagName) }
                ?? releases.first
            guard let latest else {
                return .success(OTUpdateInfo(latestVersion: currentVersion,
                                             currentVersion: currentVersion,
                                             isUpdateAvailable: false,
                                             release: nil, downloadURL: nil))
            }
            return .success(OTUpdateInfo(
                latestVersion: normalized(latest.tagName),
                currentVersion: currentVersion,
                isUpdateAvailable: isNewerVersion(latest: latest.tagName,
                                                  current: currentVersion),
                release: latest,
                downloadURL: latest.htmlURL))
        } catch {
            return .failure(error)
        }
    }

    static func fetchNightly() async -> [String: Any]? {
        guard let (data, _) = try? await URLSession.shared.data(from: URL(string: nightlyJSON)!),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return json
    }

    static func normalized(_ version: String) -> String {
        version.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "^v", with: "", options: .regularExpression)
    }

    static func isNewerVersion(latest: String, current: String) -> Bool {
        compareSemVer(normalized(latest), normalized(current)) > 0
    }

    static func isSameVersion(_ a: String, _ b: String) -> Bool {
        compareSemVer(normalized(a), normalized(b)) == 0
    }

    private static func compareSemVer(_ a: String, _ b: String) -> Int {
        func parts(_ v: String) -> ([Int], String) {
            let split = v.split(separator: "-", maxSplits: 1).map(String.init)
            let nums = split[0].split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
            return (nums, split.count > 1 ? split[1] : "")
        }
        let (an, ap) = parts(a), (bn, bp) = parts(b)
        for i in 0..<max(an.count, bn.count) {
            let x = i < an.count ? an[i] : 0
            let y = i < bn.count ? bn[i] : 0
            if x != y { return x > y ? 1 : -1 }
        }
        if ap == bp { return 0 }
        if ap.isEmpty { return 1 }       // release > prerelease
        if bp.isEmpty { return -1 }
        return ap > bp ? 1 : -1
    }
}

// MARK: - Sync (utils/SyncUtils.kt)

@MainActor
enum OTSyncUtils {
    static var isLoggedIn: Bool { !Prefs.string(PrefKey.innertubeCookie).isEmpty }
    static var isYtmSyncEnabled: Bool { Prefs.bool(PrefKey.ytmSync) }

    /// performFullSync(): liked + library + albums + artists + playlists.
    static func performFullSync(context: ModelContext) async -> String {
        guard isLoggedIn else { return "Login nahi hai — sync skip." }
        guard isYtmSyncEnabled else { return "YTM sync off hai." }
        var parts: [String] = []
        parts.append(await syncLikedSongs(context: context))
        parts.append(await syncLibrarySongs(context: context))
        parts.append(await syncLikedAlbums(context: context))
        parts.append(await syncArtistsSubscriptions(context: context))
        parts.append(await syncSavedPlaylists(context: context))
        return parts.joined(separator: "\n")
    }

    static func syncLikedSongs(context: ModelContext) async -> String {
        guard let page = try? await InnerTube.shared.likedSongs() else {
            return "Liked songs: fetch fail"
        }
        var songs = page.songs
        var continuation = page.continuation
        while let token = continuation, songs.count < 1000 {
            guard let next = try? await InnerTube.shared.playlistContinuation(token) else { break }
            songs += next.songs
            continuation = next.continuation
            if next.songs.isEmpty { break }
        }
        for (index, song) in songs.enumerated() {
            let entity = LibraryStore.upsert(song: song, context: context, inLibrary: true)
            if !entity.liked {
                entity.liked = true
                // likedSongTimestamp(): preserve remote order via staggered dates
                entity.likedDate = Date().addingTimeInterval(-Double(songs.count - index))
            }
        }
        try? context.save()
        return "Liked songs: \(songs.count) sync hue"
    }

    static func syncLibrarySongs(context: ModelContext) async -> String {
        guard let page = try? await InnerTube.shared.libraryRecentActivity() else {
            return "Library: fetch fail"
        }
        var count = 0
        for item in page.items {
            if case .song(let song) = item {
                LibraryStore.upsert(song: song, context: context, inLibrary: true)
                count += 1
            }
        }
        try? context.save()
        return "Library songs: \(count) sync hue"
    }

    static func syncLikedAlbums(context: ModelContext) async -> String {
        guard let page = try? await InnerTube.shared.libraryAlbums() else {
            return "Albums: fetch fail"
        }
        var count = 0
        for item in page.items {
            if case .album(let album) = item {
                let id = album.id
                let existing = try? context.fetch(FetchDescriptor<AlbumEntity>(
                    predicate: #Predicate { $0.id == id })).first
                if existing == nil {
                    context.insert(AlbumEntity(
                        id: id, title: album.title, year: album.year,
                        thumbnailUrl: album.thumbnailURL?.absoluteString,
                        bookmarkedAt: .now))
                    count += 1
                }
            }
        }
        try? context.save()
        return "Liked albums: \(count) naye add hue"
    }

    static func syncArtistsSubscriptions(context: ModelContext) async -> String {
        guard let page = try? await InnerTube.shared.libraryArtists() else {
            return "Artists: fetch fail"
        }
        var count = 0
        for item in page.items {
            if case .artist(let artist) = item {
                let id = artist.id
                let existing = try? context.fetch(FetchDescriptor<ArtistEntity>(
                    predicate: #Predicate { $0.id == id })).first
                if let existing {
                    existing.bookmarkedAt = existing.bookmarkedAt ?? .now
                } else {
                    context.insert(ArtistEntity(
                        id: id, name: artist.name,
                        thumbnailUrl: artist.thumbnailURL?.absoluteString,
                        channelId: id, bookmarkedAt: .now))
                    count += 1
                }
            }
        }
        try? context.save()
        return "Artists: \(count) naye add hue"
    }

    static func syncSavedPlaylists(context: ModelContext) async -> String {
        guard let page = try? await InnerTube.shared.libraryPlaylists() else {
            return "Playlists: fetch fail"
        }
        var count = 0
        for item in page.items {
            if case .playlist(let playlist) = item {
                let id = playlist.id
                let existing = try? context.fetch(FetchDescriptor<PlaylistEntity>(
                    predicate: #Predicate { $0.id == id })).first
                if existing == nil {
                    context.insert(PlaylistEntity(
                        id: id, name: playlist.title, browseId: id,
                        thumbnailUrl: playlist.thumbnailURL?.absoluteString,
                        isEditable: playlist.isEditable, bookmarkedAt: .now,
                        isAutoSync: true))
                    count += 1
                }
            }
        }
        try? context.save()
        return "Playlists: \(count) nayi add hui"
    }

    /// syncPlaylistNow(browseId, playlistId): refresh one playlist's songs.
    static func syncPlaylistNow(browseId: String, playlistId: String,
                                context: ModelContext) async {
        guard let songs = try? await InnerTube.shared.playlistAllSongs(playlistId: browseId)
        else { return }
        let oldMaps = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
            predicate: #Predicate { $0.playlistId == playlistId }))) ?? []
        oldMaps.forEach { context.delete($0) }
        for (index, song) in songs.enumerated() {
            LibraryStore.upsert(song: song, context: context, inLibrary: true)
            context.insert(PlaylistSongMap(playlistId: playlistId, songId: song.id,
                                           position: index))
        }
        try? context.save()
    }

    /// cleanupDuplicatePlaylists(): same browseId/name kept once.
    static func cleanupDuplicatePlaylists(context: ModelContext) {
        let playlists = (try? context.fetch(FetchDescriptor<PlaylistEntity>())) ?? []
        var seen = Set<String>()
        for playlist in playlists {
            let key = playlist.browseId ?? playlist.name.lowercased()
            if !seen.insert(key).inserted {
                let pid = playlist.id
                let maps = (try? context.fetch(FetchDescriptor<PlaylistSongMap>(
                    predicate: #Predicate { $0.playlistId == pid }))) ?? []
                maps.forEach { context.delete($0) }
                context.delete(playlist)
            }
        }
        try? context.save()
    }
}

// MARK: - Scrobble timer (utils/ScrobbleManager.kt)

/// Android rules: scrobble after min(delayPercent of duration, delaySeconds),
/// only if song >= minSongDuration; pause/resume adjusts the timer.
@MainActor
final class OTScrobbleTimer: ObservableObject {
    static let shared = OTScrobbleTimer()
    private var task: Task<Void, Never>?
    private var currentSongId: String?
    private var scrobbledSongId: String?
    private var accumulatedSeconds: Double = 0
    private var lastResumeDate: Date?

    private var delayPercent: Double {
        let value = UserDefaults.standard.object(forKey: "scrobbleDelayPercent") as? Double
        return value ?? 0.5
    }
    private var delaySeconds: Double {
        Double(Prefs.int("scrobbleDelaySeconds", 180))
    }
    private var minSongDuration: Double {
        Double(Prefs.int("scrobbleMinSongDuration", 30))
    }

    func onSongStart(_ song: SongItem) {
        stop()
        currentSongId = song.id
        scrobbledSongId = nil
        accumulatedSeconds = 0
        ScrobbleManager.shared.nowPlaying(song)
        Task { await LastFM.updateNowPlaying(song) }
        startTimer(song: song)
    }

    func onSongPause() {
        if let start = lastResumeDate {
            accumulatedSeconds += Date().timeIntervalSince(start)
        }
        lastResumeDate = nil
        task?.cancel()
    }

    func onSongResume(_ song: SongItem) {
        guard song.id == currentSongId, scrobbledSongId != song.id else { return }
        startTimer(song: song)
    }

    func onSongStop() { stop() }

    private func stop() {
        task?.cancel()
        task = nil
        lastResumeDate = nil
    }

    private func startTimer(song: SongItem) {
        let duration = Double(song.duration ?? 0)
        guard duration >= minSongDuration, duration > 0 else { return }
        let threshold = min(duration * delayPercent, delaySeconds)
        let remaining = max(0, threshold - accumulatedSeconds)
        lastResumeDate = .now
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled, let self,
                  self.currentSongId == song.id,
                  self.scrobbledSongId != song.id else { return }
            self.scrobbledSongId = song.id
            ScrobbleManager.shared.scrobble(song, playTimeMs: Int64(threshold * 1000))
            await LastFM.scrobble(song)
        }
    }
}

// MARK: - Translator languages (utils/TranslatorLanguages.kt)

struct OTTranslatorLang: Codable, Identifiable, Hashable {
    var id: String { code }
    var name: String
    var code: String
}

enum OTTranslatorLanguages {
    private static var cache: [OTTranslatorLang]?

    static func load() -> [OTTranslatorLang] {
        if let cache { return cache }
        guard let url = Bundle.main.url(forResource: "translator_languages",
                                        withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let langs = try? JSONDecoder().decode([OTTranslatorLang].self, from: data)
        else { return [] }
        cache = langs
        return langs
    }

    static func language(code: String) -> OTTranslatorLang? {
        load().first { $0.code == code }
    }
}

// MARK: - DAO queries (db/DatabaseDao.kt)

/// SwiftData equivalents of the DatabaseDao Flow queries the UI uses.
/// Sorting/aggregation is done in memory (library sizes are phone-scale),
/// matching the SQL ORDER BY / GROUP BY semantics of the Kotlin queries.
@MainActor
enum OTDaoQueries {

    // MARK: Fetch helpers

    static func allSongs(context: ModelContext) -> [SongEntity] {
        (try? context.fetch(FetchDescriptor<SongEntity>())) ?? []
    }

    static func allEvents(context: ModelContext) -> [EventEntity] {
        (try? context.fetch(FetchDescriptor<EventEntity>())) ?? []
    }

    static func songItem(_ entity: SongEntity, context: ModelContext) -> SongItem {
        entity.toSongItem(artists: LibraryStore.artists(forSong: entity.id, context: context))
    }

    static func songItems(_ entities: [SongEntity], context: ModelContext) -> [SongItem] {
        entities.map { songItem($0, context: context) }
    }

    // MARK: Library / liked lists (songsBy*, likedSongsBy*)

    enum SongSort { case createDate, name, playTime, likedDate }

    static func librarySongs(sort: SongSort = .createDate, ascending: Bool = true,
                             context: ModelContext) -> [SongEntity] {
        sorted(allSongs(context: context).filter { $0.inLibrary != nil },
               sort: sort, ascending: ascending)
    }

    static func likedSongs(sort: SongSort = .likedDate, ascending: Bool = true,
                           context: ModelContext) -> [SongEntity] {
        sorted(allSongs(context: context).filter(\.liked), sort: sort, ascending: ascending)
    }

    static func localSongs(context: ModelContext) -> [SongEntity] {
        allSongs(context: context)
            .filter { $0.localPath != nil }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    static func downloadedSongs(context: ModelContext) -> [SongEntity] {
        allSongs(context: context).filter {
            $0.isDownloaded || DownloadManager.shared.downloadedIds.contains($0.id)
        }
    }

    private static func sorted(_ songs: [SongEntity], sort: SongSort,
                               ascending: Bool) -> [SongEntity] {
        let result: [SongEntity]
        switch sort {
        case .createDate:
            result = songs.sorted { ($0.inLibrary ?? .distantPast) < ($1.inLibrary ?? .distantPast) }
        case .likedDate:
            result = songs.sorted { ($0.likedDate ?? .distantPast) < ($1.likedDate ?? .distantPast) }
        case .name:
            result = songs.sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .playTime:
            result = songs.sorted { $0.totalPlayTime < $1.totalPlayTime }
        }
        return ascending ? result : Array(result.reversed())
    }

    // MARK: Play counts / most played (mostPlayedSongs/Artists/Albums, playCount)

    struct PlayStats {
        var songId: String
        var playCount: Int
        var playTimeMs: Int64
        var lastPlayed: Date?
    }

    static func playStats(since: Date? = nil, context: ModelContext) -> [String: PlayStats] {
        var stats: [String: PlayStats] = [:]
        for event in allEvents(context: context) {
            if let since, event.timestamp < since { continue }
            var entry = stats[event.songId] ?? PlayStats(songId: event.songId,
                                                         playCount: 0, playTimeMs: 0,
                                                         lastPlayed: nil)
            entry.playCount += 1
            entry.playTimeMs += event.playTime
            if entry.lastPlayed == nil || event.timestamp > entry.lastPlayed! {
                entry.lastPlayed = event.timestamp
            }
            stats[event.songId] = entry
        }
        return stats
    }

    static func mostPlayedSongs(limit: Int = 50, since: Date? = nil,
                                context: ModelContext) -> [SongEntity] {
        let stats = playStats(since: since, context: context)
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        return stats.values
            .sorted { $0.playTimeMs > $1.playTimeMs }
            .prefix(limit)
            .compactMap { byId[$0.songId] }
    }

    static func mostPlayedArtists(limit: Int = 20, since: Date? = nil,
                                  context: ModelContext) -> [(artist: ArtistEntity, playTimeMs: Int64)] {
        let stats = playStats(since: since, context: context)
        let maps = (try? context.fetch(FetchDescriptor<SongArtistMap>())) ?? []
        var totals: [String: Int64] = [:]
        for map in maps {
            if let entry = stats[map.songId] {
                totals[map.artistId, default: 0] += entry.playTimeMs
            }
        }
        let artists = (try? context.fetch(FetchDescriptor<ArtistEntity>())) ?? []
        let byId = Dictionary(uniqueKeysWithValues: artists.map { ($0.id, $0) })
        return totals
            .sorted { $0.value > $1.value }
            .prefix(limit)
            .compactMap { pair in byId[pair.key].map { (artist: $0, playTimeMs: pair.value) } }
    }

    static func mostPlayedAlbums(limit: Int = 20, since: Date? = nil,
                                 context: ModelContext) -> [(album: AlbumEntity, playTimeMs: Int64)] {
        let stats = playStats(since: since, context: context)
        var totals: [String: Int64] = [:]
        for song in allSongs(context: context) {
            guard let albumId = song.albumId, let entry = stats[song.id] else { continue }
            totals[albumId, default: 0] += entry.playTimeMs
        }
        let albums = (try? context.fetch(FetchDescriptor<AlbumEntity>())) ?? []
        let byId = Dictionary(uniqueKeysWithValues: albums.map { ($0.id, $0) })
        return totals
            .sorted { $0.value > $1.value }
            .prefix(limit)
            .compactMap { pair in byId[pair.key].map { (album: $0, playTimeMs: pair.value) } }
    }

    static func lifetimePlayCount(songId: String, context: ModelContext) -> Int {
        allEvents(context: context).filter { $0.songId == songId }.count
    }

    static func playCount(songId: String, year: Int, month: Int? = nil,
                          context: ModelContext) -> Int {
        let calendar = Calendar.current
        return allEvents(context: context).filter { event in
            guard event.songId == songId else { return false }
            let comps = calendar.dateComponents([.year, .month], from: event.timestamp)
            return comps.year == year && (month == nil || comps.month == month)
        }.count
    }

    // MARK: Recent / history

    static func recentlyPlayed(limit: Int = 50, context: ModelContext) -> [SongEntity] {
        let stats = playStats(context: context)
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        return stats.values
            .sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) }
            .prefix(limit)
            .compactMap { byId[$0.songId] }
    }

    static func historyEvents(limit: Int = 200, context: ModelContext) -> [EventEntity] {
        allEvents(context: context)
            .sorted { $0.timestamp > $1.timestamp }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: Home sections (quickPicks, forgottenFavorites, speed dial, similar)

    /// quickPicks(): recently + frequently played mix, newest activity first.
    static func quickPicks(limit: Int = 20, context: ModelContext) -> [SongEntity] {
        let stats = playStats(context: context)
        let now = Date()
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        let scored = stats.values.compactMap { entry -> (SongEntity, Double)? in
            guard let song = byId[entry.songId] else { return nil }
            let daysAgo = entry.lastPlayed.map { now.timeIntervalSince($0) / 86400 } ?? 365
            let recency = 1.0 / (1.0 + daysAgo)
            let score = Double(entry.playCount) * recency
                + (song.liked ? 2 : 0)
            return (song, score)
        }
        let picks = scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
        if picks.count >= limit { return picks }
        // Fresh install fallback: liked + library (same as HomeFull approximation)
        var seen = Set(picks.map(\.id))
        var result = picks
        for song in likedSongs(context: context) + librarySongs(context: context) {
            if seen.insert(song.id).inserted { result.append(song) }
            if result.count >= limit { break }
        }
        return result
    }

    /// forgottenFavorites(): liked/heavily played long ago, not played recently.
    static func forgottenFavorites(limit: Int = 20, now: Date = .now,
                                   context: ModelContext) -> [SongEntity] {
        let stats = playStats(context: context)
        let cutoff = now.addingTimeInterval(-30 * 86400)
        return allSongs(context: context)
            .filter { song in
                guard song.liked || song.totalPlayTime > 0 else { return false }
                let last = stats[song.id]?.lastPlayed
                return last == nil || last! < cutoff
            }
            .sorted { $0.totalPlayTime > $1.totalPlayTime }
            .prefix(limit)
            .map { $0 }
    }

    /// Speed dial: pinned ids pref (speedDialSongIds, max 24) + most played fill.
    static func speedDialSongs(limit: Int = 24, context: ModelContext) -> [SongEntity] {
        let pinnedRaw = Prefs.string("speedDialSongIds")
        let pinnedIds = pinnedRaw.split(separator: ",").map(String.init)
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        var result = pinnedIds.compactMap { byId[$0] }
        var seen = Set(result.map(\.id))
        for song in mostPlayedSongs(limit: limit, context: context) {
            if seen.insert(song.id).inserted { result.append(song) }
            if result.count >= limit { break }
        }
        return Array(result.prefix(limit))
    }

    static func toggleSpeedDialPin(songId: String) {
        var ids = Prefs.string("speedDialSongIds").split(separator: ",").map(String.init)
        if let index = ids.firstIndex(of: songId) {
            ids.remove(at: index)
        } else {
            ids.insert(songId, at: 0)
            ids = Array(ids.prefix(24))
        }
        UserDefaults.standard.set(ids.joined(separator: ","), forKey: "speedDialSongIds")
    }

    /// Similar seeds: top artists + top songs for "Similar to" sections.
    static func similarSeeds(context: ModelContext)
        -> (artists: [ArtistEntity], songs: [SongEntity]) {
        (mostPlayedArtists(limit: 3, context: context).map(\.artist),
         mostPlayedSongs(limit: 2, context: context))
    }

    /// Related songs stored in RelatedSongMap (relatedSongMap DAO).
    static func relatedSongs(songId: String, context: ModelContext) -> [SongEntity] {
        let maps = ((try? context.fetch(FetchDescriptor<RelatedSongMap>(
            predicate: #Predicate { $0.songId == songId }))) ?? [])
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        return maps.compactMap { byId[$0.relatedSongId] }
    }

    // MARK: Album / artist / playlist contents

    static func albumSongs(albumId: String, context: ModelContext) -> [SongEntity] {
        let maps = ((try? context.fetch(FetchDescriptor<SongAlbumMap>(
            predicate: #Predicate { $0.albumId == albumId }))) ?? [])
            .sorted { $0.index < $1.index }
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        let mapped = maps.compactMap { byId[$0.songId] }
        if !mapped.isEmpty { return mapped }
        return allSongs(context: context).filter { $0.albumId == albumId }
    }

    static func artistSongs(artistId: String, sort: SongSort = .playTime,
                            context: ModelContext) -> [SongEntity] {
        let maps = (try? context.fetch(FetchDescriptor<SongArtistMap>(
            predicate: #Predicate { $0.artistId == artistId }))) ?? []
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        return sorted(maps.compactMap { byId[$0.songId] }, sort: sort, ascending: false)
    }

    static func artistAlbumsPreview(artistId: String, previewSize: Int = 6,
                                    context: ModelContext) -> [AlbumEntity] {
        let maps = (try? context.fetch(FetchDescriptor<AlbumArtistMap>(
            predicate: #Predicate { $0.artistId == artistId }))) ?? []
        let albums = (try? context.fetch(FetchDescriptor<AlbumEntity>())) ?? []
        let byId = Dictionary(uniqueKeysWithValues: albums.map { ($0.id, $0) })
        return maps.sorted { $0.order < $1.order }
            .prefix(previewSize)
            .compactMap { byId[$0.albumId] }
    }

    static func playlistSongs(playlistId: String, context: ModelContext) -> [SongEntity] {
        let maps = ((try? context.fetch(FetchDescriptor<PlaylistSongMap>(
            predicate: #Predicate { $0.playlistId == playlistId }))) ?? [])
            .sorted { $0.position < $1.position }
        let byId = Dictionary(uniqueKeysWithValues: allSongs(context: context).map { ($0.id, $0) })
        return maps.compactMap { byId[$0.songId] }
    }

    // MARK: Stats / Year in Music aggregates

    struct ListeningSummary {
        var totalPlayTimeMs: Int64 = 0
        var totalPlays: Int = 0
        var distinctSongs: Int = 0
        var minutes: Int { Int(totalPlayTimeMs / 60000) }
    }

    static func listeningSummary(since: Date? = nil, until: Date? = nil,
                                 context: ModelContext) -> ListeningSummary {
        var summary = ListeningSummary()
        var songs = Set<String>()
        for event in allEvents(context: context) {
            if let since, event.timestamp < since { continue }
            if let until, event.timestamp > until { continue }
            summary.totalPlayTimeMs += event.playTime
            summary.totalPlays += 1
            songs.insert(event.songId)
        }
        summary.distinctSongs = songs.count
        return summary
    }

    static func monthlyPlayTimeMs(year: Int, context: ModelContext) -> [Int64] {
        var months = [Int64](repeating: 0, count: 12)
        let calendar = Calendar.current
        for event in allEvents(context: context) {
            let comps = calendar.dateComponents([.year, .month], from: event.timestamp)
            if comps.year == year, let month = comps.month, (1...12).contains(month) {
                months[month - 1] += event.playTime
            }
        }
        return months
    }

    static func firstEventYear(context: ModelContext) -> Int? {
        allEvents(context: context).map(\.timestamp).min()
            .map { Calendar.current.component(.year, from: $0) }
    }
}
