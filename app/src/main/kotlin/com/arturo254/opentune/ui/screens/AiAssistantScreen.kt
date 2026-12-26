/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ui.screens

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import androidx.core.content.ContextCompat
import androidx.media3.common.Player
import com.arturo254.opentune.LocalDatabase
import com.arturo254.opentune.LocalPlayerConnection
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScrollableTabRow
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import com.arturo254.opentune.ai.GlobalWakeWordController
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import com.arturo254.opentune.db.entities.PlaylistEntity
import com.arturo254.opentune.db.entities.PlaylistSongMap
import com.arturo254.opentune.extensions.toMediaItem
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.SongItem
import com.arturo254.opentune.lyrics.LrcLibLyricsProvider
import com.arturo254.opentune.lyrics.NetEaseLyricsProvider
import com.arturo254.opentune.models.toMediaMetadata
import com.arturo254.opentune.playback.queues.ListQueue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.navigation.NavController
import com.arturo254.opentune.ai.AiChatMessage
import com.arturo254.opentune.ai.AiConfig
import com.arturo254.opentune.ai.AiDjResult
import com.arturo254.opentune.ai.AiLyricsResult
import com.arturo254.opentune.ai.AiModelOption
import com.arturo254.opentune.ai.AiPlaylistResult
import com.arturo254.opentune.ai.AiTrackSuggestion
import com.arturo254.opentune.ai.OpenTuneAiService
import kotlinx.coroutines.launch
import java.util.Locale

