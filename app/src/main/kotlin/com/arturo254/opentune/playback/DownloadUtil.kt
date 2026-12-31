/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */



package com.arturo254.opentune.playback

import android.content.Context
import android.media.MediaCodecList
import android.net.ConnectivityManager
import androidx.core.content.getSystemService
import androidx.core.net.toUri
import androidx.media3.database.DatabaseProvider
import androidx.media3.datasource.ResolvingDataSource
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.okhttp.OkHttpDataSource
import androidx.media3.exoplayer.offline.Download
import androidx.media3.exoplayer.offline.DownloadManager
import androidx.media3.exoplayer.offline.DownloadNotificationHelper
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.YouTubeClient
import com.arturo254.opentune.constants.AudioQuality
import com.arturo254.opentune.constants.AudioQualityKey
import com.arturo254.opentune.constants.PlayerStreamClient
import com.arturo254.opentune.constants.PlayerStreamClientKey
import com.arturo254.opentune.db.MusicDatabase
import com.arturo254.opentune.db.entities.FormatEntity
import com.arturo254.opentune.db.entities.SongEntity
import com.arturo254.opentune.di.DownloadCache
import com.arturo254.opentune.di.PlayerCache
import com.arturo254.opentune.utils.YTPlayerUtils
import com.arturo254.opentune.utils.StreamClientUtils
import com.arturo254.opentune.utils.enumPreference
import com.arturo254.opentune.constants.NetworkMeteredKey
import com.arturo254.opentune.utils.dataStore
import com.arturo254.opentune.utils.get
import com.arturo254.opentune.models.toMediaMetadata
import androidx.media3.exoplayer.offline.DownloadService
import com.arturo254.opentune.constants.AutoDownloadArtworkKey
import com.arturo254.opentune.constants.AutoDownloadLyricsKey
import com.arturo254.opentune.constants.AutoDownloadOnLikeKey
import com.arturo254.opentune.db.entities.LyricsEntity
import com.arturo254.opentune.lyrics.LyricsHelper
import com.arturo254.opentune.utils.reportException
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import okhttp3.ConnectionPool
import okhttp3.Dispatcher
import okhttp3.OkHttpClient
import java.time.LocalDateTime
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class DownloadUtil
@Inject
constructor(
    @ApplicationContext val context: Context,
    val database: MusicDatabase,
    val databaseProvider: DatabaseProvider,
    @DownloadCache val downloadCache: Cache,
    @PlayerCache val playerCache: Cache,
    val lyricsHelper: LyricsHelper,
) {
    private val connectivityManager = context.getSystemService<ConnectivityManager>()!!
    private val audioQuality by enumPreference(context, AudioQualityKey, AudioQuality.AUTO)
    private val preferredStreamClient by enumPreference(context, PlayerStreamClientKey, PlayerStreamClient.ANDROID_VR)
    private val songUrlCache = ConcurrentHashMap<String, Pair<String, Long>>()
    private val avoidStreamCodecs: Set<String> by lazy {
        if (deviceSupportsMimeType("audio/opus")) emptySet() else setOf("opus")
    }
    private val mediaOkHttpClient: OkHttpClient by lazy {
        val dispatcher = Dispatcher().apply {
            maxRequests = 64
            maxRequestsPerHost = 24
        }
        val pool = ConnectionPool(16, 5, TimeUnit.MINUTES)

        OkHttpClient
            .Builder()
            .proxy(YouTube.streamProxy)
            .dispatcher(dispatcher)
            .connectionPool(pool)
            .connectTimeout(10, TimeUnit.SECONDS)
            .readTimeout(20, TimeUnit.SECONDS)
            .retryOnConnectionFailure(true)
            .followRedirects(true)
            .followSslRedirects(true)
            .addInterceptor { chain ->
                val request = chain.request()
                val host = request.url.host
                val isYouTubeMediaHost =
                    host.endsWith("googlevideo.com") ||
                        host.endsWith("googleusercontent.com") ||
                        host.endsWith("youtube.com") ||
                        host.endsWith("youtube-nocookie.com") ||
                        host.endsWith("ytimg.com")

                if (!isYouTubeMediaHost) return@addInterceptor chain.proceed(request)

                val clientParam = request.url.queryParameter("c")?.trim().orEmpty()

                val userAgent = StreamClientUtils.resolveUserAgent(clientParam)
                val originReferer = StreamClientUtils.resolveOriginReferer(clientParam)

                val builder = request.newBuilder().header("User-Agent", userAgent)
                originReferer.origin?.let { builder.header("Origin", it) }
                originReferer.referer?.let { builder.header("Referer", it) }

                chain.proceed(builder.build())
            }.build()
    }

    data class DownloadProgressStats(
        val bytesDownloaded: Long = 0L,
        val contentLength: Long = -1L,
        val percent: Float = 0f,
        val speedBytesPerSec: Double = 0.0,
        val etaSeconds: Long? = null,
    )

    private data class SpeedSample(
        val bytes: Long,
        val timeMs: Long,
        val smoothedSpeed: Double,
    )

    val downloads = MutableStateFlow<Map<String, Download>>(emptyMap())
    val downloadStats = MutableStateFlow<Map<String, DownloadProgressStats>>(emptyMap())
    private val speedSamples = ConcurrentHashMap<String, SpeedSample>()
    private val downloadRetryCount = ConcurrentHashMap<String, Int>()
    private val MAX_DOWNLOAD_RETRIES = 4

    private val dataSourceFactory =
        ResolvingDataSource.Factory(
            CacheDataSource
                .Factory()
                .setCache(playerCache)
                .setUpstreamDataSourceFactory(
                    OkHttpDataSource.Factory(
                        mediaOkHttpClient,
                    ),
                ),
        ) { dataSpec ->
            val mediaId = dataSpec.key ?: error("No media id")
            val length = if (dataSpec.length >= 0) dataSpec.length else 1
            if (playerCache.isCached(mediaId, dataSpec.position, length)) {
                return@Factory dataSpec
            }
            songUrlCache[mediaId]?.takeIf { it.second > System.currentTimeMillis() + 60_000L }?.let {
                return@Factory dataSpec.withUri(it.first.toUri())
            }
            var playbackDataResult: Result<YTPlayerUtils.PlaybackData>? = null
            for (attempt in 0..2) {
                playbackDataResult = runBlocking(Dispatchers.IO) {
                    val networkMeteredPref = context.dataStore.get(NetworkMeteredKey, true)
                    kotlinx.coroutines.withTimeoutOrNull(20_000L) {
                        YTPlayerUtils.playerResponseForPlayback(
                            mediaId,
                            audioQuality = audioQuality,
                            preferredStreamClient = preferredStreamClient,
                            connectivityManager = connectivityManager,
                            networkMetered = networkMeteredPref,
                            avoidCodecs = avoidStreamCodecs,
                        )
                    } ?: Result.failure(java.net.SocketTimeoutException("Download stream resolution timed out"))
                }
                if (playbackDataResult.isSuccess) break
                YTPlayerUtils.invalidateCachedStreamUrls(mediaId)
                songUrlCache.remove(mediaId)
                if (attempt < 2) {
                    Thread.sleep(300L * (attempt + 1))
                }
            }
            val playbackData = playbackDataResult?.getOrThrow() ?: error("No playback data for $mediaId")
            val format = playbackData.format

            database.query {
                upsert(
                    FormatEntity(
                        id = mediaId,
                        itag = format.itag,
                        mimeType = format.mimeType.split(";")[0],
                        codecs = format.mimeType.split("codecs=").getOrNull(1)?.removeSurrounding("\"").orEmpty(),
                        bitrate = format.bitrate,
                        sampleRate = format.audioSampleRate,
                        contentLength = format.contentLength ?: 0L,
                        loudnessDb = playbackData.audioConfig?.loudnessDb,
                        perceptualLoudnessDb = playbackData.audioConfig?.perceptualLoudnessDb,
                        playbackUrl = playbackData.playbackTracking?.videostatsPlaybackUrl?.baseUrl
                    ),
                )

                val now = LocalDateTime.now()
                val existing = getSongByIdBlocking(mediaId)?.song

                val updatedSong = if (existing != null) {
                    if (existing.dateDownload == null) existing.copy(dateDownload = now) else existing
                } else {
                    SongEntity(
                        id = mediaId,
                        title = playbackData.videoDetails?.title ?: "Unknown",
                        duration = playbackData.videoDetails?.lengthSeconds?.toIntOrNull() ?: 0,
                        thumbnailUrl = playbackData.videoDetails?.thumbnail?.thumbnails?.lastOrNull()?.url,
                        dateDownload = now
                    )
                }

                upsert(updatedSong)
            }

            val streamUrl = playbackData.streamUrl

            songUrlCache[mediaId] = streamUrl to (System.currentTimeMillis() + (playbackData.streamExpiresInSeconds * 1000L))
            dataSpec.withUri(streamUrl.toUri())
        }

    val downloadNotificationHelper =
        DownloadNotificationHelper(context, ExoDownloadService.CHANNEL_ID)

    private val retryJobs = java.util.concurrent.ConcurrentHashMap<String, kotlinx.coroutines.Job>()
    private val cancelledPrefs by lazy {
        context.getSharedPreferences("opentune_cancelled_downloads", Context.MODE_PRIVATE)
    }

    fun isCancelled(songId: String): Boolean =
        cancelledPrefs.getStringSet("ids", emptySet())?.contains(songId) == true

    fun markCancelled(songIds: Collection<String>) {
        if (songIds.isEmpty()) return
        val current = cancelledPrefs.getStringSet("ids", emptySet())?.toMutableSet() ?: mutableSetOf()
        current.addAll(songIds)
        cancelledPrefs.edit().putStringSet("ids", current).apply()
        songIds.forEach { id ->
            retryJobs.remove(id)?.cancel()
            downloadRetryCount.remove(id)
            songUrlCache.remove(id)
        }
    }

    fun clearCancelled(songId: String) {
        val existing = cancelledPrefs.getStringSet("ids", emptySet()) ?: return
        if (existing.contains(songId)) {
            val next = existing.toMutableSet().apply { remove(songId) }
            cancelledPrefs.edit().putStringSet("ids", next).apply()
        }
    }

    val downloadManager: DownloadManager =
        DownloadManager(
            context,
            databaseProvider,
            downloadCache,
            dataSourceFactory,
            Executors.newFixedThreadPool(10)
        ).apply {
            maxParallelDownloads = 10
            addListener(
                object : DownloadManager.Listener {
                    override fun onDownloadChanged(
                        downloadManager: DownloadManager,
                        download: Download,
                        finalException: Exception?,
                    ) {
                        downloads.update { map ->
                            map.toMutableMap().apply {
                                set(download.request.id, download)
                            }
                        }
                        when (download.state) {
                            Download.STATE_COMPLETED -> {
                                clearCancelled(download.request.id)
                                downloadRetryCount.remove(download.request.id)
                                speedSamples.remove(download.request.id)
                                syncOfflineAssets(download.request.id)
                            }
                            Download.STATE_DOWNLOADING -> {
                                clearCancelled(download.request.id)
                                syncOfflineAssets(download.request.id)
                            }
                            Download.STATE_FAILED -> {
                                YTPlayerUtils.invalidateCachedStreamUrls(download.request.id)
                                songUrlCache.remove(download.request.id)
                                if (isCancelled(download.request.id)) return
                                retryJobs.remove(download.request.id)?.cancel()
                                retryJobs[download.request.id] = CoroutineScope(Dispatchers.IO).launch {
                                    val retries = downloadRetryCount.getOrDefault(download.request.id, 0)
                                    val delayMs = ((retries + 1) * 1500L).coerceAtMost(20_000L)
                                    downloadRetryCount[download.request.id] = retries + 1
                                    delay(delayMs)
                                    if (isCancelled(download.request.id) || downloads.value[download.request.id] == null) {
                                        return@launch
                                    }
                                    try {
                                        DownloadService.sendAddDownload(
                                            context,
                                            ExoDownloadService::class.java,
                                            download.request,
                                            false,
                                        )
                                    } catch (e: Exception) {
                                        reportException(e)
                                    }
                                }
                            }
                            Download.STATE_REMOVING -> {
                                markCancelled(listOf(download.request.id))
                            }
                        }
                    }

                    override fun onDownloadRemoved(
                        downloadManager: DownloadManager,
                        download: Download,
                    ) {
                        downloads.update { map ->
                            map.toMutableMap().apply {
                                remove(download.request.id)
                            }
                        }
                        downloadRetryCount.remove(download.request.id)
                        speedSamples.remove(download.request.id)
                        songUrlCache.remove(download.request.id)
                    }
                }
            )
        }

    init {
        CoroutineScope(Dispatchers.IO).launch {
            val result = mutableMapOf<String, Download>()
            downloadManager.downloadIndex.getDownloads().use { cursor ->
                while (cursor.moveToNext()) {
                    result[cursor.download.request.id] = cursor.download
                }
            }
            downloads.value = result
            retryFailedDownloads()
            syncLikedSongsDownloads()

            // Live speed/percentage/ETA sampler for active downloads
            launch {
                while (isActive) {
                    val active = downloadManager.currentDownloads
                    if (active.isNotEmpty()) {
                        val nowMs = System.currentTimeMillis()
                        val updatedDownloads = downloads.value.toMutableMap()
                        val updatedStats = mutableMapOf<String, DownloadProgressStats>()
                        val activeIds = HashSet<String>(active.size)

                        for (dl in active) {
                            val id = dl.request.id
                            activeIds.add(id)
                            updatedDownloads[id] = dl

                            val bytes = dl.bytesDownloaded.coerceAtLeast(0L)
                            val total = dl.contentLength
                            val pct = dl.percentDownloaded.coerceIn(0f, 100f)

                            val prev = speedSamples[id]
                            val smoothedSpeed = if (prev != null && nowMs - prev.timeMs >= 250L && bytes >= prev.bytes) {
                                val dtSec = (nowMs - prev.timeMs) / 1000.0
                                val instant = (bytes - prev.bytes) / dtSec
                                if (prev.smoothedSpeed > 0.0) {
                                    0.35 * instant + 0.65 * prev.smoothedSpeed
                                } else {
                                    instant
                                }
                            } else {
                                prev?.smoothedSpeed ?: 0.0
                            }
                            if (prev == null || nowMs - prev.timeMs >= 250L) {
                                speedSamples[id] = SpeedSample(bytes, nowMs, smoothedSpeed)
                            }

                            val estimatedTotal = when {
                                total > 0L -> total
                                pct > 1f && bytes > 0L -> ((bytes * 100.0) / pct).toLong()
                                else -> -1L
                            }
                            val etaSec = if (estimatedTotal > bytes && smoothedSpeed > 512.0) {
                                ((estimatedTotal - bytes) / smoothedSpeed).toLong().coerceAtLeast(1L)
                            } else null

                            updatedStats[id] = DownloadProgressStats(
                                bytesDownloaded = bytes,
                                contentLength = total,
                                percent = pct,
                                speedBytesPerSec = smoothedSpeed,
                                etaSeconds = etaSec,
                            )
                        }

                        speedSamples.keys.removeIf { it !in activeIds }
                        downloads.value = updatedDownloads
                        downloadStats.value = updatedStats
                        delay(750L)
                    } else {
                        if (downloadStats.value.isNotEmpty()) {
                            downloadStats.value = emptyMap()
                        }
                        speedSamples.clear()
                        delay(1500L)
                    }
                }
            }

            // Periodic auto-retry worker for any failed downloads
            while (isActive) {
                delay(30_000L)
                val failed = downloads.value.values.filter { it.state == Download.STATE_FAILED && !isCancelled(it.request.id) }
                if (failed.isNotEmpty()) {
                    failed.forEach { dl ->
                        try {
                            YTPlayerUtils.invalidateCachedStreamUrls(dl.request.id)
                            songUrlCache.remove(dl.request.id)
                            DownloadService.sendAddDownload(
                                context,
                                ExoDownloadService::class.java,
                                dl.request,
                                false,
                            )
                        } catch (e: Exception) {
                            reportException(e)
                        }
                    }
                }
            }
        }
    }

    fun retryFailedDownloads() {
        CoroutineScope(Dispatchers.IO).launch {
            val failed = downloads.value.values.filter { it.state == Download.STATE_FAILED && !isCancelled(it.request.id) }
            failed.forEach { dl ->
                try {
                    YTPlayerUtils.invalidateCachedStreamUrls(dl.request.id)
                    songUrlCache.remove(dl.request.id)
                    DownloadService.sendAddDownload(
                        context,
                        ExoDownloadService::class.java,
                        dl.request,
                        false,
                    )
                } catch (e: Exception) {
                    reportException(e)
                }
            }
        }
    }

    fun syncLikedSongsDownloads() {
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val autoDownloadOnLike = context.dataStore.data.map { it[AutoDownloadOnLikeKey] ?: true }.first()
                if (!autoDownloadOnLike) return@launch

                val likedSongs = database.likedSongs(com.arturo254.opentune.constants.SongSortType.CREATE_DATE, true).firstOrNull() ?: emptyList()
                val currentDownloads = downloads.value

                likedSongs.forEach { song ->
                    if (isCancelled(song.id)) return@forEach
                    val dl = currentDownloads[song.id]
                    if (dl == null || (dl.state != Download.STATE_COMPLETED && dl.state != Download.STATE_DOWNLOADING && dl.state != Download.STATE_QUEUED)) {
                        autoDownloadSong(song.id, song.song.title)
                    }
                }
            } catch (e: Exception) {
                reportException(e)
            }
        }
    }

    fun getDownload(songId: String): Flow<Download?> = downloads.map { it[songId] }

    fun syncOfflineAssets(songId: String) {
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val song = database.song(songId).firstOrNull()
                if (song != null) {
                    val autoLyrics = context.dataStore.data.map { it[AutoDownloadLyricsKey] ?: true }.first()
                    if (autoLyrics) {
                        val existingLyrics = database.lyrics(songId).firstOrNull()
                        if (existingLyrics == null) {
                            try {
                                val mediaMetadata = song.toMediaMetadata()
                                val lyrics = lyricsHelper.getLyrics(mediaMetadata)
                                if (lyrics.isNotBlank() && lyrics != LyricsEntity.LYRICS_NOT_FOUND) {
                                    database.query {
                                        upsert(LyricsEntity(id = songId, lyrics = lyrics))
                                    }
                                }
                            } catch (e: Exception) {
                                reportException(e)
                            }
                        }
                    }

                    val autoArtwork = context.dataStore.data.map { it[AutoDownloadArtworkKey] ?: true }.first()
                    if (autoArtwork) {
                        song.song.thumbnailUrl?.let { url ->
                            try {
                                val request = coil3.request.ImageRequest.Builder(context)
                                    .data(url)
                                    .memoryCachePolicy(coil3.request.CachePolicy.ENABLED)
                                    .diskCachePolicy(coil3.request.CachePolicy.ENABLED)
                                    .build()
                                coil3.SingletonImageLoader.get(context).enqueue(request)
                            } catch (_: Exception) {}
                        }
                        song.artists.forEach { artist ->
                            artist.thumbnailUrl?.let { url ->
                                try {
                                    val request = coil3.request.ImageRequest.Builder(context)
                                        .data(url)
                                        .memoryCachePolicy(coil3.request.CachePolicy.ENABLED)
                                        .diskCachePolicy(coil3.request.CachePolicy.ENABLED)
                                        .build()
                                    coil3.SingletonImageLoader.get(context).enqueue(request)
                                } catch (_: Exception) {}
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                reportException(e)
            }
        }
    }

    fun autoDownloadSong(songId: String, title: String) {
        val existing = downloads.value[songId]
        if (existing != null && (
                existing.state == Download.STATE_COMPLETED ||
                    existing.state == Download.STATE_DOWNLOADING ||
                    existing.state == Download.STATE_QUEUED
                )
        ) {
            return
        }
        val downloadRequest =
            androidx.media3.exoplayer.offline.DownloadRequest.Builder(songId, songId.toUri())
                .setCustomCacheKey(songId)
                .setData(title.toByteArray())
                .build()
        androidx.media3.exoplayer.offline.DownloadService.sendAddDownload(
            context,
            ExoDownloadService::class.java,
            downloadRequest,
            false,
        )
        syncOfflineAssets(songId)
    }

    private fun deviceSupportsMimeType(mimeType: String): Boolean {
        return runCatching {
            val codecList = MediaCodecList(MediaCodecList.ALL_CODECS)
            codecList.codecInfos.any { info ->
                !info.isEncoder && info.supportedTypes.any { it.equals(mimeType, ignoreCase = true) }
            }
        }.getOrDefault(false)
    }
}
