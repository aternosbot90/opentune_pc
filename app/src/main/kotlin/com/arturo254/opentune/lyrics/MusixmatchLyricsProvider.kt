/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.lyrics

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

object MusixmatchLyricsProvider : LyricsProvider {
    override val name: String = "Musixmatch"

    @Volatile
    private var cachedToken: String = ""

    @Volatile
    private var cachedTokenExpMs: Long = 0L

    override fun isEnabled(context: Context): Boolean = true

    private fun httpGet(urlStr: String, timeoutMs: Int = 5000): String? {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = timeoutMs
            readTimeout = timeoutMs
            setRequestProperty("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
            setRequestProperty("Cookie", "x-mxm-user-id=")
        }
        return try {
            if (conn.responseCode in 200..299) {
                BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use(BufferedReader::readText)
            } else {
                null
            }
        } finally {
            conn.disconnect()
        }
    }

    private fun getToken(): String {
        val now = System.currentTimeMillis()
        if (cachedToken.isNotBlank() && now < cachedTokenExpMs) return cachedToken
        val raw = runCatching {
            httpGet("https://apic-desktop.musixmatch.com/ws/1.1/token.get?app_id=web-desktop-app-v1.0", 4500)
        }.getOrNull() ?: return ""
        val token = runCatching {
            JSONObject(raw).optJSONObject("message")?.optJSONObject("body")?.optString("user_token").orEmpty()
        }.getOrDefault("")
        if (token.isNotBlank() && !token.contains("UpgradeOnly", ignoreCase = true)) {
            cachedToken = token
            cachedTokenExpMs = now + 10 * 60 * 1000L
            return token
        }
        return ""
    }

    private fun cleanTitle(t: String): String =
        t.replace(Regex("\\([^)]*(official|video|audio|lyrics|lyric|hd|4k|visualizer|mv|remaster|live|feat\\.?[^)]*|ft\\.?[^)]*)[^)]*\\)", RegexOption.IGNORE_CASE), "")
            .replace(Regex("\\[[^\\]]*(official|video|audio|lyrics|lyric|hd|4k|visualizer|mv|remaster|live)[^\\]]*\\]", RegexOption.IGNORE_CASE), "")
            .replace(Regex("\\s+"), " ")
            .trim()

    private fun cleanArtist(a: String): String =
        a.replace(Regex("\\s*-\\s*Topic$", RegexOption.IGNORE_CASE), "")
            .split(Regex("[,&]|feat\\.?|ft\\.?|\\sx\\s", RegexOption.IGNORE_CASE))
            .firstOrNull()
            ?.trim()
            .orEmpty()

    override suspend fun getLyrics(
        id: String,
        title: String,
        artist: String,
        album: String?,
        duration: Int,
    ): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val t = cleanTitle(title).ifBlank { title.trim() }
            if (t.isBlank()) error("Missing title")
            val a = cleanArtist(artist)
            val token = getToken()
            if (token.isBlank()) error("Musixmatch token unavailable")

            val encToken = URLEncoder.encode(token, "UTF-8")
            val encTrack = URLEncoder.encode(t, "UTF-8")
            val encArtist = URLEncoder.encode(a, "UTF-8")
            val durParam = if (duration > 45) "&f_subtitle_length=$duration" else ""

            val subUrl = "https://apic-desktop.musixmatch.com/ws/1.1/matcher.subtitle.get" +
                "?format=json&app_id=web-desktop-app-v1.0&usertoken=$encToken" +
                "&q_track=$encTrack&q_artist=$encArtist&subtitle_format=lrc$durParam"
            val subRaw = httpGet(subUrl, 5000)
            if (!subRaw.isNullOrBlank()) {
                val lrc = runCatching {
                    JSONObject(subRaw)
                        .optJSONObject("message")
                        ?.optJSONObject("body")
                        ?.optJSONObject("subtitle")
                        ?.optString("subtitle_body")
                        .orEmpty()
                        .trim()
                }.getOrDefault("")
                if (lrc.isNotBlank()) return@runCatching lrc
            }

            val lyrUrl = "https://apic-desktop.musixmatch.com/ws/1.1/matcher.lyrics.get" +
                "?format=json&app_id=web-desktop-app-v1.0&usertoken=$encToken" +
                "&q_track=$encTrack&q_artist=$encArtist"
            val lyrRaw = httpGet(lyrUrl, 4500)
            if (!lyrRaw.isNullOrBlank()) {
                val plain = runCatching {
                    JSONObject(lyrRaw)
                        .optJSONObject("message")
                        ?.optJSONObject("body")
                        ?.optJSONObject("lyrics")
                        ?.optString("lyrics_body")
                        .orEmpty()
                        .replace(Regex("\\*+[\\s\\S]*This Lyrics is NOT for Commercial use[\\s\\S]*$", RegexOption.IGNORE_CASE), "")
                        .trim()
                }.getOrDefault("")
                if (plain.isNotBlank()) return@runCatching plain
            }

            error("No Musixmatch lyrics found")
        }
    }
}
