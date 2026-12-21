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

object LyricsOvhProvider : LyricsProvider {
    override val name = "Lyrics.ovh"

    override fun isEnabled(context: Context): Boolean = true

    override suspend fun getLyrics(
        id: String,
        title: String,
        artist: String,
        album: String?,
        duration: Int,
    ): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            if (title.isBlank() || artist.isBlank()) error("Missing title or artist")
            val primaryArtist = artist.split(Regex("[,&]|feat\\.?", RegexOption.IGNORE_CASE)).first().trim()
            val candidates = listOf(artist.trim(), primaryArtist).distinct().filter { it.isNotBlank() }

            for (a in candidates) {
                val encA = URLEncoder.encode(a, "UTF-8").replace("+", "%20")
                val encT = URLEncoder.encode(title.trim(), "UTF-8").replace("+", "%20")
                val url = "https://api.lyrics.ovh/v1/$encA/$encT"
                val conn = (URL(url).openConnection() as HttpURLConnection).apply {
                    requestMethod = "GET"
                    connectTimeout = 6000
                    readTimeout = 6000
                    setRequestProperty("User-Agent", "OpenTune-Android/3.1.28")
                }
                try {
                    if (conn.responseCode in 200..299) {
                        val body = BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use(BufferedReader::readText)
                        val lyrics = JSONObject(body).optString("lyrics").trim()
                        if (lyrics.isNotEmpty()) return@runCatching lyrics
                    }
                } finally {
                    conn.disconnect()
                }
            }
            error("No Lyrics.ovh lyrics found")
        }
    }
}
