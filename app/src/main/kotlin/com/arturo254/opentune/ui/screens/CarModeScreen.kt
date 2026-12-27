/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ui.screens

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.speech.RecognizerIntent
import android.view.View
import android.view.ViewGroup
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.Player
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.arturo254.opentune.LocalDatabase
import com.arturo254.opentune.LocalPlayerConnection
import com.arturo254.opentune.R
import com.arturo254.opentune.ai.AiChatMessage
import com.arturo254.opentune.ai.OpenTuneAiService
import com.arturo254.opentune.constants.SongSortType
import com.arturo254.opentune.db.entities.Playlist
import com.arturo254.opentune.db.entities.Song
import com.arturo254.opentune.extensions.toMediaItem
import com.arturo254.opentune.extensions.toggleRepeatMode
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.PlaylistItem
import com.arturo254.opentune.innertube.models.SongItem
import com.arturo254.opentune.models.toMediaMetadata
import com.arturo254.opentune.playback.queues.ListQueue
import com.arturo254.opentune.playback.queues.YouTubeQueue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

const val CarModeRoute = "car_mode"

private enum class CarTab(val label: String, val iconRes: Int) {
    HOME("Home", R.drawable.home_filled),
    SEARCH("Search", R.drawable.search),
    SONGS("Songs", R.drawable.music_note),
    PLAYLISTS("Playlists", R.drawable.queue_music),
    VIDEO("Video", R.drawable.slow_motion_video),
    AI("AI", R.drawable.auto_awesome),
}

private enum class CarSearchFilter(val label: String) {
    SONGS("Songs"),
    VIDEOS("Videos"),
    PLAYLISTS("Playlists"),
}

