package com.arturo254.opentune.ui.component

import android.net.TrafficStats
import android.os.Process
import android.view.ViewGroup
import androidx.annotation.OptIn
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import com.arturo254.opentune.R
import com.arturo254.opentune.utils.YTPlayerUtils
import kotlinx.coroutines.delay

@OptIn(UnstableApi::class)
@Composable
fun OpenTuneVideoPlayerBox(
    exoPlayer: ExoPlayer,
    stream: YTPlayerUtils.ResolvedVideoStream?,
    isLoading: Boolean,
    errorMessage: String?,
    modifier: Modifier = Modifier,
    onQualitySelected: ((YTPlayerUtils.VideoQualityOption, Long) -> Unit)? = null,
    onFullscreenToggle: (() -> Unit)? = null,
) {
    var showControls by remember { mutableStateOf(true) }
    var showQualityMenu by remember { mutableStateOf(false) }
    var selectedQualityLabel by remember(stream?.videoId) {
        mutableStateOf(stream?.qualityLabel.orEmpty())
    }
    var isPlaying by remember { mutableStateOf(exoPlayer.isPlaying) }
    var isBuffering by remember { mutableStateOf(exoPlayer.playbackState == Player.STATE_BUFFERING) }
    var currentPositionMs by remember { mutableLongStateOf(exoPlayer.currentPosition.coerceAtLeast(0L)) }
    var durationMs by remember { mutableLongStateOf(exoPlayer.duration.coerceAtLeast(0L)) }
    var bufferedPercent by remember { mutableIntStateOf(exoPlayer.bufferedPercentage) }
    var networkSpeedBytesPerSec by remember { mutableDoubleStateOf(0.0) }
    var isDraggingSlider by remember { mutableStateOf(false) }
    var sliderDragPositionMs by remember { mutableLongStateOf(0L) }
    var playbackErrorText by remember(stream?.videoId) { mutableStateOf<String?>(null) }

    LaunchedEffect(stream?.qualityLabel) {
        if (!stream?.qualityLabel.isNullOrBlank()) {
            selectedQualityLabel = stream!!.qualityLabel
        }
    }

    DisposableEffect(exoPlayer, stream) {
        val listener = object : Player.Listener {
            override fun onIsPlayingChanged(playing: Boolean) {
                isPlaying = playing
                if (playing) playbackErrorText = null
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                isBuffering = playbackState == Player.STATE_BUFFERING
                durationMs = exoPlayer.duration.coerceAtLeast(0L)
            }

            override fun onPlayerError(error: androidx.media3.common.PlaybackException) {
                val qualities = stream?.availableQualities.orEmpty()
                val curIdx = qualities.indexOfFirst { it.label == selectedQualityLabel }
                val fallback = if (curIdx >= 0 && curIdx + 1 < qualities.size) {
                    qualities[curIdx + 1]
                } else null
                if (fallback != null && onQualitySelected != null) {
                    selectedQualityLabel = fallback.label
                    playbackErrorText = null
                    onQualitySelected.invoke(fallback, exoPlayer.currentPosition.coerceAtLeast(0L))
                } else {
                    playbackErrorText = error.cause?.message ?: error.message ?: "Video playback error (${error.errorCodeName})"
                }
            }
        }
        exoPlayer.addListener(listener)
        onDispose {
            exoPlayer.removeListener(listener)
        }
    }

    LaunchedEffect(exoPlayer) {
        val uid = Process.myUid()
        var lastRxBytes = TrafficStats.getUidRxBytes(uid).coerceAtLeast(0L)
        var lastTimeMs = System.currentTimeMillis()
        while (true) {
            val nowMs = System.currentTimeMillis()
            val rxBytes = TrafficStats.getUidRxBytes(uid).coerceAtLeast(0L)
            val dtSec = (nowMs - lastTimeMs) / 1000.0
            if (dtSec >= 0.4 && rxBytes >= lastRxBytes) {
                val instant = (rxBytes - lastRxBytes) / dtSec
                networkSpeedBytesPerSec = if (networkSpeedBytesPerSec > 0.0) {
                    0.4 * instant + 0.6 * networkSpeedBytesPerSec
                } else {
                    instant
                }
                lastRxBytes = rxBytes
                lastTimeMs = nowMs
            }
            if (!isDraggingSlider) {
                currentPositionMs = exoPlayer.currentPosition.coerceAtLeast(0L)
            }
            durationMs = exoPlayer.duration.coerceAtLeast(0L)
            bufferedPercent = exoPlayer.bufferedPercentage
            isPlaying = exoPlayer.isPlaying
            isBuffering = exoPlayer.playbackState == Player.STATE_BUFFERING
            delay(500L)
        }
    }

    LaunchedEffect(showControls, isPlaying, showQualityMenu) {
        if (showControls && isPlaying && !showQualityMenu) {
            delay(3500L)
            showControls = false
        }
    }

    Box(
        modifier = modifier
            .background(Color.Black)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
            ) {
                showControls = !showControls
            },
        contentAlignment = Alignment.Center,
    ) {
        if (stream != null) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { ctx ->
                    PlayerView(ctx).apply {
                        player = exoPlayer
                        useController = false
                        resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                        layoutParams = ViewGroup.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT,
                            ViewGroup.LayoutParams.MATCH_PARENT,
                        )
                    }
                },
                update = { view ->
                    if (view.player !== exoPlayer) {
                        view.player = exoPlayer
                    }
                },
            )
        }

        if (isLoading || (stream != null && isBuffering && !isPlaying)) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier
                    .clip(RoundedCornerShape(14.dp))
                    .background(Color.Black.copy(alpha = 0.65f))
                    .padding(horizontal = 16.dp, vertical = 12.dp),
            ) {
                CircularProgressIndicator(
                    color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(30.dp),
                    strokeWidth = 3.dp,
                )
                val loadLabel = buildString {
                    append(if (isLoading) "Loading video" else "Buffering $bufferedPercent%")
                    if (networkSpeedBytesPerSec > 512.0) {
                        append(" • ")
                        append(formatVideoSpeed(networkSpeedBytesPerSec))
                    }
                }
                Text(
                    text = loadLabel,
                    color = Color.White,
                    style = MaterialTheme.typography.labelSmall,
                    fontWeight = FontWeight.Medium,
                )
            }
        } else if (playbackErrorText != null || (errorMessage != null && stream == null)) {
            Text(
                text = playbackErrorText ?: errorMessage.orEmpty(),
                color = Color.White.copy(alpha = 0.85f),
                style = MaterialTheme.typography.bodySmall,
                modifier = Modifier.padding(16.dp),
            )
        }

        AnimatedVisibility(
            visible = showControls && stream != null,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier.fillMaxSize(),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(
                        Brush.verticalGradient(
                            colors = listOf(
                                Color.Black.copy(alpha = 0.55f),
                                Color.Black.copy(alpha = 0.15f),
                                Color.Black.copy(alpha = 0.68f),
                            ),
                        ),
                    ),
            ) {
                // Top bar: Quality selector + Live buffer/network speed
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .align(Alignment.TopCenter)
                        .padding(horizontal = 10.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val speedText = if (networkSpeedBytesPerSec > 512.0) {
                        "Buffer $bufferedPercent% • ${formatVideoSpeed(networkSpeedBytesPerSec)}"
                    } else {
                        "Buffer $bufferedPercent%"
                    }
                    Surface(
                        color = Color.Black.copy(alpha = 0.6f),
                        shape = RoundedCornerShape(999.dp),
                    ) {
                        Text(
                            text = speedText,
                            color = Color.White.copy(alpha = 0.92f),
                            style = MaterialTheme.typography.labelSmall,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                        )
                    }

                    val qualities = stream?.availableQualities.orEmpty()
                    if (qualities.isNotEmpty() || selectedQualityLabel.isNotBlank()) {
                        Box {
                            Surface(
                                color = MaterialTheme.colorScheme.primary.copy(alpha = 0.9f),
                                shape = RoundedCornerShape(999.dp),
                                modifier = Modifier.clickable(enabled = qualities.size > 1) {
                                    showQualityMenu = true
                                },
                            ) {
                                Text(
                                    text = selectedQualityLabel.ifBlank { "Auto" },
                                    color = MaterialTheme.colorScheme.onPrimary,
                                    style = MaterialTheme.typography.labelSmall,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                                )
                            }
                            DropdownMenu(
                                expanded = showQualityMenu,
                                onDismissRequest = { showQualityMenu = false },
                            ) {
                                qualities.forEach { option ->
                                    DropdownMenuItem(
                                        text = {
                                            Text(
                                                text = option.label,
                                                fontWeight = if (option.label == selectedQualityLabel) FontWeight.Bold else FontWeight.Normal,
                                            )
                                        },
                                        onClick = {
                                            showQualityMenu = false
                                            if (option.label != selectedQualityLabel) {
                                                selectedQualityLabel = option.label
                                                onQualitySelected?.invoke(option, exoPlayer.currentPosition.coerceAtLeast(0L))
                                            }
                                        },
                                    )
                                }
                            }
                        }
                    }
                }

                // Center playback controls: -10s, Play/Pause, +10s
                Row(
                    modifier = Modifier.align(Alignment.Center),
                    horizontalArrangement = Arrangement.spacedBy(24.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconButton(
                        onClick = {
                            exoPlayer.seekTo((exoPlayer.currentPosition - 10_000L).coerceAtLeast(0L))
                        },
                        modifier = Modifier
                            .size(42.dp)
                            .clip(CircleShape)
                            .background(Color.Black.copy(alpha = 0.55f)),
                    ) {
                        Icon(
                            painter = painterResource(R.drawable.replay),
                            contentDescription = "Rewind 10s",
                            tint = Color.White,
                            modifier = Modifier.size(22.dp),
                        )
                    }

                    IconButton(
                        onClick = {
                            if (exoPlayer.isPlaying) exoPlayer.pause() else exoPlayer.play()
                        },
                        modifier = Modifier
                            .size(54.dp)
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.92f)),
                    ) {
                        Icon(
                            painter = painterResource(if (isPlaying) R.drawable.pause else R.drawable.play),
                            contentDescription = if (isPlaying) "Pause" else "Play",
                            tint = Color.Black,
                            modifier = Modifier.size(28.dp),
                        )
                    }

                    IconButton(
                        onClick = {
                            val maxPos = exoPlayer.duration.takeIf { it > 0L } ?: Long.MAX_VALUE
                            exoPlayer.seekTo((exoPlayer.currentPosition + 10_000L).coerceAtMost(maxPos))
                        },
                        modifier = Modifier
                            .size(42.dp)
                            .clip(CircleShape)
                            .background(Color.Black.copy(alpha = 0.55f)),
                    ) {
                        Icon(
                            painter = painterResource(R.drawable.skip_next),
                            contentDescription = "Forward 10s",
                            tint = Color.White,
                            modifier = Modifier.size(22.dp),
                        )
                    }
                }

                // Bottom seekbar & timestamps
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .align(Alignment.BottomCenter)
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                ) {
                    val activePos = if (isDraggingSlider) sliderDragPositionMs else currentPositionMs
                    val total = durationMs.coerceAtLeast(1L)
                    Slider(
                        value = (activePos.toFloat() / total.toFloat()).coerceIn(0f, 1f),
                        onValueChange = { frac ->
                            isDraggingSlider = true
                            sliderDragPositionMs = (frac * total).toLong()
                        },
                        onValueChangeFinished = {
                            exoPlayer.seekTo(sliderDragPositionMs)
                            currentPositionMs = sliderDragPositionMs
                            isDraggingSlider = false
                        },
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(24.dp),
                        colors = SliderDefaults.colors(
                            thumbColor = MaterialTheme.colorScheme.primary,
                            activeTrackColor = MaterialTheme.colorScheme.primary,
                            inactiveTrackColor = Color.White.copy(alpha = 0.35f),
                        ),
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = "${formatVideoTime(activePos)} / ${formatVideoTime(durationMs)}",
                            color = Color.White,
                            style = MaterialTheme.typography.labelSmall,
                        )
                        if (onFullscreenToggle != null) {
                            IconButton(
                                onClick = onFullscreenToggle,
                                modifier = Modifier.size(28.dp),
                            ) {
                                Icon(
                                    painter = painterResource(R.drawable.fullscreen),
                                    contentDescription = "Fullscreen",
                                    tint = Color.White,
                                    modifier = Modifier.size(18.dp),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(UnstableApi::class)
fun prepareVideoExoPlayer(
    exoPlayer: ExoPlayer,
    videoUrl: String,
    audioUrl: String?,
    seekPositionMs: Long = 0L,
) {
    val dsFactory = YTPlayerUtils.createVideoDataSourceFactory()
    val source = when {
        audioUrl != null -> {
            val vSrc = ProgressiveMediaSource.Factory(dsFactory)
                .createMediaSource(MediaItem.fromUri(videoUrl))
            val aSrc = ProgressiveMediaSource.Factory(dsFactory)
                .createMediaSource(MediaItem.fromUri(audioUrl))
            MergingMediaSource(true, true, vSrc, aSrc)
        }
        videoUrl.contains(".m3u8") -> {
            HlsMediaSource.Factory(dsFactory)
                .createMediaSource(MediaItem.fromUri(videoUrl))
        }
        else -> {
            ProgressiveMediaSource.Factory(dsFactory)
                .createMediaSource(MediaItem.fromUri(videoUrl))
        }
    }
    exoPlayer.setMediaSource(source)
    exoPlayer.prepare()
    if (seekPositionMs > 0L) {
        exoPlayer.seekTo(seekPositionMs)
    }
    exoPlayer.playWhenReady = true
}

private fun formatVideoSpeed(bytesPerSec: Double): String {
    val kb = bytesPerSec / 1024.0
    return if (kb >= 1024.0) {
        String.format(java.util.Locale.US, "%.1f MB/s", kb / 1024.0)
    } else {
        String.format(java.util.Locale.US, "%.0f KB/s", kb.coerceAtLeast(1.0))
    }
}

private fun formatVideoTime(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val mins = totalSec / 60L
    val secs = totalSec % 60L
    return String.format(java.util.Locale.US, "%d:%02d", mins, secs)
}
