/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.lyrics

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.Normalizer

object HinglishTransliterator {
    private val devanagariRegex = Regex("[\u0900-\u097F]")
    private val urduRegex = Regex("[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]")
    private val gurmukhiRegex = Regex("[\u0A00-\u0A7F]")
    private val lrcPrefixRegex = Regex("^((?:\\[\\d{1,2}:\\d{2}(?:[.:]\\d{1,3})?\\]\\s*)+)(.*)$")
    private val metaLineRegex = Regex("^\\[[a-z]{1,4}:.*]$", RegexOption.IGNORE_CASE)
    private val inlineTimestampRegex = Regex("<\\d{1,2}:\\d{2}(?:[.:]\\d{1,3})?>")
    private val combiningMarksRegex = Regex("[\u0300-\u036F]")

    fun hasIndicOrUrduScript(text: String?): Boolean {
        if (text.isNullOrEmpty()) return false
        return devanagariRegex.containsMatchIn(text) ||
            urduRegex.containsMatchIn(text) ||
            gurmukhiRegex.containsMatchIn(text)
    }

    private data class ParsedLine(
        val prefix: String,
        var body: String,
        val isMeta: Boolean
    )

    suspend fun transliterate(rawText: String): String = withContext(Dispatchers.IO) {
        if (rawText.isBlank()) return@withContext rawText

        val parsedLines = rawText.split("\n").map { rawLine ->
            val match = lrcPrefixRegex.matchEntire(rawLine)
            when {
                match != null -> ParsedLine(match.groupValues[1], match.groupValues[2], false)
                metaLineRegex.matches(rawLine.trim()) -> ParsedLine(rawLine, "", true)
                else -> ParsedLine("", rawLine, false)
            }
        }

        val targetIndices = mutableListOf<Int>()
        var hasDevanagari = false
        var hasUrdu = false
        var hasGurmukhi = false

        parsedLines.forEachIndexed { idx, entry ->
            if (!entry.isMeta && entry.body.isNotEmpty() && hasIndicOrUrduScript(entry.body)) {
                if (devanagariRegex.containsMatchIn(entry.body)) hasDevanagari = true
                if (urduRegex.containsMatchIn(entry.body)) hasUrdu = true
                if (gurmukhiRegex.containsMatchIn(entry.body)) hasGurmukhi = true
                targetIndices.add(idx)
            }
        }

        if (targetIndices.isEmpty()) return@withContext rawText

        val sourceLang = when {
            hasGurmukhi -> "pa"
            hasDevanagari -> "hi"
            hasUrdu -> "ur"
            else -> "auto"
        }

        for (start in targetIndices.indices step 25) {
            val batchIndices = targetIndices.subList(start, minOf(start + 25, targetIndices.size))
            val batchBodies = batchIndices.map { idx ->
                parsedLines[idx].body.replace(inlineTimestampRegex, "").trim()
            }
            val remoteRomanized = runCatching {
                fetchGoogleRomanization(batchBodies, sourceLang)
            }.getOrNull()

            batchIndices.forEachIndexed { pos, lineIdx ->
                val origBody = parsedLines[lineIdx].body
                var romLine = remoteRomanized?.getOrNull(pos)
                if (romLine.isNullOrBlank() || hasIndicOrUrduScript(romLine)) {
                    romLine = when {
                        gurmukhiRegex.containsMatchIn(origBody) -> offlineGurmukhiToHinglish(origBody)
                        devanagariRegex.containsMatchIn(origBody) -> offlineDevanagariToHinglish(origBody)
                        else -> offlineUrduToHinglish(origBody)
                    }
                }
                parsedLines[lineIdx].body = cleanLine(romLine)
            }
        }

        parsedLines.joinToString("\n") { p ->
            if (p.isMeta) p.prefix else "${p.prefix}${p.body}"
        }
    }