@Composable
fun CarModeScreen(navController: NavController) {
    val context = LocalContext.current
    val database = LocalDatabase.current
    val playerConnection = LocalPlayerConnection.current
    val scope = rememberCoroutineScope()

    val mediaMetadata by playerConnection?.mediaMetadata?.collectAsState()
        ?: remember { mutableStateOf(null) }
    val isPlaying by playerConnection?.isPlaying?.collectAsState()
        ?: remember { mutableStateOf(false) }

    var activeTab by remember { mutableStateOf(CarTab.HOME) }
    var showInlineVideo by remember { mutableStateOf(false) }
    var isVideoFullscreen by remember { mutableStateOf(false) }
    var activeVideoId by remember { mutableStateOf<String?>(null) }
    var activeVideoTitle by remember { mutableStateOf("") }
    var videoMatches by remember { mutableStateOf<List<SongItem>>(emptyList()) }
    var isVideoLoading by remember { mutableStateOf(false) }

    var searchQuery by remember { mutableStateOf("") }
    var searchFilter by remember { mutableStateOf(CarSearchFilter.SONGS) }
    var isSearching by remember { mutableStateOf(false) }
    var songResults by remember { mutableStateOf<List<SongItem>>(emptyList()) }
    var videoResults by remember { mutableStateOf<List<SongItem>>(emptyList()) }
    var playlistResults by remember { mutableStateOf<List<PlaylistItem>>(emptyList()) }

    val allSongs by database.songs(SongSortType.CREATE_DATE, descending = true)
        .collectAsState(initial = emptyList())
    val likedSongs by database.likedSongs(SongSortType.CREATE_DATE, descending = true)
        .collectAsState(initial = emptyList())
    val playlists by database.playlistsByCreateDateAsc()
        .collectAsState(initial = emptyList())
    val recentEvents by database.events()
        .collectAsState(initial = emptyList())

    var selectedPlaylist by remember { mutableStateOf<Playlist?>(null) }
    var selectedPlaylistSongs by remember { mutableStateOf<List<Song>>(emptyList()) }
    var selectedOnlinePlaylist by remember { mutableStateOf<PlaylistItem?>(null) }
    var selectedOnlinePlaylistSongs by remember { mutableStateOf<List<SongItem>>(emptyList()) }

    // AI state
    val aiMessages = remember { mutableStateListOf<AiChatMessage>() }
    var aiPrompt by remember { mutableStateOf("") }
    var isAiBusy by remember { mutableStateOf(false) }

    // Playback position tracking
    var currentPosMs by remember { mutableLongStateOf(0L) }
    var durationMs by remember { mutableLongStateOf(0L) }
    var shuffleEnabled by remember { mutableStateOf(false) }
    var repeatMode by remember { mutableStateOf(Player.REPEAT_MODE_OFF) }

    LaunchedEffect(playerConnection) {
        while (true) {
            val player = playerConnection?.player
            if (player != null) {
                currentPosMs = player.currentPosition.coerceAtLeast(0L)
                durationMs = player.duration.coerceAtLeast(0L)
                shuffleEnabled = player.shuffleModeEnabled
                repeatMode = player.repeatMode
            }
            delay(500)
        }
    }

    fun playLocalSongs(songs: List<Song>, startIndex: Int = 0, title: String = "Car Queue") {
        if (songs.isEmpty()) return
        showInlineVideo = false
        isVideoFullscreen = false
        playerConnection?.playQueue(
            ListQueue(
                title = title,
                items = songs.map { it.toMediaItem() },
                startIndex = startIndex.coerceIn(0, songs.lastIndex),
            )
        )
    }

    fun playOnlineSong(song: SongItem) {
        showInlineVideo = false
        isVideoFullscreen = false
        playerConnection?.playQueue(YouTubeQueue.radio(song.toMediaMetadata()))
    }

    fun playVideoForItem(videoId: String, title: String) {
        activeVideoId = videoId
        activeVideoTitle = title
        showInlineVideo = true
        playerConnection?.player?.pause()
    }

    fun findAndPlayVideoForCurrentSong() {
        val title = mediaMetadata?.title?.toString().orEmpty()
        val artist = mediaMetadata?.artists?.joinToString { it.name }.orEmpty()
        val query = if (title.isNotBlank()) "$title $artist official music video".trim() else "trending music videos"
        isVideoLoading = true
        scope.launch {
            val items = withContext(Dispatchers.IO) {
                runCatching {
                    YouTube.search(query, YouTube.SearchFilter.FILTER_VIDEO).getOrNull()
                        ?.items
                        ?.filterIsInstance<SongItem>()
                        .orEmpty()
                }.getOrDefault(emptyList())
            }
            videoMatches = items
            if (items.isNotEmpty() && activeVideoId == null) {
                playVideoForItem(items.first().id, items.first().title)
            }
            isVideoLoading = false
        }
    }

    fun runSearch(query: String) {
        val q = query.trim()
        if (q.isBlank()) return
        isSearching = true
        scope.launch {
            withContext(Dispatchers.IO) {
                when (searchFilter) {
                    CarSearchFilter.SONGS -> {
                        val res = runCatching {
                            YouTube.search(q, YouTube.SearchFilter.FILTER_SONG).getOrNull()
                                ?.items
                                ?.filterIsInstance<SongItem>()
                                .orEmpty()
                        }.getOrDefault(emptyList())
                        songResults = res
                    }

                    CarSearchFilter.VIDEOS -> {
                        val res = runCatching {
                            YouTube.search(q, YouTube.SearchFilter.FILTER_VIDEO).getOrNull()
                                ?.items
                                ?.filterIsInstance<SongItem>()
                                .orEmpty()
                        }.getOrDefault(emptyList())
                        videoResults = res
                    }

                    CarSearchFilter.PLAYLISTS -> {
                        val res = runCatching {
                            YouTube.search(q, YouTube.SearchFilter.FILTER_COMMUNITY_PLAYLIST).getOrNull()
                                ?.items
                                ?.filterIsInstance<PlaylistItem>()
                                .orEmpty()
                        }.getOrDefault(emptyList())
                        playlistResults = res
                    }
                }
            }
            isSearching = false
        }
    }

    fun sendAiQuery(prompt: String) {
        val q = prompt.trim()
        if (q.isBlank() || isAiBusy) return
        aiMessages += AiChatMessage(role = "user", content = q)
        aiPrompt = ""
        isAiBusy = true
        scope.launch {
            val config = OpenTuneAiService.loadConfig(context)
            val result = OpenTuneAiService.chat(
                config = config,
                history = aiMessages.toList(),
                currentSongTitle = mediaMetadata?.title,
                currentSongArtist = mediaMetadata?.artists?.joinToString { it.name },
            )
            result.onSuccess { reply ->
                aiMessages += reply
                val action = reply.action
                if (action != null && (action.type == "play_song" || action.type == "search_and_play") && action.query.isNotBlank()) {
                    val found = withContext(Dispatchers.IO) {
                        runCatching {
                            YouTube.search(action.query, YouTube.SearchFilter.FILTER_SONG).getOrNull()
                                ?.items
                                ?.filterIsInstance<SongItem>()
                                ?.firstOrNull()
                        }.getOrNull()
                    }
                    if (found != null) {
                        playOnlineSong(found)
                    }
                } else if (reply.tracks.isNotEmpty() && q.contains("play", ignoreCase = true)) {
                    val first = reply.tracks.first()
                    val found = withContext(Dispatchers.IO) {
                        runCatching {
                            YouTube.search("${first.title} ${first.artist}", YouTube.SearchFilter.FILTER_SONG)
                                .getOrNull()
                                ?.items
                                ?.filterIsInstance<SongItem>()
                                ?.firstOrNull()
                        }.getOrNull()
                    }
                    if (found != null) {
                        playOnlineSong(found)
                    }
                }
            }.onFailure { err ->
                aiMessages += AiChatMessage(
                    role = "assistant",
                    content = "AI error: ${err.message ?: "Unable to reach AI"}",
                )
            }
            isAiBusy = false
        }
    }

    var voiceTargetIsAi by remember { mutableStateOf(false) }
    val voiceLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.StartActivityForResult()
    ) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            val spoken = result.data
                ?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                ?.firstOrNull()
                ?.trim()
                .orEmpty()
            if (spoken.isNotBlank()) {
                if (voiceTargetIsAi) {
                    activeTab = CarTab.AI
                    sendAiQuery(spoken)
                } else {
                    searchQuery = spoken
                    activeTab = CarTab.SEARCH
                    runSearch(spoken)
                }
            }
        }
    }

    fun launchVoiceInput(forAi: Boolean) {
        voiceTargetIsAi = forAi
        runCatching {
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_PROMPT, if (forAi) "Ask OpenTune AI..." else "Search song, video, or playlist...")
            }
            voiceLauncher.launch(intent)
        }
    }

    LaunchedEffect(selectedPlaylist) {
        val pl = selectedPlaylist
        if (pl != null) {
            database.playlistSongs(pl.id).collect { list ->
                selectedPlaylistSongs = list.map { it.song }
            }
        } else {
            selectedPlaylistSongs = emptyList()
        }
    }

    if (isVideoFullscreen && !activeVideoId.isNullOrBlank()) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black)
                .systemBarsPadding(),
        ) {
            CarVideoEmbedPlayer(
                videoId = activeVideoId!!,
                modifier = Modifier.fillMaxSize(),
            )
            FilledTonalButton(
                onClick = { isVideoFullscreen = false },
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(16.dp),
            ) {
                Text("Exit Fullscreen", fontWeight = FontWeight.Bold)
            }
        }
        return
    }

    Surface(
        modifier = Modifier
            .fillMaxSize()
            .systemBarsPadding(),
        color = MaterialTheme.colorScheme.surface,
    ) {
        BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
            val isUltrawide = maxWidth >= 1000.dp
            val isLandscapeOrWide = maxWidth >= 600.dp || maxWidth > maxHeight
            val isCompactHeight = maxHeight < 520.dp

            Column(modifier = Modifier.fillMaxSize()) {
                // Top Car Header Bar
                CarTopBar(
                    isCompact = isCompactHeight,
                    onExit = { navController.popBackStack() },
                    onVoiceSearch = { launchVoiceInput(forAi = false) },
                    onVoiceAi = { launchVoiceInput(forAi = true) },
                    onOpenVideo = {
                        activeTab = CarTab.VIDEO
                        findAndPlayVideoForCurrentSong()
                    },
                )

                if (isUltrawide) {
                    // 3-Column Ultrawide Car Cockpit (12.3"+ displays)
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        CarNowPlayingPane(
                            modifier = Modifier
                                .weight(0.32f)
                                .fillMaxHeight(),
                            isCompactHeight = isCompactHeight,
                            title = mediaMetadata?.title ?: "Ready to Play",
                            artist = mediaMetadata?.artists?.joinToString { it.name } ?: "Select a song or ask AI",
                            artworkUrl = mediaMetadata?.thumbnailUrl,
                            isPlaying = isPlaying,
                            currentPosMs = currentPosMs,
                            durationMs = durationMs,
                            shuffleEnabled = shuffleEnabled,
                            repeatMode = repeatMode,
                            showVideo = showInlineVideo && !activeVideoId.isNullOrBlank(),
                            activeVideoId = activeVideoId,
                            onToggleVideo = {
                                if (showInlineVideo) {
                                    showInlineVideo = false
                                } else {
                                    findAndPlayVideoForCurrentSong()
                                }
                            },
                            onFullscreenVideo = { isVideoFullscreen = true },
                            onSeek = { playerConnection?.player?.seekTo(it) },
                            onPlayPause = {
                                val p = playerConnection?.player ?: return@CarNowPlayingPane
                                if (p.isPlaying) p.pause() else p.play()
                            },
                            onPrevious = { playerConnection?.player?.seekToPrevious() },
                            onNext = { playerConnection?.player?.seekToNext() },
                            onShuffle = {
                                playerConnection?.player?.let { it.shuffleModeEnabled = !it.shuffleModeEnabled }
                            },
                            onRepeat = { playerConnection?.player?.toggleRepeatMode() },
                            onLike = { playerConnection?.toggleLike() },
                        )

                        CarBrowserPane(
                            modifier = Modifier
                                .weight(0.40f)
                                .fillMaxHeight(),
                            tabs = listOf(CarTab.HOME, CarTab.SEARCH, CarTab.SONGS, CarTab.PLAYLISTS, CarTab.VIDEO),
                            activeTab = if (activeTab == CarTab.AI) CarTab.HOME else activeTab,
                            onSelectTab = { tab ->
                                activeTab = tab
                                if (tab == CarTab.VIDEO) findAndPlayVideoForCurrentSong()
                            },
                            searchQuery = searchQuery,
                            onSearchQueryChange = { searchQuery = it },
                            searchFilter = searchFilter,
                            onSearchFilterChange = {
                                searchFilter = it
                                if (searchQuery.isNotBlank()) runSearch(searchQuery)
                            },
                            isSearching = isSearching,
                            onRunSearch = { runSearch(searchQuery) },
                            onVoiceSearch = { launchVoiceInput(forAi = false) },
                            songResults = songResults,
                            videoResults = videoResults,
                            playlistResults = playlistResults,
                            allSongs = allSongs,
                            likedSongs = likedSongs,
                            recentSongs = recentEvents.map { it.song }.distinctBy { it.id },
                            playlists = playlists,
                            selectedPlaylist = selectedPlaylist,
                            selectedPlaylistSongs = selectedPlaylistSongs,
                            selectedOnlinePlaylist = selectedOnlinePlaylist,
                            selectedOnlinePlaylistSongs = selectedOnlinePlaylistSongs,
                            videoMatches = videoMatches,
                            isVideoLoading = isVideoLoading,
                            onPlayLocalSong = { list, idx, title -> playLocalSongs(list, idx, title) },
                            onPlayOnlineSong = { playOnlineSong(it) },
                            onPlayVideo = { id, title -> playVideoForItem(id, title) },
                            onSelectLocalPlaylist = { selectedPlaylist = it },
                            onSelectOnlinePlaylist = { pl ->
                                selectedOnlinePlaylist = pl
                                scope.launch {
                                    selectedOnlinePlaylistSongs = withContext(Dispatchers.IO) {
                                        runCatching {
                                            YouTube.playlist(pl.id).getOrNull()?.songs.orEmpty()
                                        }.getOrDefault(emptyList())
                                    }
                                }
                            },
                            onBackFromPlaylist = {
                                selectedPlaylist = null
                                selectedOnlinePlaylist = null
                                selectedOnlinePlaylistSongs = emptyList()
                            },
                            aiContent = {},
                        )

                        CarAiPane(
                            modifier = Modifier
                                .weight(0.28f)
                                .fillMaxHeight(),
                            messages = aiMessages,
                            prompt = aiPrompt,
                            onPromptChange = { aiPrompt = it },
                            isBusy = isAiBusy,
                            onSend = { sendAiQuery(it) },
                            onVoiceAi = { launchVoiceInput(forAi = true) },
                            onPlaySuggestion = { title, artist ->
                                scope.launch {
                                    val found = withContext(Dispatchers.IO) {
                                        runCatching {
                                            YouTube.search("$title $artist", YouTube.SearchFilter.FILTER_SONG)
                                                .getOrNull()?.items?.filterIsInstance<SongItem>()?.firstOrNull()
                                        }.getOrNull()
                                    }
                                    if (found != null) playOnlineSong(found)
                                }
                            },
                        )
                    }
                } else if (isLandscapeOrWide) {
                    // 2-Column Car Head Unit / Landscape Tablet / Landscape Phone
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth()
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        CarNowPlayingPane(
                            modifier = Modifier
                                .weight(0.43f)
                                .fillMaxHeight(),
                            isCompactHeight = isCompactHeight,
                            title = mediaMetadata?.title ?: "Ready to Play",
                            artist = mediaMetadata?.artists?.joinToString { it.name } ?: "Select a song or ask AI",
                            artworkUrl = mediaMetadata?.thumbnailUrl,
                            isPlaying = isPlaying,
                            currentPosMs = currentPosMs,
                            durationMs = durationMs,
                            shuffleEnabled = shuffleEnabled,
                            repeatMode = repeatMode,
                            showVideo = showInlineVideo && !activeVideoId.isNullOrBlank(),
                            activeVideoId = activeVideoId,
                            onToggleVideo = {
                                if (showInlineVideo) {
                                    showInlineVideo = false
                                } else {
                                    findAndPlayVideoForCurrentSong()
                                }
                            },
                            onFullscreenVideo = { isVideoFullscreen = true },
                            onSeek = { playerConnection?.player?.seekTo(it) },
                            onPlayPause = {
                                val p = playerConnection?.player ?: return@CarNowPlayingPane
                                if (p.isPlaying) p.pause() else p.play()
                            },
                            onPrevious = { playerConnection?.player?.seekToPrevious() },
                            onNext = { playerConnection?.player?.seekToNext() },
                            onShuffle = {
                                playerConnection?.player?.let { it.shuffleModeEnabled = !it.shuffleModeEnabled }
                            },
                            onRepeat = { playerConnection?.player?.toggleRepeatMode() },
                            onLike = { playerConnection?.toggleLike() },
                        )

                        CarBrowserPane(
                            modifier = Modifier
                                .weight(0.57f)
                                .fillMaxHeight(),
                            tabs = CarTab.entries,
                            activeTab = activeTab,
                            onSelectTab = { tab ->
                                activeTab = tab
                                if (tab == CarTab.VIDEO) findAndPlayVideoForCurrentSong()
                            },
                            searchQuery = searchQuery,
                            onSearchQueryChange = { searchQuery = it },
                            searchFilter = searchFilter,
                            onSearchFilterChange = {
                                searchFilter = it
                                if (searchQuery.isNotBlank()) runSearch(searchQuery)
                            },
                            isSearching = isSearching,
                            onRunSearch = { runSearch(searchQuery) },
                            onVoiceSearch = { launchVoiceInput(forAi = false) },
                            songResults = songResults,
                            videoResults = videoResults,
                            playlistResults = playlistResults,
                            allSongs = allSongs,
                            likedSongs = likedSongs,
                            recentSongs = recentEvents.map { it.song }.distinctBy { it.id },
                            playlists = playlists,
                            selectedPlaylist = selectedPlaylist,
                            selectedPlaylistSongs = selectedPlaylistSongs,
                            selectedOnlinePlaylist = selectedOnlinePlaylist,
                            selectedOnlinePlaylistSongs = selectedOnlinePlaylistSongs,
                            videoMatches = videoMatches,
                            isVideoLoading = isVideoLoading,
                            onPlayLocalSong = { list, idx, title -> playLocalSongs(list, idx, title) },
                            onPlayOnlineSong = { playOnlineSong(it) },
                            onPlayVideo = { id, title -> playVideoForItem(id, title) },
                            onSelectLocalPlaylist = { selectedPlaylist = it },
                            onSelectOnlinePlaylist = { pl ->
                                selectedOnlinePlaylist = pl
                                scope.launch {
                                    selectedOnlinePlaylistSongs = withContext(Dispatchers.IO) {
                                        runCatching {
                                            YouTube.playlist(pl.id).getOrNull()?.songs.orEmpty()
                                        }.getOrDefault(emptyList())
                                    }
                                }
                            },
                            onBackFromPlaylist = {
                                selectedPlaylist = null
                                selectedOnlinePlaylist = null
                                selectedOnlinePlaylistSongs = emptyList()
                            },
                            aiContent = {
                                CarAiPane(
                                    modifier = Modifier.fillMaxSize(),
                                    messages = aiMessages,
                                    prompt = aiPrompt,
                                    onPromptChange = { aiPrompt = it },
                                    isBusy = isAiBusy,
                                    onSend = { sendAiQuery(it) },
                                    onVoiceAi = { launchVoiceInput(forAi = true) },
                                    onPlaySuggestion = { title, artist ->
                                        scope.launch {
                                            val found = withContext(Dispatchers.IO) {
                                                runCatching {
                                                    YouTube.search("$title $artist", YouTube.SearchFilter.FILTER_SONG)
                                                        .getOrNull()?.items?.filterIsInstance<SongItem>()?.firstOrNull()
                                                }.getOrNull()
                                            }
                                            if (found != null) playOnlineSong(found)
                                        }
                                    },
                                )
                            },
                        )
                    }
                } else {
                    // Compact Portrait Car Mode
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 6.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        CarNowPlayingPane(
                            modifier = Modifier.fillMaxWidth(),
                            isCompactHeight = true,
                            title = mediaMetadata?.title ?: "Ready to Play",
                            artist = mediaMetadata?.artists?.joinToString { it.name } ?: "Select a song or ask AI",
                            artworkUrl = mediaMetadata?.thumbnailUrl,
                            isPlaying = isPlaying,
                            currentPosMs = currentPosMs,
                            durationMs = durationMs,
                            shuffleEnabled = shuffleEnabled,
                            repeatMode = repeatMode,
                            showVideo = showInlineVideo && !activeVideoId.isNullOrBlank(),
                            activeVideoId = activeVideoId,
                            onToggleVideo = {
                                if (showInlineVideo) {
                                    showInlineVideo = false
                                } else {
                                    findAndPlayVideoForCurrentSong()
                                }
                            },
                            onFullscreenVideo = { isVideoFullscreen = true },
                            onSeek = { playerConnection?.player?.seekTo(it) },
                            onPlayPause = {
                                val p = playerConnection?.player ?: return@CarNowPlayingPane
                                if (p.isPlaying) p.pause() else p.play()
                            },
                            onPrevious = { playerConnection?.player?.seekToPrevious() },
                            onNext = { playerConnection?.player?.seekToNext() },
                            onShuffle = {
                                playerConnection?.player?.let { it.shuffleModeEnabled = !it.shuffleModeEnabled }
                            },
                            onRepeat = { playerConnection?.player?.toggleRepeatMode() },
                            onLike = { playerConnection?.toggleLike() },
                        )

                        CarBrowserPane(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxWidth(),
                            tabs = CarTab.entries,
                            activeTab = activeTab,
                            onSelectTab = { tab ->
                                activeTab = tab
                                if (tab == CarTab.VIDEO) findAndPlayVideoForCurrentSong()
                            },
                            searchQuery = searchQuery,
                            onSearchQueryChange = { searchQuery = it },
                            searchFilter = searchFilter,
                            onSearchFilterChange = {
                                searchFilter = it
                                if (searchQuery.isNotBlank()) runSearch(searchQuery)
                            },
                            isSearching = isSearching,
                            onRunSearch = { runSearch(searchQuery) },
                            onVoiceSearch = { launchVoiceInput(forAi = false) },
                            songResults = songResults,
                            videoResults = videoResults,
                            playlistResults = playlistResults,
                            allSongs = allSongs,
                            likedSongs = likedSongs,
                            recentSongs = recentEvents.map { it.song }.distinctBy { it.id },
                            playlists = playlists,
                            selectedPlaylist = selectedPlaylist,
                            selectedPlaylistSongs = selectedPlaylistSongs,
                            selectedOnlinePlaylist = selectedOnlinePlaylist,
                            selectedOnlinePlaylistSongs = selectedOnlinePlaylistSongs,
                            videoMatches = videoMatches,
                            isVideoLoading = isVideoLoading,
                            onPlayLocalSong = { list, idx, title -> playLocalSongs(list, idx, title) },
                            onPlayOnlineSong = { playOnlineSong(it) },
                            onPlayVideo = { id, title -> playVideoForItem(id, title) },
                            onSelectLocalPlaylist = { selectedPlaylist = it },
                            onSelectOnlinePlaylist = { pl ->
                                selectedOnlinePlaylist = pl
                                scope.launch {
                                    selectedOnlinePlaylistSongs = withContext(Dispatchers.IO) {
                                        runCatching {
                                            YouTube.playlist(pl.id).getOrNull()?.songs.orEmpty()
                                        }.getOrDefault(emptyList())
                                    }
                                }
                            },
                            onBackFromPlaylist = {
                                selectedPlaylist = null
                                selectedOnlinePlaylist = null
                                selectedOnlinePlaylistSongs = emptyList()
                            },
                            aiContent = {
                                CarAiPane(
                                    modifier = Modifier.fillMaxSize(),
                                    messages = aiMessages,
                                    prompt = aiPrompt,
                                    onPromptChange = { aiPrompt = it },
                                    isBusy = isAiBusy,
                                    onSend = { sendAiQuery(it) },
                                    onVoiceAi = { launchVoiceInput(forAi = true) },
                                    onPlaySuggestion = { title, artist ->
                                        scope.launch {
                                            val found = withContext(Dispatchers.IO) {
                                                runCatching {
                                                    YouTube.search("$title $artist", YouTube.SearchFilter.FILTER_SONG)
                                                        .getOrNull()?.items?.filterIsInstance<SongItem>()?.firstOrNull()
                                                }.getOrNull()
                                            }
                                            if (found != null) playOnlineSong(found)
                                        }
                                    },
                                )
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CarTopBar(
    isCompact: Boolean,
    onExit: () -> Unit,
    onVoiceSearch: () -> Unit,
    onVoiceAi: () -> Unit,
    onOpenVideo: () -> Unit,
) {
    Surface(
        color = MaterialTheme.colorScheme.surfaceContainer,
        tonalElevation = 2.dp,
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = if (isCompact) 6.dp else 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            FilledTonalButton(
                onClick = onExit,
                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 8.dp),
            ) {
                Icon(
                    painter = painterResource(R.drawable.arrow_back),
                    contentDescription = "Exit Car Mode",
                    modifier = Modifier.size(20.dp),
                )
                Spacer(Modifier.width(6.dp))
                Text("Exit", fontWeight = FontWeight.SemiBold)
            }

            Icon(
                painter = painterResource(R.drawable.directions_car),
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.size(24.dp),
            )
            Text(
                text = "OpenTune Car Auto",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )

            FilledTonalButton(
                onClick = onOpenVideo,
                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 8.dp),
            ) {
                Icon(
                    painter = painterResource(R.drawable.slow_motion_video),
                    contentDescription = "Video",
                    modifier = Modifier.size(18.dp),
                )
                if (!isCompact) {
                    Spacer(Modifier.width(6.dp))
                    Text("Video")
                }
            }

            FilledTonalButton(
                onClick = onVoiceSearch,
                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 8.dp),
            ) {
                Icon(
                    painter = painterResource(R.drawable.mic),
                    contentDescription = "Voice Search",
                    modifier = Modifier.size(18.dp),
                )
                if (!isCompact) {
                    Spacer(Modifier.width(6.dp))
                    Text("Voice")
                }
            }

            Button(
                onClick = onVoiceAi,
                contentPadding = PaddingValues(horizontal = 14.dp, vertical = 8.dp),
            ) {
                Icon(
                    painter = painterResource(R.drawable.auto_awesome),
                    contentDescription = "Ask AI",
                    modifier = Modifier.size(18.dp),
                )
                Spacer(Modifier.width(6.dp))
                Text("AI")
            }
        }
    }
}

