package com.arturo254.opentune.ui.component

import android.app.Activity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.nfc.NfcAdapter
import android.provider.Settings
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.arturo254.opentune.LocalDatabase
import com.arturo254.opentune.LocalPlayerConnection
import com.arturo254.opentune.R
import com.arturo254.opentune.db.entities.Playlist
import com.arturo254.opentune.db.entities.PlaylistEntity
import com.arturo254.opentune.db.entities.PlaylistSongMap
import com.arturo254.opentune.db.entities.Song
import com.arturo254.opentune.extensions.toMediaItem
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.SongItem
import com.arturo254.opentune.models.toMediaMetadata
import com.arturo254.opentune.playback.queues.ListQueue
import com.arturo254.opentune.utils.PlaylistShareUtils
import com.arturo254.opentune.utils.SharedPlaylistPayload
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun SharePlaylistNfcDialog(
    playlist: Playlist,
    songs: List<Song>,
    onDismiss: () -> Unit,
) {
    val context = LocalContext.current
    val activity = context as? Activity
    val shareUri = remember(playlist.id, songs) {
        PlaylistShareUtils.buildShareUri(playlist, songs).toString()
    }
    val nfcAdapter = remember(context) { NfcAdapter.getDefaultAdapter(context) }
    var nfcStatus by remember {
        mutableStateOf(
            when {
                nfcAdapter == null -> "NFC is not supported on this device"
                !nfcAdapter.isEnabled -> "Turn on NFC in Settings to write tags or tap phones"
                else -> "Hold an NFC tag or friend's phone near the back of your device"
            }
        )
    }
    var nfcSuccess by remember { mutableStateOf(false) }

    DisposableEffect(nfcAdapter, activity, shareUri) {
        if (nfcAdapter != null && nfcAdapter.isEnabled && activity != null) {
            val flags = NfcAdapter.FLAG_READER_NFC_A or
                NfcAdapter.FLAG_READER_NFC_B or
                NfcAdapter.FLAG_READER_NFC_F or
                NfcAdapter.FLAG_READER_NFC_V
            nfcAdapter.enableReaderMode(
                activity,
                { tag ->
                    val res = PlaylistShareUtils.writeNdefUriToTag(tag, shareUri)
                    activity.runOnUiThread {
                        res.onSuccess {
                            nfcSuccess = true
                            nfcStatus = "NFC tag programmed! Tap any phone to open this playlist."
                        }.onFailure { err ->
                            nfcSuccess = false
                            nfcStatus = err.message ?: "Failed to write NFC tag"
                        }
                    }
                },
                flags,
                null
            )
        }
        onDispose {
            if (nfcAdapter != null && activity != null) {
                runCatching { nfcAdapter.disableReaderMode(activity) }
            }
        }
    }

    DefaultDialog(
        onDismiss = onDismiss,
        icon = {
            Icon(
                painter = painterResource(R.drawable.share),
                contentDescription = null,
            )
        },
        title = {
            Text(
                text = "Share \"${playlist.playlist.name}\"",
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        },
        buttons = {
            TextButton(onClick = onDismiss) {
                Text("Close")
            }
        },
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = "Direct Link",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary,
            )
            Surface(
                shape = MaterialTheme.shapes.medium,
                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(
                    text = shareUri,
                    style = MaterialTheme.typography.bodySmall,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(10.dp),
                )
            }
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedButton(
                    onClick = {
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                        cm.setPrimaryClip(ClipData.newPlainText("OpenTune Playlist", shareUri))
                        Toast.makeText(context, "Playlist link copied", Toast.LENGTH_SHORT).show()
                    },
                    modifier = Modifier.weight(1f),
                ) {
                    Text("Copy Link")
                }
                Button(
                    onClick = {
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, shareUri)
                        }
                        context.startActivity(Intent.createChooser(sendIntent, "Share Playlist"))
                    },
                    modifier = Modifier.weight(1f),
                ) {
                    Text("Share Link")
                }
            }

            HorizontalDivider()

            Text(
                text = "NFC Tag & Tap-to-Share",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary,
            )
            Text(
                text = nfcStatus,
                style = MaterialTheme.typography.bodySmall,
                color = if (nfcSuccess) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (nfcAdapter != null && !nfcAdapter.isEnabled) {
                OutlinedButton(
                    onClick = {
                        runCatching { context.startActivity(Intent(Settings.ACTION_NFC_SETTINGS)) }
                    },
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text("Open NFC Settings")
                }
            }
        }
    }
}

