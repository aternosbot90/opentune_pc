/*
 * OpenTune Project Original
 * Arturo254 (github.com/Arturo254)
 *
 * DownloadQueueScreen author:
 * RajnishKMehta (github.com/RajnishKMehta)
 *
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ui.screens

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.media3.exoplayer.offline.Download
import androidx.navigation.NavController
import coil3.compose.AsyncImage
import com.arturo254.opentune.R
import com.arturo254.opentune.ui.component.EmptyPlaceholder
import com.arturo254.opentune.viewmodels.DownloadItem
import com.arturo254.opentune.viewmodels.DownloadQueueViewModel

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DownloadQueueScreen(
    navController: NavController,
    viewModel: DownloadQueueViewModel = hiltViewModel(),
) {
    val downloads by viewModel.downloads.collectAsState()
    val isPaused by viewModel.downloadsPaused.collectAsState()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.download_queue)) },
                navigationIcon = {
                    IconButton(onClick = { navController.popBackStack() }) {
                        Icon(
                            painter = painterResource(R.drawable.arrow_back),
                            contentDescription = null
                        )
                    }
                },
                actions = {
                    if (downloads.isNotEmpty()) {
                        IconButton(
                            onClick = {
                                if (isPaused) viewModel.resumeAll() else viewModel.pauseAll()
                            }
                        ) {
                            Icon(
                                painter = painterResource(if (isPaused) R.drawable.play else R.drawable.pause),
                                contentDescription = null
                            )
                        }
                        IconButton(onClick = { viewModel.removeAll() }) {
                            Icon(
                                painter = painterResource(R.drawable.close),
                                contentDescription = null
                            )
                        }
                    }
                }
            )
        }
    ) { paddingValues ->
        if (downloads.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(paddingValues),
                contentAlignment = Alignment.Center
            ) {
                EmptyPlaceholder(
                    icon = R.drawable.downloading,
                    text = stringResource(R.string.no_active_downloads)
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(paddingValues),
                contentPadding = PaddingValues(bottom = 80.dp)
            ) {
                items(downloads, key = { it.download.request.id }) { item ->
                    DownloadQueueItem(
                        item = item,
                        onRemove = { viewModel.removeDownload(item.download.request.id) }
                    )
                }
            }
        }
    }
}

@Composable
fun DownloadQueueItem(
    item: DownloadItem,
    onRemove: () -> Unit,
) {
    val progress = (item.percent / 100f).coerceIn(0f, 1f)
    val animatedProgress by animateFloatAsState(targetValue = progress, label = "DownloadProgress")

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        AsyncImage(
            model = item.song?.song?.thumbnailUrl,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .size(56.dp)
                .clip(RoundedCornerShape(8.dp)),
            placeholder = painterResource(R.drawable.music_note)
        )

        Spacer(modifier = Modifier.width(16.dp))

        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = item.title,
                style = MaterialTheme.typography.bodyLarge,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )

            val baseStatus = when (item.download.state) {
                Download.STATE_QUEUED -> stringResource(R.string.queued)
                Download.STATE_DOWNLOADING -> stringResource(R.string.downloading)
                Download.STATE_RESTARTING -> stringResource(R.string.restarting)
                Download.STATE_FAILED -> stringResource(R.string.failed)
                Download.STATE_STOPPED -> stringResource(R.string.paused)
                else -> ""
            }
            val statusText = if (item.download.state == Download.STATE_DOWNLOADING) {
                buildList {
                    add(baseStatus)
                    add("${item.percent.toInt()}%")
                    if (item.speedBytesPerSec > 0.0) {
                        add(formatDownloadSpeed(item.speedBytesPerSec))
                    }
                    item.etaSeconds?.let { add(formatEta(it)) }
                }.joinToString(" • ")
            } else if (item.download.state == Download.STATE_STOPPED && item.percent > 0f) {
                "$baseStatus • ${item.percent.toInt()}%"
            } else {
                baseStatus
            }

            Text(
                text = statusText,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.secondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )

            Spacer(modifier = Modifier.height(4.dp))

            if (item.download.state == Download.STATE_DOWNLOADING || item.download.state == Download.STATE_STOPPED) {
                LinearProgressIndicator(
                    progress = { animatedProgress },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(4.dp)
                        .clip(RoundedCornerShape(2.dp)),
                )
            }
        }

        IconButton(onClick = onRemove) {
            Icon(
                painter = painterResource(R.drawable.close),
                contentDescription = stringResource(R.string.remove),
                modifier = Modifier.size(20.dp)
            )
        }
    }
}

private fun formatDownloadSpeed(bytesPerSec: Double): String {
    val kbPerSec = bytesPerSec / 1024.0
    return if (kbPerSec >= 1024.0) {
        String.format(java.util.Locale.US, "%.1f MB/s", kbPerSec / 1024.0)
    } else {
        String.format(java.util.Locale.US, "%.0f KB/s", kbPerSec.coerceAtLeast(1.0))
    }
}

private fun formatEta(seconds: Long): String {
    val s = seconds.coerceAtLeast(1L)
    val mins = s / 60L
    val remSec = s % 60L
    return when {
        mins >= 60L -> "${mins / 60L}h ${mins % 60L}m left"
        mins > 0L -> "${mins}m ${remSec}s left"
        else -> "${remSec}s left"
    }
}