const val AiAssistantRoute = "ai_assistant"

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun AiAssistantScreen(navController: NavController) {
    val context = LocalContext.current
    val playerConnection = LocalPlayerConnection.current
    val database = LocalDatabase.current
    GlobalWakeWordController.bindConnection { playerConnection }
    GlobalWakeWordController.bindDatabase { database }
    val scope = rememberCoroutineScope()
    var config by remember { mutableStateOf(OpenTuneAiService.loadConfig(context)) }
    var selectedTab by remember { mutableIntStateOf(0) }
    var showSettings by remember { mutableStateOf(false) }

    val messages = remember { mutableStateListOf<AiChatMessage>() }
    var chatInput by remember { mutableStateOf("") }
    var isBusy by remember { mutableStateOf(false) }
    var errorText by remember { mutableStateOf<String?>(null) }

    var playlistPrompt by remember { mutableStateOf("") }
    var playlistCount by remember { mutableIntStateOf(12) }
    var playlistResult by remember { mutableStateOf<AiPlaylistResult?>(null) }

    val currentMedia = playerConnection?.player?.currentMediaItem
    val currentPlayingTitle = currentMedia?.mediaMetadata?.title?.toString().orEmpty()
    val currentPlayingArtist = currentMedia?.mediaMetadata?.artist?.toString().orEmpty()

    var lyricsTitle by remember { mutableStateOf(currentPlayingTitle) }
    var lyricsArtist by remember { mutableStateOf(currentPlayingArtist) }
    var lyricsBody by remember { mutableStateOf("") }
    var lyricsResult by remember { mutableStateOf<AiLyricsResult?>(null) }

    var djMood by remember { mutableStateOf("") }
    var djResult by remember { mutableStateOf<AiDjResult?>(null) }
    var actionStatus by remember { mutableStateOf("") }

    var tts by remember { mutableStateOf<TextToSpeech?>(null) }
    val wakeWordEnabled by GlobalWakeWordController.isEnabled.collectAsState()
    val wakeStatus by GlobalWakeWordController.statusText.collectAsState()
    var savedPlayerVolume by remember { mutableStateOf<Float?>(null) }

    fun duckMusic() {
        val player = playerConnection?.player ?: return
        if (savedPlayerVolume == null) savedPlayerVolume = player.volume
        player.volume = (savedPlayerVolume ?: 1f) * 0.22f
    }

    fun restoreMusic() {
        val player = playerConnection?.player ?: return
        savedPlayerVolume?.let { player.volume = it }
        savedPlayerVolume = null
    }

    DisposableEffect(context) {
        var engine: TextToSpeech? = null
        engine = TextToSpeech(context) { status ->
            if (status == TextToSpeech.SUCCESS) {
                engine?.language = Locale.US
            }
        }
        tts = engine
        onDispose {
            engine?.stop()
            engine?.shutdown()
            restoreMusic()
        }
    }

    fun speak(text: String) {
        if (!config.voiceReplies || text.isBlank()) return
        duckMusic()
        tts?.speak(text.take(260), TextToSpeech.QUEUE_FLUSH, null, "opentune_ai")
        Handler(Looper.getMainLooper()).postDelayed({ restoreMusic() }, 4500L)
    }

    fun queueSongDirectly(query: String) {
        val conn = playerConnection ?: return
        scope.launch {
            val song = withContext(Dispatchers.IO) {
                YouTube.search(query, YouTube.SearchFilter.FILTER_SONG)
                    .getOrNull()?.items?.filterIsInstance<SongItem>()?.firstOrNull()
            }
            if (song != null) {
                conn.addToQueue(song.toMediaItem())
                actionStatus = "Added \"${song.title}\" to queue."
                speak(actionStatus)
            } else {
                actionStatus = "Could not find \"$query\"."
            }
        }
    }

    suspend fun resolveSongsOnYt(tracks: List<AiTrackSuggestion>): List<SongItem> = withContext(Dispatchers.IO) {
        tracks.mapNotNull { t ->
            val q = "${t.title} ${t.artist}".trim()
            YouTube.search(q, YouTube.SearchFilter.FILTER_SONG)
                .getOrNull()?.items?.filterIsInstance<SongItem>()?.firstOrNull()
        }
    }

    fun playAllSuggestions(title: String, tracks: List<AiTrackSuggestion>) {
        val conn = playerConnection ?: return
        isBusy = true; actionStatus = "Matching ${tracks.size} songs on YouTube Music..."
        scope.launch {
            val songs = resolveSongsOnYt(tracks)
            if (songs.isNotEmpty()) {
                conn.playQueue(ListQueue(title = title, items = songs.map { it.toMediaItem() }))
                actionStatus = "Playing \"$title\" (${songs.size} songs)."
                speak("Playing $title.")
            } else {
                errorText = "Could not match those songs on YouTube Music."
                actionStatus = ""
            }
            isBusy = false
        }
    }

    fun addAllToQueue(tracks: List<AiTrackSuggestion>) {
        val conn = playerConnection ?: return
        isBusy = true; actionStatus = "Adding ${tracks.size} tracks to Up Next..."
        scope.launch {
            val songs = resolveSongsOnYt(tracks)
            if (songs.isNotEmpty()) {
                conn.addToQueue(songs.map { it.toMediaItem() })
                actionStatus = "Added ${songs.size} tracks to Up Next!"
                speak("Added ${songs.size} tracks to your queue.")
            } else {
                errorText = "Could not match those songs on YouTube Music."
                actionStatus = ""
            }
            isBusy = false
        }
    }

    fun saveSuggestionsAsPlaylist(title: String, tracks: List<AiTrackSuggestion>) {
        isBusy = true; actionStatus = "Resolving & saving \"$title\"..."
        scope.launch {
            val songs = resolveSongsOnYt(tracks)
            if (songs.isNotEmpty()) {
                withContext(Dispatchers.IO) {
                    val pl = PlaylistEntity(name = title.ifBlank { "OpenTune AI Mix" }, isLocal = true)
                    database.query {
                        insert(pl)
                        songs.forEachIndexed { idx, song ->
                            insert(song.toMediaMetadata())
                            insert(PlaylistSongMap(playlistId = pl.id, songId = song.id, position = idx))
                        }
                    }
                }
                actionStatus = "Saved \"$title\" (${songs.size} songs) to Library!"
                speak("Saved playlist $title.")
            } else {
                errorText = "Could not match songs to save."
                actionStatus = ""
            }
            isBusy = false
        }
    }

    fun handleLyricsAnalysis(mode: String) {
        val t = lyricsTitle.ifBlank { currentPlayingTitle }
        val a = lyricsArtist.ifBlank { currentPlayingArtist }
        if (t.isBlank() && lyricsBody.isBlank()) {
            errorText = "Play a song or enter a title / lyrics first."
            return
        }
        isBusy = true; errorText = null; actionStatus = "Fetching & analyzing lyrics..."
        scope.launch {
            var body = lyricsBody.trim()
            if (body.isBlank()) {
                body = withContext(Dispatchers.IO) {
                    val id = currentMedia?.mediaId.orEmpty()
                    val fromNetEase = NetEaseLyricsProvider.getLyrics(id, t, a, null, 0).getOrNull().orEmpty()
                    if (fromNetEase.isNotBlank()) fromNetEase
                    else LrcLibLyricsProvider.getLyrics(id, t, a, null, 0).getOrNull().orEmpty()
                }.replace(Regex("\\[\\d{1,2}:\\d{2}(?:[.:]\\d{1,3})?\\]"), "").trim()
                if (body.isNotBlank()) lyricsBody = body
            }
            if (body.isBlank()) {
                errorText = "No lyrics found automatically — paste them above."
                actionStatus = ""
                isBusy = false
                return@launch
            }
            OpenTuneAiService.analyzeLyrics(config, t, a, body, config.translateLanguage, mode)
                .onSuccess { lyricsResult = it; actionStatus = "" }
                .onFailure { errorText = it.message; actionStatus = "" }
            isBusy = false
        }
    }

    fun openTrackSearch(query: String) {
        val encoded = Uri.encode(query.trim())
        navController.navigate("search/$encoded")
    }

    fun isOnline(): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return true
        val net = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(net) ?: return false
        return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
    }

    fun playSongDirectly(query: String, wantsPlaylist: Boolean = false, preferLibrary: Boolean = wantsPlaylist) {
        val conn = playerConnection ?: run { openTrackSearch(query); return }
        GlobalWakeWordController.bindConnection { conn }
        GlobalWakeWordController.bindDatabase { database }
        scope.launch {
            val played = GlobalWakeWordController.playDirect(
                query = query,
                wantsPlaylist = wantsPlaylist,
                preferLibrary = preferLibrary,
                conn = conn,
                player = conn.player,
                db = database,
            )
            if (played != null) {
                messages.add(AiChatMessage(role = "assistant", content = played, provider = "library", model = "direct-play"))
                speak(played)
            } else {
                openTrackSearch(query)
            }
        }
    }

    val typoMap = remember {
        mapOf(
            "reusme" to "resume", "resum" to "resume", "resme" to "resume", "rsum" to "resume", "rezume" to "resume",
            "paus" to "pause", "paush" to "pause", "puse" to "pause",
            "plya" to "play", "paly" to "play", "plau" to "play",
            "nxt" to "next", "nex" to "next",
            "previos" to "previous", "previus" to "previous", "privious" to "previous",
            "shufle" to "shuffle", "shuffel" to "shuffle",
            "repaet" to "repeat", "repet" to "repeat",
            "volum" to "volume", "volme" to "volume", "valume" to "volume",
            "lyrcs" to "lyrics", "lirics" to "lyrics",
            "sng" to "song", "sonng" to "song", "trak" to "track", "musci" to "music", "msuic" to "music",
        )
    }

    fun handleLocalCommand(raw: String): String? {
        val t = raw.trim().lowercase().trimEnd('.', ',', '!', '?')
            .split(Regex("\\s+"))
            .filter { it.isNotBlank() }
            .joinToString(" ") { typoMap[it] ?: it }
            .replace(Regex("^(?:please|can you|could you|hey|ok|okay|just)\\s+"), "")
            .replace(Regex("\\s+(?:please|for me|right now|now)$"), "")
            .trim()
        val player = playerConnection?.player
        val audioMgr = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager

        GlobalWakeWordController.matchNaturalControlCommand(t, context, player, navController)?.let { return it }

        when (t) {
            "pause", "stop", "pause music", "stop music", "pause song", "pause the song" -> {
                player?.pause()
                return "Paused playback."
            }
            "resume", "continue", "unpause", "resume music", "resume song", "resume the song", "resume this song", "resume track", "resume the track", "resume the music", "continue playing", "play again" -> {
                player?.play()
                return "Resumed playback."
            }
            "next", "skip", "next song", "next track", "skip song" -> {
                player?.seekToNext()
                return "Skipped to the next song."
            }
            "previous", "prev", "back", "previous song", "last song" -> {
                player?.seekToPrevious()
                return "Went back to the previous song."
            }
            "restart", "start over", "beginning" -> {
                player?.seekTo(0L)
                return "Restarted the current song."
            }
            "shuffle", "shuffle on", "toggle shuffle" -> {
                if (player != null) {
                    val next = !player.shuffleModeEnabled
                    player.shuffleModeEnabled = next
                    return if (next) "Shuffle turned on." else "Shuffle turned off."
                }
            }
            "shuffle off" -> {
                player?.shuffleModeEnabled = false
                return "Shuffle turned off."
            }
            "repeat one", "loop song", "loop this" -> {
                player?.repeatMode = Player.REPEAT_MODE_ONE
                return "Repeat set to current song."
            }
            "repeat all", "loop queue" -> {
                player?.repeatMode = Player.REPEAT_MODE_ALL
                return "Repeat set to all songs."
            }
            "repeat off", "no repeat" -> {
                player?.repeatMode = Player.REPEAT_MODE_OFF
                return "Repeat turned off."
            }
            "mute", "mute audio" -> {
                audioMgr?.setStreamVolume(AudioManager.STREAM_MUSIC, 0, 0)
                return "Muted media volume."
            }
            "volume up" -> {
                audioMgr?.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_RAISE, 0)
                return "Turned volume up."
            }
            "volume down" -> {
                audioMgr?.adjustStreamVolume(AudioManager.STREAM_MUSIC, AudioManager.ADJUST_LOWER, 0)
                return "Turned volume down."
            }
            "what's playing", "what song is this", "current song" -> {
                val title = player?.currentMediaItem?.mediaMetadata?.title?.toString()
                return if (!title.isNullOrBlank()) "Now playing \"$title\"." else "Nothing is playing right now."
            }
            "what's next", "what is next", "next in queue" -> {
                val nextIdx = player?.nextMediaItemIndex ?: -1
                val nextTitle = if (nextIdx >= 0) player?.getMediaItemAt(nextIdx)?.mediaMetadata?.title?.toString() else null
                return if (!nextTitle.isNullOrBlank()) "Up next: \"$nextTitle\"." else "Nothing queued up next yet."
            }
        }

        Regex("^(?:skip |seek |jump )?(?:forward|ahead)\\s+(\\d+)").find(t)?.let { m ->
            val sec = (m.groupValues[1].toLongOrNull() ?: 15L).coerceIn(1L, 300L)
            if (player != null) player.seekTo((player.currentPosition + sec * 1000L).coerceAtMost(player.duration.coerceAtLeast(0L)))
            return "Skipped forward $sec seconds."
        }
        Regex("^(?:skip |seek |jump |go )?(?:back|backward|rewind)\\s+(\\d+)").find(t)?.let { m ->
            val sec = (m.groupValues[1].toLongOrNull() ?: 15L).coerceIn(1L, 300L)
            if (player != null) player.seekTo((player.currentPosition - sec * 1000L).coerceAtLeast(0L))
            return "Rewound $sec seconds."
        }
        Regex("^(?:set )?volume (?:to )?(\\d{1,3})\\s*%?$").find(t)?.let { m ->
            val pct = (m.groupValues[1].toIntOrNull() ?: 50).coerceIn(0, 100)
            if (audioMgr != null) {
                val max = audioMgr.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                audioMgr.setStreamVolume(AudioManager.STREAM_MUSIC, (max * pct) / 100, 0)
            }
            return "Volume set to $pct%."
        }

        val navMatch = Regex("^(?:open|go to|show) (home|search|playlists|liked|history|stats|settings)$").find(t)
        if (navMatch != null) {
            val view = navMatch.groupValues[1]
            val route = when (view) {
                "liked" -> "auto_playlist/liked"
                "playlists" -> "library"
                else -> view
            }
            runCatching { navController.navigate(route) }
            return "Opened $view."
        }
        GlobalWakeWordController.parsePlayCommand(t)?.let { cmd ->
            playSongDirectly(cmd.query, wantsPlaylist = cmd.wantsPlaylist, preferLibrary = cmd.preferLibrary)
            return if (cmd.wantsPlaylist) "Finding your playlist \"${cmd.query}\"..." else "Finding and playing \"${cmd.query}\"..."
        }
        return null
    }

    fun sendChat(rawText: String) {
        val text = rawText.trim()
        if (text.isEmpty() || isBusy) return
        errorText = null
        messages.add(AiChatMessage(role = "user", content = text))

        val localReply = handleLocalCommand(text)
        if (localReply != null) {
            messages.add(AiChatMessage(role = "assistant", content = localReply, provider = "offline-local", model = "instant"))
            speak(localReply)
            return
        }

        if (!isOnline()) {
            val pred = com.arturo254.opentune.ai.MiniIntentClassifier.predict(context, text)
            if (pred != null) {
                if (pred.intent == "play_song" || pred.intent == "song_search") {
                    playSongDirectly(text, wantsPlaylist = false, preferLibrary = true)
                    val offlinePlayMsg = "Searching your offline library for \"$text\"..."
                    messages.add(AiChatMessage(role = "assistant", content = offlinePlayMsg, provider = "opentune_mini", model = "opentune-mini-v2"))
                    speak(offlinePlayMsg)
                    return
                }
                if (pred.intent != "web_search") {
                    val msg = pred.reply.ifBlank { "Done!" }
                    messages.add(AiChatMessage(role = "assistant", content = msg, provider = "opentune_mini", model = "opentune-mini-v2"))
                    speak(msg)
                    pred.action?.let { act ->
                        when (act.type) {
                            "pause" -> playerConnection?.player?.pause()
                            "resume" -> playerConnection?.player?.play()
                            "next" -> playerConnection?.player?.seekToNext()
                            "previous" -> playerConnection?.player?.seekToPrevious()
                            "restart" -> playerConnection?.player?.seekTo(0L)
                            "navigate" -> if (act.view.isNotBlank()) runCatching { navController.navigate(act.view) }
                        }
                    }
                    return
                }
            }
            val offlineMsg = "Offline mode: try \"next song\", \"pause\", \"resume\", \"volume 50\", \"shuffle\", \"repeat one\", \"forward 30\"."
            messages.add(AiChatMessage(role = "assistant", content = offlineMsg, provider = "offline", model = "local"))
            speak(offlineMsg)
            return
        }

        isBusy = true
        scope.launch {
            OpenTuneAiService.chat(config, messages.toList(), currentPlayingTitle, currentPlayingArtist)
                .onSuccess { msg ->
                    val rawContent = msg.content
                    val tagPlay = Regex("\\[ACTION:PLAY\\|([^\\]]+)]", RegexOption.IGNORE_CASE).find(rawContent)?.groupValues?.getOrNull(1)?.trim()
                    val tagQueue = Regex("\\[ACTION:QUEUE\\|([^\\]]+)]", RegexOption.IGNORE_CASE).find(rawContent)?.groupValues?.getOrNull(1)?.trim()
                    val tagCmd = Regex("\\[ACTION:CMD\\|([^\\]]+)]", RegexOption.IGNORE_CASE).find(rawContent)?.groupValues?.getOrNull(1)?.trim()
                    val cleanContent = rawContent.replace(Regex("\\[ACTION:[^\\]]+]", RegexOption.IGNORE_CASE), "").trim()
                    val cleanMsg = msg.copy(content = cleanContent.ifBlank { rawContent })
                    messages.add(cleanMsg)
                    speak(cleanMsg.content)

                    val act = msg.action
                    if (act != null) {
                        when (act.type) {
                            "play_song" -> if (act.query.isNotBlank()) playSongDirectly(act.query, wantsPlaylist = false)
                            "play_playlist" -> if (act.name.isNotBlank()) playSongDirectly(act.name, wantsPlaylist = true, preferLibrary = true)
                            "pause" -> playerConnection?.player?.pause()
                            "resume" -> playerConnection?.player?.play()
                            "next" -> playerConnection?.player?.seekToNext()
                            "previous" -> playerConnection?.player?.seekToPrevious()
                            "restart" -> playerConnection?.player?.seekTo(0L)
                            "navigate" -> if (act.view.isNotBlank()) runCatching { navController.navigate(act.view) }
                        }
                    } else if (!tagCmd.isNullOrBlank()) {
                        handleLocalCommand(tagCmd)
                    } else if (!tagPlay.isNullOrBlank()) {
                        playSongDirectly(tagPlay, wantsPlaylist = false)
                    } else if (!tagQueue.isNullOrBlank()) {
                        playSongDirectly(tagQueue, wantsPlaylist = false)
                    } else {
                        val quotedPlay = Regex("(?:now\\s+)?playing\\s+\"([^\"]+)\"(?:\\s+by\\s+([^\\n.!?]+))?", RegexOption.IGNORE_CASE).find(cleanContent)
                        val qTitle = quotedPlay?.groupValues?.getOrNull(1)?.trim().orEmpty()
                        val qArtist = quotedPlay?.groupValues?.getOrNull(2)?.trim().orEmpty()
                        if (qTitle.isNotBlank()) {
                            playSongDirectly("$qTitle $qArtist".trim(), wantsPlaylist = false)
                        }
                    }
                }
                .onFailure { errorText = it.message }
            isBusy = false
        }
    }

    val voiceLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.StartActivityForResult(),
    ) { result ->
        restoreMusic()
        if (result.resultCode == Activity.RESULT_OK) {
            val spoken = result.data
                ?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                ?.firstOrNull()
                ?.trim()
            if (!spoken.isNullOrBlank()) {
                selectedTab = 0
                sendChat(spoken)
            }
        }
    }

    fun launchVoiceInput() {
        duckMusic()
        val langTag = GlobalWakeWordController.resolveSpeechLocale(context)
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, langTag)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, langTag)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
            putExtra(RecognizerIntent.EXTRA_PROMPT, "Say \"play Starboy\" or ask OpenTune AI...")
        }
        runCatching { voiceLauncher.launch(intent) }
            .onFailure {
                restoreMusic()
                errorText = "Voice input is not available on this device."
            }
    }

    val recordAudioPermLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) {
            GlobalWakeWordController.start(
                appContext = context.applicationContext,
                playerProvider = { playerConnection?.player },
                navControllerProvider = { navController },
            )
        } else {
            errorText = "Microphone permission is required for hands-free wake word."
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                navigationIcon = {
                    androidx.compose.material3.IconButton(onClick = { navController.popBackStack() }) {
                        androidx.compose.material3.Icon(
                            painter = androidx.compose.ui.res.painterResource(com.arturo254.opentune.R.drawable.arrow_back),
                            contentDescription = "Back",
                        )
                    }
                },
                title = {
                    Column {
                        Text("OpenTune AI", fontWeight = FontWeight.Bold, maxLines = 1, softWrap = false)
                        Text(
                            text = when (config.provider) {
                                "opentune_mini" -> "OpenTune Mini • Offline"
                                "pollinations" -> "Free Cloud • No Key"
                                else -> "${config.provider.uppercase()} • ${config.model}"
                            },
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.primary,
                            maxLines = 1,
                        )
                    }
                },
                actions = {
                    TextButton(
                        contentPadding = PaddingValues(horizontal = 6.dp),
                        onClick = {
                            val isMini = config.provider == "opentune_mini"
                            val next = config.copy(
                                provider = if (isMini) "pollinations" else "opentune_mini",
                                model = if (isMini) "openai-fast" else "opentune-mini-v1",
                            )
                            OpenTuneAiService.saveConfig(context, next)
                            config = next
                        },
                    ) {
                        Text(if (config.provider == "opentune_mini") "Mini" else "Cloud")
                    }
                    TextButton(
                        onClick = {
                            if (wakeWordEnabled) {
                                GlobalWakeWordController.stop(playerConnection?.player, context)
                            } else {
                                val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
                                if (granted) {
                                    GlobalWakeWordController.start(
                                        appContext = context.applicationContext,
                                        playerProvider = { playerConnection?.player },
                                        navControllerProvider = { navController },
                                    )
                                } else {
                                    recordAudioPermLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                }
                            }
                        },
                    ) {
                        Text(if (wakeWordEnabled) "Wake On" else "Wake Off")
                    }
                    TextButton(
                        onClick = {
                            val next = config.copy(voiceReplies = !config.voiceReplies)
                            OpenTuneAiService.saveConfig(context, next)
                            config = next
                        },
                    ) {
                        Text(if (config.voiceReplies) "Voice On" else "Voice Off")
                    }
                    TextButton(onClick = { showSettings = true }) {
                        Text("Settings")
                    }
                },
            )
        },
    ) { padding ->
        val imeVisible = WindowInsets.ime.getBottom(LocalDensity.current) > 0
        val miniPlayerBottomPad = if (imeVisible) 8.dp else if (currentMedia != null) 92.dp else 12.dp
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .imePadding()
                .padding(bottom = miniPlayerBottomPad),
        ) {
            val tabs = listOf("Chat", "Playlist", "Lyrics AI", "AI DJ")
            androidx.compose.material3.Surface(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                shape = RoundedCornerShape(999.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHigh,
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(4.dp),
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    tabs.forEachIndexed { idx, label ->
                        val active = selectedTab == idx
                        androidx.compose.material3.Surface(
                            modifier = Modifier.weight(1f),
                            shape = RoundedCornerShape(999.dp),
                            color = if (active) MaterialTheme.colorScheme.primaryContainer else androidx.compose.ui.graphics.Color.Transparent,
                            onClick = { selectedTab = idx; errorText = null },
                        ) {
                            Text(
                                text = label,
                                modifier = Modifier.padding(vertical = 8.dp),
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                                style = MaterialTheme.typography.labelMedium,
                                fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
                                color = if (active) MaterialTheme.colorScheme.onPrimaryContainer else MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                            )
                        }
                    }
                }
            }

            if (wakeStatus.isNotBlank()) {
                androidx.compose.material3.Surface(
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp),
                    shape = RoundedCornerShape(999.dp),
                    color = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.45f),
                ) {
                    Text(
                        text = wakeStatus,
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
            }

            if (actionStatus.isNotBlank()) {
                Text(
                    text = actionStatus,
                    modifier = Modifier.padding(horizontal = 14.dp, vertical = 4.dp),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.secondary,
                )
            }

            errorText?.let { err ->
                Card(
                    modifier = Modifier.fillMaxWidth().padding(12.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.errorContainer),
                ) {
                    Text(
                        text = err,
                        modifier = Modifier.padding(12.dp),
                        color = MaterialTheme.colorScheme.onErrorContainer,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }

            when (selectedTab) {
                0 -> {
                    LazyColumn(
                        modifier = Modifier.weight(1f).fillMaxWidth().padding(horizontal = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        if (messages.isEmpty()) {
                            item {
                                Column(
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 20.dp),
                                    verticalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    Text("Ask or speak to OpenTune AI", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                                    Text(
                                        "Tap Mic to speak commands like \"play Starboy\" or ask for mood recommendations.",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        listOf(
                                            "next song",
                                            "shuffle",
                                            "volume 50",
                                            "repeat one",
                                            "what's next",
                                            "Late night rainy drive lo-fi",
                                        ).forEach { chip ->
                                            FilterChip(
                                                selected = false,
                                                onClick = { sendChat(chip) },
                                                label = { Text(chip) },
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        items(messages) { msg ->
                            Card(
                                modifier = Modifier.fillMaxWidth(),
                                colors = CardDefaults.cardColors(
                                    containerColor = if (msg.role == "user") {
                                        MaterialTheme.colorScheme.primaryContainer
                                    } else {
                                        MaterialTheme.colorScheme.surfaceContainerHigh
                                    },
                                ),
                                shape = RoundedCornerShape(16.dp),
                            ) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(msg.content, style = MaterialTheme.typography.bodyMedium)
                                    if (msg.tracks.isNotEmpty()) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            horizontalArrangement = Arrangement.SpaceBetween,
                                            verticalAlignment = Alignment.CenterVertically,
                                        ) {
                                            Text(
                                                msg.playlistTitle.ifBlank { "Suggested Tracks" },
                                                style = MaterialTheme.typography.labelMedium,
                                                fontWeight = FontWeight.Bold,
                                                color = MaterialTheme.colorScheme.primary,
                                            )
                                            TextButton(
                                                onClick = { saveSuggestionsAsPlaylist(msg.playlistTitle.ifBlank { "OpenTune AI Mix" }, msg.tracks) },
                                            ) { Text("Save Playlist") }
                                        }
                                        msg.tracks.forEach { t ->
                                            TrackSuggestionRow(
                                                track = t,
                                                onPlay = { playSongDirectly("${t.title} ${t.artist}") },
                                                onQueue = { queueSongDirectly("${t.title} ${t.artist}") },
                                            )
                                        }
                                    }
                                    if (msg.provider.isNotBlank()) {
                                        Text(
                                            "${msg.provider} • ${msg.model}",
                                            style = MaterialTheme.typography.labelSmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                    }
                                }
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        OutlinedButton(onClick = { launchVoiceInput() }) {
                            Text("Mic")
                        }
                        OutlinedTextField(
                            value = chatInput,
                            onValueChange = { chatInput = it },
                            placeholder = { Text("Ask or say \"play...\"") },
                            modifier = Modifier.weight(1f),
                            singleLine = true,
                        )
                        Button(
                            enabled = !isBusy && chatInput.isNotBlank(),
                            onClick = {
                                val text = chatInput
                                chatInput = ""
                                sendChat(text)
                            },
                        ) {
                            if (isBusy) CircularProgressIndicator(modifier = Modifier.height(16.dp), strokeWidth = 2.dp) else Text("Send")
                        }
                    }
                }

                1 -> {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize().padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        item {
                            OutlinedTextField(
                                value = playlistPrompt,
                                onValueChange = { playlistPrompt = it },
                                label = { Text("Describe your playlist vibe") },
                                modifier = Modifier.fillMaxWidth(),
                                minLines = 3,
                            )
                            Spacer(Modifier.height(6.dp))
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                listOf(8, 12, 16, 20).forEach { cnt ->
                                    FilterChip(
                                        selected = playlistCount == cnt,
                                        onClick = { playlistCount = cnt },
                                        label = { Text("$cnt songs") },
                                    )
                                }
                            }
                            Spacer(Modifier.height(8.dp))
                            Button(
                                enabled = !isBusy && playlistPrompt.isNotBlank(),
                                onClick = {
                                    isBusy = true; errorText = null
                                    scope.launch {
                                        OpenTuneAiService.generatePlaylist(config, playlistPrompt, playlistCount)
                                            .onSuccess { playlistResult = it }
                                            .onFailure { errorText = it.message }
                                        isBusy = false
                                    }
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(if (isBusy) "Curating..." else "Generate Playlist ($playlistCount songs)")
                            }
                        }
                        playlistResult?.let { pl ->
                            item {
                                Text(pl.title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                                Text(pl.description, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Spacer(Modifier.height(6.dp))
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Button(onClick = { playAllSuggestions(pl.title, pl.tracks) }) { Text("Play All") }
                                    OutlinedButton(onClick = { saveSuggestionsAsPlaylist(pl.title, pl.tracks) }) { Text("Save Playlist") }
                                }
                            }
                            items(pl.tracks) { t ->
                                TrackSuggestionRow(
                                    track = t,
                                    onPlay = { playSongDirectly("${t.title} ${t.artist}") },
                                    onQueue = { queueSongDirectly("${t.title} ${t.artist}") },
                                )
                            }
                        }
                    }
                }

                2 -> {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize().padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        item {
                            if (currentPlayingTitle.isNotBlank()) {
                                Card(modifier = Modifier.fillMaxWidth()) {
                                    Text(
                                        text = "Now Playing: $currentPlayingTitle${if (currentPlayingArtist.isNotBlank()) " — $currentPlayingArtist" else ""} (leave lyrics blank to auto-fetch)",
                                        modifier = Modifier.padding(10.dp),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                }
                                Spacer(Modifier.height(6.dp))
                            }
                            OutlinedTextField(value = lyricsTitle, onValueChange = { lyricsTitle = it }, label = { Text("Song Title (auto-detected)") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                            Spacer(Modifier.height(6.dp))
                            OutlinedTextField(value = lyricsArtist, onValueChange = { lyricsArtist = it }, label = { Text("Artist") }, modifier = Modifier.fillMaxWidth(), singleLine = true)
                            Spacer(Modifier.height(6.dp))
                            OutlinedTextField(value = lyricsBody, onValueChange = { lyricsBody = it }, label = { Text("Lyrics (optional — auto-fetched)") }, modifier = Modifier.fillMaxWidth(), minLines = 3)
                            Spacer(Modifier.height(8.dp))
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OutlinedButton(enabled = !isBusy, onClick = { handleLyricsAnalysis("explain") }) { Text("Explain") }
                                OutlinedButton(enabled = !isBusy, onClick = { handleLyricsAnalysis("translate") }) { Text("Translate (${config.translateLanguage})") }
                                Button(enabled = !isBusy, onClick = { handleLyricsAnalysis("both") }) { Text(if (isBusy) "Analyzing..." else "Both") }
                            }
                        }
                        lyricsResult?.let { res ->
                            item {
                                Card(modifier = Modifier.fillMaxWidth()) {
                                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                        if (res.mood.isNotBlank()) Text("Mood: ${res.mood}", color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.SemiBold)
                                        if (res.meaning.isNotBlank()) {
                                            Text("Meaning", fontWeight = FontWeight.Bold)
                                            Text(res.meaning, style = MaterialTheme.typography.bodyMedium)
                                        }
                                        if (res.translation.isNotBlank()) {
                                            Text("Translation (${config.translateLanguage})", fontWeight = FontWeight.Bold)
                                            Text(res.translation, style = MaterialTheme.typography.bodyMedium)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                3 -> {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize().padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        item {
                            if (currentPlayingTitle.isNotBlank()) {
                                Text(
                                    "Mixing from: $currentPlayingTitle${if (currentPlayingArtist.isNotBlank()) " — $currentPlayingArtist" else ""}",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MaterialTheme.colorScheme.primary,
                                )
                                Spacer(Modifier.height(6.dp))
                            }
                            OutlinedTextField(
                                value = djMood,
                                onValueChange = { djMood = it },
                                label = { Text("DJ Vibe / Transition Mood") },
                                placeholder = { Text("e.g., build energy, chill acoustic...") },
                                modifier = Modifier.fillMaxWidth(),
                                singleLine = true,
                            )
                            Spacer(Modifier.height(8.dp))
                            Button(
                                enabled = !isBusy,
                                onClick = {
                                    isBusy = true; errorText = null
                                    scope.launch {
                                        OpenTuneAiService.aiDjQueue(config, currentPlayingTitle.ifBlank { null }, currentPlayingArtist.ifBlank { null }, djMood, 6)
                                            .onSuccess { djResult = it }
                                            .onFailure { errorText = it.message }
                                        isBusy = false
                                    }
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(if (isBusy) "Mixing..." else "Mix Next Set")
                            }
                        }
                        djResult?.let { dj ->
                            item {
                                Text("AI DJ Set", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                                Text(dj.djIntro, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Spacer(Modifier.height(6.dp))
                                Button(onClick = { addAllToQueue(dj.tracks) }) { Text("Add All to Up Next") }
                            }
                            items(dj.tracks) { t ->
                                TrackSuggestionRow(
                                    track = t,
                                    onPlay = { playSongDirectly("${t.title} ${t.artist}") },
                                    onQueue = { queueSongDirectly("${t.title} ${t.artist}") },
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (showSettings) {
        AiSettingsDialog(
            initial = config,
            onDismiss = { showSettings = false },
            onSave = {
                OpenTuneAiService.saveConfig(context, it)
                config = it
                showSettings = false
                if (it.wakeWordEnabled) {
                    GlobalWakeWordController.restartWithPreferredEngine(
                        context.applicationContext,
                        playerProvider = { playerConnection?.player },
                        navControllerProvider = { navController },
                    )
                }
            },
        )
    }
}

@Composable
private fun TrackSuggestionRow(
    track: AiTrackSuggestion,
    onPlay: () -> Unit,
    onQueue: () -> Unit = {},
) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainer),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(track.title, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodyMedium)
                Text(
                    text = listOfNotNull(track.artist.ifBlank { null }, track.reason.ifBlank { null }).joinToString(" • "),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            TextButton(onClick = onQueue) { Text("+ Queue") }
            OutlinedButton(onClick = onPlay) { Text("Play") }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun AiSettingsDialog(
    initial: AiConfig,
    onDismiss: () -> Unit,
    onSave: (AiConfig) -> Unit,
) {
    val scope = rememberCoroutineScope()
    val uriHandler = LocalUriHandler.current
    var provider by remember { mutableStateOf(initial.provider) }
    var model by remember { mutableStateOf(initial.model) }
    var apiKey by remember { mutableStateOf(initial.apiKey) }
    var endpoint by remember { mutableStateOf(initial.customEndpoint) }
    var lang by remember { mutableStateOf(initial.translateLanguage) }
    var wakePhrase by remember { mutableStateOf(initial.wakePhrase) }
    var wakeAliases by remember { mutableStateOf(initial.wakeAliases) }
    var isEnrollingWake by remember { mutableStateOf(false) }
    var enrollStatus by remember { mutableStateOf("") }
    var speechLang by remember { mutableStateOf(initial.speechLanguage) }
    var preferredMicId by remember { mutableStateOf(initial.preferredMicId) }
    var testStatus by remember { mutableStateOf("") }
    var fetchedModels by remember { mutableStateOf<List<AiModelOption>>(emptyList()) }
    var modelMenuExpanded by remember { mutableStateOf(false) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("OpenTune AI Settings") },
        text = {
            Column(
                modifier = Modifier.heightIn(max = 460.dp).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    OpenTuneAiService.PROVIDERS.forEach { p ->
                        FilterChip(
                            selected = provider == p.id,
                            onClick = {
                                provider = p.id
                                model = p.defaultModel
                                fetchedModels = emptyList()
                            },
                            label = { Text(p.id.replaceFirstChar(Char::uppercase)) },
                        )
                    }
                }
                OutlinedTextField(
                    value = model,
                    onValueChange = { model = it },
                    label = { Text("Model") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                if (fetchedModels.isNotEmpty()) {
                    ExposedDropdownMenuBox(
                        expanded = modelMenuExpanded,
                        onExpandedChange = { modelMenuExpanded = it },
                    ) {
                        OutlinedTextField(
                            value = fetchedModels.find { it.id == model }?.label ?: model,
                            onValueChange = {},
                            readOnly = true,
                            label = { Text("Fetched Models") },
                            trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded = modelMenuExpanded) },
                            modifier = Modifier.menuAnchor().fillMaxWidth(),
                        )
                        ExposedDropdownMenu(
                            expanded = modelMenuExpanded,
                            onDismissRequest = { modelMenuExpanded = false },
                        ) {
                            fetchedModels.forEach { opt ->
                                DropdownMenuItem(
                                    text = { Text(opt.label) },
                                    onClick = {
                                        model = opt.id
                                        modelMenuExpanded = false
                                    },
                                )
                            }
                        }
                    }
                }
                if (provider != "pollinations" && provider != "opentune_mini") {
                    OutlinedTextField(
                        value = apiKey,
                        onValueChange = { apiKey = it },
                        label = { Text("API Key (Free Tier)") },
                        visualTransformation = PasswordVisualTransformation(),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                if (provider == "custom") {
                    OutlinedTextField(
                        value = endpoint,
                        onValueChange = { endpoint = it },
                        label = { Text("Custom Endpoint URL") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                OutlinedTextField(
                    value = lang,
                    onValueChange = { lang = it },
                    label = { Text("Translation Language") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("English", "Hindi", "Hinglish", "Spanish", "Japanese", "Korean").forEach { l ->
                        FilterChip(selected = lang == l, onClick = { lang = l }, label = { Text(l) })
                    }
                }
                OutlinedTextField(
                    value = wakePhrase,
                    onValueChange = { wakePhrase = it },
                    label = { Text("Voice Wake Phrase") },
                    placeholder = { Text("hey opentune") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                val enrollCtx = androidx.compose.ui.platform.LocalContext.current
                val enrollPermLauncher = rememberLauncherForActivityResult(
                    contract = ActivityResultContracts.RequestPermission(),
                ) { granted ->
                    enrollStatus = if (granted) {
                        "Microphone permission granted — tap Record Voice now."
                    } else {
                        "Microphone permission is required to record your voice."
                    }
                }
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("Train My Voice Wake Word", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                                Text(
                                    "Record your own voice (even low/helmet voice) so wake-up recognizes you faster.",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            OutlinedButton(
                                enabled = !isEnrollingWake,
                                onClick = {
                                    val hasMic = ContextCompat.checkSelfPermission(enrollCtx, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
                                    if (!hasMic) {
                                        enrollStatus = "Please grant Microphone permission first, then tap Record Voice again."
                                        enrollPermLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                        return@OutlinedButton
                                    }
                                    isEnrollingWake = true
                                    enrollStatus = "Listening for 3.5s — say \"$wakePhrase\"..."
                                    scope.launch {
                                        GlobalWakeWordController.enrollWakeSample(enrollCtx)
                                            .onSuccess { heard ->
                                                val clean = heard.trim().lowercase()
                                                if (clean.length >= 3) {
                                                    wakeAliases = wakeAliases + clean
                                                    val updated = OpenTuneAiService.loadConfig(enrollCtx).copy(wakeAliases = wakeAliases)
                                                    OpenTuneAiService.saveConfig(enrollCtx, updated)
                                                    GlobalWakeWordController.refreshWakeAliases(enrollCtx)
                                                    enrollStatus = "Added \"$clean\" to your voice wake aliases!"
                                                } else {
                                                    enrollStatus = "Too short (\"$clean\"). Try again."
                                                }
                                            }
                                            .onFailure { err ->
                                                enrollStatus = err.message ?: "Voice capture failed"
                                            }
                                        isEnrollingWake = false
                                    }
                                },
                            ) {
                                Text(if (isEnrollingWake) "Listening..." else "Record Voice")
                            }
                        }
                        if (enrollStatus.isNotBlank()) {
                            Text(enrollStatus, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                        }
                        if (wakeAliases.isNotEmpty()) {
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                wakeAliases.forEach { alias ->
                                    FilterChip(
                                        selected = true,
                                        onClick = { wakeAliases = wakeAliases - alias },
                                        label = { Text("$alias ×") },
                                    )
                                }
                            }
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(
                        onClick = {
                            testStatus = "Fetching models..."
                            scope.launch {
                                OpenTuneAiService.listModels(AiConfig(provider, model, apiKey, endpoint, lang))
                                    .onSuccess { list ->
                                        fetchedModels = list
                                        if (list.isNotEmpty() && list.none { it.id == model }) model = list.first().id
                                        testStatus = "Loaded ${list.size} models!"
                                    }
                                    .onFailure { testStatus = "Fetch failed: ${it.message}" }
                            }
                        },
                    ) { Text("Fetch Models") }
                    TextButton(
                        onClick = {
                            testStatus = "Testing..."
                            scope.launch {
                                OpenTuneAiService.testConnection(AiConfig(provider, model, apiKey, endpoint, lang))
                                    .onSuccess { testStatus = it }
                                    .onFailure { testStatus = "Failed: ${it.message}" }
                            }
                        },
                    ) { Text("Test") }
                }
                if (testStatus.isNotBlank()) {
                    Text(testStatus, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                }
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Get a FREE API Key:", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                        Text(
                            "Recommended free Gemini model: gemini-3.1-flash-lite-preview",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.primary,
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            TextButton(onClick = { uriHandler.openUri("https://console.groq.com/keys") }) { Text("Groq") }
                            TextButton(onClick = { uriHandler.openUri("https://aistudio.google.com/apikey") }) { Text("Gemini") }
                            TextButton(onClick = { uriHandler.openUri("https://openrouter.ai/keys") }) { Text("OpenRouter") }
                        }
                    }
                }
                val ctx = androidx.compose.ui.platform.LocalContext.current
                var miniInstalled by remember { mutableStateOf(OpenTuneAiService.isMiniModelInstalled(ctx)) }
                var miniBusy by remember { mutableStateOf(false) }
                val dlState by com.arturo254.opentune.ai.OfflineSpeechModelManager.downloadState.collectAsState()
                val installedPacks by com.arturo254.opentune.ai.OfflineSpeechModelManager.installedIds.collectAsState()
                val micOptions by com.arturo254.opentune.ai.MicDeviceManager.availableMics.collectAsState()
                val activeMicLabel by com.arturo254.opentune.ai.MicDeviceManager.activeMicLabel.collectAsState()
                androidx.compose.runtime.LaunchedEffect(preferredMicId) {
                    miniInstalled = OpenTuneAiService.isMiniModelInstalled(ctx)
                    com.arturo254.opentune.ai.OfflineSpeechModelManager.refreshInstalled(ctx)
                    com.arturo254.opentune.ai.MicDeviceManager.refreshMics(ctx, preferredMicId)
                }
                Card(modifier = Modifier.fillMaxWidth()) {
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(10.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text("OpenTune Mini (Instant Engine)", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                            Text(
                                text = if (miniInstalled) "Instant command model cached offline" else "Cache instant command dataset (0.2 MB)",
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        TextButton(
                            enabled = !miniBusy,
                            onClick = {
                                if (miniInstalled) {
                                    OpenTuneAiService.deleteMiniModel(ctx)
                                    miniInstalled = false
                                } else {
                                    miniBusy = true
                                    scope.launch {
                                        OpenTuneAiService.downloadMiniModel(ctx)
                                        miniInstalled = OpenTuneAiService.isMiniModelInstalled(ctx)
                                        miniBusy = false
                                    }
                                }
                            },
                        ) {
                            Text(if (miniBusy) "..." else if (miniInstalled) "Delete" else "Download")
                        }
                    }
                }
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text("Microphone Input", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                            TextButton(onClick = { com.arturo254.opentune.ai.MicDeviceManager.refreshMics(ctx, preferredMicId) }) {
                                Text("Refresh")
                            }
                        }
                        Text(
                            text = "Active Mic: $activeMicLabel",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.primary,
                        )
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            micOptions.forEach { mic ->
                                FilterChip(
                                    selected = preferredMicId == mic.id,
                                    onClick = {
                                        preferredMicId = mic.id
                                        com.arturo254.opentune.ai.MicDeviceManager.applyPreferredMic(ctx, mic.id)
                                    },
                                    label = { Text(mic.label) },
                                )
                            }
                        }
                    }
                }
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("In-App Offline Voice Models (No Google Needed)", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                        Text(
                            "Select language for offline \"hey opentune\" wake word & commands:",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            listOf("auto" to "Auto", "en-in" to "Hinglish", "en" to "English", "hi" to "Hindi").forEach { (id, label) ->
                                FilterChip(selected = speechLang == id, onClick = { speechLang = id }, label = { Text(label) })
                            }
                        }
                        com.arturo254.opentune.ai.OfflineSpeechModelManager.PACKS.forEach { pack ->
                            val isInstalled = pack.id in installedPacks
                            val isDownloading = dlState.packId == pack.id
                            Column(modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(pack.label, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
                                        Text("${pack.subtitle} (~${pack.approxSizeMb} MB)", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                    if (isInstalled) {
                                        TextButton(onClick = { com.arturo254.opentune.ai.OfflineSpeechModelManager.deletePack(ctx, pack.id) }) {
                                            Text("Delete")
                                        }
                                    } else {
                                        OutlinedButton(
                                            enabled = dlState.packId == null,
                                            onClick = {
                                                scope.launch {
                                                    com.arturo254.opentune.ai.OfflineSpeechModelManager.downloadPack(ctx, pack)
                                                }
                                            },
                                        ) { Text(if (isDownloading) "${dlState.progress}%" else "Download") }
                                    }
                                }
                                if (isDownloading) {
                                    androidx.compose.material3.LinearProgressIndicator(
                                        progress = { (dlState.progress / 100f).coerceIn(0f, 1f) },
                                        modifier = Modifier.fillMaxWidth(),
                                    )
                                }
                            }
                        }
                        if (dlState.status.isNotBlank()) {
                            Text(dlState.status, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                        }
                        dlState.error?.let { err ->
                            Text("Error: $err", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.error)
                        }
                        TextButton(
                            onClick = { openOfflineSpeechPackSettings(ctx) },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text("Open Google Offline Speech Settings (Optional)")
                        }
                    }
                }
            }
        },
        confirmButton = {
            Button(onClick = {
                val nextCfg = AiConfig(provider, model, apiKey, endpoint, lang, initial.voiceReplies, wakePhrase, initial.wakeWordEnabled, speechLang, preferredMicId, wakeAliases)
                onSave(nextCfg)
            }) {
                Text("Save")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        },
    )
}

private fun openOfflineSpeechPackSettings(context: Context) {
    val candidates = listOf(
        // Google App -> Offline speech recognition download screen
        Intent().setClassName(
            "com.google.android.googlequicksearchbox",
            "com.google.android.voicesearch.greco3.languagepack.InstallActivity",
        ),
        // Android Voice Input Settings (OnePlus / OxygenOS 11+)
        Intent(android.provider.Settings.ACTION_VOICE_INPUT_SETTINGS),
        // Fallback: General Language & Input Settings
        Intent(android.provider.Settings.ACTION_INPUT_METHOD_SETTINGS),
        Intent(android.provider.Settings.ACTION_SETTINGS),
    )
    for (intent in candidates) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val launched = runCatching { context.startActivity(intent) }.isSuccess
        if (launched) return
    }
}