@Composable
fun ImportSharedPlaylistDialog(
    uri: Uri,
    onDismiss: () -> Unit,
    onImported: (String) -> Unit,
) {
    val payload: SharedPlaylistPayload? = remember(uri) { PlaylistShareUtils.parseShareUri(uri) }
    if (payload == null) {
        LaunchedEffect(uri) { onDismiss() }
        return
    }

    val context = LocalContext.current
    val database = LocalDatabase.current
    val playerConnection = LocalPlayerConnection.current
    val scope = rememberCoroutineScope()

    var isLoading by remember { mutableStateOf(true) }
    var resolvedSongs by remember { mutableStateOf<List<SongItem>>(emptyList()) }
    var keepSynced by remember { mutableStateOf(payload.browseId != null) }

    LaunchedEffect(payload) {
        isLoading = true
        resolvedSongs = withContext(Dispatchers.IO) {
            if (payload.browseId != null) {
                YouTube.playlist(payload.browseId).getOrNull()?.songs.orEmpty()
            } else {
                emptyList()
            }.ifEmpty {
                if (payload.songIds.isNotEmpty()) {
                    YouTube.queue(payload.songIds).getOrNull().orEmpty()
                } else {
                    emptyList()
                }
            }
        }
        isLoading = false
    }

    DefaultDialog(
        onDismiss = onDismiss,
        icon = {
            Icon(
                painter = painterResource(R.drawable.playlist_add),
                contentDescription = null,
            )
        },
        title = {
            Text(
                text = payload.name,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        },
        buttons = {
            TextButton(onClick = onDismiss) {
                Text("Cancel")
            }
            if (!isLoading && resolvedSongs.isNotEmpty()) {
                OutlinedButton(
                    onClick = {
                        playerConnection?.playQueue(
                            ListQueue(
                                title = payload.name,
                                items = resolvedSongs.map { it.toMediaItem() },
                            )
                        )
                        onDismiss()
                    },
                ) {
                    Text("Play")
                }
                Spacer(modifier = Modifier.width(6.dp))
                Button(
                    onClick = {
                        scope.launch {
                            val newId = withContext(Dispatchers.IO) {
                                val entity = PlaylistEntity(
                                    name = payload.name,
                                    browseId = if (keepSynced) payload.browseId else null,
                                    isAutoSync = keepSynced && payload.browseId != null,
                                    isLocal = !(keepSynced && payload.browseId != null),
                                    remoteSongCount = resolvedSongs.size,
                                )
                                database.query {
                                    insert(entity)
                                    resolvedSongs.forEachIndexed { idx, songItem ->
                                        insert(songItem.toMediaMetadata())
                                        insert(
                                            PlaylistSongMap(
                                                songId = songItem.id,
                                                playlistId = entity.id,
                                                position = idx,
                                            )
                                        )
                                    }
                                }
                                entity.id
                            }
                            Toast.makeText(context, "Added \"${payload.name}\" to library", Toast.LENGTH_SHORT).show()
                            onImported(newId)
                        }
                    },
                ) {
                    Text("Add to Library")
                }
            }
        },
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (isLoading) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                    Text("Loading shared playlist...", style = MaterialTheme.typography.bodyMedium)
                }
            } else if (resolvedSongs.isEmpty()) {
                Text(
                    text = "Could not load tracks from this shared playlist.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.error,
                )
            } else {
                Text(
                    text = "${resolvedSongs.size} songs ready to import",
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium,
                )
                resolvedSongs.take(4).forEach { song ->
                    Text(
                        text = "• ${song.title} — ${song.artists.joinToString { it.name }}",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (resolvedSongs.size > 4) {
                    Text(
                        text = "+ ${resolvedSongs.size - 4} more songs",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                if (payload.browseId != null) {
                    Spacer(modifier = Modifier.height(4.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "Keep synced with original",
                                style = MaterialTheme.typography.bodyMedium,
                            )
                            Text(
                                text = "Auto-update when the creator edits this playlist",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Switch(
                            checked = keepSynced,
                            onCheckedChange = { keepSynced = it },
                        )
                    }
                }
            }
        }
    }
}
