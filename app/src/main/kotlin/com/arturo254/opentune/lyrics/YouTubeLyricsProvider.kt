/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */



package com.arturo254.opentune.lyrics

import android.content.Context
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.WatchEndpoint
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale

object YouTubeLyricsProvider : LyricsProvider {
    override val name = "YouTube Music"

    override fun isEnabled(context: Context) = true

    private fun fetchTimedLyricsFromBrowse(browseId: String): String? {
        val conn = (URL("https://music.youtube.com/youtubei/v1/browse?prettyPrint=false").openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = 5000
            readTimeout = 5000
            setRequestProperty("Content-Type", "application/json")
            setRequestProperty("User-Agent", "com.google.android.apps.youtube.music/7.16.53 (Linux; U; Android 14) gzip")
        }
        return try {
            val payload = JSONObject().apply {
                put("browseId", browseId)
                put("context", JSONObject().put("client", JSONObject().apply {
                    put("clientName", "ANDROID_MUSIC")
                    put("clientVersion", "7.16.53")
                    put("androidSdkVersion", 34)
                    put("hl", "en")
                    put("gl", "IN")
                }))
            }.toString()
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { it.write(payload) }
            if (conn.responseCode !in 200..299) return null
            val body = BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use(BufferedReader::readText)
            val root = JSONObject(body)
            val timed = root.optJSONObject("contents")
                ?.optJSONObject("elementRenderer")
                ?.optJSONObject("newElement")
                ?.optJSONObject("type")
                ?.optJSONObject("componentType")
                ?.optJSONObject("model")
                ?.optJSONObject("timedLyricsModel")
                ?.optJSONObject("lyricsData")
                ?.optJSONArray("timedLyricsData") ?: return null
            val sb = StringBuilder()
            for (i in 0 until timed.length()) {
                val row = timed.optJSONObject(i) ?: continue
                val ms = row.optJSONObject("cueRange")?.optString("startTimeMilliseconds")?.toLongOrNull() ?: continue
                val line = row.optString("lyricLine").trim()
                if (line.isBlank()) continue
                val totalSec = ms / 1000.0
                val mm = (totalSec / 60).toInt()
                val ss = totalSec % 60.0
                if (sb.isNotEmpty()) sb.append('\n')
                sb.append(String.format(Locale.US, "[%02d:%05.2f] %s", mm, ss, line))
            }
            sb.toString().takeIf { it.isNotBlank() }
        } catch (_: Throwable) {
            null
        } finally {
            conn.disconnect()
        }
    }

    override suspend fun getLyrics(
        id: String,
        title: String,
        artist: String,
        album: String?,
        duration: Int,
    ): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val nextResult = YouTube.next(WatchEndpoint(videoId = id)).getOrThrow()
            val endpoint = nextResult.lyricsEndpoint
                ?: throw IllegalStateException("Lyrics endpoint not found")
            fetchTimedLyricsFromBrowse(endpoint.browseId)?.let { return@runCatching it }
            YouTube.lyrics(endpoint = endpoint).getOrThrow()
                ?: throw IllegalStateException("Lyrics unavailable")
        }
    }

    override suspend fun getAllLyrics(
        id: String,
        title: String,
        artist: String,
        album: String?,
        duration: Int,
        callback: (String) -> Unit,
    ) {
        getLyrics(id, title, artist, album, duration).onSuccess(callback)
    }
}
