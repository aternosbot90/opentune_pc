import Foundation

// Mirrors lyrics/*Provider.kt + LyricsHelper.kt + LyricsUtils.kt (LRC parsing).
// Providers whose Android modules were missing from the zip (kugou/simpmusic/
// betterlyrics) are interface stubs; LRCLIB + lyrics.ovh + YouTube are live.

struct LyricsLine: Identifiable, Hashable {
    var id = UUID()
    var time: TimeInterval?    // nil = unsynced
    var text: String
}

enum LyricsParser {
    static func parse(_ raw: String) -> [LyricsLine] {
        var lines: [LyricsLine] = []
        let pattern = #"\[(\d+):(\d+(?:\.\d+)?)\]"#
        let regex = try? NSRegularExpression(pattern: pattern)
        for rawLine in raw.components(separatedBy: .newlines) {
            let ns = rawLine as NSString
            let matches = regex?.matches(in: rawLine, range: NSRange(location: 0, length: ns.length)) ?? []
            if matches.isEmpty {
                let text = rawLine.trimmingCharacters(in: .whitespaces)
                if !text.isEmpty && !text.hasPrefix("[") {
                    lines.append(LyricsLine(time: nil, text: text))
                }
            } else {
                let text = regex!.stringByReplacingMatches(
                    in: rawLine, range: NSRange(location: 0, length: ns.length), withTemplate: "")
                    .trimmingCharacters(in: .whitespaces)
                for m in matches {
                    let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
                    let sec = Double(ns.substring(with: m.range(at: 2))) ?? 0
                    lines.append(LyricsLine(time: min * 60 + sec, text: text))
                }
            }
        }
        return lines.sorted { ($0.time ?? .infinity) < ($1.time ?? .infinity) }
    }
}

protocol LyricsProvider {
    var name: String { get }
    func lyrics(for song: SongItem) async throws -> String?
}

struct LrcLibProvider: LyricsProvider {
    let name = "LRCLIB"
    func lyrics(for song: SongItem) async throws -> String? {
        var comps = URLComponents(string: "https://lrclib.net/api/get")!
        comps.queryItems = [
            .init(name: "track_name", value: song.title),
            .init(name: "artist_name", value: song.artists.first?.name ?? ""),
            .init(name: "album_name", value: song.album?.name ?? ""),
            .init(name: "duration", value: song.duration.map(String.init)),
        ]
        var req = URLRequest(url: comps.url!)
        req.setValue("OpenTune iOS (https://github.com/Arturo254/OpenTune)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? JSON else { return nil }
        return JSONWalk.str(json["syncedLyrics"]) ?? JSONWalk.str(json["plainLyrics"])
    }
}

struct LyricsOvhProvider: LyricsProvider {
    let name = "lyrics.ovh"
    func lyrics(for song: SongItem) async throws -> String? {
        guard let artist = song.artists.first?.name else { return nil }
        let a = artist.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? artist
        let t = song.title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? song.title
        let (data, resp) = try await URLSession.shared.data(
            from: URL(string: "https://api.lyrics.ovh/v1/\(a)/\(t)")!)
        guard (resp as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? JSON else { return nil }
        return JSONWalk.str(json["lyrics"])
    }
}

/// Stub: Android module :kugou / :simpmusic / :betterlyrics not present in app.zip.
struct StubLyricsProvider: LyricsProvider {
    let name: String
    func lyrics(for song: SongItem) async throws -> String? { nil }
}

enum LyricsHelper {
    static func providers() -> [LyricsProvider] {
        var list: [LyricsProvider] = []
        if Prefs.bool(PrefKey.enableLrclib, true) { list.append(LrcLibProvider()) }
        if Prefs.bool(PrefKey.enableBetterLyrics) { list.append(BetterLyricsProvider()) }
        if Prefs.bool(PrefKey.enableKugou) { list.append(KuGouProvider()) }
        if Prefs.bool(PrefKey.enableSimpMusicLyrics) { list.append(SimpMusicProvider()) }
        list.append(LyricsOvhProvider())
        return list
    }

    static func fetch(for song: SongItem) async -> [LyricsLine] {
        for provider in providers() {
            if let raw = (try? await provider.lyrics(for: song)) ?? nil, !raw.isEmpty {
                return LyricsParser.parse(raw)
            }
        }
        return []
    }
}

// Mirrors lyrics/HinglishTransliterator.kt (Devanagari -> Roman) at a basic level:
// full akshara rules live in the Android file; this covers the common mapping.
enum HinglishTransliterator {
    private static let map: [Character: String] = [
        "अ": "a", "आ": "aa", "इ": "i", "ई": "ee", "उ": "u", "ऊ": "oo", "ए": "e", "ऐ": "ai",
        "ओ": "o", "औ": "au", "क": "k", "ख": "kh", "ग": "g", "घ": "gh", "ङ": "ng",
        "च": "ch", "छ": "chh", "ज": "j", "झ": "jh", "ञ": "ny", "ट": "t", "ठ": "th",
        "ड": "d", "ढ": "dh", "ण": "n", "त": "t", "थ": "th", "द": "d", "ध": "dh", "न": "n",
        "प": "p", "फ": "ph", "ब": "b", "भ": "bh", "म": "m", "य": "y", "र": "r", "ल": "l",
        "व": "v", "श": "sh", "ष": "sh", "स": "s", "ह": "h", "ा": "aa", "ि": "i", "ी": "ee",
        "ु": "u", "ू": "oo", "े": "e", "ै": "ai", "ो": "o", "ौ": "au", "्": "", "ं": "n",
        "ँ": "n", "ः": "h", "़": "", "ृ": "ri",
    ]
    static func transliterate(_ text: String) -> String {
        String(text.flatMap { map[$0] ?? String($0) })
    }
    static func containsDevanagari(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) }
    }
}
