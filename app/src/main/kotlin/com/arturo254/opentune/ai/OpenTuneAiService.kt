/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ai

import android.content.Context
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.PlaylistItem
import com.arturo254.opentune.innertube.models.SongItem
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

data class AiProviderMeta(
    val id: String,
    val label: String,
    val endpoint: String,
    val defaultModel: String,
    val requiresKey: Boolean,
    val models: List<String>,
)

data class AiModelOption(
    val id: String,
    val label: String,
)

data class AiConfig(
    val provider: String = "opentune_mini",
    val model: String = "opentune-mini-v1",
    val apiKey: String = "",
    val customEndpoint: String = "",
    val translateLanguage: String = "English",
    val voiceReplies: Boolean = true,
    val wakePhrase: String = "hey opentune",
    val wakeWordEnabled: Boolean = true,
    val speechLanguage: String = "auto", // "auto" | "en-in" | "en" | "hi"
    val preferredMicId: Int = -1, // -1 = Auto / System Default
    val wakeAliases: Set<String> = emptySet(),
)

data class AiTrackSuggestion(
    val title: String,
    val artist: String,
    val reason: String = "",
)

data class AiAction(
    val type: String,
    val query: String = "",
    val name: String = "",
    val view: String = "",
)

data class AiChatMessage(
    val role: String,
    val content: String,
    val playlistTitle: String = "",
    val tracks: List<AiTrackSuggestion> = emptyList(),
    val action: AiAction? = null,
    val provider: String = "",
    val model: String = "",
)

data class AiPlaylistResult(
    val title: String,
    val description: String,
    val tracks: List<AiTrackSuggestion>,
    val provider: String,
    val model: String,
)

data class AiLyricsResult(
    val mood: String,
    val meaning: String,
    val translation: String,
    val provider: String,
    val model: String,
)

data class AiDjResult(
    val djIntro: String,
    val tracks: List<AiTrackSuggestion>,
    val provider: String,
    val model: String,
)

object OpenTuneAiService {
    private const val PREFS_NAME = "opentune_ai_prefs"
    private const val KEY_PROVIDER = "provider"
    private const val KEY_MODEL = "model"
    private const val KEY_API_KEY = "api_key"
    private const val KEY_CUSTOM_ENDPOINT = "custom_endpoint"
    private const val KEY_TRANSLATE_LANG = "translate_language"
    private const val KEY_VOICE_REPLIES = "voice_replies"
    private const val KEY_WAKE_PHRASE = "wake_phrase"
    private const val KEY_WAKE_ENABLED = "wake_word_enabled"
    private const val KEY_SPEECH_LANG = "speech_language"
    private const val KEY_PREFERRED_MIC_ID = "preferred_mic_id"
    private const val KEY_WAKE_ALIASES = "wake_aliases"

    val PROVIDERS: List<AiProviderMeta> = listOf(
        AiProviderMeta(
            id = "opentune_mini",
            label = "OpenTune Mini (Inbuilt Offline • Zero Key)",
            endpoint = "local://opentune-mini",
            defaultModel = "opentune-mini-v1",
            requiresKey = false,
            models = listOf("opentune-mini-v1"),
        ),
        AiProviderMeta(
            id = "pollinations",
            label = "Pollinations AI (Free • No Key)",
            endpoint = "https://text.pollinations.ai/openai",
            defaultModel = "openai-fast",
            requiresKey = false,
            models = listOf("openai-fast"),
        ),
        AiProviderMeta(
            id = "groq",
            label = "Groq (Free Tier • Fast)",
            endpoint = "https://api.groq.com/openai/v1/chat/completions",
            defaultModel = "llama-3.3-70b-versatile",
            requiresKey = true,
            models = listOf("llama-3.3-70b-versatile", "llama-3.1-8b-instant", "gemma2-9b-it"),
        ),
        AiProviderMeta(
            id = "gemini",
            label = "Google Gemini (Free Tier)",
            endpoint = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions",
            defaultModel = "gemini-3.1-flash-lite-preview",
            requiresKey = true,
            models = listOf("gemini-3.1-flash-lite-preview", "gemini-3.5-flash-lite", "gemini-4-hydrogen"),
        ),
        AiProviderMeta(
            id = "openrouter",
            label = "OpenRouter (Free Models)",
            endpoint = "https://openrouter.ai/api/v1/chat/completions",
            defaultModel = "meta-llama/llama-3.3-70b-instruct:free",
            requiresKey = true,
            models = listOf(
                "meta-llama/llama-3.3-70b-instruct:free",
                "google/gemini-2.0-flash-exp:free",
                "mistralai/mistral-7b-instruct:free",
            ),
        ),
        AiProviderMeta(
            id = "custom",
            label = "Custom OpenAI Endpoint",
            endpoint = "",
            defaultModel = "",
            requiresKey = false,
            models = emptyList(),
        ),
    )

    @Volatile
    private var appContext: Context? = null

