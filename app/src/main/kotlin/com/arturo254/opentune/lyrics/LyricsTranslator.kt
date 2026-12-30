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

    private val LANGUAGE_TO_ISO: Map<String, String> = mapOf(
        "AFRIKAANS" to "af", "ALBANIAN" to "sq", "AMHARIC" to "am", "ARABIC" to "ar",
        "ARMENIAN" to "hy", "ASSAMESE" to "as", "AZERBAIJANI" to "az", "BASQUE" to "eu",
        "BELARUSIAN" to "be", "BENGALI" to "bn", "BHOJPURI" to "bho", "BOSNIAN" to "bs",
        "BULGARIAN" to "bg", "BURMESE" to "my", "CATALAN" to "ca", "CEBUANO" to "ceb",
        "CHINESE_SIMPLIFIED" to "zh-CN", "CHINESE_TRADITIONAL" to "zh-TW", "CORSICAN" to "co",
        "CROATIAN" to "hr", "CZECH" to "cs", "DANISH" to "da", "DUTCH" to "nl",
        "ENGLISH" to "en", "ESPERANTO" to "eo", "ESTONIAN" to "et", "FILIPINO" to "tl",
        "FINNISH" to "fi", "FRENCH" to "fr", "FRISIAN" to "fy", "GALICIAN" to "gl",
        "GEORGIAN" to "ka", "GERMAN" to "de", "GREEK" to "el", "GUJARATI" to "gu",
        "HAITIAN_CREOLE" to "ht", "HAUSA" to "ha", "HAWAIIAN" to "haw", "HEBREW" to "iw",
        "HINDI" to "hi", "HINGLISH" to "hinglish", "HMONG" to "hmn", "HUNGARIAN" to "hu",
        "ICELANDIC" to "is", "IGBO" to "ig", "INDONESIAN" to "id", "IRISH" to "ga",
        "ITALIAN" to "it", "JAPANESE" to "ja", "JAVANESE" to "jw", "KANNADA" to "kn",
        "KAZAKH" to "kk", "KHMER" to "km", "KINYARWANDA" to "rw", "KOREAN" to "ko",
        "KURDISH_KURMANJI" to "ku", "KYRGYZ" to "ky", "LAO" to "lo", "LATIN" to "la",
        "LATVIAN" to "lv", "LITHUANIAN" to "lt", "LUXEMBOURGISH" to "lb", "MACEDONIAN" to "mk",
        "MALAGASY" to "mg", "MALAY" to "ms", "MALAYALAM" to "ml", "MALTESE" to "mt",
        "MAORI" to "mi", "MARATHI" to "mr", "MONGOLIAN" to "mn", "NEPALI" to "ne",
        "NORWEGIAN" to "no", "NYANJA_CHICHEWA" to "ny", "ODIA_ORIYA" to "or", "PASHTO" to "ps",
        "PERSIAN" to "fa", "POLISH" to "pl", "PORTUGUESE" to "pt", "PUNJABI" to "pa",
        "ROMANIAN" to "ro", "RUSSIAN" to "ru", "SAMOAN" to "sm", "SCOTS_GAELIC" to "gd",
        "SERBIAN" to "sr", "SESOTHO" to "st", "SHONA" to "sn", "SINDHI" to "sd",
        "SINHALA" to "si", "SLOVAK" to "sk", "SLOVENIAN" to "sl", "SOMALI" to "so",
        "SPANISH" to "es", "SUNDANESE" to "su", "SWAHILI" to "sw", "SWEDISH" to "sv",
        "TAJIK" to "tg", "TAMIL" to "ta", "TATAR" to "tt", "TELUGU" to "te",
        "THAI" to "th", "TURKISH" to "tr", "TURKMEN" to "tk", "UKRAINIAN" to "uk",
        "URDU" to "ur", "UIGHUR" to "ug", "UZBEK" to "uz", "VIETNAMESE" to "vi",
        "WELSH" to "cy", "XHOSA" to "xh", "YIDDISH" to "yi", "YORUBA" to "yo", "ZULU" to "zu"
    )

    suspend fun translateLines(
        lines: List<LyricsEntry>,
        targetLang: String = Locale.getDefault().language.ifBlank { "en" },
    ) = withContext(Dispatchers.IO) {
        val nonBlank = lines.withIndex().filter { it.value.text.isNotBlank() }
        if (nonBlank.isEmpty()) return@withContext

        val lang = normalizeLangCode(targetLang)
        val cacheKey = "$lang:${nonBlank.joinToString("\n") { it.value.text }.hashCode()}"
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
            val translatedChunk = translateText(joined, lang) ?: continue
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

    suspend fun translateText(text: String, targetLang: String): String? {
        if (text.isBlank()) return text
        val lang = normalizeLangCode(targetLang)
        if (lang == "hinglish") {
            val hindi = fetchBatchTranslation(text, "hi") ?: return null
            return HinglishTransliterator.transliterate(hindi)
        }
        return fetchBatchTranslation(text, lang)
    }

    private fun normalizeLangCode(raw: String): String {
        val trimmed = raw.trim()
        val upper = trimmed.uppercase(Locale.US).replace(' ', '_')
        LANGUAGE_TO_ISO[upper]?.let { return it }
        if (trimmed.length <= 6 && trimmed.all { it.isLetter() || it == '-' || it == '_' }) {
            return trimmed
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
