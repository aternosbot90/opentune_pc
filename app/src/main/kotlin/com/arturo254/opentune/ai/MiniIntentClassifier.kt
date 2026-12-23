/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ai

import android.content.Context
import org.json.JSONObject
import java.io.File
import kotlin.math.ln
import kotlin.math.sqrt

data class MiniPrediction(
    val intent: String,
    val score: Double,
    val action: AiAction?,
    val reply: String,
)

object MiniIntentClassifier {
    @Volatile
    private var cachedPack: JSONObject? = null

    private fun loadPack(context: Context): JSONObject? {
        cachedPack?.let { return it }
        synchronized(this) {
            cachedPack?.let { return it }
            val localFile = File(context.filesDir, "opentune-mini-v2.json")
            val raw = runCatching {
                if (localFile.exists() && localFile.length() > 1024) {
                    localFile.readText(Charsets.UTF_8)
                } else {
                    context.assets.open("opentune-mini-v2.json").bufferedReader(Charsets.UTF_8).use { it.readText() }
                }
            }.getOrNull() ?: return null
            val parsed = runCatching { JSONObject(raw) }.getOrNull()
            if (parsed != null && parsed.has("idf") && parsed.has("centroids")) {
                cachedPack = parsed
            }
            return cachedPack
        }
    }

    fun invalidate() {
        cachedPack = null
    }

    private fun tokenize(text: String): List<String> {
        val clean = text.lowercase()
            .replace(Regex("[^a-z0-9\\u0900-\\u097F\\s]"), " ")
            .replace(Regex("\\s+"), " ")
            .trim()
        if (clean.isEmpty()) return emptyList()
        val words = clean.split(' ').filter { it.isNotEmpty() }
        val grams = ArrayList<String>(words.size * 3)
        grams.addAll(words)
        for (i in 0 until words.size - 1) {
            grams.add("${words[i]}_${words[i + 1]}")
        }
        val joined = words.joinToString(" ")
        for (i in 0..(joined.length - 3)) {
            grams.add("c:${joined.substring(i, i + 3)}")
        }
        return grams
    }

    fun predict(context: Context, text: String): MiniPrediction? {
        val pack = loadPack(context) ?: return null
        val idfObj = pack.optJSONObject("idf") ?: return null
        val centroidsObj = pack.optJSONObject("centroids") ?: return null
        val tokens = tokenize(text)
        if (tokens.isEmpty()) return null

        val tf = HashMap<String, Int>()
        for (tok in tokens) tf[tok] = (tf[tok] ?: 0) + 1

        val qVec = HashMap<String, Double>()
        var qSq = 0.0
        for ((tok, cnt) in tf) {
            if (idfObj.has(tok)) {
                val w = (1.0 + ln(cnt.toDouble())) * idfObj.optDouble(tok, 1.0)
                qVec[tok] = w
                qSq += w * w
            }
        }
        val qNorm = sqrt(qSq).let { if (it > 0.0) it else 1.0 }

        var bestIntent: String? = null
        var bestScore = -1.0
        val keys = centroidsObj.keys()
        while (keys.hasNext()) {
            val intent = keys.next()
            val cVec = centroidsObj.optJSONObject(intent) ?: continue
            var dot = 0.0
            for ((k, v) in qVec) {
                if (cVec.has(k)) {
                    dot += v * cVec.optDouble(k, 0.0)
                }
            }
            val score = dot / qNorm
            if (score > bestScore) {
                bestScore = score
                bestIntent = intent
            }
        }

        if (bestIntent == null || bestScore < 0.22) return null
        val meta = pack.optJSONObject("intentMeta")?.optJSONObject(bestIntent)
        val actObj = meta?.optJSONObject("action")
        val action = actObj?.let {
            val type = it.optString("type").trim()
            if (type.isNotEmpty()) {
                AiAction(
                    type = type,
                    query = it.optString("query"),
                    name = it.optString("name"),
                    view = it.optString("view"),
                )
            } else null
        }
        return MiniPrediction(
            intent = bestIntent,
            score = bestScore,
            action = action,
            reply = meta?.optString("reply").orEmpty(),
        )
    }
}
