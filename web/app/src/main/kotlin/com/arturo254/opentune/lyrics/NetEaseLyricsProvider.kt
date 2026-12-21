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

object NetEaseLyricsProvider : LyricsProvider {
    override val name = "NetEase"

    override fun isEnabled(context: Context): Boolean = true

    override suspend fun getLyrics(
        id: String,
        title: String,
        artist: String,
        album: String?,
        duration: Int,
    ): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val kw = "$title $artist".trim()
            if (kw.isEmpty()) error("Empty query")
            val searchUrl = "https://music.163.com/api/search/get?type=1&limit=3&s=${URLEncoder.encode(kw, "UTF-8")}"
            val searchJson = JSONObject(fetchText(searchUrl))
            val songs = searchJson.optJSONObject("result")?.optJSONArray("songs")
                ?: error("No NetEase songs found")
            if (songs.length() == 0) error("No NetEase songs found")

            for (i in 0 until songs.length()) {
                val song = songs.optJSONObject(i) ?: continue
                val songId = song.optLong("id", -1L)
                if (songId <= 0) continue
                val lrcUrl = "https://music.163.com/api/song/lyric?os=pc&id=$songId&lv=-1"
                val lrcJson = JSONObject(fetchText(lrcUrl))
                val rawLrc = lrcJson.optJSONObject("lrc")?.optString("lyric").orEmpty().trim()
                if (rawLrc.length >= 20) {
                    return@runCatching rawLrc
                }
            }
            error("No NetEase lyrics found")
        }
    }

    private fun fetchText(urlStr: String): String {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 6000
            readTimeout = 6000
            setRequestProperty("Referer", "https://music.163.com/")
            setRequestProperty("User-Agent", "Mozilla/5.0")
        }
        try {
            if (conn.responseCode !in 200..299) error("HTTP ${conn.responseCode}")
            return BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use(BufferedReader::readText)
        } finally {
            conn.disconnect()
        }
    }
}
