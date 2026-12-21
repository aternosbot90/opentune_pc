/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */

package com.arturo254.opentune.ai

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.withContext
import java.io.BufferedInputStream
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.zip.ZipInputStream

data class OfflineSpeechPack(
    val id: String,
    val label: String,
    val subtitle: String,
    val url: String,
    val approxSizeMb: Int,
)

data class SpeechDownloadState(
    val packId: String? = null,
    val progress: Int = 0, // 0..100
    val status: String = "",
    val error: String? = null,
)

object OfflineSpeechModelManager {
    val PACKS: List<OfflineSpeechPack> = listOf(
        OfflineSpeechPack(
            id = "en-in",
            label = "Hinglish / English (India)",
            subtitle = "Best for English + Hinglish songs & commands",
            url = "https://alphacephei.com/vosk/models/vosk-model-small-en-in-0.4.zip",
            approxSizeMb = 36,
        ),
        OfflineSpeechPack(
            id = "en",
            label = "English (US)",
            subtitle = "Fast lightweight offline English recognition",
            url = "https://alphacephei.com/vosk/models/vosk-model-small-en-us-0.15.zip",
            approxSizeMb = 40,
        ),
        OfflineSpeechPack(
            id = "hi",
            label = "Hindi (हिन्दी)",
            subtitle = "Native Hindi speech recognition offline",
            url = "https://alphacephei.com/vosk/models/vosk-model-small-hi-0.22.zip",
            approxSizeMb = 42,
        ),
    )

    val downloadState = MutableStateFlow(SpeechDownloadState())
    val installedIds = MutableStateFlow<Set<String>>(emptySet())

    private fun modelsRoot(context: Context): File = File(context.filesDir, "vosk-models")

    fun modelDir(context: Context, packId: String): File = File(modelsRoot(context), packId)

    fun refreshInstalled(context: Context): Set<String> {
        val set = PACKS.filter { isInstalled(context, it.id) }.map { it.id }.toSet()
        installedIds.value = set
        return set
    }

    fun isInstalled(context: Context, packId: String): Boolean {
        val dir = modelDir(context, packId)
        if (!dir.isDirectory) return false
        return File(dir, "am").exists() || File(dir, "conf").exists() || File(dir, "graph").exists()
    }

    fun getBestInstalledPackId(context: Context, preferred: String): String? {
        val installed = refreshInstalled(context)
        if (installed.isEmpty()) return null
        if (preferred != "auto" && preferred in installed) return preferred
        // Auto-detect priority: Hinglish/EN-IN first, then EN-US, then Hindi
        return listOf("en-in", "en", "hi").firstOrNull { it in installed }
    }

    fun deletePack(context: Context, packId: String) {
        runCatching { modelDir(context, packId).deleteRecursively() }
        refreshInstalled(context)
    }

    suspend fun downloadPack(context: Context, pack: OfflineSpeechPack): Result<Unit> = withContext(Dispatchers.IO) {
        runCatching {
            val root = modelsRoot(context).apply { mkdirs() }
            val zipFile = File(root, "${pack.id}.zip")
            val tmpExtract = File(root, "${pack.id}_tmp")
            val finalDir = modelDir(context, pack.id)

            downloadState.value = SpeechDownloadState(pack.id, 0, "Connecting...")
            runCatching { if (tmpExtract.exists()) tmpExtract.deleteRecursively() }
            runCatching { if (zipFile.exists()) zipFile.delete() }

            val conn = (URL(pack.url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 20000
                readTimeout = 30000
                instanceFollowRedirects = true
            }
            try {
                val code = conn.responseCode
                if (code !in 200..299) error("Download failed (HTTP $code)")
                val totalBytes = conn.contentLengthLong.takeIf { it > 0 } ?: (pack.approxSizeMb * 1024L * 1024L)
                var readBytes = 0L
                val buf = ByteArray(16 * 1024)
                BufferedInputStream(conn.inputStream).use { input ->
                    FileOutputStream(zipFile).use { output ->
                        while (true) {
                            val n = input.read(buf)
                            if (n <= 0) break
                            output.write(buf, 0, n)
                            readBytes += n
                            val pct = ((readBytes * 85L) / totalBytes).toInt().coerceIn(0, 85)
                            downloadState.value = SpeechDownloadState(pack.id, pct, "Downloading ${readBytes / (1024 * 1024)} MB...")
                        }
                    }
                }
            } finally {
                conn.disconnect()
            }

            downloadState.value = SpeechDownloadState(pack.id, 88, "Extracting offline model...")
            tmpExtract.mkdirs()
            ZipInputStream(BufferedInputStream(zipFile.inputStream())).use { zis ->
                var entry = zis.nextEntry
                val buf = ByteArray(16 * 1024)
                while (entry != null) {
                    val outFile = File(tmpExtract, entry.name)
                    // Protect against zip path traversal
                    if (!outFile.canonicalPath.startsWith(tmpExtract.canonicalPath)) {
                        zis.closeEntry()
                        entry = zis.nextEntry
                        continue
                    }
                    if (entry.isDirectory) {
                        outFile.mkdirs()
                    } else {
                        outFile.parentFile?.mkdirs()
                        FileOutputStream(outFile).use { fos ->
                            while (true) {
                                val n = zis.read(buf)
                                if (n <= 0) break
                                fos.write(buf, 0, n)
                            }
                        }
                    }
                    zis.closeEntry()
                    entry = zis.nextEntry
                }
            }
            runCatching { zipFile.delete() }

            // Unwrap single nested folder inside zip (Vosk zips contain vosk-model-small-xxx/)
            val nested = tmpExtract.listFiles()?.singleOrNull { it.isDirectory }
            val sourceDir = nested ?: tmpExtract
            runCatching { if (finalDir.exists()) finalDir.deleteRecursively() }
            if (!sourceDir.renameTo(finalDir)) {
                sourceDir.copyRecursively(finalDir, overwrite = true)
            }
            runCatching { if (tmpExtract.exists()) tmpExtract.deleteRecursively() }

            refreshInstalled(context)
            downloadState.value = SpeechDownloadState(null, 100, "${pack.label} ready offline!")
        }.onFailure { err ->
            downloadState.value = SpeechDownloadState(null, 0, "", err.message ?: "Download failed")
        }
    }
}