    fun loadConfig(context: Context): AiConfig {
        appContext = context.applicationContext
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val provider = prefs.getString(KEY_PROVIDER, "opentune_mini") ?: "opentune_mini"
        var model = prefs.getString(KEY_MODEL, "opentune-mini-v1") ?: "opentune-mini-v1"
        if (provider == "pollinations" && (model.isBlank() || model == "openai" || model == "mistral")) {
            model = "openai-fast"
        }
        if (provider == "gemini" && (model.isBlank() || model == "gemini-1.5-flash" || model == "gemini-2.0-flash" || model == "gemini-2.5-flash" || model == "gemini-2.5-flash-lite")) {
            model = "gemini-3.1-flash-lite-preview"
        }
        val aliasesRaw = prefs.getString(KEY_WAKE_ALIASES, "") ?: ""
        val aliases = aliasesRaw.split('\n').map { it.trim().lowercase() }.filter { it.length >= 3 }.toSet()
        return AiConfig(
            provider = provider,
            model = model,
            apiKey = prefs.getString(KEY_API_KEY, "") ?: "",
            customEndpoint = prefs.getString(KEY_CUSTOM_ENDPOINT, "") ?: "",
            translateLanguage = prefs.getString(KEY_TRANSLATE_LANG, "English") ?: "English",
            voiceReplies = prefs.getBoolean(KEY_VOICE_REPLIES, true),
            wakePhrase = (prefs.getString(KEY_WAKE_PHRASE, "hey opentune") ?: "hey opentune").ifBlank { "hey opentune" }.lowercase(),
            wakeWordEnabled = prefs.getBoolean(KEY_WAKE_ENABLED, true),
            speechLanguage = prefs.getString(KEY_SPEECH_LANG, "auto") ?: "auto",
            preferredMicId = prefs.getInt(KEY_PREFERRED_MIC_ID, -1),
            wakeAliases = aliases,
        )
    }

