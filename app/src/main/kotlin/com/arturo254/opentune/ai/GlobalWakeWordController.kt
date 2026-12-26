/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ai

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.ContextCompat
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import androidx.media3.common.Player
import androidx.navigation.NavController
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import com.arturo254.opentune.db.MusicDatabase
import com.arturo254.opentune.extensions.toMediaItem
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.AlbumItem
import com.arturo254.opentune.innertube.models.PlaylistItem
import com.arturo254.opentune.innertube.models.SongItem
import com.arturo254.opentune.innertube.models.WatchEndpoint
import com.arturo254.opentune.models.toMediaMetadata
import com.arturo254.opentune.playback.PlayerConnection
import com.arturo254.opentune.playback.queues.ListQueue
import com.arturo254.opentune.playback.queues.YouTubeQueue
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import org.vosk.android.SpeechService
import java.util.Locale

object GlobalWakeWordController {
    val isEnabled = MutableStateFlow(false)
    val statusText = MutableStateFlow("")
    val isOverlayVisible = MutableStateFlow(false)
    val liveTranscript = MutableStateFlow("")
    val overlayPhase = MutableStateFlow("listening") // "listening" | "thinking" | "reply"
    val rmsLevel = MutableStateFlow(0f)
    val activeEngine = MutableStateFlow("")

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val handler = Handler(Looper.getMainLooper())
    private var recognizer: SpeechRecognizer? = null
    private var voskModel: Model? = null
    private var voskService: SpeechService? = null
    private var voskAudioThread: Thread? = null
    @Volatile private var voskLoopActive = false
    private var voskNoiseSuppressor: NoiseSuppressor? = null
    private var voskAgc: AutomaticGainControl? = null
    private var voskAec: AcousticEchoCanceler? = null
    private var loadedVoskPackId: String? = null
    private var tts: TextToSpeech? = null
    private var awaitCommandUntil = 0L
    private var savedVolume: Float? = null
    private var running = false
    private var hideOverlayRunnable: Runnable? = null
    private var connectionProvider: () -> PlayerConnection? = { null }
    private var databaseProvider: () -> MusicDatabase? = { null }
    private var lastPlayerProvider: (() -> Player?)? = null
    private var lastNavProvider: (() -> NavController?)? = null
    @Volatile
    private var cachedWakeAliases: Set<String> = emptySet()

    fun refreshWakeAliases(context: Context) {
        cachedWakeAliases = OpenTuneAiService.loadConfig(context).wakeAliases
    }

    fun bindConnection(provider: () -> PlayerConnection?) {
        connectionProvider = provider
    }

    fun bindDatabase(provider: () -> MusicDatabase?) {
        databaseProvider = provider
    }

    fun toggle(context: Context, playerProvider: () -> Player?, navControllerProvider: () -> NavController?) {
        if (isEnabled.value) {
            stop(playerProvider())
        } else {
            start(context.applicationContext, playerProvider, navControllerProvider)
        }
    }

    fun dismissOverlay(player: Player? = null) {
        hideOverlayRunnable?.let { handler.removeCallbacks(it) }
        awaitCommandUntil = 0L
        isOverlayVisible.value = false
        liveTranscript.value = ""
        overlayPhase.value = "listening"
        rmsLevel.value = 0f
        restoreDuck(player)
    }

    private fun scheduleOverlayHide(delayMs: Long, player: Player?) {
        hideOverlayRunnable?.let { handler.removeCallbacks(it) }
        val r = Runnable {
            isOverlayVisible.value = false
            liveTranscript.value = ""
            rmsLevel.value = 0f
            restoreDuck(player)
        }
        hideOverlayRunnable = r
        handler.postDelayed(r, delayMs)
    }

    private fun showOverlay(phase: String, text: String) {
        hideOverlayRunnable?.let { handler.removeCallbacks(it) }
        overlayPhase.value = phase
        liveTranscript.value = text
        isOverlayVisible.value = true
    }

    fun isDeviceOnline(context: Context): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? android.net.ConnectivityManager ?: return false
        val caps = cm.activeNetwork?.let { cm.getNetworkCapabilities(it) } ?: return false
        return caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    fun resolveSpeechLocale(appContext: Context): String {
        return when (OpenTuneAiService.loadConfig(appContext).speechLanguage) {
            "hi" -> "hi-IN"
            "en" -> "en-US"
            "en-in", "auto" -> "en-IN"
            else -> Locale.getDefault().toLanguageTag()
        }
    }