@Composable
private fun CarNowPlayingPane(
    modifier: Modifier,
    isCompactHeight: Boolean,
    title: String,
    artist: String,
    artworkUrl: String?,
    isPlaying: Boolean,
    currentPosMs: Long,
    durationMs: Long,
    shuffleEnabled: Boolean,
    repeatMode: Int,
    showVideo: Boolean,
    activeVideoId: String?,
    onToggleVideo: () -> Unit,
    onFullscreenVideo: () -> Unit,
    onSeek: (Long) -> Unit,
    onPlayPause: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onShuffle: () -> Unit,
    onRepeat: () -> Unit,
    onLike: () -> Unit,
) {
    Card(
        modifier = modifier,
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(if (isCompactHeight) 10.dp else 14.dp),
            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 10.dp),
        ) {
            if (showVideo && !activeVideoId.isNullOrBlank()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .aspectRatio(16f / 9f)
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color.Black),
                ) {
                    CarVideoEmbedPlayer(
                        videoId = activeVideoId,
                        modifier = Modifier.fillMaxSize(),
                    )
                    Row(
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(6.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        FilledTonalButton(
                            onClick = onFullscreenVideo,
                            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                        ) {
                            Text("Fullscreen", fontSize = 12.sp)
                        }
                        FilledTonalButton(
                            onClick = onToggleVideo,
                            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                        ) {
                            Text("Audio", fontSize = 12.sp)
                        }
                    }
                }
            } else {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    AsyncImage(
                        model = artworkUrl ?: R.drawable.music_note,
                        contentDescription = title,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(if (isCompactHeight) 72.dp else 96.dp)
                            .clip(RoundedCornerShape(14.dp))
                            .background(MaterialTheme.colorScheme.surfaceContainerHighest),
                    )
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = title,
                            style = if (isCompactHeight) MaterialTheme.typography.titleMedium else MaterialTheme.typography.titleLarge,
                            fontWeight = FontWeight.Bold,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = artist,
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Spacer(Modifier.height(6.dp))
                        FilledTonalButton(
                            onClick = onToggleVideo,
                            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 4.dp),
                        ) {
                            Icon(
                                painter = painterResource(R.drawable.slow_motion_video),
                                contentDescription = "Watch Video",
                                modifier = Modifier.size(16.dp),
                            )
                            Spacer(Modifier.width(6.dp))
                            Text("Watch Video", fontSize = 12.sp)
                        }
                    }
                }
            }

            // Seek slider
            val safeDuration = durationMs.coerceAtLeast(1L)
            Column(modifier = Modifier.fillMaxWidth()) {
                Slider(
                    value = (currentPosMs.toFloat() / safeDuration.toFloat()).coerceIn(0f, 1f),
                    onValueChange = { frac -> onSeek((frac * safeDuration).toLong()) },
                    modifier = Modifier.fillMaxWidth(),
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(formatCarDuration(currentPosMs), style = MaterialTheme.typography.labelSmall)
                    Text(formatCarDuration(durationMs), style = MaterialTheme.typography.labelSmall)
                }
            }

            // Car-safe large transport controls
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceEvenly,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(
                    onClick = onShuffle,
                    modifier = Modifier.size(44.dp),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.shuffle),
                        contentDescription = "Shuffle",
                        tint = if (shuffleEnabled) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                FilledIconButton(
                    onClick = onPrevious,
                    modifier = Modifier.size(if (isCompactHeight) 48.dp else 56.dp),
                    colors = IconButtonDefaults.filledIconButtonColors(
                        containerColor = MaterialTheme.colorScheme.secondaryContainer,
                    ),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.skip_previous),
                        contentDescription = "Previous",
                        modifier = Modifier.size(28.dp),
                    )
                }

                FilledIconButton(
                    onClick = onPlayPause,
                    modifier = Modifier.size(if (isCompactHeight) 58.dp else 68.dp),
                    shape = CircleShape,
                    colors = IconButtonDefaults.filledIconButtonColors(
                        containerColor = MaterialTheme.colorScheme.primary,
                        contentColor = MaterialTheme.colorScheme.onPrimary,
                    ),
                ) {
                    Icon(
                        painter = painterResource(if (isPlaying) R.drawable.pause else R.drawable.play),
                        contentDescription = if (isPlaying) "Pause" else "Play",
                        modifier = Modifier.size(34.dp),
                    )
                }

                FilledIconButton(
                    onClick = onNext,
                    modifier = Modifier.size(if (isCompactHeight) 48.dp else 56.dp),
                    colors = IconButtonDefaults.filledIconButtonColors(
                        containerColor = MaterialTheme.colorScheme.secondaryContainer,
                    ),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.skip_next),
                        contentDescription = "Next",
                        modifier = Modifier.size(28.dp),
                    )
                }

                IconButton(
                    onClick = onLike,
                    modifier = Modifier.size(44.dp),
                ) {
                    Icon(
                        painter = painterResource(R.drawable.favorite_border),
                        contentDescription = "Like",
                    )
                }

                IconButton(
                    onClick = onRepeat,
                    modifier = Modifier.size(44.dp),
                ) {
                    Icon(
                        painter = painterResource(
                            if (repeatMode == Player.REPEAT_MODE_ONE) R.drawable.repeat_one else R.drawable.repeat
                        ),
                        contentDescription = "Repeat",
                        tint = if (repeatMode != Player.REPEAT_MODE_OFF) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

@Composable
private fun CarBrowserPane(
    modifier: Modifier,
    tabs: List<CarTab>,
    activeTab: CarTab,
    onSelectTab: (CarTab) -> Unit,
    searchQuery: String,
    onSearchQueryChange: (String) -> Unit,
    searchFilter: CarSearchFilter,
    onSearchFilterChange: (CarSearchFilter) -> Unit,
    isSearching: Boolean,
    onRunSearch: () -> Unit,
    onVoiceSearch: () -> Unit,
    songResults: List<SongItem>,
    videoResults: List<SongItem>,
    playlistResults: List<PlaylistItem>,
    allSongs: List<Song>,
    likedSongs: List<Song>,
    recentSongs: List<Song>,
    playlists: List<Playlist>,
    selectedPlaylist: Playlist?,
    selectedPlaylistSongs: List<Song>,
    selectedOnlinePlaylist: PlaylistItem?,
    selectedOnlinePlaylistSongs: List<SongItem>,
    videoMatches: List<SongItem>,
    isVideoLoading: Boolean,
    onPlayLocalSong: (List<Song>, Int, String) -> Unit,
    onPlayOnlineSong: (SongItem) -> Unit,
    onPlayVideo: (String, String) -> Unit,
    onSelectLocalPlaylist: (Playlist) -> Unit,
    onSelectOnlinePlaylist: (PlaylistItem) -> Unit,
    onBackFromPlaylist: () -> Unit,
    aiContent: @Composable () -> Unit,
) {
    Card(
        modifier = modifier,
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainer),
    ) {
        Column(modifier = Modifier.fillMaxSize().padding(12.dp)) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                tabs.forEach { tab ->
                    FilterChip(
                        selected = activeTab == tab,
                        onClick = { onSelectTab(tab) },
                        label = {
                            Text(
                                text = tab.label,
                                fontWeight = if (activeTab == tab) FontWeight.Bold else FontWeight.Medium,
                            )
                        },
                        leadingIcon = {
                            Icon(
                                painter = painterResource(tab.iconRes),
                                contentDescription = tab.label,
                                modifier = Modifier.size(18.dp),
                            )
                        },
                    )
                }
            }

            Spacer(Modifier.height(10.dp))

            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                when (activeTab) {
                    CarTab.HOME -> {
                        LazyColumn(
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                            modifier = Modifier.fillMaxSize(),
                        ) {
                            if (likedSongs.isNotEmpty()) {
                                item {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Text(
                                            "Quick Picks & Liked",
                                            style = MaterialTheme.typography.titleMedium,
                                            fontWeight = FontWeight.Bold,
                                        )
                                        FilledTonalButton(
                                            onClick = { onPlayLocalSong(likedSongs, 0, "Liked Songs") }
                                        ) {
                                            Text("Play All")
                                        }
                                    }
                                }
                                itemsIndexed(likedSongs.take(12)) { idx, song ->
                                    CarLocalSongRow(
                                        song = song,
                                        onPlay = { onPlayLocalSong(likedSongs, idx, "Liked Songs") },
                                        onVideo = { onPlayVideo(song.id, song.song.title) },
                                    )
                                }
                            }
                            if (recentSongs.isNotEmpty()) {
                                item {
                                    Text(
                                        "Recently Played",
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier.padding(top = 6.dp),
                                    )
                                }
                                itemsIndexed(recentSongs.take(12)) { idx, song ->
                                    CarLocalSongRow(
                                        song = song,
                                        onPlay = { onPlayLocalSong(recentSongs, idx, "Recent History") },
                                        onVideo = { onPlayVideo(song.id, song.song.title) },
                                    )
                                }
                            }
                            if (likedSongs.isEmpty() && recentSongs.isEmpty()) {
                                item {
                                    Text(
                                        "Search for songs, browse playlists, or ask OpenTune AI to start playing.",
                                        style = MaterialTheme.typography.bodyLarge,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                        }
                    }

                    CarTab.SEARCH -> {
                        Column(
                            modifier = Modifier.fillMaxSize(),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                OutlinedTextField(
                                    value = searchQuery,
                                    onValueChange = onSearchQueryChange,
                                    placeholder = { Text("Search songs, videos, playlists...") },
                                    singleLine = true,
                                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                                    keyboardActions = KeyboardActions(onSearch = { onRunSearch() }),
                                    modifier = Modifier.weight(1f),
                                )
                                FilledTonalButton(onClick = onVoiceSearch) {
                                    Icon(
                                        painter = painterResource(R.drawable.mic),
                                        contentDescription = "Voice Search",
                                        modifier = Modifier.size(20.dp),
                                    )
                                }
                                Button(onClick = onRunSearch) {
                                    Text("Go")
                                }
                            }

                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                CarSearchFilter.entries.forEach { f ->
                                    FilterChip(
                                        selected = searchFilter == f,
                                        onClick = { onSearchFilterChange(f) },
                                        label = { Text(f.label) },
                                    )
                                }
                            }

                            if (isSearching) {
                                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                    CircularProgressIndicator()
                                }
                            } else {
                                LazyColumn(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(8.dp),
                                ) {
                                    when (searchFilter) {
                                        CarSearchFilter.SONGS -> {
                                            items(songResults) { item ->
                                                CarOnlineSongRow(
                                                    item = item,
                                                    onPlay = { onPlayOnlineSong(item) },
                                                    onVideo = { onPlayVideo(item.id, item.title) },
                                                )
                                            }
                                        }

                                        CarSearchFilter.VIDEOS -> {
                                            items(videoResults) { item ->
                                                CarOnlineSongRow(
                                                    item = item,
                                                    onPlay = { onPlayVideo(item.id, item.title) },
                                                    onVideo = { onPlayVideo(item.id, item.title) },
                                                )
                                            }
                                        }

                                        CarSearchFilter.PLAYLISTS -> {
                                            items(playlistResults) { pl ->
                                                CarPlaylistRow(
                                                    title = pl.title,
                                                    subtitle = pl.author?.name ?: "YouTube Playlist",
                                                    thumbnail = pl.thumbnail,
                                                    onClick = { onSelectOnlinePlaylist(pl) },
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    CarTab.SONGS -> {
                        LazyColumn(
                            modifier = Modifier.fillMaxSize(),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            item {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        "All Songs (${allSongs.size})",
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                    )
                                    if (allSongs.isNotEmpty()) {
                                        Button(onClick = { onPlayLocalSong(allSongs.shuffled(), 0, "All Songs Shuffle") }) {
                                            Text("Shuffle All")
                                        }
                                    }
                                }
                            }
                            itemsIndexed(allSongs) { idx, song ->
                                CarLocalSongRow(
                                    song = song,
                                    onPlay = { onPlayLocalSong(allSongs, idx, "All Songs") },
                                    onVideo = { onPlayVideo(song.id, song.song.title) },
                                )
                            }
                        }
                    }

                    CarTab.PLAYLISTS -> {
                        if (selectedPlaylist != null) {
                            Column(modifier = Modifier.fillMaxSize()) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    FilledTonalButton(onClick = onBackFromPlaylist) {
                                        Text("Back")
                                    }
                                    Text(
                                        selectedPlaylist.playlist.name,
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f).padding(horizontal = 8.dp),
                                    )
                                    if (selectedPlaylistSongs.isNotEmpty()) {
                                        Button(onClick = {
                                            onPlayLocalSong(selectedPlaylistSongs, 0, selectedPlaylist.playlist.name)
                                        }) {
                                            Text("Play All")
                                        }
                                    }
                                }
                                Spacer(Modifier.height(8.dp))
                                LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    itemsIndexed(selectedPlaylistSongs) { idx, song ->
                                        CarLocalSongRow(
                                            song = song,
                                            onPlay = { onPlayLocalSong(selectedPlaylistSongs, idx, selectedPlaylist.playlist.name) },
                                            onVideo = { onPlayVideo(song.id, song.song.title) },
                                        )
                                    }
                                }
                            }
                        } else if (selectedOnlinePlaylist != null) {
                            Column(modifier = Modifier.fillMaxSize()) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    FilledTonalButton(onClick = onBackFromPlaylist) {
                                        Text("Back")
                                    }
                                    Text(
                                        selectedOnlinePlaylist.title,
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f).padding(horizontal = 8.dp),
                                    )
                                    if (selectedOnlinePlaylistSongs.isNotEmpty()) {
                                        Button(onClick = { onPlayOnlineSong(selectedOnlinePlaylistSongs.first()) }) {
                                            Text("Play")
                                        }
                                    }
                                }
                                Spacer(Modifier.height(8.dp))
                                LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    items(selectedOnlinePlaylistSongs) { item ->
                                        CarOnlineSongRow(
                                            item = item,
                                            onPlay = { onPlayOnlineSong(item) },
                                            onVideo = { onPlayVideo(item.id, item.title) },
                                        )
                                    }
                                }
                            }
                        } else {
                            LazyColumn(
                                modifier = Modifier.fillMaxSize(),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                item {
                                    CarPlaylistRow(
                                        title = "Liked Songs",
                                        subtitle = "${likedSongs.size} songs",
                                        thumbnail = likedSongs.firstOrNull()?.song?.thumbnailUrl,
                                        onClick = { onPlayLocalSong(likedSongs, 0, "Liked Songs") },
                                    )
                                }
                                items(playlists) { pl ->
                                    CarPlaylistRow(
                                        title = pl.playlist.name,
                                        subtitle = "${pl.songCount} songs",
                                        thumbnail = pl.thumbnails.firstOrNull(),
                                        onClick = { onSelectLocalPlaylist(pl) },
                                    )
                                }
                            }
                        }
                    }

                    CarTab.VIDEO -> {
                        if (isVideoLoading) {
                            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                                CircularProgressIndicator()
                            }
                        } else {
                            LazyColumn(
                                modifier = Modifier.fillMaxSize(),
                                verticalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                item {
                                    Text(
                                        "Music Videos",
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                    )
                                }
                                items(videoMatches) { item ->
                                    CarOnlineSongRow(
                                        item = item,
                                        onPlay = { onPlayVideo(item.id, item.title) },
                                        onVideo = { onPlayVideo(item.id, item.title) },
                                    )
                                }
                            }
                        }
                    }

                    CarTab.AI -> aiContent()
                }
            }
        }
    }
}

