package com.arturo254.opentune.lyrics

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

object LyricsTranslator {
    private val cache = ConcurrentHashMap<String, List<String?>>()

    suspend fun translateLines(
        lines: List<LyricsEntry>,
        targetLang: String = Locale.getDefault().language.ifBlank { "en" },
    ) = withContext(Dispatchers.IO) {
        val nonBlank = lines.withIndex().filter { it.value.text.isNotBlank() }
        if (nonBlank.isEmpty()) return@withContext

        val cacheKey = "$targetLang:${nonBlank.joinToString("\n") { it.value.text }.hashCode()}"
        cache[cacheKey]?.let { cached ->
            nonBlank.forEachIndexed { i, indexed ->
                indexed.value.translatedTextFlow.value = cached.getOrNull(i)
            }
            return@withContext
        }

        val chunkSize = 25
        val translatedResults = MutableList<String?>(nonBlank.size) { null }
        for (start in nonBlank.indices step chunkSize) {
            val end = minOf(start + chunkSize, nonBlank.size)
            val chunk = nonBlank.subList(start, end)
            val joined = chunk.joinToString("\n") { it.value.text.replace("\n", " ") }
            val translatedChunk = fetchBatchTranslation(joined, targetLang) ?: continue
            val split = translatedChunk.split("\n")
            for (i in chunk.indices) {
                val orig = chunk[i].value.text.trim()
                val tr = split.getOrNull(i)?.trim()
                val finalTr = if (!tr.isNullOrBlank() && !tr.equals(orig, ignoreCase = true)) tr else null
                translatedResults[start + i] = finalTr
                chunk[i].value.translatedTextFlow.value = finalTr
            }
        }
        cache[cacheKey] = translatedResults
    }

    fun translateText(text: String, targetLang: String): String? {
        if (text.isBlank()) return text
        val lang = normalizeLangCode(targetLang)
        return fetchBatchTranslation(text, lang)
    }

    private fun normalizeLangCode(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.equals("ENGLISH", ignoreCase = true)) return "en"
        if (trimmed.equals("HINDI", ignoreCase = true)) return "hi"
        if (trimmed.equals("SPANISH", ignoreCase = true)) return "es"
        if (trimmed.equals("PORTUGUESE", ignoreCase = true)) return "pt"
        if (trimmed.length <= 5 && trimmed.all { it.isLetter() || it == '-' || it == '_' }) {
            return trimmed.lowercase()
        }
        return "en"
    }

    private fun fetchBatchTranslation(text: String, targetLang: String): String? {
        return runCatching {
            val encoded = URLEncoder.encode(text, "UTF-8")
            val url = URL("https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=$targetLang&dt=t&q=$encoded")
            val conn = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 6000
                readTimeout = 6000
                setRequestProperty("User-Agent", "Mozilla/5.0")
            }
            try {
                if (conn.responseCode != HttpURLConnection.HTTP_OK) return@runCatching null
                val body = conn.inputStream.bufferedReader().readText()
                val root = JSONArray(body)
                val segments = root.optJSONArray(0) ?: return@runCatching null
                val sb = StringBuilder()
                for (i in 0 until segments.length()) {
                    val seg = segments.optJSONArray(i) ?: continue
                    sb.append(seg.optString(0, ""))
                }
                sb.toString()
            } finally {
                conn.disconnect()
            }
        }.getOrNull()
    }
}