    fun saveConfig(context: Context, config: AiConfig) {
        appContext = context.applicationContext
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_PROVIDER, config.provider)
            .putString(KEY_MODEL, config.model.trim())
            .putString(KEY_API_KEY, config.apiKey.trim())
            .putString(KEY_CUSTOM_ENDPOINT, config.customEndpoint.trim())
            .putString(KEY_TRANSLATE_LANG, config.translateLanguage.ifBlank { "English" })
            .putBoolean(KEY_VOICE_REPLIES, config.voiceReplies)
            .putString(KEY_WAKE_PHRASE, config.wakePhrase.trim().lowercase().ifBlank { "hey opentune" })
            .putBoolean(KEY_WAKE_ENABLED, config.wakeWordEnabled)
            .putString(KEY_SPEECH_LANG, config.speechLanguage.ifBlank { "auto" })
            .putInt(KEY_PREFERRED_MIC_ID, config.preferredMicId)
            .putString(KEY_WAKE_ALIASES, config.wakeAliases.map { it.trim().lowercase() }.filter { it.length >= 3 }.distinct().joinToString("\n"))
            .apply()
    }

    private data class Attempt(
        val provider: String,
        val endpoint: String,
        val apiKey: String,
        val model: String,
    )

    private data class RawAiResult(
        val text: String,
        val provider: String,
        val model: String,
    )

    private fun extractJsonObject(rawText: String): JSONObject? {
        var cleaned = rawText.trim()
        if (cleaned.startsWith("```")) {
            cleaned = cleaned
                .removePrefix("```json")
                .removePrefix("```")
                .removeSuffix("```")
                .trim()
        }
        return try {
            JSONObject(cleaned)
        } catch (_: Exception) {
            val first = cleaned.indexOf('{')
            val last = cleaned.lastIndexOf('}')
            if (first != -1 && last > first) {
                try {
                    JSONObject(cleaned.substring(first, last + 1))
                } catch (_: Exception) {
                    null
                }
            } else {
                null
            }
        }
    }

    private fun parseTracks(arr: JSONArray?): List<AiTrackSuggestion> {
        if (arr == null) return emptyList()
        val list = mutableListOf<AiTrackSuggestion>()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            val title = obj.optString("title").trim()
            if (title.isEmpty()) continue
            list.add(
                AiTrackSuggestion(
                    title = title,
                    artist = obj.optString("artist").trim(),
                    reason = obj.optString("reason").trim(),
                ),
            )
        }
        return list
    }

    private fun httpGet(urlStr: String, bearerKey: String = "", timeoutMs: Int = 15000): String {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = timeoutMs
            readTimeout = timeoutMs
            if (bearerKey.isNotBlank()) setRequestProperty("Authorization", "Bearer $bearerKey")
        }
        try {
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.let { BufferedReader(InputStreamReader(it, Charsets.UTF_8)).use(BufferedReader::readText) }.orEmpty()
            if (code !in 200..299) throw IllegalStateException("HTTP $code: ${text.take(160)}")
            return text
        } finally {
            conn.disconnect()
        }
    }

    private fun postOpenAiCompatible(
        endpoint: String,
        apiKey: String,
        model: String,
        messages: JSONArray,
        temperature: Double = 0.7,
        timeoutMs: Int = 25000,
    ): String {
        val conn = (URL(endpoint).openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            connectTimeout = timeoutMs
            readTimeout = timeoutMs
            doOutput = true
            setRequestProperty("Content-Type", "application/json")
            if (apiKey.isNotBlank()) setRequestProperty("Authorization", "Bearer $apiKey")
            if (endpoint.contains("openrouter.ai")) {
                setRequestProperty("HTTP-Referer", "https://github.com/aternosbot90/opentune_pc")
                setRequestProperty("X-Title", "OpenTune Android")
            }
        }
        try {
            val body = JSONObject().apply {
                put("model", model)
                put("messages", messages)
                put("temperature", temperature)
            }
            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { it.write(body.toString()) }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.let { BufferedReader(InputStreamReader(it, Charsets.UTF_8)).use(BufferedReader::readText) }.orEmpty()
            if (code !in 200..299) throw IllegalStateException("HTTP $code: ${text.take(220)}")
            val json = JSONObject(text)
            val content = json.optJSONArray("choices")
                ?.optJSONObject(0)
                ?.optJSONObject("message")
                ?.optString("content")
                ?.trim()
                .orEmpty()
            if (content.isBlank()) throw IllegalStateException("Empty AI response")
            return content
        } finally {
            conn.disconnect()
        }
    }

    suspend fun listModels(config: AiConfig): Result<List<AiModelOption>> = withContext(Dispatchers.IO) {
        runCatching {
            when (config.provider) {
                "opentune_mini" -> listOf(
                    AiModelOption("opentune-mini-v1", "OpenTune Mini v1 (Inbuilt Offline)"),
                )
                "pollinations" -> {
                    val raw = httpGet("https://text.pollinations.ai/models")
                    val arr = if (raw.trim().startsWith("[")) JSONArray(raw) else JSONArray().put(JSONObject(raw))
                    (0 until arr.length()).mapNotNull { i ->
                        val o = arr.optJSONObject(i) ?: return@mapNotNull null
                        val id = o.optString("name").trim()
                        if (id.isEmpty()) null else AiModelOption(id, "$id — ${o.optString("description").take(36)}")
                    }
                }
                "gemini" -> {
                    if (config.apiKey.isBlank()) error("Enter your Google AI Studio API key first.")
                    val encodedKey = URLEncoder.encode(config.apiKey.trim(), "UTF-8")
                    val raw = httpGet("https://generativelanguage.googleapis.com/v1beta/models?key=$encodedKey")
                    val list = JSONObject(raw).optJSONArray("models") ?: JSONArray()
                    val out = mutableListOf<AiModelOption>()
                    for (i in 0 until list.length()) {
                        val m = list.optJSONObject(i) ?: continue
                        val methods = m.optJSONArray("supportedGenerationMethods") ?: continue
                        var supportsGen = false
                        for (j in 0 until methods.length()) {
                            if (methods.optString(j) == "generateContent") supportsGen = true
                        }
                        if (!supportsGen) continue
                        val id = m.optString("name").removePrefix("models/").trim()
                        if (id.isEmpty() || Regex("embedding|imagen|veo|tts|aqa", RegexOption.IGNORE_CASE).containsMatchIn(id)) continue
                        val label = m.optString("displayName").ifBlank { id }
                        out.add(AiModelOption(id, "$label ($id)"))
                    }
                    out
                }
                "groq" -> {
                    if (config.apiKey.isBlank()) error("Enter your Groq API key first.")
                    val raw = httpGet("https://api.groq.com/openai/v1/models", config.apiKey.trim())
                    val data = JSONObject(raw).optJSONArray("data") ?: JSONArray()
                    (0 until data.length()).mapNotNull { i ->
                        val id = data.optJSONObject(i)?.optString("id")?.trim().orEmpty()
                        if (id.isEmpty()) null else AiModelOption(id, id)
                    }
                }
                "openrouter" -> {
                    val raw = httpGet("https://openrouter.ai/api/v1/models", config.apiKey.trim())
                    val data = JSONObject(raw).optJSONArray("data") ?: JSONArray()
                    val all = (0 until data.length()).mapNotNull { i ->
                        val o = data.optJSONObject(i) ?: return@mapNotNull null
                        val id = o.optString("id").trim()
                        if (id.isEmpty()) null else AiModelOption(id, o.optString("name").ifBlank { id })
                    }
                    val free = all.filter { it.id.endsWith(":free") }
                    if (free.isNotEmpty()) free else all.take(50)
                }
                "custom" -> {
                    if (config.customEndpoint.isBlank()) error("Enter a custom endpoint URL first.")
                    val modelsUrl = config.customEndpoint.replace(Regex("/chat/completions/?$", RegexOption.IGNORE_CASE), "/models")
                    val raw = httpGet(modelsUrl, config.apiKey.trim())
                    val data = JSONObject(raw).optJSONArray("data") ?: JSONArray()
                    (0 until data.length()).mapNotNull { i ->
                        val id = data.optJSONObject(i)?.optString("id")?.trim().orEmpty()
                        if (id.isEmpty()) null else AiModelOption(id, id)
                    }
                }
                else -> emptyList()
            }
        }
    }

    private suspend fun callAi(
        config: AiConfig,
        messages: JSONArray,
        temperature: Double = 0.7,
        isTest: Boolean = false,
    ): RawAiResult = withContext(Dispatchers.IO) {
        val meta = PROVIDERS.find { it.id == config.provider } ?: PROVIDERS.first()
        val poll = PROVIDERS.first()
        val attempts = mutableListOf<Attempt>()

        if (config.provider == "custom" && config.customEndpoint.isNotBlank()) {
            attempts.add(Attempt("custom", config.customEndpoint, config.apiKey, config.model.ifBlank { "gpt-4o-mini" }))
        } else if (config.provider != "pollinations") {
            if (config.apiKey.isBlank() && isTest) {
                throw IllegalStateException("Please paste your ${meta.label} API key first.")
            }
            if (config.apiKey.isNotBlank()) {
                val primary = config.model.ifBlank { meta.defaultModel }
                attempts.add(Attempt(config.provider, meta.endpoint, config.apiKey, primary))
                if (config.provider == "gemini") {
                    meta.models.filter { it != primary }.forEach { alt ->
                        attempts.add(Attempt("gemini", meta.endpoint, config.apiKey, alt))
                    }
                }
            }
        }

        if (config.provider == "opentune_mini") {
            if (isTest) {
                return@withContext RawAiResult("""{"reply":"OK (OpenTune Mini ready)","action":null}""", "opentune_mini", "opentune-mini-v1")
            }
            val lastUser = (messages.length() - 1 downTo 0)
                .mapNotNull { messages.optJSONObject(it) }
                .firstOrNull { it.optString("role") == "user" }
                ?.optString("content")
                .orEmpty()
            val sysText = (0 until messages.length())
                .mapNotNull { messages.optJSONObject(it) }
                .firstOrNull { it.optString("role") == "system" }
                ?.optString("content")
                .orEmpty()
            if ((sysText.contains("Playlist Curator") || sysText.contains("AI DJ")) && sysText.contains("\"tracks\"")) {
                val rawTopic = lastUser
                    .replace(Regex("Now playing:.*?\\.", RegexOption.IGNORE_CASE), "")
                    .replace(Regex("(?:Vibe|Prompt|Mood):\\s*", RegexOption.IGNORE_CASE), "")
                    .trim()
                    .ifBlank { lastUser.trim() }
                val sug = runCatching { YouTube.searchSuggestions(rawTopic).getOrNull() }.getOrNull()
                val correctedTopic = resolveCorrectedQuery(rawTopic, sug?.queries.orEmpty())
                val liveSongs = runCatching {
                    val res = YouTube.search(correctedTopic, YouTube.SearchFilter.FILTER_SONG).getOrNull()
                    val sugSongs = sug?.recommendedItems.orEmpty().filterIsInstance<SongItem>()
                    (sugSongs + res?.items.orEmpty().filterIsInstance<SongItem>()).distinctBy { it.id }.take(10)
                }.getOrDefault(emptyList())

                val tracksArr = JSONArray()
                if (liveSongs.isNotEmpty()) {
                    for (s in liveSongs) {
                        val artistName = s.artists.joinToString(", ") { it.name }.ifBlank { "Various Artists" }
                        tracksArr.put(
                            JSONObject()
                                .put("title", s.title)
                                .put("artist", artistName)
                                .put("reason", "Live match for \"$correctedTopic\""),
                        )
                    }
                } else {
                    tracksArr.put(JSONObject().put("title", "Chaleya").put("artist", "Arijit Singh").put("reason", "Smooth upbeat vibe"))
                    tracksArr.put(JSONObject().put("title", "295").put("artist", "Sidhu Moose Wala").put("reason", "High-energy anthem"))
                    tracksArr.put(JSONObject().put("title", "Blinding Lights").put("artist", "The Weeknd").put("reason", "Synth drive hit"))
                    tracksArr.put(JSONObject().put("title", "Brown Rang").put("artist", "Yo Yo Honey Singh").put("reason", "Classic party track"))
                }
                val jsonReply = JSONObject().apply {
                    put("reply", if (liveSongs.isNotEmpty()) "OpenTune Mini curated ${liveSongs.size} tracks for \"$correctedTopic\"." else "OpenTune Mini built a local mix for you.")
                    put("djIntro", "OpenTune Mini curated a mix for \"${correctedTopic.take(36)}\".")
                    put("playlistTitle", "${correctedTopic.take(26).ifBlank { "OpenTune" }} Mix")
                    put("tracks", tracksArr)
                }.toString()
                return@withContext RawAiResult(jsonReply, "opentune_mini", if (liveSongs.isNotEmpty()) "opentune-mini-live" else "opentune-mini-v1")
            }

            val ctx = appContext
            val pred = if (ctx != null) MiniIntentClassifier.predict(ctx, lastUser) else null
            if (pred != null && pred.intent !in setOf("play_song", "song_search", "web_search")) {
                val jsonReply = JSONObject().apply {
                    put("reply", pred.reply.ifBlank { "Done!" })
                    pred.action?.let { a ->
                        put("action", JSONObject().apply {
                            put("type", a.type)
                            if (a.query.isNotBlank()) put("query", a.query)
                            if (a.name.isNotBlank()) put("name", a.name)
                            if (a.view.isNotBlank()) put("view", a.view)
                        })
                    }
                }.toString()
                return@withContext RawAiResult(jsonReply, "opentune_mini", "opentune-mini-v2")
            }

            // Background music/movie/playlist resolution when user asks conversationally to play or find music
            val musicQuery = extractMusicIntentQuery(lastUser, pred?.intent)
            if (!musicQuery.isNullOrBlank()) {
                val wantsPlaylist = Regex("\\b(?:playlist|mix|album|jukebox|songs|gaane)\\b", RegexOption.IGNORE_CASE).containsMatchIn(lastUser)
                val sug = runCatching { YouTube.searchSuggestions(musicQuery).getOrNull() }.getOrNull()
                val corrected = resolveCorrectedQuery(musicQuery, sug?.queries.orEmpty())
                val summary = runCatching { YouTube.searchSummary(corrected).getOrNull() }.getOrNull()
                val summaryItems = summary?.summaries.orEmpty().flatMap { it.items }
                if (wantsPlaylist) {
                    val pl = summaryItems.filterIsInstance<PlaylistItem>().firstOrNull()
                        ?: runCatching {
                            YouTube.search(corrected, YouTube.SearchFilter.FILTER_COMMUNITY_PLAYLIST).getOrNull()
                                ?.items?.filterIsInstance<PlaylistItem>()?.firstOrNull()
                        }.getOrNull()
                    if (pl != null) {
                        val jsonReply = JSONObject().apply {
                            put("reply", "Playing playlist \"${pl.title}\".")
                            put("action", JSONObject().put("type", "play_playlist").put("name", corrected))
                        }.toString()
                        return@withContext RawAiResult(jsonReply, "opentune_mini", "opentune-mini-live")
                    }
                }
                val topSong = summaryItems.filterIsInstance<SongItem>().firstOrNull()
                    ?: sug?.recommendedItems.orEmpty().filterIsInstance<SongItem>().firstOrNull()
                    ?: runCatching {
                        YouTube.search(corrected, YouTube.SearchFilter.FILTER_SONG).getOrNull()
                            ?.items?.filterIsInstance<SongItem>()?.firstOrNull()
                    }.getOrNull()
                if (topSong != null) {
                    val artistName = topSong.artists.firstOrNull()?.name.orEmpty()
                    val fullQ = if (artistName.isNotBlank()) "${topSong.title} $artistName" else topSong.title
                    val replyText = if (artistName.isNotBlank()) "Playing \"${topSong.title}\" by $artistName." else "Playing \"${topSong.title}\"."
                    val jsonReply = JSONObject().apply {
                        put("reply", replyText)
                        put("action", JSONObject().put("type", "play_song").put("query", fullQ))
                    }.toString()
                    return@withContext RawAiResult(jsonReply, "opentune_mini", "opentune-mini-live")
                }
                val jsonReply = JSONObject().apply {
                    put("reply", "Searching and playing \"$corrected\".")
                    put("action", JSONObject().put("type", if (wantsPlaylist) "play_playlist" else "play_song").put(if (wantsPlaylist) "name" else "query", corrected))
                }.toString()
                return@withContext RawAiResult(jsonReply, "opentune_mini", "opentune-mini-live")
            }

            val webCtx = runCatching { webSearch(lastUser) }.getOrDefault("")
            if (webCtx.isNotBlank()) {
                val jsonReply = JSONObject().put("reply", webCtx).toString()
                return@withContext RawAiResult(jsonReply, "opentune_mini", "opentune-mini-web")
            }

            if (pred != null && pred.reply.isNotBlank()) {
                val jsonReply = JSONObject().put("reply", pred.reply).toString()
                return@withContext RawAiResult(jsonReply, "opentune_mini", "opentune-mini-v2")
            }

            val fallbackReply = JSONObject().apply {
                put("reply", "I'm OpenTune Mini (Instant Engine). Say or type any command like pause, resume, next, volume 60, or ask any question!")
            }.toString()
            return@withContext RawAiResult(fallbackReply, "opentune_mini", "opentune-mini-v1")
        }

        if (config.provider == "pollinations" || (!isTest && config.apiKey.isBlank())) {
            attempts.add(Attempt("pollinations", poll.endpoint, "", "openai-fast"))
        }

        var firstError: Exception? = null
        var lastError: Exception? = null
        var retried503 = false
        var didGeminiDiscovery = false
        var idx = 0
        while (idx < attempts.size) {
            val attempt = attempts[idx]
            try {
                val reply = postOpenAiCompatible(
                    endpoint = attempt.endpoint,
                    apiKey = attempt.apiKey,
                    model = attempt.model,
                    messages = messages,
                    temperature = temperature,
                )
                return@withContext RawAiResult(reply, attempt.provider, attempt.model)
            } catch (e: Exception) {
                if (firstError == null) firstError = e
                lastError = e
                val msg = e.message.orEmpty()
                if (attempt.provider == "gemini" && !didGeminiDiscovery && attempt.apiKey.isNotBlank() &&
                    (msg.contains("HTTP 404") || msg.contains("no longer available", ignoreCase = true))
                ) {
                    didGeminiDiscovery = true
                    listModels(config).getOrNull()?.take(4)?.forEach { opt ->
                        if (attempts.none { it.model == opt.id }) {
                            attempts.add(Attempt("gemini", attempt.endpoint, attempt.apiKey, opt.id))
                        }
                    }
                }
                if (attempt.provider == "pollinations") {
                    if ((msg.contains("HTTP 503") || msg.contains("SERVICE_UNAVAILABLE")) && !retried503) {
                        retried503 = true
                        val waitSec = Regex("Retry after\\s*(\\d+)s", RegexOption.IGNORE_CASE)
                            .find(msg)?.groupValues?.getOrNull(1)?.toLongOrNull()?.coerceIn(2L, 12L) ?: 5L
                        delay(waitSec * 1000L)
                        continue
                    }
                    if (msg.contains("FREE_LIMIT") || msg.contains("HTTP 402") || msg.contains("HTTP 429")) {
                        throw IllegalStateException("Free cloud AI is cooling down. Wait ~45s or add a free Groq / Gemini / OpenRouter key in AI Settings.")
                    }
                }
            }
            idx++
        }
        val reported = if (isTest && firstError != null) firstError else lastError
        throw IllegalStateException("AI unavailable: ${reported?.message ?: "unknown error"}")
    }

    suspend fun testConnection(config: AiConfig): Result<String> = runCatching {
        val start = System.currentTimeMillis()
        val msgs = JSONArray().put(JSONObject().put("role", "user").put("content", "Reply with just: OK"))
        val res = callAi(config, msgs, temperature = 0.0, isTest = true)
        val ms = System.currentTimeMillis() - start
        "Connected: ${res.provider}/${res.model} (${ms}ms)"
    }

    suspend fun chat(
        config: AiConfig,
        history: List<AiChatMessage>,
        currentSongTitle: String? = null,
        currentSongArtist: String? = null,
    ): Result<AiChatMessage> = runCatching {
        val ctxLine = if (!currentSongTitle.isNullOrBlank()) {
            "\nNow Playing: \"$currentSongTitle\" by ${currentSongArtist.orEmpty()}"
        } else ""
        val systemPrompt = """
            You are OpenTune AI, a friendly, sharp voice & chat music assistant built inside OpenTune.
            $ctxLine
            Respond with valid JSON ONLY (no markdown fences):
            {"reply":"short natural answer (1-2 sentences)","action":null,"playlistTitle":"optional title","tracks":[{"title":"Exact Song Name","artist":"Artist Name","reason":"3-7 word vibe note"}]}
            Optional "action": {"type":"play_song","query":"song name"} or {"type":"navigate","view":"home|search|playlists|liked|history|stats|settings"}
            Include 3 to 8 real songs in "tracks" when recommending music or vibes; otherwise set "tracks": [].
        """.trimIndent()

        val msgs = JSONArray().put(JSONObject().put("role", "system").put("content", systemPrompt))
        history.takeLast(10).forEach { m ->
            msgs.put(JSONObject().put("role", if (m.role == "assistant") "assistant" else "user").put("content", m.content.take(1500)))
        }
        val res = callAi(config, msgs)
        val parsed = extractJsonObject(res.text)
        if (parsed != null && parsed.has("reply")) {
            val actionObj = parsed.optJSONObject("action")
            val action = actionObj?.let {
                val type = it.optString("type").trim()
                if (type.isNotEmpty()) AiAction(type, it.optString("query"), it.optString("name"), it.optString("view")) else null
            }
            AiChatMessage(
                role = "assistant",
                content = parsed.optString("reply"),
                playlistTitle = parsed.optString("playlistTitle"),
                tracks = parseTracks(parsed.optJSONArray("tracks")).take(12),
                action = action,
                provider = res.provider,
                model = res.model,
            )
        } else {
            AiChatMessage(role = "assistant", content = res.text, provider = res.provider, model = res.model)
        }
    }

    suspend fun generatePlaylist(
        config: AiConfig,
        prompt: String,
        count: Int = 12,
    ): Result<AiPlaylistResult> = runCatching {
        val safeCount = count.coerceIn(5, 25)
        val systemPrompt = """
            You are OpenTune AI Playlist Curator.
            Create a cohesive playlist of exactly $safeCount real, playable songs matching the user prompt.
            Respond with valid JSON ONLY (no markdown fences):
            {"title":"Catchy Playlist Title","description":"1 short sentence","tracks":[{"title":"Exact Song Name","artist":"Artist Name","reason":"short vibe note"}]}
        """.trimIndent()
        val msgs = JSONArray()
            .put(JSONObject().put("role", "system").put("content", systemPrompt))
            .put(JSONObject().put("role", "user").put("content", prompt.take(800)))
        val res = callAi(config, msgs, temperature = 0.75)
        val parsed = extractJsonObject(res.text)
            ?: throw IllegalStateException("AI returned an unexpected playlist format.")
        val tracks = parseTracks(parsed.optJSONArray("tracks")).take(safeCount)
        if (tracks.isEmpty()) throw IllegalStateException("AI returned no tracks.")
        AiPlaylistResult(
            title = parsed.optString("title", "AI Curated Mix"),
            description = parsed.optString("description"),
            tracks = tracks,
            provider = res.provider,
            model = res.model,
        )
    }

    suspend fun analyzeLyrics(
        config: AiConfig,
        title: String,
        artist: String,
        lyrics: String,
        targetLanguage: String,
        mode: String = "both",
    ): Result<AiLyricsResult> = runCatching {
        val modeInstruction = when (mode) {
            "translate" -> "Translate the lyrics naturally into $targetLanguage keeping line breaks. Leave \"meaning\" empty."
            "explain" -> "Explain the song meaning, themes, mood, and key lyrical metaphors concisely. Leave \"translation\" empty."
            else -> "Provide a concise meaning/themes breakdown AND a natural translation into $targetLanguage keeping line breaks."
        }
        val systemPrompt = """
            You are OpenTune AI Lyrics Expert.
            $modeInstruction
            Respond with valid JSON ONLY (no markdown fences):
            {"mood":"2-4 words","meaning":"concise explanation","translation":"translated lyrics"}
        """.trimIndent()
        val msgs = JSONArray()
            .put(JSONObject().put("role", "system").put("content", systemPrompt))
            .put(JSONObject().put("role", "user").put("content", "Song: \"$title\" by $artist\n\nLyrics:\n${lyrics.take(5500)}"))
        val res = callAi(config, msgs, temperature = 0.45)
        val parsed = extractJsonObject(res.text)
        if (parsed != null) {
            AiLyricsResult(
                mood = parsed.optString("mood"),
                meaning = parsed.optString("meaning"),
                translation = parsed.optString("translation"),
                provider = res.provider,
                model = res.model,
            )
        } else {
            AiLyricsResult(mood = "", meaning = res.text, translation = "", provider = res.provider, model = res.model)
        }
    }

    suspend fun aiDjQueue(
        config: AiConfig,
        currentTitle: String?,
        currentArtist: String?,
        mood: String,
        count: Int = 6,
    ): Result<AiDjResult> = runCatching {
        val safeCount = count.coerceIn(3, 12)
        val nowPlaying = if (!currentTitle.isNullOrBlank()) "Currently Playing: \"$currentTitle\" by ${currentArtist.orEmpty()}" else ""
        val systemPrompt = """
            You are OpenTune AI DJ. Queue seamless next tracks that flow smoothly in energy and vibe.
            $nowPlaying
            Requested Vibe: ${mood.ifBlank { "smooth continuation" }}
            Pick exactly $safeCount real songs.
            Respond with valid JSON ONLY (no markdown fences):
            {"djIntro":"1 short DJ line","tracks":[{"title":"Exact Song Name","artist":"Artist Name","reason":"short transition note"}]}
        """.trimIndent()
        val msgs = JSONArray()
            .put(JSONObject().put("role", "system").put("content", systemPrompt))
            .put(JSONObject().put("role", "user").put("content", mood.ifBlank { "Pick the best next songs." }))
        val res = callAi(config, msgs, temperature = 0.8)
        val parsed = extractJsonObject(res.text)
            ?: throw IllegalStateException("AI DJ returned an unexpected format.")
        AiDjResult(
            djIntro = parsed.optString("djIntro", "Transitioning into your next set."),
            tracks = parseTracks(parsed.optJSONArray("tracks")).take(safeCount),
            provider = res.provider,
            model = res.model,
        )
    }

    private fun miniModelFile(context: Context): java.io.File =
        java.io.File(context.filesDir, "opentune-mini-v2.json")

    fun isMiniModelInstalled(context: Context): Boolean =
        miniModelFile(context).let { it.exists() && it.length() > 1024 }

    suspend fun downloadMiniModel(context: Context): Result<Int> = withContext(Dispatchers.IO) {
        runCatching {
            val urls = listOf(
                "https://opentunepc-web.vercel.app/models/opentune-mini-v2.json",
                "https://raw.githubusercontent.com/aternosbot90/opentune_pc/main/web/public/models/opentune-mini-v2.json",
            )
            var body = ""
            var lastErr: Exception? = null
            for (u in urls) {
                try {
                    body = httpGet(u, timeoutMs = 30000)
                    if (body.length > 1024) break
                } catch (e: Exception) {
                    lastErr = e
                }
            }
            if (body.length <= 1024) throw lastErr ?: IllegalStateException("Download failed")
            miniModelFile(context).writeText(body, Charsets.UTF_8)
            (body.length / 1024).coerceAtLeast(1)
        }
    }

    fun deleteMiniModel(context: Context) {
        runCatching { miniModelFile(context).delete() }
    }

    suspend fun webSearch(query: String): String = withContext(Dispatchers.IO) {
        val q = query.trim()
        if (q.isEmpty()) return@withContext ""
        val weatherMatch = Regex("weather\\s+(?:in|of|for|at)?\\s*([a-zA-Z\\s]{2,40})", RegexOption.IGNORE_CASE).find(q)
        val city = weatherMatch?.groupValues?.getOrNull(1)?.trim().orEmpty()
        if (city.isNotBlank()) {
            val wt = runCatching {
                httpGet("https://wttr.in/${URLEncoder.encode(city, "UTF-8").replace("+", "%20")}?format=3", timeoutMs = 3500)
            }.getOrNull()?.trim().orEmpty()
            if (wt.isNotBlank() && !wt.contains("Unknown location", ignoreCase = true)) {
                return@withContext wt.take(320)
            }
        }
        val ddgRaw = runCatching {
            httpGet("https://api.duckduckgo.com/?q=${URLEncoder.encode(q, "UTF-8")}&format=json&no_html=1&skip_disambig=1", timeoutMs = 4000)
        }.getOrNull()
        if (!ddgRaw.isNullOrBlank()) {
            val obj = runCatching { JSONObject(ddgRaw) }.getOrNull()
            val ans = obj?.optString("AbstractText").orEmpty()
                .ifBlank { obj?.optString("Answer").orEmpty() }
                .ifBlank { obj?.optString("Definition").orEmpty() }
            if (ans.isNotBlank()) return@withContext ans.take(420)
        }
        val cleanTopic = q.replace(Regex("^(?:who is|what is|tell me about|define|about|search|explain|when was|where is)\\s+", RegexOption.IGNORE_CASE), "").trim().ifBlank { q }
        val wkSearchRaw = runCatching {
            httpGet("https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=${URLEncoder.encode(cleanTopic, "UTF-8")}&format=json&origin=*&srlimit=2", timeoutMs = 4500)
        }.getOrNull()
        if (!wkSearchRaw.isNullOrBlank()) {
            val hits = runCatching { JSONObject(wkSearchRaw).optJSONObject("query")?.optJSONArray("search") }.getOrNull()
            if (hits != null && hits.length() > 0) {
                val sb = StringBuilder()
                for (i in 0 until hits.length()) {
                    val h = hits.optJSONObject(i) ?: continue
                    val title = h.optString("title")
                    val snippet = h.optString("snippet").replace(Regex("<[^>]+>"), "")
                    if (title.isNotBlank() && snippet.isNotBlank()) {
                        if (sb.isNotEmpty()) sb.append('\n')
                        sb.append(title).append(": ").append(snippet)
                    }
                }
                if (sb.isNotEmpty()) return@withContext sb.toString().take(420)
            }
        }
        ""
    }

    private fun resolveCorrectedQuery(baseQuery: String, queries: List<String>): String {
        val topQuery = queries.firstOrNull { it.isNotBlank() } ?: return baseQuery
        if (topQuery.equals(baseQuery, ignoreCase = true)) return baseQuery
        val rawWords = baseQuery.lowercase().split(Regex("\\s+")).filter { it.isNotBlank() }
        val topWords = topQuery.lowercase().split(Regex("\\s+")).filter { it.isNotBlank() }
        val useCorrected =
            rawWords.size == topWords.size &&
                rawWords.indices.all { i ->
                    val w = rawWords[i]
                    w == topWords[i] || (w.length >= 4 && topWords[i].startsWith(w.take(3)))
                }
        return if (useCorrected) topQuery else baseQuery
    }

    private fun extractMusicIntentQuery(raw: String, predictedIntent: String?): String? {
        val t = raw.trim().trimEnd('.', ',', '!', '?')
        val explicit = Regex(
            "^(?:please\\s+)?(?:can you\\s+|could you\\s+)?(?:play|listen to|put on|i want to (?:hear|listen(?: to)?)|suggest and play|find and play|chalao|sunao|baja)\\s+(.+)$",
            RegexOption.IGNORE_CASE,
        ).find(t)?.groupValues?.getOrNull(1)?.trim()
        if (!explicit.isNullOrBlank()) {
            return explicit
                .replace(Regex("^(?:some|the|a|an|this|that)\\s+", RegexOption.IGNORE_CASE), "")
                .trim()
                .ifBlank { null }
        }
        val hasMusicNoun = Regex("\\b(?:movie song|movie songs|film song|soundtrack|ost|gaana|gaane|playlist|album|jukebox)\\b", RegexOption.IGNORE_CASE)
            .containsMatchIn(t)
        if (hasMusicNoun || predictedIntent in setOf("play_song", "song_search")) {
            return t
                .replace(Regex("^(?:please\\s+|play\\s+|find\\s+|search\\s+|this\\s+|that\\s+)+", RegexOption.IGNORE_CASE), "")
                .trim()
                .ifBlank { null }
        }
        return null
    }
}