    private fun fetchGoogleRomanization(lines: List<String>, sourceLang: String): List<String>? {
        if (lines.isEmpty()) return emptyList()
        val joined = lines.joinToString("\n")
        val encoded = URLEncoder.encode(joined, "UTF-8")
        val url = URL("https://translate.googleapis.com/translate_a/single?client=gtx&sl=$sourceLang&tl=en&dt=rm&q=$encoded")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 7000
            readTimeout = 7000
            setRequestProperty("User-Agent", "Mozilla/5.0")
        }
        return try {
            if (conn.responseCode !in 200..299) return null
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            val root = JSONArray(body)
            val segments = root.optJSONArray(0) ?: return null
            val combined = buildString {
                for (i in 0 until segments.length()) {
                    val seg = segments.optJSONArray(i) ?: continue
                    val rom = seg.optString(3).takeIf { it.isNotBlank() }
                        ?: seg.optString(2).takeIf { it.isNotBlank() }
                        ?: seg.optString(0)
                    append(rom)
                }
            }
            val split = combined.split("\n")
            if (split.size == lines.size) split else null
        } finally {
            conn.disconnect()
        }
    }

    private fun normalizeToPlainHinglish(input: String): String {
        val pre = input
            .replace("ḵẖ", "kh")
            .replace("ḴH̱", "Kh")
            .replace('ā', 'a').replace('Ā', 'A')
            .replace('ī', 'i').replace('Ī', 'I')
            .replace('ū', 'u').replace('Ū', 'U')
            .replace('ē', 'e').replace('Ē', 'E')
            .replace('ō', 'o').replace('Ō', 'O')
            .replace("ś", "sh").replace("Ś", "Sh")
            .replace("ṣ", "sh").replace("Ṣ", "Sh")
            .replace('ṛ', 'r').replace('Ṛ', 'R')
            .replace('ṭ', 't').replace('Ṭ', 'T')
            .replace('ḍ', 'd').replace('Ḍ', 'D')
            .replace(Regex("[ṇṅñṁṃ]"), "n")
            .replace(Regex("[ṆṄÑṀṂ]"), "N")
            .replace('ḻ', 'l').replace('Ḷ', 'L')
            .replace('ḥ', 'h').replace('Ḥ', 'H')
            .replace("ġ", "gh").replace("Ġ", "Gh")
            .replace('ẓ', 'z').replace('Ẓ', 'Z')
        return Normalizer.normalize(pre, Normalizer.Form.NFKD)
            .replace(combiningMarksRegex, "")
    }

    private fun cleanLine(input: String): String {
        val t = normalizeToPlainHinglish(input).replace(Regex("\\s+"), " ").trim()
        return if (t.isNotEmpty()) t.replaceFirstChar { it.uppercaseChar() } else ""
    }

    private val devaConsonants = mapOf(
        'क' to "k", 'ख' to "kh", 'ग' to "g", 'घ' to "gh", 'ङ' to "ng",
        'च' to "ch", 'छ' to "chh", 'ज' to "j", 'झ' to "jh", 'ञ' to "ny",
        'ट' to "t", 'ठ' to "th", 'ड' to "d", 'ढ' to "dh", 'ण' to "n",
        'त' to "t", 'थ' to "th", 'द' to "d", 'ध' to "dh", 'न' to "n",
        'प' to "p", 'फ' to "ph", 'ब' to "b", 'भ' to "bh", 'म' to "m",
        'य' to "y", 'र' to "r", 'ल' to "l", 'व' to "v", 'श' to "sh",
        'ष' to "sh", 'स' to "s", 'ह' to "h", 'ळ' to "l",
        'क़' to "q", 'ख़' to "kh", 'ग़' to "gh", 'ज़' to "z", 'ड़' to "r", 'ढ़' to "rh", 'फ़' to "f"
    )

    private val devaVowels = mapOf(
        'अ' to "a", 'आ' to "aa", 'इ' to "i", 'ई' to "ee", 'उ' to "u", 'ऊ' to "oo",
        'ऋ' to "ri", 'ए' to "e", 'ऐ' to "ai", 'ओ' to "o", 'औ' to "au", 'ऑ' to "o", 'ऍ' to "e"
    )

    private val devaMatras = mapOf(
        'ा' to "aa", 'ि' to "i", 'ी' to "ee", 'ु' to "u", 'ू' to "oo",
        'ृ' to "ri", 'े' to "e", 'ै' to "ai", 'ो' to "o", 'ौ' to "au", 'ॉ' to "o", 'ॅ' to "e"
    )

    private fun offlineDevanagariToHinglish(text: String): String {
        val out = StringBuilder()
        var i = 0
        while (i < text.length) {
            val ch = text[i]
            val next = text.getOrNull(i + 1)
            when {
                devaVowels.containsKey(ch) -> {
                    out.append(devaVowels[ch])
                    i++
                }
                devaConsonants.containsKey(ch) -> {
                    out.append(devaConsonants[ch])
                    when {
                        next == '्' -> i += 2
                        next != null && devaMatras.containsKey(next) -> {
                            out.append(devaMatras[next])
                            i += 2
                        }
                        else -> {
                            if (next != null && (devaConsonants.containsKey(next) || devaVowels.containsKey(next))) {
                                out.append('a')
                            }
                            i++
                        }
                    }
                }
                ch == 'ं' || ch == 'ँ' -> {
                    out.append('n')
                    i++
                }
                ch == 'ः' -> {
                    out.append('h')
                    i++
                }
                ch == '।' || ch == '॥' -> {
                    out.append('.')
                    i++
                }
                else -> {
                    out.append(ch)
                    i++
                }
            }
        }
        return out.toString()
    }

    private val gurmukhiConsonants = mapOf(
        'ਕ' to "k", 'ਖ' to "kh", 'ਗ' to "g", 'ਘ' to "gh", 'ਙ' to "ng",
        'ਚ' to "ch", 'ਛ' to "chh", 'ਜ' to "j", 'ਝ' to "jh", 'ਞ' to "ny",
        'ਟ' to "t", 'ਠ' to "th", 'ਡ' to "d", 'ਢ' to "dh", 'ਣ' to "n",
        'ਤ' to "t", 'ਥ' to "th", 'ਦ' to "d", 'ਧ' to "dh", 'ਨ' to "n",
        'ਪ' to "p", 'ਫ' to "ph", 'ਬ' to "b", 'ਭ' to "bh", 'ਮ' to "m",
        'ਯ' to "y", 'ਰ' to "r", 'ਲ' to "l", 'ਵ' to "v", 'ੜ' to "r",
        'ਸ਼' to "sh", 'ਖ਼' to "kh", 'ਗ਼' to "gh", 'ਜ਼' to "z", 'ਫ਼' to "f", 'ਲ਼' to "l", 'ਸ' to "s", 'ਹ' to "h"
    )

    private val gurmukhiVowels = mapOf(
        'ਅ' to "a", 'ਆ' to "aa", 'ਇ' to "i", 'ਈ' to "ee", 'ਉ' to "u", 'ਊ' to "oo",
        'ਏ' to "e", 'ਐ' to "ai", 'ਓ' to "o", 'ਔ' to "au"
    )

    private val gurmukhiMatras = mapOf(
        'ਾ' to "aa", 'ਿ' to "i", 'ੀ' to "ee", 'ੁ' to "u", 'ੂ' to "oo",
        'ੇ' to "e", 'ੈ' to "ai", 'ੋ' to "o", 'ੌ' to "au"
    )

    private fun offlineGurmukhiToHinglish(text: String): String {
        val out = StringBuilder()
        var i = 0
        while (i < text.length) {
            val ch = text[i]
            val next = text.getOrNull(i + 1)
            when {
                gurmukhiVowels.containsKey(ch) -> {
                    out.append(gurmukhiVowels[ch])
                    i++
                }
                gurmukhiConsonants.containsKey(ch) -> {
                    out.append(gurmukhiConsonants[ch])
                    when {
                        next == '੍' -> i += 2
                        next != null && gurmukhiMatras.containsKey(next) -> {
                            out.append(gurmukhiMatras[next])
                            i += 2
                        }
                        else -> {
                            if (next != null && (gurmukhiConsonants.containsKey(next) || gurmukhiVowels.containsKey(next))) {
                                out.append('a')
                            }
                            i++
                        }
                    }
                }
                ch == 'ਂ' || ch == 'ੰ' -> {
                    out.append('n')
                    i++
                }
                ch == 'ੱ' -> {
                    i++
                }
                else -> {
                    out.append(ch)
                    i++
                }
            }
        }
        return out.toString()
    }

    private val urduMap = mapOf(
        'ا' to "a", 'آ' to "aa", 'ب' to "b", 'پ' to "p", 'ت' to "t", 'ٹ' to "t",
        'ث' to "s", 'ج' to "j", 'چ' to "ch", 'ح' to "h", 'خ' to "kh", 'د' to "d",
        'ڈ' to "d", 'ذ' to "z", 'ر' to "r", 'ڑ' to "r", 'ز' to "z", 'ژ' to "zh",
        'س' to "s", 'ش' to "sh", 'ص' to "s", 'ض' to "z", 'ط' to "t", 'ظ' to "z",
        'ع' to "a", 'غ' to "gh", 'ف' to "f", 'ق' to "q", 'ک' to "k", 'گ' to "g",
        'ل' to "l", 'م' to "m", 'ن' to "n", 'ں' to "n", 'و' to "o", 'ہ' to "h",
        'ھ' to "h", 'ء' to "", 'ی' to "y", 'ے' to "e", 'ئ' to "i", 'ؤ' to "o", 'ۃ' to "t"
    )

    private fun offlineUrduToHinglish(text: String): String {
        val out = StringBuilder()
        for (ch in text) {
            out.append(urduMap[ch] ?: ch)
        }
        return out.toString()
    }
}