@Composable
private fun CarAiPane(
    modifier: Modifier,
    messages: List<AiChatMessage>,
    prompt: String,
    onPromptChange: (String) -> Unit,
    isBusy: Boolean,
    onSend: (String) -> Unit,
    onVoiceAi: () -> Unit,
    onPlaySuggestion: (String, String) -> Unit,
) {
    val quickPrompts = remember {
        listOf(
            "Play driving mix",
            "Play chill hits",
            "Play upbeat workout",
            "Explain this song",
        )
    }

    Card(
        modifier = modifier,
        shape = RoundedCornerShape(20.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(
                        painter = painterResource(R.drawable.auto_awesome),
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                    )
                    Text("OpenTune AI", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                }
                FilledTonalButton(onClick = onVoiceAi) {
                    Icon(
                        painter = painterResource(R.drawable.mic),
                        contentDescription = "Voice AI",
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(Modifier.width(4.dp))
                    Text("Speak")
                }
            }

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                quickPrompts.forEach { qp ->
                    FilterChip(
                        selected = false,
                        onClick = { onSend(qp) },
                        label = { Text(qp) },
                    )
                }
            }

            LazyColumn(
                modifier = Modifier.weight(1f).fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (messages.isEmpty()) {
                    item {
                        Text(
                            "Tap Speak or pick a quick prompt to play music or ask about the current track.",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                items(messages) { msg ->
                    Card(
                        colors = CardDefaults.cardColors(
                            containerColor = if (msg.role == "user") {
                                MaterialTheme.colorScheme.primaryContainer
                            } else {
                                MaterialTheme.colorScheme.surfaceContainer
                            }
                        ),
                        shape = RoundedCornerShape(14.dp),
                    ) {
                        Column(modifier = Modifier.fillMaxWidth().padding(10.dp)) {
                            Text(
                                text = msg.content,
                                style = MaterialTheme.typography.bodyMedium,
                            )
                            if (msg.tracks.isNotEmpty()) {
                                Spacer(Modifier.height(6.dp))
                                msg.tracks.take(4).forEach { tr ->
                                    FilledTonalButton(
                                        onClick = { onPlaySuggestion(tr.title, tr.artist) },
                                        modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp),
                                    ) {
                                        Text(
                                            text = "Play: ${tr.title} - ${tr.artist}",
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                OutlinedTextField(
                    value = prompt,
                    onValueChange = onPromptChange,
                    placeholder = { Text("Ask AI to play...") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = { onSend(prompt) }),
                    modifier = Modifier.weight(1f),
                )
                Button(
                    onClick = { onSend(prompt) },
                    enabled = !isBusy && prompt.isNotBlank(),
                    colors = ButtonDefaults.buttonColors(),
                ) {
                    Text(if (isBusy) "..." else "Ask")
                }
            }
        }
    }
}

@Composable
private fun CarLocalSongRow(
    song: Song,
    onPlay: () -> Unit,
    onVideo: () -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onPlay),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            AsyncImage(
                model = song.song.thumbnailUrl ?: R.drawable.music_note,
                contentDescription = song.song.title,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(48.dp)
                    .clip(RoundedCornerShape(10.dp)),
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = song.song.title,
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = song.artists.joinToString { it.name },
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onVideo) {
                Icon(
                    painter = painterResource(R.drawable.slow_motion_video),
                    contentDescription = "Play Video",
                )
            }
        }
    }
}

@Composable
private fun CarOnlineSongRow(
    item: SongItem,
    onPlay: () -> Unit,
    onVideo: () -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onPlay),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            AsyncImage(
                model = item.thumbnail,
                contentDescription = item.title,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(48.dp)
                    .clip(RoundedCornerShape(10.dp)),
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = item.title,
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = item.artists.joinToString { it.name },
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onClick = onVideo) {
                Icon(
                    painter = painterResource(R.drawable.slow_motion_video),
                    contentDescription = "Play Video",
                )
            }
        }
    }
}

@Composable
private fun CarPlaylistRow(
    title: String,
    subtitle: String,
    thumbnail: String?,
    onClick: () -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            AsyncImage(
                model = thumbnail ?: R.drawable.queue_music,
                contentDescription = title,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .size(52.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(MaterialTheme.colorScheme.surfaceContainerHighest),
            )
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    style = MaterialTheme.typography.titleSmall,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@SuppressLint("SetJavaScriptEnabled")
@Composable
private fun CarVideoEmbedPlayer(
    videoId: String,
    modifier: Modifier = Modifier,
) {
    val embedUrl =
        "https://www.youtube-nocookie.com/embed/$videoId?autoplay=1&rel=0&modestbranding=1&playsinline=1&fs=1&enablejsapi=1"
    val headers = remember { mapOf("Referer" to "https://www.youtube.com/") }
    var webViewRef by remember { mutableStateOf<WebView?>(null) }

    DisposableEffect(Unit) {
        onDispose {
            webViewRef?.destroy()
            webViewRef = null
        }
    }

    AndroidView(
        modifier = modifier,
        factory = { ctx ->
            WebView(ctx).apply {
                setBackgroundColor(android.graphics.Color.BLACK)
                setLayerType(View.LAYER_TYPE_HARDWARE, null)
                layoutParams = ViewGroup.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT,
                )
                settings.apply {
                    javaScriptEnabled = true
                    domStorageEnabled = true
                    databaseEnabled = true
                    loadWithOverviewMode = true
                    useWideViewPort = true
                    mediaPlaybackRequiresUserGesture = false
                    mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
                    setSupportMultipleWindows(false)
                    allowContentAccess = true
                }
                webChromeClient = object : WebChromeClient() {
                    override fun getDefaultVideoPoster(): Bitmap =
                        Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
                }
                webViewClient = WebViewClient()
                loadUrl(embedUrl, headers)
                webViewRef = this
            }
        },
        update = { wv ->
            if (wv.url != embedUrl) {
                wv.loadUrl(embedUrl, headers)
            }
        },
    )
}

private fun formatCarDuration(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val min = totalSec / 60L
    val sec = totalSec % 60L
    return "%d:%02d".format(min, sec)
}
