package com.arturo254.opentune.utils

import android.content.Intent
import android.net.Uri
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.Ndef
import android.nfc.tech.NdefFormatable
import android.os.Build
import com.arturo254.opentune.db.entities.Playlist
import com.arturo254.opentune.db.entities.Song

data class SharedPlaylistPayload(
    val name: String,
    val browseId: String?,
    val songIds: List<String>,
)

object PlaylistShareUtils {
    private const val MAX_NFC_SONGS = 35

    fun buildShareUri(playlist: Playlist, songs: List<Song>): Uri {
        val builder = Uri.Builder()
            .scheme("opentune")
            .authority("share-playlist")
            .appendQueryParameter("name", playlist.playlist.name)

        playlist.playlist.browseId?.takeIf { it.isNotBlank() }?.let { bid ->
            builder.appendQueryParameter("id", bid)
        }

        val ids = songs.map { it.id }.filter { it.isNotBlank() }.distinct().take(MAX_NFC_SONGS)
        if (ids.isNotEmpty()) {
            builder.appendQueryParameter("songs", ids.joinToString(","))
        }
        return builder.build()
    }

    fun parseShareUri(uri: Uri): SharedPlaylistPayload? {
        if (!uri.scheme.equals("opentune", ignoreCase = true) ||
            !uri.authority.equals("share-playlist", ignoreCase = true)
        ) {
            return null
        }
        val name = uri.getQueryParameter("name")?.takeIf { it.isNotBlank() } ?: "Shared Playlist"
        val browseId = uri.getQueryParameter("id")?.takeIf { it.isNotBlank() }
        val songIds = uri.getQueryParameter("songs")
            ?.split(",")
            ?.map { it.trim() }
            ?.filter { it.isNotBlank() }
            .orEmpty()
        if (browseId == null && songIds.isEmpty()) return null
        return SharedPlaylistPayload(name = name, browseId = browseId, songIds = songIds)
    }

    @Suppress("DEPRECATION")
    fun extractUriFromNfcIntent(intent: Intent): Uri? {
        if (intent.action != NfcAdapter.ACTION_NDEF_DISCOVERED) return null
        val rawMessages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES, NdefMessage::class.java)
        } else {
            intent.getParcelableArrayExtra(NfcAdapter.EXTRA_NDEF_MESSAGES)
        } ?: return null

        for (raw in rawMessages) {
            val msg = raw as? NdefMessage ?: continue
            for (record in msg.records) {
                record.toUri()?.let { return it }
            }
        }
        return null
    }

    fun writeNdefUriToTag(tag: Tag, uriString: String): Result<Unit> = runCatching {
        val record = NdefRecord.createUri(uriString)
        val message = NdefMessage(arrayOf(record))

        val ndef = Ndef.get(tag)
        if (ndef != null) {
            ndef.connect()
            try {
                if (!ndef.isWritable) {
                    error("This NFC tag is read-only")
                }
                val size = message.toByteArray().size
                if (ndef.maxSize < size) {
                    error("NFC tag capacity (${ndef.maxSize}B) is smaller than playlist link (${size}B)")
                }
                ndef.writeNdefMessage(message)
            } finally {
                runCatching { ndef.close() }
            }
        } else {
            val formatable = NdefFormatable.get(tag)
                ?: error("Tag does not support NDEF")
            formatable.connect()
            try {
                formatable.format(message)
            } finally {
                runCatching { formatable.close() }
            }
        }
    }
}
