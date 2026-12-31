/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ui.screens

import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.view.View
import android.view.ViewGroup
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import androidx.annotation.OptIn
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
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
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.arturo254.opentune.LocalPlayerConnection
import com.arturo254.opentune.R
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.SongItem
import com.arturo254.opentune.innertube.models.YouTubeClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

const val MusicVideoRoute = "music_video"

private data class ResolvedVideoStream(
    val hlsUrl: String? = null,
    val muxedUrl: String? = null,
    val videoUrl: String? = null,
    val audioUrl: String? = null,
    val userAgent: String,
)

@SuppressLint("SetJavaScriptEnabled")
@OptIn(ExperimentalMaterial3Api::class, UnstableApi::class)
@Composable
fun MusicVideoScreen(navController: NavController) {
    val playerConnection = LocalPlayerConnection.current
    val context = LocalContext.current
    val focusManager = LocalFocusManager.current
    val scope = rememberCoroutineScope()
    val currentMedia = playerConnection?.player?.currentMediaItem
    val currentTitle = currentMedia?.mediaMetadata?.title?.toString().orEmpty()
    val currentArtist = currentMedia?.mediaMetadata?.artist?.toString().orEmpty()
    val initialQuery = remember(currentTitle, currentArtist) {
        val cleanTitle = currentTitle.replace(Regex("\\([^)]*\\)|\\[[^]]*]"), "").trim()
        val firstArtist = currentArtist.split(",", "&", "feat.", "ft.", "|").firstOrNull()?.trim().orEmpty()
        if (cleanTitle.isNotBlank()) "$cleanTitle $firstArtist".trim() else "trending official music videos"
    }

    var searchQuery by remember { mutableStateOf(initialQuery) }
    var videoMatches by remember { mutableStateOf<List<SongItem>>(emptyList()) }
    var activeVideo by remember { mutableStateOf<SongItem?>(null) }
    var resolvedStream by remember { mutableStateOf<com.arturo254.opentune.utils.YTPlayerUtils.ResolvedVideoStream?>(null) }
    var videoError by remember { mutableStateOf<String?>(null) }
    var isLoading by remember { mutableStateOf(false) }
    var isResolvingVideo by remember { mutableStateOf(false) }
    var webViewRef by remember { mutableStateOf<WebView?>(null) }
    var customFullscreenView by remember { mutableStateOf<View?>(null) }
    var customViewCallback by remember { mutableStateOf<WebChromeClient.CustomViewCallback?>(null) }

    val exoPlayer = remember(context) {
        ExoPlayer.Builder(context).build().apply {
            playWhenReady = true
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            runCatching { exoPlayer.release() }
            runCatching { customViewCallback?.onCustomViewHidden() }
            webViewRef?.apply {
                stopLoading()
                loadUrl("about:blank")
                onPause()
                removeAllViews()
                destroy()
            }
            webViewRef = null
        }
    }

    fun loadVideoMatches(query: String) {
        val clean = query.trim().ifEmpty { "official music video" }
        focusManager.clearFocus()
        isLoading = true
        scope.launch {
            val hits = withContext(Dispatchers.IO) {
                val raw = com.arturo254.opentune.utils.YTPlayerUtils.searchYouTubeVideos(clean)
                val qWords = clean.lowercase().split(Regex("\\s+")).filter { it.length >= 3 }
                raw.sortedByDescending { item ->
                    val t = item.title.lowercase()
                    var score = qWords.count { it in t } * 25
                    if ("official music video" in t || "official video" in t) score += 30
                    if ("remix" in t || "bass boosted" in t || "slowed" in t || "reverb" in t || "lofi" in t || "8d" in t || "#shorts" in t) score -= 120
                    score
                }
            }
            videoMatches = hits
            if (hits.isNotEmpty()) {
                playerConnection?.player?.pause()
                activeVideo = hits.first()
            }
            isLoading = false
        }
    }

    // Resolve direct video stream for ExoPlayer (pure video only — zero YouTube UI/logo/nav)
    LaunchedEffect(activeVideo?.id) {
        val vid = activeVideo?.id ?: return@LaunchedEffect
        isResolvingVideo = true
        videoError = null
        resolvedStream = null
        exoPlayer.stop()
        exoPlayer.clearMediaItems()

        val resolved = withContext(Dispatchers.IO) {
            com.arturo254.opentune.utils.YTPlayerUtils.resolveVideoStream(
                title = activeVideo?.title.orEmpty(),
                artist = activeVideo?.artists?.firstOrNull()?.name.orEmpty(),
                fallbackVideoId = vid,
                skipSearch = true,
            )
        }

        if (resolved != null) {
            resolvedStream = resolved
            com.arturo254.opentune.ui.component.prepareVideoExoPlayer(
                exoPlayer = exoPlayer,
                videoUrl = resolved.videoUrl,
                audioUrl = resolved.audioUrl,
            )
        } else {
            videoError = "Video stream unavailable for this track"
        }
        isResolvingVideo = false
    }

    // Automatically resolve & play the currently playing song's official music video (like Desktop!)
    LaunchedEffect(initialQuery) {
        loadVideoMatches(initialQuery)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                navigationIcon = {
                    IconButton(onClick = { navController.popBackStack() }) {
                        Icon(
                            painter = painterResource(R.drawable.arrow_back),
                            contentDescription = "Back",
                        )
                    }
                },
                title = {
                    Column {
                        Text("Official Music Video", fontWeight = FontWeight.Bold)
                        activeVideo?.let {
                            Text(
                                text = it.title,
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.primary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                },
                actions = {
                    activeVideo?.let { vid ->
                        TextButton(
                            onClick = {
                                runCatching {
                                    context.startActivity(
                                        Intent(Intent.ACTION_VIEW, Uri.parse("https://www.youtube.com/watch?v=${vid.id}"))
                                    )
                                }
                            },
                        ) {
                            Text("YouTube")
                        }
                    }
                },
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
        ) {
            com.arturo254.opentune.ui.component.OpenTuneVideoPlayerBox(
                exoPlayer = exoPlayer,
                stream = resolvedStream,
                isLoading = isLoading || isResolvingVideo,
                errorMessage = videoError ?: if (!isLoading && !isResolvingVideo && activeVideo == null) "No matching video found" else null,
                modifier = Modifier
                    .fillMaxWidth()
                    .aspectRatio(16f / 9f),
                onQualitySelected = { option, posMs ->
                    val s = resolvedStream ?: return@OpenTuneVideoPlayerBox
                    com.arturo254.opentune.ui.component.prepareVideoExoPlayer(
                        exoPlayer = exoPlayer,
                        videoUrl = option.videoUrl,
                        audioUrl = s.audioUrl,
                        seekPositionMs = posMs,
                    )
                },
            )

            customFullscreenView?.let { fsView ->
                AndroidView(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color.Black),
                    factory = { ctx ->
                        FrameLayout(ctx).apply {
                            (fsView.parent as? ViewGroup)?.removeView(fsView)
                            addView(
                                fsView,
                                FrameLayout.LayoutParams(
                                    ViewGroup.LayoutParams.MATCH_PARENT,
                                    ViewGroup.LayoutParams.MATCH_PARENT,
                                ),
                            )
                        }
                    },
                )
            }

            // Compact video switcher search bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedTextField(
                    value = searchQuery,
                    onValueChange = { searchQuery = it },
                    placeholder = { Text("Search another music video...") },
                    modifier = Modifier.weight(1f),
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { loadVideoMatches(searchQuery) }),
                )
                Button(onClick = { loadVideoMatches(searchQuery) }) {
                    Text("Play")
                }
            }

            // Alternate official video matches list (official / live / lyric video)
            LazyColumn(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                items(videoMatches, key = { it.id }) { item ->
                    val isSelected = item.id == activeVideo?.id
                    Card(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                playerConnection?.player?.pause()
                                activeVideo = item
                            },
                        colors = CardDefaults.cardColors(
                            containerColor = if (isSelected) {
                                MaterialTheme.colorScheme.primaryContainer
                            } else {
                                MaterialTheme.colorScheme.surfaceContainerHigh
                            },
                        ),
                        shape = RoundedCornerShape(14.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            AsyncImage(
                                model = item.thumbnail,
                                contentDescription = item.title,
                                contentScale = ContentScale.Crop,
                                modifier = Modifier
                                    .size(width = 96.dp, height = 54.dp)
                                    .clip(RoundedCornerShape(8.dp)),
                            )
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = item.title,
                                    style = MaterialTheme.typography.bodyMedium,
                                    fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = item.artists.joinToString(", ") { it.name },
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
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
}