    private fun buildListenIntent(appContext: Context): Intent {
        val online = isDeviceOnline(appContext)
        val langTag = resolveSpeechLocale(appContext)
        return Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, langTag)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, langTag)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, appContext.packageName)
            // Automatically switch to on-device offline speech pack when internet is off
            if (!online) {
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
            }
        }
    }

    fun start(appContext: Context, playerProvider: () -> Player?, navControllerProvider: () -> NavController?) {
        val granted = ContextCompat.checkSelfPermission(appContext, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        val curCfg = OpenTuneAiService.loadConfig(appContext)
        if (!granted) {
            if (curCfg.wakeWordEnabled) {
                OpenTuneAiService.saveConfig(appContext, curCfg.copy(wakeWordEnabled = false))
            }
            running = false
            isEnabled.value = false
            statusText.value = "Microphone permission required for Wake Word."
            return
        }
        if (!curCfg.wakeWordEnabled) {
            OpenTuneAiService.saveConfig(appContext, curCfg.copy(wakeWordEnabled = true))
        }
        if (running) return
        running = true
        isEnabled.value = true
        runCatching { MicDeviceManager.applyPreferredMic(appContext, curCfg.preferredMicId) }
        statusText.value = "Listening (${MicDeviceManager.activeMicLabel.value}) — say \"${curCfg.wakePhrase}\""

        if (tts == null) {
            runCatching {
                tts = TextToSpeech(appContext) { st ->
                    if (st == TextToSpeech.SUCCESS) runCatching { tts?.language = Locale.US }
                }
            }
        }

        lastPlayerProvider = playerProvider
        lastNavProvider = navControllerProvider
        fun extractAfterWakePhrase(lowerText: String, configuredPhrase: String): String? {
            val cleanLower = lowerText.replace(Regex("[^a-z0-9\\u0900-\\u097F\\s]"), " ").replace(Regex("\\s+"), " ").trim()
            val candidates = (cachedWakeAliases.toList() + listOf(
                configuredPhrase.trim().lowercase(),
                configuredPhrase.replace("opentune", "open tune").trim().lowercase(),
                "hey opentune",
                "hey open tune",
                "hey opentoon",
                "hey open toon",
                "hey opentunes",
                "hey open tunes",
                "hey open to",
                "hey open two",
                "hey open tube",
                "hey open soon",
                "hey open june",
                "hey open room",
                "hey open moon",
                "hey open you",
                "hey up on tune",
                "open tune",
                "opentune",
                "open toon",
                "open tube",
                "hi opentune",
                "hi open tune",
                "ok opentune",
                "okay opentune",
                "ok open tune",
                "okay open tune",
                "a opentune",
                "a open tune",
                "hey tune",
                "हे ओपनट्यून",
                "हे ओपन ट्यून",
                "ओके ओपनट्यून",
                "हाय ओपनट्यून",
            )).filter { it.isNotBlank() }.distinct()
            for (c in candidates) {
                val idx = cleanLower.indexOf(c)
                if (idx != -1) {
                    return cleanLower.substring(idx + c.length).trim(',', '.', '!', '?', ' ')
                }
            }
            // Phonetic Vosk fallback: "hey/hi/ok/okay open <t*/j*/s*>"
            val phonetic = Regex("(?:^|\\s)(?:hey|hi|ok|okay|a)\\s+open\\s+(?:t[a-z]{1,4}|j[a-z]{2,4}|s[a-z]{2,4})(?=\\s|$)").find(cleanLower)
            if (phonetic != null) {
                return cleanLower.substring(phonetic.range.last + 1).trim(',', '.', '!', '?', ' ')
            }
            return null
        }

        // 1. Prefer in-app 100% offline Vosk engine whenever a model is downloaded!
        cachedWakeAliases = curCfg.wakeAliases
        val chosenPack = OfflineSpeechModelManager.getBestInstalledPackId(appContext, curCfg.speechLanguage)
        if (chosenPack != null) {
            scope.launch(Dispatchers.IO) {
                val loaded = startVoskInternal(
                    appContext = appContext,
                    packId = chosenPack,
                    playerProvider = playerProvider,
                    navControllerProvider = navControllerProvider,
                    extractWake = ::extractAfterWakePhrase,
                )
                if (loaded) return@launch
                // Fall back to Android SpeechRecognizer if Vosk model failed to load
                withContext(Dispatchers.Main) {
                    if (running) startAndroidSpeechFallback(appContext, playerProvider, navControllerProvider, ::extractAfterWakePhrase)
                }
            }
            return
        }

        startAndroidSpeechFallback(appContext, playerProvider, navControllerProvider, ::extractAfterWakePhrase)
    }

    fun restartWithPreferredEngine(appContext: Context, playerProvider: () -> Player?, navControllerProvider: () -> NavController?) {
        val wasRunning = running
        stopVoskOnly()
        stopAndroidRecognizerOnly()
        running = false
        if (wasRunning || OpenTuneAiService.loadConfig(appContext).wakeWordEnabled) {
            start(appContext, playerProvider, navControllerProvider)
        }
    }

    private fun startVoskInternal(
        appContext: Context,
        packId: String,
        playerProvider: () -> Player?,
        navControllerProvider: () -> NavController?,
        extractWake: (String, String) -> String?,
    ): Boolean {
        return try {
            val dir = OfflineSpeechModelManager.modelDir(appContext, packId)
            val model = if (loadedVoskPackId == packId && voskModel != null) {
                voskModel!!
            } else {
                runCatching { voskModel?.close() }
                Model(dir.absolutePath).also {
                    voskModel = it
                    loadedVoskPackId = packId
                }
            }
            val rec = Recognizer(model, 16000.0f)
            voskLoopActive = true
            activeEngine.value = "offline:$packId"
            statusText.value = "Offline AI ready ($packId, Noise-Filter) — say \"${OpenTuneAiService.loadConfig(appContext).wakePhrase}\""

            val sampleRate = 16000
            val minBuf = AudioRecord.getMinBufferSize(sampleRate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            val bufBytes = maxOf(minBuf * 2, 8192)

            // Prefer VOICE_RECOGNITION for clean, flat-response ASR audio (avoid VoIP VOICE_COMMUNICATION distortion)
            var ar: AudioRecord? = null
            for (src in intArrayOf(MediaRecorder.AudioSource.VOICE_RECOGNITION, MediaRecorder.AudioSource.MIC, MediaRecorder.AudioSource.VOICE_COMMUNICATION)) {
                val cand = runCatching {
                    AudioRecord(src, sampleRate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, bufBytes)
                }.getOrNull()
                if (cand?.state == AudioRecord.STATE_INITIALIZED) {
                    ar = cand
                    break
                }
                runCatching { cand?.release() }
            }
            val audioRecord = ar ?: run {
                rec.close()
                return false
            }

            // Prefer Bluetooth / wired headset mic when connected
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                runCatching {
                    val am = appContext.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                    val headset = am?.availableCommunicationDevices?.firstOrNull {
                        it.type == android.media.AudioDeviceInfo.TYPE_BLE_HEADSET ||
                            it.type == android.media.AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                            it.type == android.media.AudioDeviceInfo.TYPE_WIRED_HEADSET
                    }
                    if (headset != null) audioRecord.setPreferredDevice(headset)
                }
            }

            val loopThread = Thread({
                val frameBytes = 4096 // 128ms @ 16kHz 16-bit mono — standard raw PCM frame for accurate Vosk recognition
                val raw = ByteArray(frameBytes)
                var lastWakePartialMs = 0L
                val cachedWakePhrase = OpenTuneAiService.loadConfig(appContext).wakePhrase

                fun handleFinalUtterance(spokenRaw: String) {
                    val spoken = spokenRaw.trim()
                    if (spoken.isEmpty()) return
                    val phrase = cachedWakePhrase
                    handler.post {
                        val stripped = extractWake(spoken.lowercase(), phrase)
                        if (stripped != null) {
                            if (stripped.isNotBlank()) {
                                awaitCommandUntil = 0L
                                duck(playerProvider())
                                showOverlay("thinking", stripped)
                                handleSpokenCommand(appContext, stripped, playerProvider(), navControllerProvider())
                            } else {
                                if (isDeviceOnline(appContext) && SpeechRecognizer.isRecognitionAvailable(appContext)) {
                                    // Hand off command capture to cloud SpeechRecognizer for accurate song/movie/artist names
                                    captureCloudCommandOnce(
                                        appContext = appContext,
                                        packId = packId,
                                        playerProvider = playerProvider,
                                        navControllerProvider = navControllerProvider,
                                        extractWake = extractWake,
                                    )
                                } else {
                                    awaitCommandUntil = System.currentTimeMillis() + 9000L
                                    duck(playerProvider())
                                    showOverlay("listening", "Yes? I'm listening...")
                                    scheduleOverlayHide(9500L, playerProvider())
                                    speak("Yes?", playerProvider(), autoHide = false)
                                }
                            }
                        } else if (System.currentTimeMillis() < awaitCommandUntil) {
                            awaitCommandUntil = 0L
                            showOverlay("thinking", spoken)
                            handleSpokenCommand(appContext, spoken, playerProvider(), navControllerProvider())
                        } else {
                            statusText.value = "Offline ($packId) heard: \"$spoken\""
                        }
                    }
                }

                try {
                    audioRecord.startRecording()
                    while (running && voskLoopActive) {
                        val n = audioRecord.read(raw, 0, frameBytes)
                        if (n <= 1) continue
                        val samples = n / 2

                        var sumSq = 0.0
                        for (i in 0 until samples) {
                            val lo = raw[i * 2].toInt() and 0xFF
                            val hi = raw[i * 2 + 1].toInt()
                            val x = ((hi shl 8) or lo).toShort().toFloat()
                            sumSq += (x * x).toDouble()
                        }
                        val rms = kotlin.math.sqrt(sumSq / samples.coerceAtLeast(1)).toFloat()
                        rmsLevel.value = (rms / 3500f).coerceIn(0f, 1f)

                        if (rec.acceptWaveForm(raw, samples * 2)) {
                            val spoken = runCatching { JSONObject(rec.result).optString("text") }.getOrNull().orEmpty()
                            handleFinalUtterance(spoken)
                        } else if (overlayPhase.value != "thinking" && overlayPhase.value != "reply") {
                            val partial = runCatching { JSONObject(rec.partialResult).optString("partial") }.getOrNull().orEmpty().trim()
                            if (partial.isNotEmpty()) {
                                val now = System.currentTimeMillis()
                                if (now < awaitCommandUntil) {
                                    val cleanPartial = extractWake(partial.lowercase(), cachedWakePhrase) ?: partial
                                    handler.post { showOverlay("listening", cleanPartial.ifBlank { "Yes? I'm listening..." }) }
                                } else {
                                    val after = extractWake(partial.lowercase(), cachedWakePhrase)
                                    if (after != null && now - lastWakePartialMs > 900L) {
                                        lastWakePartialMs = now
                                        awaitCommandUntil = now + 9000L
                                        handler.post {
                                            duck(playerProvider())
                                            showOverlay("listening", after.ifBlank { "Yes? I'm listening..." })
                                            scheduleOverlayHide(9500L, playerProvider())
                                        }
                                    }
                                }
                            }
                        }
                    }
                } catch (t: Throwable) {
                    statusText.value = "Offline speech error: ${t.message ?: "unknown"}"
                } finally {
                    runCatching { audioRecord.stop() }
                    runCatching { audioRecord.release() }
                    runCatching { rec.close() }
                }
            }, "OpenTune-Vosk-DSP")
            voskAudioThread = loopThread
            loopThread.start()
            true
        } catch (t: Throwable) {
            statusText.value = "Vosk load error: ${t.message ?: "falling back"}"
            false
        }
    }

    private fun resumeVoskAfterCloud(
        appContext: Context,
        packId: String,
        playerProvider: () -> Player?,
        navControllerProvider: () -> NavController?,
        extractWake: (String, String) -> String?,
    ) {
        if (!running) return
        scope.launch(Dispatchers.IO) {
            val loaded = startVoskInternal(appContext, packId, playerProvider, navControllerProvider, extractWake)
            if (!loaded) {
                withContext(Dispatchers.Main) {
                    if (running) startAndroidSpeechFallback(appContext, playerProvider, navControllerProvider, extractWake)
                }
            }
        }
    }

    private fun captureCloudCommandOnce(
        appContext: Context,
        packId: String,
        playerProvider: () -> Player?,
        navControllerProvider: () -> NavController?,
        extractWake: (String, String) -> String?,
    ) {
        stopVoskOnly()
        awaitCommandUntil = 0L
        duck(playerProvider())
        showOverlay("listening", "Yes? I'm listening...")
        scheduleOverlayHide(11000L, playerProvider())
        speak("Yes?", playerProvider(), autoHide = false)

        // Wait briefly so AudioRecord releases cleanly and TTS "Yes?" doesn't bleed into the mic
        handler.postDelayed({
            if (!running) return@postDelayed
            try {
                runCatching {
                    recognizer?.cancel()
                    recognizer?.destroy()
                }
                activeEngine.value = "cloud-stt"
                recognizer = SpeechRecognizer.createSpeechRecognizer(appContext).apply {
                    setRecognitionListener(object : RecognitionListener {
                        override fun onReadyForSpeech(params: Bundle?) {
                            statusText.value = "Listening for your command..."
                        }

                        override fun onBeginningOfSpeech() {}

                        override fun onRmsChanged(rmsdB: Float) {
                            if (isOverlayVisible.value) {
                                rmsLevel.value = ((rmsdB + 2f) / 12f).coerceIn(0f, 1f)
                            }
                        }

                        override fun onBufferReceived(buffer: ByteArray?) {}
                        override fun onEndOfSpeech() {}

                        override fun onError(error: Int) {
                            runCatching { destroy() }
                            recognizer = null
                            restoreDuck(playerProvider())
                            if (error == SpeechRecognizer.ERROR_NO_MATCH || error == SpeechRecognizer.ERROR_SPEECH_TIMEOUT) {
                                scheduleOverlayHide(600L, playerProvider())
                            }
                            handler.postDelayed({
                                resumeVoskAfterCloud(appContext, packId, playerProvider, navControllerProvider, extractWake)
                            }, 200L)
                        }

                        override fun onPartialResults(partialResults: Bundle?) {
                            if (overlayPhase.value == "thinking" || overlayPhase.value == "reply") return
                            val partial = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.trim().orEmpty()
                            if (partial.isNotEmpty()) {
                                showOverlay("listening", partial)
                            }
                        }

                        override fun onResults(results: Bundle?) {
                            val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty()
                            val spoken = matches.firstOrNull()?.trim().orEmpty()
                            runCatching { destroy() }
                            recognizer = null
                            if (spoken.isNotBlank()) {
                                showOverlay("thinking", spoken)
                                handleSpokenCommand(appContext, spoken, playerProvider(), navControllerProvider())
                            } else {
                                scheduleOverlayHide(600L, playerProvider())
                            }
                            handler.postDelayed({
                                resumeVoskAfterCloud(appContext, packId, playerProvider, navControllerProvider, extractWake)
                            }, if (spoken.isNotBlank()) 900L else 250L)
                        }

                        override fun onEvent(eventType: Int, params: Bundle?) {}
                    })
                    startListening(buildListenIntent(appContext))
                }
            } catch (_: Throwable) {
                resumeVoskAfterCloud(appContext, packId, playerProvider, navControllerProvider, extractWake)
            }
        }, 500L)
    }

    private fun startAndroidSpeechFallback(
        appContext: Context,
        playerProvider: () -> Player?,
        navControllerProvider: () -> NavController?,
        extractAfterWakePhrase: (String, String) -> String?,
    ) {
        if (!SpeechRecognizer.isRecognitionAvailable(appContext)) {
            running = false
            isEnabled.value = false
            val cfg = OpenTuneAiService.loadConfig(appContext)
            if (cfg.wakeWordEnabled) OpenTuneAiService.saveConfig(appContext, cfg.copy(wakeWordEnabled = false))
            statusText.value = "Speech recognizer unavailable — download an In-App Offline Voice Model in AI Settings."
            return
        }
        activeEngine.value = "android-stt"

        var consecutiveErrors = 0

        fun buildAndStart() {
            if (!running) return
            try {
                runCatching {
                    recognizer?.cancel()
                    recognizer?.destroy()
                }
                recognizer = SpeechRecognizer.createSpeechRecognizer(appContext).apply {
                    setRecognitionListener(object : RecognitionListener {
                        override fun onReadyForSpeech(params: Bundle?) {
                            consecutiveErrors = 0
                            val phrase = OpenTuneAiService.loadConfig(appContext).wakePhrase
                            statusText.value = if (System.currentTimeMillis() < awaitCommandUntil) {
                                "Listening for your command..."
                            } else {
                                "Wake Word active — say \"$phrase\""
                            }
                        }

                        override fun onBeginningOfSpeech() {}

                        override fun onRmsChanged(rmsdB: Float) {
                            if (isOverlayVisible.value) {
                                rmsLevel.value = ((rmsdB + 2f) / 12f).coerceIn(0f, 1f)
                            }
                        }

                        override fun onBufferReceived(buffer: ByteArray?) {}
                        override fun onEndOfSpeech() {}

                        override fun onError(error: Int) {
                            if (error == SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS) {
                                running = false
                                isEnabled.value = false
                                statusText.value = "Mic permission required — allow Microphone in App Info."
                                restoreDuck(playerProvider())
                                return
                            }
                            if (System.currentTimeMillis() > awaitCommandUntil && overlayPhase.value == "listening") {
                                restoreDuck(playerProvider())
                            }
                            consecutiveErrors++
                            val waitMs = when (error) {
                                SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> 900L
                                SpeechRecognizer.ERROR_NO_MATCH,
                                SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> {
                                    consecutiveErrors = 0
                                    180L
                                }
                                else -> 500L
                            }
                            if (consecutiveErrors >= 2 || error == SpeechRecognizer.ERROR_CLIENT || error == SpeechRecognizer.ERROR_AUDIO) {
                                consecutiveErrors = 0
                                handler.postDelayed({ buildAndStart() }, waitMs)
                            } else {
                                handler.postDelayed({
                                    if (running) runCatching { recognizer?.startListening(buildListenIntent(appContext)) }
                                }, waitMs)
                            }
                        }

                        override fun onPartialResults(partialResults: Bundle?) {
                            if (overlayPhase.value == "thinking" || overlayPhase.value == "reply") return
                            val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty()
                            val partial = matches.firstOrNull()?.trim().orEmpty()
                            if (partial.isEmpty()) return
                            val phrase = OpenTuneAiService.loadConfig(appContext).wakePhrase
                            if (System.currentTimeMillis() < awaitCommandUntil) {
                                showOverlay("listening", partial)
                            } else {
                                val after = matches.firstNotNullOfOrNull { extractAfterWakePhrase(it.lowercase(), phrase) }
                                if (after != null) {
                                    duck(playerProvider())
                                    showOverlay("listening", after.ifBlank { "I'm listening..." })
                                }
                            }
                        }

                        override fun onResults(results: Bundle?) {
                            consecutiveErrors = 0
                            val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION).orEmpty()
                            val spoken = matches.firstOrNull()?.trim().orEmpty()
                            val phrase = OpenTuneAiService.loadConfig(appContext).wakePhrase
                            var restartDelay = 250L
                            if (spoken.isNotBlank()) {
                                if (System.currentTimeMillis() < awaitCommandUntil) {
                                    awaitCommandUntil = 0L
                                    showOverlay("thinking", spoken)
                                    handleSpokenCommand(appContext, spoken, playerProvider(), navControllerProvider())
                                    restartDelay = 2200L
                                } else {
                                    val after = matches.firstNotNullOfOrNull { extractAfterWakePhrase(it.lowercase(), phrase) }
                                    if (after != null) {
                                        if (after.isNotBlank()) {
                                            awaitCommandUntil = 0L
                                            duck(playerProvider())
                                            showOverlay("thinking", after)
                                            handleSpokenCommand(appContext, after, playerProvider(), navControllerProvider())
                                            restartDelay = 2200L
                                        } else {
                                            awaitCommandUntil = System.currentTimeMillis() + 9000L
                                            duck(playerProvider())
                                            showOverlay("listening", "Yes? I'm listening...")
                                            scheduleOverlayHide(9500L, playerProvider())
                                            speak("Yes?", playerProvider(), autoHide = false)
                                            restartDelay = 700L
                                        }
                                    } else {
                                        statusText.value = "Heard: \"$spoken\" (say \"$phrase\")"
                                    }
                                }
                            }
                            handler.postDelayed({
                                if (running) runCatching { recognizer?.startListening(buildListenIntent(appContext)) }
                            }, restartDelay)
                        }

                        override fun onEvent(eventType: Int, params: Bundle?) {}
                    })
                    runCatching { startListening(buildListenIntent(appContext)) }
                }
            } catch (t: Throwable) {
                running = false
                isEnabled.value = false
                statusText.value = "Speech recognizer unavailable: ${t.message ?: "install Google Speech Services"}"
            }
        }

        handler.post { buildAndStart() }
    }

    private fun stopVoskOnly() {
        voskLoopActive = false
        runCatching { voskAudioThread?.interrupt() }
        voskAudioThread = null
        runCatching { voskNoiseSuppressor?.release() }
        voskNoiseSuppressor = null
        runCatching { voskAgc?.release() }
        voskAgc = null
        runCatching { voskAec?.release() }
        voskAec = null
        runCatching {
            voskService?.stop()
            voskService?.shutdown()
        }
        voskService = null
    }

    private fun stopAndroidRecognizerOnly() {
        handler.post {
            runCatching {
                recognizer?.cancel()
                recognizer?.destroy()
            }
            recognizer = null
        }
    }

    fun stop(player: Player? = null, context: Context? = null) {
        if (context != null) {
            val cfg = OpenTuneAiService.loadConfig(context)
            if (cfg.wakeWordEnabled) {
                OpenTuneAiService.saveConfig(context, cfg.copy(wakeWordEnabled = false))
            }
        }
        running = false
        isEnabled.value = false
        activeEngine.value = ""
        statusText.value = ""
        dismissOverlay(player)
        handler.removeCallbacksAndMessages(null)
        stopVoskOnly()
        stopAndroidRecognizerOnly()
        context?.let { MicDeviceManager.releaseBluetoothScoIfUnused(it) }
    }

    private fun duck(player: Player?) {
        player ?: return
        if (savedVolume == null) savedVolume = player.volume
        player.volume = (savedVolume ?: 1f) * 0.22f
    }

    private fun restoreDuck(player: Player?) {
        player ?: return
        savedVolume?.let { player.volume = it }
        savedVolume = null
    }

    private fun speak(
        text: String,
        player: Player?,
        autoHide: Boolean = true,
        keepListeningAfter: Boolean = false,
    ) {
        if (text.isBlank()) {
            if (autoHide && !keepListeningAfter) scheduleOverlayHide(1800L, player)
            return
        }
        duck(player)
        tts?.speak(text.take(260), TextToSpeech.QUEUE_FLUSH, null, "opentune_wake")
        if (keepListeningAfter) {
            // Keep conversation open after AI replies so user can continue talking without repeating the wake phrase
            awaitCommandUntil = System.currentTimeMillis() + 20000L
            scheduleOverlayHide(21000L, player)
        } else if (autoHide) {
            awaitCommandUntil = 0L
            scheduleOverlayHide(2400L, player)
        }
    }

    suspend fun enrollWakeSample(context: Context, durationMs: Long = 3500L): Result<String> = withContext(Dispatchers.IO) {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            return@withContext Result.failure(IllegalStateException("Allow Microphone permission first."))
        }
        val cfg = OpenTuneAiService.loadConfig(context)
        val packId = OfflineSpeechModelManager.getBestInstalledPackId(context, cfg.speechLanguage)
            ?: return@withContext Result.failure(IllegalStateException("Download an In-App Offline Voice Model below first."))
        val wasRunning = running
        if (wasRunning) {
            withContext(Dispatchers.Main) { stop(context = context) }
            kotlinx.coroutines.delay(220L)
        }
        try {
            val dir = OfflineSpeechModelManager.modelDir(context, packId)
            val model = if (loadedVoskPackId == packId && voskModel != null) voskModel!! else Model(dir.absolutePath).also {
                voskModel = it
                loadedVoskPackId = packId
            }
            val rec = Recognizer(model, 16000.0f)
            val sampleRate = 16000
            val minBuf = AudioRecord.getMinBufferSize(sampleRate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            val bufBytes = maxOf(minBuf * 2, 8192)
            var ar: AudioRecord? = null
            for (src in intArrayOf(MediaRecorder.AudioSource.VOICE_RECOGNITION, MediaRecorder.AudioSource.MIC, MediaRecorder.AudioSource.VOICE_COMMUNICATION)) {
                val cand = runCatching { AudioRecord(src, sampleRate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, bufBytes) }.getOrNull()
                if (cand?.state == AudioRecord.STATE_INITIALIZED) { ar = cand; break }
                runCatching { cand?.release() }
            }
            val audioRecord = ar ?: run {
                rec.close()
                return@withContext Result.failure(IllegalStateException("Microphone permission or audio device unavailable."))
            }
            val raw = ByteArray(4096)
            val segments = mutableListOf<String>()
            var lastPartial = ""
            try {
                audioRecord.startRecording()
                val endAt = System.currentTimeMillis() + durationMs
                while (System.currentTimeMillis() < endAt) {
                    val n = audioRecord.read(raw, 0, raw.size)
                    if (n <= 1) continue
                    val samples = n / 2
                    if (rec.acceptWaveForm(raw, samples * 2)) {
                        val txt = runCatching { JSONObject(rec.result).optString("text") }.getOrNull().orEmpty().trim()
                        if (txt.isNotBlank()) segments.add(txt)
                    } else {
                        val part = runCatching { JSONObject(rec.partialResult).optString("partial") }.getOrNull().orEmpty().trim()
                        if (part.isNotBlank()) lastPartial = part
                    }
                }
                val finalTxt = runCatching { JSONObject(rec.finalResult).optString("text") }.getOrNull().orEmpty().trim()
                if (finalTxt.isNotBlank()) segments.add(finalTxt)
            } finally {
                runCatching { audioRecord.stop() }
                runCatching { audioRecord.release() }
                runCatching { rec.close() }
            }
            val heard = (segments.joinToString(" ").trim().ifBlank { lastPartial }).trim()
            if (heard.isBlank()) Result.failure(IllegalStateException("Didn't hear clear speech. Speak your wake phrase closer to mic."))
            else Result.success(heard.lowercase())
        } catch (t: Throwable) {
            Result.failure(IllegalStateException(t.message ?: "Voice recognition engine unavailable on this device."))
        } finally {
            if (wasRunning) {
                withContext(Dispatchers.Main) {
                    val pp = lastPlayerProvider
                    val np = lastNavProvider
                    if (pp != null && np != null) start(context, pp, np)
                }
            }
        }
    }

    private fun handleSpokenCommand(
        context: Context,
        raw: String,
        player: Player?,
        navController: NavController?,
    ) {
        val t = raw.trim().lowercase().trimEnd('.', ',', '!', '?')
        val audioMgr = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager

        // Normalize filler words (English + Hinglish) for rock-solid natural-language command matching
        val clean = t
            .replace(Regex("^(?:please|pls|plz|can you|could you|would you|will you|hey|hi|ok|okay|just|bhai|yaar|bro|zara|ek baar)\\s+"), "")
            .replace(Regex("\\s+(?:please|pls|for me|right now|now|yaar|bhai|karo|kar do|kardo|lagao|laga do)$"), "")
            .trim()

        // Explicit close / end conversation phrases
        if (Regex("^(?:bye|goodbye|bye\\s+bye|see\\s+you|stop\\s+listening|never\\s*mind|close|dismiss|exit|cancel|nothing|that'?s\\s+all|that\\s+is\\s+all|thanks\\s+bye|ok\\s+bye|okay\\s+bye|chalo\\s+bye|अलविदा)$").matches(clean)) {
            val byeMsg = "Okay, catch you later!"
            statusText.value = byeMsg
            showOverlay("reply", byeMsg)
            speak(byeMsg, player, autoHide = true, keepListeningAfter = false)
            return
        }

        val localReply: String? = matchNaturalControlCommand(clean, context, player, navController)

        if (localReply != null) {
            statusText.value = localReply
            showOverlay("reply", localReply)
            speak(localReply, player)
            return
        }

        Regex("^(?:set )?volume (?:to )?(\\d{1,3})\\s*%?$").find(clean)?.let { m ->
            val pct = (m.groupValues[1].toIntOrNull() ?: 50).coerceIn(0, 100)
            if (audioMgr != null) {
                val max = audioMgr.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                audioMgr.setStreamVolume(AudioManager.STREAM_MUSIC, (max * pct) / 100, 0)
            }
            val msg = "Volume set to $pct%."
            statusText.value = msg
            showOverlay("reply", msg)
            speak(msg, player)
            return
        }

        parsePlayCommand(clean)?.let { (rawQuery, wantsPlaylist, preferLibrary, wantsNext, wantsShuffle) ->
            val conn = connectionProvider()
            if (conn != null) {
                showOverlay("thinking", if (wantsPlaylist) "Finding playlist \"$rawQuery\"..." else "Finding \"$rawQuery\"...")
                scope.launch {
                    val played = playDirect(rawQuery, wantsPlaylist, preferLibrary, conn, player, databaseProvider(), wantsNext, wantsShuffle)
                    if (played != null) {
                        statusText.value = played
                        showOverlay("reply", played)
                        speak(played, player)
                    } else {
                        navController?.navigate("search/${Uri.encode(rawQuery)}")
                        val msg = "Couldn't auto-play \"$rawQuery\" — opened search."
                        statusText.value = msg
                        showOverlay("reply", msg)
                        speak(msg, player)
                    }
                }
                return
            }
            navController?.navigate("search/${Uri.encode(rawQuery)}")
            val msg = "Playing $rawQuery."
            statusText.value = msg
            showOverlay("reply", msg)
            speak(msg, player)
            return
        }

        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? android.net.ConnectivityManager
        val activeCaps = cm?.activeNetwork?.let { cm.getNetworkCapabilities(it) }
        val online = activeCaps?.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET) == true

        // Song search & Live Internet Web Search
        val songSearch = Regex("^(?:search|find|lookup|look up|khojo|dhundo)\\s+(?:the\\s+)?(?:song|track|music|video|artist)\\s+(.+)$").find(clean)
            ?: Regex("^(.+?)\\s+(?:gaana|song)\\s+(?:dhundo|search karo|khojo)$").find(clean)
        if (songSearch != null) {
            val q = songSearch.groupValues[1].trim()
            if (q.isNotBlank()) {
                val conn = connectionProvider()
                if (online && conn != null) {
                    showOverlay("thinking", "Searching song \"$q\"...")
                    scope.launch {
                        val played = playDirect(q, wantsPlaylist = false, preferLibrary = false, conn, player, databaseProvider())
                        val msg = played ?: "Opened search for $q."
                        if (played == null) navController?.navigate("search/${Uri.encode(q)}")
                        statusText.value = msg
                        showOverlay("reply", msg)
                        speak(msg, player)
                    }
                } else {
                    navController?.navigate("search/${Uri.encode(q)}")
                    val msg = if (online) "Searching for $q." else "Offline mode — opened local search for $q."
                    statusText.value = msg
                    showOverlay("reply", msg)
                    speak(msg, player)
                }
                return
            }
        }

        val webSearch = Regex("^(?:search\\s+(?:the\\s+)?(?:internet|web|google|online)\\s+(?:for|about)?\\s*|google\\s+|internet\\s+pe\\s+(?:search|dhundo)\\s+)(.+)$").find(clean)
            ?: Regex("^(?:who is|what is|tell me about|define|kaun hai|kya hai)\\s+(.+)$").find(clean)
        if (webSearch != null) {
            val q = webSearch.groupValues[1].trim()
            if (q.isNotBlank()) {
                if (!online) {
                    val msg = "Offline mode — cannot search internet for $q without connection."
                    statusText.value = msg
                    showOverlay("reply", msg)
                    speak(msg, player)
                    return
                }
                showOverlay("thinking", "Searching internet for \"$q\"...")
                scope.launch {
                    val ans = OpenTuneAiService.webSearch(q)
                    val msg = ans.ifBlank { "No instant web answer found for $q." }
                    statusText.value = msg.take(80)
                    showOverlay("reply", msg)
                    speak(msg, player)
                }
                return
            }
        }

        if (!online) {
            val pred = MiniIntentClassifier.predict(context, raw)
            if (pred != null && pred.intent !in setOf("play_song", "song_search", "web_search")) {
                val msg = pred.reply.ifBlank { "Done!" }
                when (pred.action?.type) {
                    "pause" -> player?.pause()
                    "resume" -> player?.play()
                    "next" -> player?.seekToNext()
                    "previous" -> player?.seekToPrevious()
                    "restart" -> player?.seekTo(0L)
                }
                statusText.value = msg
                showOverlay("reply", msg)
                speak(msg, player)
                return
            }
            val offlineMsg = "Offline mode — try: pause, resume, next, volume 50, shuffle, or play my playlist."
            statusText.value = offlineMsg
            showOverlay("reply", offlineMsg)
            speak(offlineMsg, player)
            return
        }

        scope.launch {
            val cfg = OpenTuneAiService.loadConfig(context)
            val title = player?.currentMediaItem?.mediaMetadata?.title?.toString()
            val artist = player?.currentMediaItem?.mediaMetadata?.artist?.toString()
            OpenTuneAiService.chat(cfg, listOf(AiChatMessage("user", raw)), title, artist)
                .onSuccess { msg ->
                    val act = msg.action
                    val conn = connectionProvider()
                    val didAction = act != null && conn != null && (act.type == "play_song" || act.type == "play_playlist")
                    if (didAction && act != null && conn != null) {
                        val q = if (act.type == "play_playlist") act.name else act.query
                        if (q.isNotBlank()) {
                            playDirect(q, act.type == "play_playlist", act.type == "play_playlist", conn, player, databaseProvider())
                        }
                    }
                    statusText.value = msg.content.take(80)
                    showOverlay("reply", msg.content)
                    // Commands auto-dismiss; normal conversation stays open for follow-ups!
                    speak(msg.content, player, autoHide = didAction, keepListeningAfter = !didAction)
                }
                .onFailure {
                    val err = it.message ?: "AI unavailable"
                    statusText.value = err.take(80)
                    showOverlay("reply", err)
                    speak(err, player, autoHide = true, keepListeningAfter = false)
                }
        }
    }

    fun matchNaturalControlCommand(
        rawClean: String,
        context: Context,
        player: Player?,
        navController: NavController?,
    ): String? {
        val c = rawClean.trim().lowercase().trimEnd('.', ',', '!', '?')
        val audioMgr = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager

        // Greetings / Offline Help / App Knowledge
        if (Regex("^(?:hi|hello|hey|heyy|hii|namaste|namaskar|salam|salaam|ram ram|sat sri akal|good morning|good afternoon|good evening|good night|yo|sup)$").matches(c)) {
            return "Hey! I'm OpenTune Mini, ready to DJ. Say a song, mood, or command!"
        }
        if (Regex("^(?:how are you|kya haal|kya hal|kaise ho|whats up|what's up|sab badiya)$").matches(c)) {
            return "I'm doing great and ready to DJ! What should we play?"
        }
        if (Regex("^(?:what can you do|help|commands|how to use opentune|app features|features)$").matches(c)) {
            return "I know all of OpenTune: play any song, pause, next, volume, speed, shuffle, repeat, Song/Video switch, or say auto fix!"
        }
        if (Regex("^(?:auto\\s*fix|fix\\s*(?:app|all|everything|audio|sound|mic|wake\\s*word|playback|player)|repair)$").matches(c)) {
            restartWithPreferredEngine(context, { player }, { navController })
            return "Auto-Fix complete: restarted voice DSP engine and refreshed playback state."
        }
        // Unmute / Full Volume
        if (Regex("^(?:unmute|restore volume|sound on|audio on)$").matches(c)) {
            audioMgr?.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_UNMUTE, 0)
            return "Unmuted."
        }
        if (Regex("^(?:full volume|max volume|maximum volume|volume full|awaaz full)$").matches(c)) {
            if (audioMgr != null) {
                val max = audioMgr.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                audioMgr.setStreamVolume(AudioManager.STREAM_MUSIC, max, 0)
            }
            return "Volume set to 100%."
        }
        // Speed controls
        Regex("^(?:set\\s+)?(?:playback\\s+)?speed\\s+(?:to\\s+)?(\\d+(?:\\.\\d+)?)x?$").find(c)?.let { m ->
            val spd = (m.groupValues[1].toFloatOrNull() ?: 1f).coerceIn(0.5f, 2.0f)
            player?.setPlaybackSpeed(spd)
            return "Playback speed set to ${spd}x."
        }
        if (Regex("^(?:normal speed|reset speed|1x speed)$").matches(c)) {
            player?.setPlaybackSpeed(1f)
            return "Playback speed reset to 1x."
        }
        if (Regex("^(?:faster|speed up|increase speed|tez chalao)$").matches(c)) {
            val next = ((player?.playbackParameters?.speed ?: 1f) + 0.15f).coerceIn(0.5f, 2.0f)
            player?.setPlaybackSpeed(next)
            return "Speed set to ${"%.2f".format(next)}x."
        }
        if (Regex("^(?:slower|slow down|decrease speed|dheere chalao)$").matches(c)) {
            val next = ((player?.playbackParameters?.speed ?: 1f) - 0.15f).coerceIn(0.5f, 2.0f)
            player?.setPlaybackSpeed(next)
            return "Speed set to ${"%.2f".format(next)}x."
        }
        // Navigation shortcuts (English + Hinglish)
        if (Regex("^(?:open|show|go to|switch to)\\s+(?:the\\s+)?home(?:\\s+(?:page|screen|tab))?$").matches(c)) {
            navController?.navigate("home")
            return "Opened Home."
        }
        if (Regex("^(?:open|show|go to|switch to)\\s+(?:the\\s+)?(?:library|playlists|saved|downloads?)(?:\\s+(?:page|screen|tab))?$").matches(c)) {
            navController?.navigate("library")
            return "Opened Library."
        }
        if (Regex("^(?:open|show|go to|switch to)\\s+(?:the\\s+)?search(?:\\s+(?:page|screen|tab))?$").matches(c)) {
            navController?.navigate("search")
            return "Opened Search."
        }
        if (Regex("^(?:open|show|go to)\\s+(?:the\\s+)?settings$").matches(c)) {
            navController?.navigate("settings")
            return "Opened Settings."
        }
        // Pause (English + Hindi + Hinglish)
        if (Regex("^(?:pause|stop|hold)(?:\\s+(?:the|this|my|current))?(?:\\s+(?:song|track|music|audio|playback|playing))?$").matches(c) ||
            Regex("^(?:ruko|rok\\s+do|band\\s+karo|gaana\\s+roko|gana\\s+roko|pause\\s+karo|stop\\s+karo|रुको|गाना\\s+रोको|बंद\\s+करो)$").matches(c)
        ) {
            player?.pause()
            return "Paused."
        }
        // Resume / unpause (English + Hindi + Hinglish)
        if ((Regex("^(?:resume|unpause|continue|play)(?:\\s+(?:the|this|my|current))?(?:\\s+(?:song|track|music|audio|playback|playing))?$").matches(c) &&
                c != "play song" && c != "play track") ||
            Regex("^(?:chalu\\s+karo|resume\\s+karo|gaana\\s+chalao|gana\\s+chalao|chalao|चालू\\s+करो|गाना\\s+चलाओ)$").matches(c)
        ) {
            player?.play()
            return "Resumed."
        }
        // Next / skip song (English + Hindi + Hinglish)
        if (Regex("^(?:play\\s+|go\\s+to\\s+|switch\\s+to\\s+)?(?:the\\s+)?(?:next|skip|change)(?:\\s+(?:the|this))?(?:\\s+(?:song|track|music|one))?$").matches(c) ||
            Regex("^skip\\s+(?:to\\s+)?(?:the\\s+)?next(?:\\s+(?:song|track))?$").matches(c) ||
            Regex("^(?:agla|agla\\s+gaana|agla\\s+gana|next\\s+lagao|gaana\\s+badlo|gana\\s+badlo|badlo|अगला|अगला\\s+गाना|गाना\\s+बदलो)$").matches(c)
        ) {
            player?.seekToNext()
            return "Skipping to next song."
        }
        // Previous song (English + Hindi + Hinglish)
        if (Regex("^(?:play\\s+|go\\s+to\\s+|go\\s+)?(?:the\\s+)?(?:previous|prev|last|back)(?:\\s+(?:the|this))?(?:\\s+(?:song|track|music|one))?$").matches(c) ||
            Regex("^(?:pichla|pichla\\s+gaana|pichla\\s+gana|peeche|पिछला|पिछला\\s+गाना)$").matches(c)
        ) {
            player?.seekToPrevious()
            return "Going to previous song."
        }
        // Restart / replay
        if (Regex("^(?:restart|replay|start\\s+over|play\\s+again)(?:\\s+(?:the|this|current))?(?:\\s+(?:song|track|music))?$").matches(c) ||
            Regex("^play\\s+(?:from\\s+)?(?:the\\s+)?(?:start|beginning)$").matches(c)
        ) {
            player?.seekTo(0L)
            player?.play()
            return "Restarted the song."
        }
        // Shuffle off (check before generic shuffle)
        if (Regex("^(?:turn\\s+off|disable|stop)\\s+shuffle$|^shuffle\\s+off$|^unshuffle$").matches(c)) {
            player?.shuffleModeEnabled = false
            return "Shuffle turned off."
        }
        // Shuffle on / shuffle playlist
        if (Regex("^(?:turn\\s+on\\s+|enable\\s+)?shuffle(?:\\s+(?:the|this|my))?(?:\\s+(?:playlist|queue|songs|music|on))?$").matches(c) ||
            Regex("^mix\\s+(?:it\\s+up|the\\s+queue|the\\s+playlist)$").matches(c)
        ) {
            if (player != null) {
                player.shuffleModeEnabled = true
                return "Shuffle turned on."
            }
        }
        // Repeat off
        if (Regex("^(?:turn\\s+off|disable|stop|no)\\s+(?:repeat|loop|repeating|looping)$|^repeat\\s+off$").matches(c)) {
            player?.repeatMode = Player.REPEAT_MODE_OFF
            return "Repeat turned off."
        }
        // Repeat one
        if (Regex("^(?:repeat|loop)(?:\\s+(?:one|this|the|current))?(?:\\s+(?:song|track|one))?$").matches(c) &&
            !c.contains("all") && !c.contains("playlist") && !c.contains("queue")
        ) {
            player?.repeatMode = Player.REPEAT_MODE_ONE
            return "Repeating current song."
        }
        // Repeat all / playlist / queue
        if (Regex("^(?:repeat|loop)\\s+(?:all|playlist|the\\s+playlist|queue|the\\s+queue|everything)$").matches(c)) {
            player?.repeatMode = Player.REPEAT_MODE_ALL
            return "Repeating all songs."
        }
        // Mute
        if (Regex("^mute(?:\\s+(?:the\\s+)?(?:volume|audio|sound|music|song))?$").matches(c)) {
            audioMgr?.setStreamVolume(AudioManager.STREAM_MUSIC, 0, 0)
            return "Muted."
        }
        // Volume up / down (English + Hindi + Hinglish)
        if (Regex("^(?:volume\\s+up|turn\\s+(?:it\\s+|the\\s+volume\\s+)?up|increase\\s+(?:the\\s+)?volume|louder|awaaz\\s+badhao|awaz\\s+badhao|tez\\s+karo|आवाज\\s+बढ़ाओ)$").matches(c)) {
            audioMgr?.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, 0)
            return "Turned volume up."
        }
        if (Regex("^(?:volume\\s+down|turn\\s+(?:it\\s+|the\\s+volume\\s+)?down|decrease\\s+(?:the\\s+)?volume|quieter|softer|lower\\s+(?:the\\s+)?volume|awaaz\\s+kam\\s+karo|awaz\\s+kam\\s+karo|dheere\\s+karo|आवाज\\s+कम\\s+करो)$").matches(c)) {
            audioMgr?.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, 0)
            return "Turned volume down."
        }
        // Open video
        if (Regex("^(?:open|watch|show|play|switch\\s+to)\\s+(?:the\\s+)?(?:music\\s+)?video(?:\\s+mode)?$|^video\\s+mode$").matches(c)) {
            navController?.navigate("music_video")
            return "Opening music video."
        }
        // What's playing / what's next
        if (Regex("^(?:what'?s|what\\s+is|which)\\s+(?:song\\s+is\\s+)?(?:playing|this)$|^current\\s+song$|^song\\s+name$").matches(c)) {
            val title = player?.currentMediaItem?.mediaMetadata?.title?.toString()
            return if (!title.isNullOrBlank()) "Now playing $title." else "Nothing playing."
        }
        if (Regex("^(?:what'?s|what\\s+is|which)\\s+(?:song\\s+is\\s+)?next(?:\\s+in\\s+queue)?$").matches(c)) {
            val nextIdx = player?.nextMediaItemIndex ?: -1
            val nextTitle = if (nextIdx >= 0) player?.getMediaItemAt(nextIdx)?.mediaMetadata?.title?.toString() else null
            return if (!nextTitle.isNullOrBlank()) "Up next: $nextTitle." else "Nothing queued up next yet."
        }
        // Seek forward / backward
        Regex("^(?:skip|seek|jump|go)?\\s*(?:forward|ahead)\\s+(\\d+)").find(c)?.let { m ->
            val sec = (m.groupValues[1].toLongOrNull() ?: 15L).coerceIn(1L, 300L)
            if (player != null) player.seekTo((player.currentPosition + sec * 1000L).coerceAtMost(player.duration.coerceAtLeast(0L)))
            return "Skipped forward $sec seconds."
        }
        Regex("^(?:skip|seek|jump|go)?\\s*(?:back|backward|rewind)\\s+(\\d+)").find(c)?.let { m ->
            val sec = (m.groupValues[1].toLongOrNull() ?: 15L).coerceIn(1L, 300L)
            if (player != null) player.seekTo((player.currentPosition - sec * 1000L).coerceAtLeast(0L))
            return "Rewound $sec seconds."
        }
        return null
    }

    data class PlayCommand(
        val query: String,
        val wantsPlaylist: Boolean,
        val preferLibrary: Boolean,
        val wantsNext: Boolean = false,
        val wantsShuffle: Boolean = false,
    )

    fun parsePlayCommand(normalizedLower: String): PlayCommand? {
        val t = normalizedLower.trim().trimEnd('.', ',', '!', '?')
        if (!t.startsWith("play ")) return null
        val rest = t.removePrefix("play ").trim()
        // Never treat playback control phrases as a song title
        if (Regex("^(?:the\\s+)?(?:next|previous|prev|last|pause|resume|again|music|song|songs|track|video|from\\s+start|from\\s+the\\s+start|from\\s+beginning)(?:\\s+(?:song|track|one))?$").matches(rest)) {
            return null
        }
        val hasMy = rest.startsWith("my ") || rest.startsWith("our ")
        val hasPlaylistWord = Regex("\\bplaylist\\b").containsMatchIn(rest)
        val wantsNext = Regex("\\b(?:up\\s+next|next|in\\s+(?:the\\s+)?queue|to\\s+queue)\\b").containsMatchIn(rest)
        val wantsShuffle = Regex("\\b(?:in\\s+shuffle|on\\s+shuffle|with\\s+shuffle|shuffled|shuffle)\\b").containsMatchIn(rest)
        val cleaned = rest
            .replace(Regex("\\b(?:up\\s+next|next\\s+in\\s+shuffle|in\\s+shuffle|on\\s+shuffle|with\\s+shuffle|shuffled|shuffle|in\\s+the\\s+queue|in\\s+queue|to\\s+queue|next)\\b"), " ")
            .replace(Regex("^(?:my|the|our|some|a|an)\\s+"), "")
            .replace(Regex("^playlist\\s+(?:called|named)?\\s*"), "")
            .replace(Regex("\\s+playlist$"), "")
            .replace(Regex("\\s+from\\s+(?:my\\s+)?library$"), "")
            .replace(Regex("\\s+"), " ")
            .trim()
        if (cleaned.isBlank()) return null
        return PlayCommand(
            query = cleaned,
            wantsPlaylist = hasPlaylistWord || hasMy,
            preferLibrary = hasPlaylistWord || hasMy,
            wantsNext = wantsNext,
            wantsShuffle = wantsShuffle,
        )
    }

    private fun normalizeMatch(s: String): String =
        s.lowercase().replace(Regex("[^a-z0-9\\s]"), " ").replace(Regex("\\s+"), " ").trim()

    suspend fun playDirect(
        query: String,
        wantsPlaylist: Boolean,
        preferLibrary: Boolean,
        conn: PlayerConnection,
        player: Player?,
        db: MusicDatabase?,
        wantsNext: Boolean = false,
        wantsShuffle: Boolean = false,
    ): String? {
        return withContext(Dispatchers.IO) {
            val normQuery = normalizeMatch(query)

            // 1. Check user's own Library & Liked Songs FIRST when asked for a playlist or "my ..."
            if (db != null && (wantsPlaylist || preferLibrary || normQuery in setOf("liked", "liked songs", "liked music", "favorites", "favourites"))) {
                if (normQuery in setOf("liked", "liked songs", "liked music", "favorites", "favourites")) {
                    val liked = db.likedSongsByCreateDateAsc().first().map { it.toMediaItem() }
                    if (liked.isNotEmpty()) {
                        withContext(Dispatchers.Main) {
                            restoreDuck(player)
                            conn.playQueue(ListQueue(title = "Liked Music", items = liked))
                        }
                        return@withContext "Playing your Liked Music (${liked.size} songs)."
                    }
                }

                val playlists = db.playlistsByCreateDateAsc().first()
                if (playlists.isNotEmpty()) {
                    val queryTokens = normQuery.split(" ").filter { it.length >= 2 }.toSet()
                    val bestMatch = playlists
                        .map { pl ->
                            val name = normalizeMatch(pl.playlist.name)
                            val plTokens = name.split(" ").filter { it.length >= 2 }.toSet()
                            val score = when {
                                name == normQuery -> 100
                                name.contains(normQuery) || normQuery.contains(name) -> 80
                                queryTokens.isNotEmpty() && plTokens.isNotEmpty() -> {
                                    val overlap = queryTokens.count { qt -> plTokens.any { pt -> pt.startsWith(qt) || qt.startsWith(pt) } }
                                    (overlap * 60) / maxOf(queryTokens.size, 1)
                                }
                                else -> 0
                            }
                            pl to score
                        }
                        .filter { it.second >= 45 }
                        .maxByOrNull { it.second }
                        ?.first

                    if (bestMatch != null) {
                        var items = db.playlistSongs(bestMatch.id).first().map { it.song.toMediaItem() }
                        val browseId = bestMatch.playlist.browseId
                        if (items.isEmpty() && !browseId.isNullOrBlank()) {
                            val page = YouTube.playlist(browseId).getOrNull()
                            items = page?.songs?.map { it.toMediaItem() }.orEmpty()
                        }
                        if (items.isNotEmpty()) {
                            withContext(Dispatchers.Main) {
                                restoreDuck(player)
                                conn.playQueue(ListQueue(title = bestMatch.playlist.name, items = items))
                            }
                            return@withContext "Playing your playlist ${bestMatch.playlist.name} (${items.size} songs)."
                        }
                    }
                }
            }

            // 2. Check YouTube Music suggestions (with spelling correction) & movie/album/playlist intent
            val sug = YouTube.searchSuggestions(query).getOrNull()
            val topQuery = sug?.queries.orEmpty().firstOrNull { it.isNotBlank() }
            val correctedQuery = if (!topQuery.isNullOrBlank() && !topQuery.equals(query, ignoreCase = true)) {
                val rw = query.lowercase().split(Regex("\\s+")).filter { it.isNotBlank() }
                val tw = topQuery.lowercase().split(Regex("\\s+")).filter { it.isNotBlank() }
                if (rw.size == tw.size && rw.indices.all { i -> rw[i] == tw[i] || (rw[i].length >= 4 && tw[i].startsWith(rw[i].take(3))) }) topQuery else query
            } else query

            val isMovieOrCollection = wantsPlaylist || Regex("\\b(movie|film|soundtrack|ost|album|songs|gaane|jukebox|mix|playlist)\\b").containsMatchIn(normQuery)
            val wantsMultiQueue = wantsPlaylist || Regex("\\b(songs|gaane|album|jukebox|mix|playlist|soundtrack)\\b").containsMatchIn(normQuery)

            if (wantsPlaylist) {
                val plSearch = YouTube.search(correctedQuery, YouTube.SearchFilter.FILTER_COMMUNITY_PLAYLIST).getOrNull()
                val pl = sug?.recommendedItems.orEmpty().filterIsInstance<PlaylistItem>().firstOrNull()
                    ?: plSearch?.items?.filterIsInstance<PlaylistItem>()?.firstOrNull()
                if (pl != null) {
                    val plPage = YouTube.playlist(pl.id).getOrNull()
                    val mediaItems = plPage?.songs?.map { it.toMediaItem() }.orEmpty()
                    if (mediaItems.isNotEmpty()) {
                        withContext(Dispatchers.Main) {
                            restoreDuck(player)
                            conn.playQueue(ListQueue(title = pl.title, items = mediaItems))
                        }
                        return@withContext "Playing playlist ${pl.title} (${mediaItems.size} songs)."
                    }
                }
            }

            if (isMovieOrCollection) {
                val sugAlbum = sug?.recommendedItems.orEmpty().filterIsInstance<AlbumItem>().firstOrNull()
                val album = sugAlbum ?: if (wantsMultiQueue) {
                    YouTube.search(correctedQuery, YouTube.SearchFilter.FILTER_ALBUM).getOrNull()
                        ?.items?.filterIsInstance<AlbumItem>()?.firstOrNull()
                } else null
                if (wantsMultiQueue && album != null) {
                    val albumPage = YouTube.album(album.browseId).getOrNull()
                    val albumItems = albumPage?.songs?.map { it.toMediaItem() }.orEmpty()
                    if (albumItems.isNotEmpty()) {
                        withContext(Dispatchers.Main) {
                            restoreDuck(player)
                            conn.playQueue(ListQueue(title = album.title, items = albumItems))
                        }
                        return@withContext "Playing ${album.title} (${albumItems.size} songs)."
                    }
                }
            }

            // 2b. Check downloaded / offline songs in MusicDatabase BEFORE going online!
            if (db != null && normQuery.isNotBlank()) {
                val downloaded = runCatching {
                    db.allSongs().first().filter { it.song.dateDownload != null }
                }.getOrDefault(emptyList())
                if (downloaded.isNotEmpty()) {
                    val qWords = normQuery.split(" ").filter { it.length >= 2 }
                    val scored = downloaded.map { s ->
                        val nt = normalizeMatch(s.song.title)
                        val na = normalizeMatch(s.artists.joinToString(" ") { it.name })
                        val full = "$nt $na".trim()
                        val score = when {
                            nt == normQuery -> 100
                            nt.startsWith(normQuery) -> 92
                            full.contains(normQuery) -> 84
                            qWords.isNotEmpty() -> {
                                val hits = qWords.count { w -> full.contains(w) }
                                (hits * 76) / qWords.size
                            }
                            else -> 0
                        }
                        s to score
                    }
                    val best = scored.maxByOrNull { it.second }
                    val onlineNow = isDeviceOnline(conn.service)
                    if (best != null && best.second >= if (onlineNow) 76 else 48) {
                        val songItem = best.first
                        withContext(Dispatchers.Main) {
                            restoreDuck(player)
                            conn.playQueue(ListQueue(title = "Offline Music", items = listOf(songItem.toMediaItem())))
                        }
                        val artistName = songItem.artists.firstOrNull()?.name.orEmpty()
                        return@withContext if (artistName.isNotBlank()) {
                            "Playing ${songItem.song.title} by $artistName from downloaded songs."
                        } else {
                            "Playing ${songItem.song.title} from downloaded songs."
                        }
                    }
                }
            }

            if (!isDeviceOnline(conn.service)) {
                return@withContext "\"$query\" is not downloaded offline. Please download it first or connect to the internet."
            }

            // 3. Direct song playback from YouTube Music (preferring Top Result from searchSummary, then suggestions & FILTER_SONG)
            val summary = YouTube.searchSummary(correctedQuery).getOrNull()
            val summarySongs = summary?.summaries.orEmpty().flatMap { it.items }.filterIsInstance<SongItem>()
            val sugSong = sug?.recommendedItems.orEmpty().filterIsInstance<SongItem>().firstOrNull()
            val songSearch = if (summarySongs.isEmpty()) YouTube.search(correctedQuery, YouTube.SearchFilter.FILTER_SONG).getOrNull() else null
            val allSongs = (summarySongs + listOfNotNull(sugSong) + songSearch?.items.orEmpty().filterIsInstance<SongItem>()).distinctBy { it.id }
            if (wantsMultiQueue && allSongs.size > 1) {
                val baseItems = allSongs.take(15).map { it.toMediaItem() }
                val mediaItems = if (wantsShuffle) baseItems.shuffled() else baseItems
                withContext(Dispatchers.Main) {
                    restoreDuck(player)
                    if (wantsNext && player?.currentMediaItem != null) {
                        player.addMediaItems(player.currentMediaItemIndex + 1, mediaItems)
                    } else {
                        conn.playQueue(ListQueue(title = correctedQuery, items = mediaItems))
                    }
                    if (wantsShuffle) player?.shuffleModeEnabled = true
                }
                val suffix = if (wantsShuffle) " (shuffled)" else ""
                return@withContext if (wantsNext && player?.currentMediaItem != null) {
                    "Queued ${mediaItems.size} songs for $correctedQuery next$suffix."
                } else {
                    "Playing ${allSongs.first().title} and ${mediaItems.size - 1} more songs for $correctedQuery$suffix."
                }
            }
            val song = allSongs.firstOrNull()
            if (song != null) {
                val item = song.toMediaItem()
                withContext(Dispatchers.Main) {
                    restoreDuck(player)
                    if (wantsNext && player?.currentMediaItem != null) {
                        player.addMediaItems(player.currentMediaItemIndex + 1, listOf(item))
                    } else {
                        conn.playQueue(YouTubeQueue(WatchEndpoint(videoId = song.id), song.toMediaMetadata()))
                    }
                    if (wantsShuffle) player?.shuffleModeEnabled = true
                }
                val artistName = song.artists.firstOrNull()?.name.orEmpty()
                return@withContext if (wantsNext && player?.currentMediaItem != null) {
                    "Queued ${song.title} next."
                } else if (artistName.isNotBlank()) {
                    "Playing ${song.title} by $artistName."
                } else {
                    "Playing ${song.title}."
                }
            }
            null
        }
    }
}
