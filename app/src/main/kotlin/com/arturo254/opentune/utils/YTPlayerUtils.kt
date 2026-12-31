/*
 * OpenTune Project Original (2026)
 * Arturo254 (github.com/Arturo254)
 * Licensed Under GPL-3.0 | see git history for contributors
 */



package com.arturo254.opentune.utils

import android.net.ConnectivityManager
import androidx.media3.common.PlaybackException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import com.arturo254.opentune.constants.AudioQuality
import com.arturo254.opentune.constants.PlayerStreamClient
import com.arturo254.opentune.innertube.NewPipeUtils
import com.arturo254.opentune.innertube.YouTube
import com.arturo254.opentune.innertube.models.YouTubeClient
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.IOS
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.TVHTML5_SIMPLY_EMBEDDED_PLAYER
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.WEB_REMIX
import com.arturo254.opentune.innertube.models.response.PlayerResponse
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.ANDROID_CREATOR
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.ANDROID_MUSIC
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.ANDROID_TESTSUITE
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.ANDROID_UNPLUGGED
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.ANDROID_VR_1_43_32
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.ANDROID_VR_1_61_48
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.ANDROID_VR_NO_AUTH
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.IPADOS
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.IOS_MUSIC
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.MOBILE
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.TVHTML5
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.VISIONOS
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.WEB
import com.arturo254.opentune.innertube.models.YouTubeClient.Companion.WEB_CREATOR
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import timber.log.Timber
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap

object YTPlayerUtils {
    private const val logTag = "YTPlayerUtils"
    private const val FAILED_CLIENT_BACKOFF_MS = 10 * 60 * 1000L

    class LoginRequiredForPlaybackException(
        val videoId: String,
        val targetUrl: String,
        reason: String?,
    ) : IllegalStateException(reason)

    private data class PlaybackGateFailure(
        val clientName: String,
        val status: String,
        val reason: String?,
    )

    @Volatile private var streamClientPair: Pair<java.net.Proxy?, OkHttpClient>? = null

    private fun currentStreamClient(): OkHttpClient {
        val current = YouTube.streamProxy
        streamClientPair?.let { (proxy, client) ->
            if (proxy == current) return client
        }
        val client = OkHttpClient.Builder()
            .proxy(current)
            .connectTimeout(6, java.util.concurrent.TimeUnit.SECONDS)
            .readTimeout(6, java.util.concurrent.TimeUnit.SECONDS)
            .callTimeout(10, java.util.concurrent.TimeUnit.SECONDS)
            .build()
        streamClientPair = current to client
        return client
    }
    /**
     * The main client is used for metadata and initial streams.
     * Do not use other clients for this because it can result in inconsistent metadata.
     * For example other clients can have different normalization targets (loudnessDb).
     *
     * [com.arturo254.opentune.innertube.models.YouTubeClient.WEB_REMIX] should be preferred here because currently it is the only client which provides:
     * - the correct metadata (like loudnessDb)
     * - premium formats
     */
    private val MAIN_CLIENT: YouTubeClient = WEB_REMIX
    /**
     * Clients used for fallback streams in case the streams of the main client do not work.
     */
    private val STREAM_FALLBACK_CLIENTS: Array<YouTubeClient> = arrayOf(
        ANDROID_VR_1_61_48,
        IOS,
        VISIONOS,
        ANDROID_VR_1_43_32,
        ANDROID_VR_NO_AUTH,
        ANDROID_MUSIC,
        IOS_MUSIC,
        TVHTML5,
        TVHTML5_SIMPLY_EMBEDDED_PLAYER,
        WEB_REMIX
    )
    private data class CachedStreamUrl(
        val url: String,
        val expiresAtMs: Long,
    )

    private val streamUrlCache = ConcurrentHashMap<String, CachedStreamUrl>()
    private val failedStreamClientsUntil = ConcurrentHashMap<String, Long>()

    fun invalidateCachedStreamUrls(videoId: String) {
        val prefix = "$videoId:"
        streamUrlCache.keys.removeIf { it.startsWith(prefix) }
    }

    fun markStreamClientFailed(videoId: String, clientKey: String?, httpStatusCode: Int?) {
        if (httpStatusCode != 403) return
        val normalizedClientKey = normalizeStreamClientKey(clientKey)
        if (normalizedClientKey.isEmpty()) return
        failedStreamClientsUntil[buildFailedClientKey(videoId, normalizedClientKey)] =
            System.currentTimeMillis() + FAILED_CLIENT_BACKOFF_MS
    }

    fun markPreferredClientFailed(videoId: String, client: PlayerStreamClient, httpStatusCode: Int?) {
        markStreamClientFailed(videoId, client.name, httpStatusCode)
    }

    private fun isStreamClientTemporarilyBlocked(videoId: String, clientKey: String?): Boolean {
        val normalizedClientKey = normalizeStreamClientKey(clientKey)
        if (normalizedClientKey.isEmpty()) return false
        val key = buildFailedClientKey(videoId, normalizedClientKey)
        val until = failedStreamClientsUntil[key] ?: return false
        if (until <= System.currentTimeMillis()) {
            failedStreamClientsUntil.remove(key)
            return false
        }
        return true
    }

    class InvalidPlaybackLoginContextException(
        val videoId: String,
        val targetUrl: String,
        cause: Throwable,
    ) : IllegalStateException("Invalid YouTube Music playback login context", cause)

    private fun normalizeStreamClientKey(clientKey: String?): String {
        return clientKey?.trim()?.takeIf { it.isNotBlank() }?.uppercase(Locale.US).orEmpty()
    }

    private fun buildFailedClientKey(videoId: String, clientKey: String): String {
        return "$videoId:${normalizeStreamClientKey(clientKey)}"
    }

    data class PlaybackData(
        val audioConfig: PlayerResponse.PlayerConfig.AudioConfig?,
        val videoDetails: PlayerResponse.VideoDetails?,
        val playbackTracking: PlayerResponse.PlaybackTracking?,
        val format: PlayerResponse.StreamingData.Format,
        val streamUrl: String,
        val streamExpiresInSeconds: Int,
    )
    /**
     * Custom player response intended to use for playback.
     * Metadata like audioConfig and videoDetails are from [MAIN_CLIENT].
     * Format & stream can be from [MAIN_CLIENT] or [STREAM_FALLBACK_CLIENTS].
     */
    suspend fun playerResponseForPlayback(
        videoId: String,
        playlistId: String? = null,
        audioQuality: AudioQuality,
        connectivityManager: ConnectivityManager,
        preferredStreamClient: PlayerStreamClient = PlayerStreamClient.ANDROID_VR,
        // if provided, this preference overrides ConnectivityManager.isActiveNetworkMetered
        networkMetered: Boolean? = null,
        avoidCodecs: Set<String> = emptySet(),
    ): Result<PlaybackData> = runCatching {
        val attempts =
            when (audioQuality) {
                AudioQuality.HIGHEST -> listOf(AudioQuality.HIGHEST, AudioQuality.HIGH)
                AudioQuality.AUTO -> listOf(AudioQuality.AUTO, AudioQuality.HIGH)
                else -> listOf(audioQuality)
            }.distinct()

        val clientAttempts = listOf(
            preferredStreamClient,
            PlayerStreamClient.ANDROID_VR,
            PlayerStreamClient.IOS,
        ).distinct()

        var lastError: Throwable? = null
        val triedClients = mutableSetOf<String>()
        var triedImmediateNoAuth = false

        for ((clientIdx, clientAttempt) in clientAttempts.withIndex()) {
            val useAvoidCodecs = if (clientAttempt == preferredStreamClient) avoidCodecs else emptySet()
            for (attempt in attempts) {
                val attemptResult =
                    runCatching {
                        playerResponseForPlaybackOnce(
                            videoId = videoId,
                            playlistId = playlistId,
                            audioQuality = attempt,
                            connectivityManager = connectivityManager,
                            preferredStreamClient = clientAttempt,
                            networkMetered = networkMetered,
                            avoidCodecs = useAvoidCodecs,
                            triedClients = triedClients,
                        )
                    }
                if (attemptResult.isSuccess) return@runCatching attemptResult.getOrThrow()
                val err = attemptResult.exceptionOrNull()
                lastError = err

                // If the primary attempt failed, immediately try cookie-free/visitorData-free playback
                if (!triedImmediateNoAuth) {
                    triedImmediateNoAuth = true
                    for (noAuthClient in listOf(PlayerStreamClient.IOS, PlayerStreamClient.ANDROID_VR)) {
                        val noAuthResult = runCatching {
                            playerResponseForPlaybackOnce(
                                videoId = videoId,
                                playlistId = playlistId,
                                audioQuality = attempts.first(),
                                connectivityManager = connectivityManager,
                                preferredStreamClient = noAuthClient,
                                networkMetered = networkMetered,
                                avoidCodecs = avoidCodecs,
                                forceNoAuth = true,
                                triedClients = triedClients,
                            )
                        }
                        if (noAuthResult.isSuccess) return@runCatching noAuthResult.getOrThrow()
                    }
                }

                if (err is LoginRequiredForPlaybackException && clientAttempt == clientAttempts.last() && YouTube.cookie == null) {
                    throw err
                }
            }
        }
        throw lastError ?: IllegalStateException("Failed to resolve stream")
    }

    private suspend fun playerResponseForPlaybackOnce(
        videoId: String,
        playlistId: String?,
        audioQuality: AudioQuality,
        connectivityManager: ConnectivityManager,
        preferredStreamClient: PlayerStreamClient,
        networkMetered: Boolean?,
        avoidCodecs: Set<String>,
        forceNoAuth: Boolean = false,
        triedClients: MutableSet<String> = mutableSetOf(),
    ): PlaybackData {
        Timber.tag(logTag).i("Fetching player response for videoId: $videoId, playlistId: $playlistId")
        val preferredNeedsSig = preferredStreamClient != PlayerStreamClient.ANDROID_VR && preferredStreamClient != PlayerStreamClient.IOS
        val signatureTimestamp = if (preferredNeedsSig) getSignatureTimestampOrNull(videoId) else null
        Timber.tag(logTag).v("Signature timestamp: $signatureTimestamp")

        val isLoggedIn = !forceNoAuth && YouTube.cookie != null
        val sessionId = if (isLoggedIn) YouTube.dataSyncId else YouTube.visitorData
        Timber.tag(logTag).v("Session authentication status: ${if (isLoggedIn) "Logged in" else "Not logged in"} (sessionId=${sessionId.orEmpty()})")

        var format: PlayerResponse.StreamingData.Format? = null
        var streamUrl: String? = null
        var streamExpiresInSeconds: Int? = null
        var streamPlayerResponse: PlayerResponse? = null

        val orderedFallbackClients =
            (
                STREAM_FALLBACK_CLIENTS.filterNot { StreamClientUtils.isWebClient(it.clientName) } +
                    STREAM_FALLBACK_CLIENTS.filter { StreamClientUtils.isWebClient(it.clientName) }
                ).distinct()

        val preferredYouTubeClient =
            when (preferredStreamClient) {
                PlayerStreamClient.ANDROID_VR -> ANDROID_VR_1_61_48
                PlayerStreamClient.WEB_REMIX -> WEB_REMIX
                PlayerStreamClient.IOS -> IOS
                PlayerStreamClient.TVHTML5 -> TVHTML5
                PlayerStreamClient.ANDROID_MUSIC -> ANDROID_MUSIC
            }

        val metadataClient =
            preferredYouTubeClient.takeIf { preferredStreamClient == PlayerStreamClient.ANDROID_VR } ?: MAIN_CLIENT

        Timber.tag(logTag).i("Fetching metadata & primary streams in parallel: ${metadataClient.clientName} + IOS + noAuth")
        val noAuthState = com.arturo254.opentune.innertube.PlaybackAuthState.EMPTY
        val (primaryResp, iosResp, noAuthVrResp, noAuthIosResp) = kotlinx.coroutines.coroutineScope {
            val d1 = this.async {
                if (forceNoAuth) {
                    YouTube.player(videoId, playlistId, metadataClient, signatureTimestamp, setLogin = false, authState = noAuthState).getOrNull()
                } else {
                    YouTube.player(videoId, playlistId, metadataClient, signatureTimestamp).getOrNull()
                }
            }
            val d2 = this.async {
                if (metadataClient != IOS) {
                    if (forceNoAuth) {
                        YouTube.player(videoId, playlistId, IOS, null, setLogin = false, authState = noAuthState).getOrNull()
                    } else {
                        YouTube.player(videoId, playlistId, IOS, null).getOrNull()
                    }
                } else null
            }
            val d3 = this.async {
                if (!forceNoAuth) {
                    YouTube.player(videoId, playlistId, ANDROID_VR_1_61_48, null, setLogin = false, authState = noAuthState).getOrNull()
                } else null
            }
            val d4 = this.async {
                if (!forceNoAuth) {
                    YouTube.player(videoId, playlistId, IOS, null, setLogin = false, authState = noAuthState).getOrNull()
                } else null
            }
            listOf(d1.await(), d2.await(), d3.await(), d4.await())
        }
        val metadataPlayerResponse = primaryResp
            ?: iosResp
            ?: noAuthVrResp
            ?: noAuthIosResp
            ?: if (forceNoAuth) {
                YouTube.player(videoId, playlistId, IOS, null, setLogin = false, authState = noAuthState).getOrNull()
            } else {
                YouTube.player(videoId, playlistId, ANDROID_VR_1_61_48, signatureTimestamp).getOrNull()
            }
        val audioConfig = metadataPlayerResponse?.playerConfig?.audioConfig
        val videoDetails = metadataPlayerResponse?.videoDetails
        val playbackTracking = metadataPlayerResponse?.playbackTracking
        val expectedDurationMs = videoDetails?.lengthSeconds?.toLongOrNull()?.takeIf { it > 0 }?.times(1000L)

        val streamClients =
            buildList {
                add(preferredYouTubeClient)
                addAll(orderedFallbackClients)
                if (preferredYouTubeClient != MAIN_CLIENT) add(MAIN_CLIENT)
            }.distinct().filterNot { client ->
                if (forceNoAuth && (client == ANDROID_VR_1_61_48 || client == ANDROID_VR_NO_AUTH || client == IOS)) {
                    false
                } else {
                    val blocked = isStreamClientTemporarilyBlocked(videoId, client.clientName)
                    if (blocked) {
                        Timber.tag(logTag).w("Temporarily blocked stream client for $videoId: ${client.clientName}")
                    }
                    blocked
                }
            }

        val botDetectedClients = mutableSetOf<String>()
        var gateFailure: PlaybackGateFailure? = null

        for ((index, client) in streamClients.withIndex()) {
            val clientTryKey = "${client.clientName}:${client.clientVersion}:$forceNoAuth:${audioQuality.name}"
            if (!triedClients.add(clientTryKey)) continue

            format = null
            streamUrl = null
            streamExpiresInSeconds = null
            streamPlayerResponse = null

            Timber.tag(logTag).v(
                "Trying ${if (client == MAIN_CLIENT) "MAIN_CLIENT" else "fallback client"} ${index + 1}/${streamClients.size}: ${client.clientName}"
            )

            if (client != MAIN_CLIENT && client.loginRequired && !isLoggedIn) {
                Timber.tag(logTag).w("Skipping client ${client.clientName} - requires login but user is not logged in")
                continue
            }

            val candidateResponses: List<Pair<PlayerResponse, Boolean>> =
                when {
                    client == ANDROID_VR_1_61_48 -> buildList {
                        if (client == metadataClient && primaryResp != null) add(primaryResp to forceNoAuth)
                        if (noAuthVrResp != null) add(noAuthVrResp to true)
                        if (isEmpty()) {
                            val fetched = if (forceNoAuth) {
                                YouTube.player(videoId, playlistId, client, signatureTimestamp, setLogin = false, authState = noAuthState).getOrNull()
                            } else {
                                YouTube.player(videoId, playlistId, client, signatureTimestamp).getOrNull()
                            }
                            if (fetched != null) add(fetched to forceNoAuth)
                        }
                    }
                    client == metadataClient && primaryResp != null -> listOf(primaryResp to forceNoAuth)
                    client == IOS -> buildList {
                        if (iosResp != null) add(iosResp to forceNoAuth)
                        if (noAuthIosResp != null) add(noAuthIosResp to true)
                        if (isEmpty()) {
                            val fetched = if (forceNoAuth) {
                                YouTube.player(videoId, playlistId, IOS, null, setLogin = false, authState = noAuthState).getOrNull()
                            } else {
                                YouTube.player(videoId, playlistId, IOS, null).getOrNull()
                            }
                            if (fetched != null) add(fetched to forceNoAuth)
                        }
                    }
                    else -> {
                        Timber.tag(logTag).i("Fetching player response for fallback client: ${client.clientName}")
                        val fetched = if (forceNoAuth) {
                            YouTube.player(videoId, playlistId, client, signatureTimestamp, setLogin = false, authState = noAuthState).getOrNull()
                        } else {
                            YouTube.player(videoId, playlistId, client, signatureTimestamp).getOrNull()
                        }
                        listOfNotNull(fetched?.let { it to forceNoAuth })
                    }
                }

            if (candidateResponses.isEmpty()) continue

            for ((respCandidate, candidateNoAuth) in candidateResponses) {
                streamPlayerResponse = respCandidate
                if (respCandidate.playabilityStatus.status != "OK") {
                    val reason = respCandidate.playabilityStatus.reason.orEmpty()
                    val isLoginRecovery = isLoginRecoveryError(reason)
                    val isBotDetection = isBotDetectionError(reason)
                    Timber.tag(logTag).w(
                        "Player response status not OK: ${respCandidate.playabilityStatus.status}, reason: $reason, loginRecovery: $isLoginRecovery, botDetection: $isBotDetection"
                    )
                    if (isLoginRecovery) {
                        gateFailure = PlaybackGateFailure(
                            clientName = client.clientName,
                            status = respCandidate.playabilityStatus.status,
                            reason = respCandidate.playabilityStatus.reason,
                        )
                    } else if (isBotDetection) {
                        botDetectedClients.add(client.clientName)
                    }
                    streamPlayerResponse = null
                    continue
                }

                val isMetered = networkMetered ?: connectivityManager.isActiveNetworkMetered
                val candidates =
                    selectAudioFormatCandidates(
                        respCandidate,
                        audioQuality,
                        isMetered,
                        avoidCodecs = avoidCodecs,
                    )

                if (candidates.isEmpty()) {
                    streamPlayerResponse = null
                    continue
                }

                var selectedFormat: PlayerResponse.StreamingData.Format? = null
                var selectedUrl: String? = null
                val effectiveAuthState = if (candidateNoAuth) noAuthState else YouTube.currentPlaybackAuthState()

                for (candidate in candidates.asSequence().take(6)) {
                    if (!candidateNoAuth && isLoggedIn && expectedDurationMs != null && isLikelyPreview(candidate, expectedDurationMs)) continue
                    if (shouldSkipCipheredWebCandidate(client, candidate)) continue
                    val cacheKey = buildCacheKey(videoId, candidate.itag)
                    val cached = streamUrlCache[cacheKey]
                    val candidateUrl =
                        if (cached != null && cached.expiresAtMs > System.currentTimeMillis()) {
                            cached.url
                        } else {
                            findUrlOrNull(candidate, videoId, client, effectiveAuthState)
                        } ?: continue
                    selectedFormat = candidate
                    selectedUrl = candidateUrl
                    break
                }

                if (selectedFormat == null || selectedUrl == null) {
                    streamPlayerResponse = null
                    continue
                }

                val candidateExpires = respCandidate.streamingData?.expiresInSeconds
                if (candidateExpires == null) {
                    streamPlayerResponse = null
                    continue
                }

                Timber.tag(logTag).i("Format found: ${selectedFormat.mimeType}, bitrate: ${selectedFormat.bitrate}")
                Timber.tag(logTag).v("Stream expires in: $candidateExpires seconds")

                val valid = validateStatus(selectedUrl, client.userAgent)
                if (valid) {
                    format = selectedFormat
                    streamUrl = selectedUrl
                    streamExpiresInSeconds = candidateExpires
                    Timber.tag(logTag).i("Stream validated successfully with client: ${client.clientName} (noAuth=$candidateNoAuth)")
                    break
                }

                Timber.tag(logTag).w("Stream validation failed with client: ${client.clientName} (noAuth=$candidateNoAuth), trying next fallback")
                streamPlayerResponse = null
            }

            if (streamPlayerResponse != null && format != null && streamUrl != null) {
                break
            }
        }

        if (streamPlayerResponse == null) {
            gateFailure?.let { failure ->
                Timber.tag(logTag).w(
                    "Playback requires login recovery for $videoId via ${failure.clientName} (${failure.status}): ${failure.reason.orEmpty()}"
                )
                throw LoginRequiredForPlaybackException(
                    videoId = videoId,
                    targetUrl = "https://music.youtube.com/watch?v=$videoId",
                    reason = failure.reason,
                )
            }
            if (botDetectedClients.isNotEmpty()) {
                Timber.tag(logTag).e("Bot detection triggered on clients: $botDetectedClients - all clients failed")
                throw PlaybackException(
                    "Sign in to confirm you're not a bot",
                    null,
                    PlaybackException.ERROR_CODE_REMOTE_ERROR
                )
            }
            Timber.tag(logTag).e("Bad stream player response - all clients failed")
            throw Exception("Bad stream player response")
        }

        if (streamPlayerResponse.playabilityStatus.status != "OK") {
            val errorReason = streamPlayerResponse.playabilityStatus.reason
            if (isLoginRecoveryError(errorReason.orEmpty())) {
                Timber.tag(logTag).w("Playback requires login recovery for $videoId: $errorReason")
                throw LoginRequiredForPlaybackException(
                    videoId = videoId,
                    targetUrl = "https://music.youtube.com/watch?v=$videoId",
                    reason = errorReason,
                )
            }
            Timber.tag(logTag).e("Playability status not OK: $errorReason")
            throw PlaybackException(
                errorReason,
                null,
                PlaybackException.ERROR_CODE_REMOTE_ERROR
            )
        }

        if (streamExpiresInSeconds == null) {
            Timber.tag(logTag).e("Missing stream expire time")
            throw Exception("Missing stream expire time")
        }

        if (format == null) {
            Timber.tag(logTag).e("Could not find suitable format for quality: $audioQuality. Available formats from last client: ${streamPlayerResponse.streamingData?.adaptiveFormats?.filter { it.isAudio }?.map { "${it.mimeType} @ ${it.bitrate}bps (itag: ${it.itag})" }}")
            throw Exception("Could not find format for quality: $audioQuality")
        }

        if (streamUrl == null) {
            Timber.tag(logTag).e("Could not find stream url for format: ${format.mimeType}, itag: ${format.itag}")
            throw Exception("Could not find stream url")
        }

        Timber.tag(logTag).i("Successfully obtained playback data with format: ${format.mimeType}, bitrate: ${format.bitrate}")

        streamUrlCache[buildCacheKey(videoId, format.itag)] =
            CachedStreamUrl(
                url = streamUrl,
                expiresAtMs = System.currentTimeMillis() + (streamExpiresInSeconds * 1000L),
            )

        return PlaybackData(
            audioConfig,
            videoDetails,
            playbackTracking,
            format,
            streamUrl,
            streamExpiresInSeconds,
        )
    }
    /**
     * Simple player response intended to use for metadata only.
     * Stream URLs of this response might not work so don't use them.
     */
    suspend fun playerResponseForMetadata(
        videoId: String,
        playlistId: String? = null,
    ): Result<PlayerResponse> {
        Timber.tag(logTag).i("Fetching metadata-only player response for videoId: $videoId using MAIN_CLIENT: ${MAIN_CLIENT.clientName}")
        return YouTube.player(videoId, playlistId, client = MAIN_CLIENT)
            .onSuccess { Timber.tag(logTag).d("Successfully fetched metadata") }
            .onFailure { Timber.tag(logTag).e(it, "Failed to fetch metadata") }
    }

    private fun findFormat(
        playerResponse: PlayerResponse,
        audioQuality: AudioQuality,
        connectivityManager: ConnectivityManager,
        // optional override from user preference; if non-null, use this instead of ConnectivityManager
        networkMetered: Boolean? = null,
        avoidCodecs: Set<String> = emptySet(),
    ): PlayerResponse.StreamingData.Format? {
        val isMetered = networkMetered ?: connectivityManager.isActiveNetworkMetered
        return selectAudioFormatCandidates(
            playerResponse,
            audioQuality,
            isMetered,
            avoidCodecs = avoidCodecs,
        ).firstOrNull()
    }

    private fun selectAudioFormatCandidates(
        playerResponse: PlayerResponse,
        audioQuality: AudioQuality,
        networkMetered: Boolean,
        avoidCodecs: Set<String> = emptySet(),
    ): List<PlayerResponse.StreamingData.Format> {
        Timber.tag(logTag).i("Finding format with audioQuality: $audioQuality, network metered: $networkMetered")

        val audioFormats =
            playerResponse.streamingData?.adaptiveFormats
                ?.asSequence()
                ?.filter { it.isAudio && it.bitrate > 0 }
                ?.filter { it.url != null || it.signatureCipher != null || it.cipher != null }
                ?.filter { format ->
                    val codec = extractCodec(format.mimeType)?.lowercase()
                    codec == null || codec !in avoidCodecs
                }
                ?.toList()
                .orEmpty()

        if (audioFormats.isEmpty()) return emptyList()

        val effectiveQuality =
            when (audioQuality) {
                AudioQuality.AUTO -> if (networkMetered) AudioQuality.HIGH else AudioQuality.HIGHEST
                else -> audioQuality
            }

        val targetBitrateBps =
            when (effectiveQuality) {
                AudioQuality.LOW -> 70_000
                AudioQuality.HIGH -> 160_000
                AudioQuality.HIGHEST -> 320_000
                AudioQuality.AUTO -> null
            }

        val preferHigher =
            compareByDescending<PlayerResponse.StreamingData.Format> { it.url != null }
                .thenByDescending { it.bitrate }
                .thenByDescending { codecRank(extractCodec(it.mimeType)) }
                .thenByDescending { it.audioSampleRate ?: 0 }

        val preferLowerAboveTarget =
            compareByDescending<PlayerResponse.StreamingData.Format> { it.url != null }
                .thenBy { it.bitrate }
                .thenByDescending { codecRank(extractCodec(it.mimeType)) }
                .thenByDescending { it.audioSampleRate ?: 0 }

        val candidates =
            if (targetBitrateBps == null) {
                audioFormats.sortedWith(preferHigher)
            } else {
                val belowOrEqual = audioFormats.filter { it.bitrate <= targetBitrateBps }
                if (belowOrEqual.isNotEmpty()) {
                    belowOrEqual.sortedWith(preferHigher)
                } else {
                    val aboveOrEqual = audioFormats.filter { it.bitrate >= targetBitrateBps }
                    if (aboveOrEqual.isNotEmpty()) aboveOrEqual.sortedWith(preferLowerAboveTarget)
                    else audioFormats.sortedWith(preferHigher)
                }
            }

        Timber.tag(logTag)
            .v(
                "Available audio formats: ${
                    candidates.take(12).map {
                        val codec = extractCodec(it.mimeType)
                        val direct = if (it.url != null) "direct" else "cipher"
                        "${it.mimeType} ($direct, codec=${codec ?: "unknown"}) @ ${it.bitrate}bps"
                    }
                }"
            )

        return candidates
    }

    private fun extractCodec(mimeType: String): String? {
        val match = Regex("""codecs="([^"]+)"""").find(mimeType) ?: return null
        return match.groupValues.getOrNull(1)?.split(",")?.firstOrNull()?.trim()
    }

    private fun isCipheredFormat(format: PlayerResponse.StreamingData.Format): Boolean {
        return format.url == null && (format.signatureCipher != null || format.cipher != null)
    }

    private fun shouldSkipCipheredWebCandidate(
        client: YouTubeClient,
        format: PlayerResponse.StreamingData.Format,
    ): Boolean {
        if (!YouTube.webClientPoTokenEnabled) return false
        if (!StreamClientUtils.isWebClient(client.clientName)) return false
        if (!isCipheredFormat(format)) return false

        Timber.tag(logTag).w(
            "Skipping ciphered ${client.clientName} stream candidate while Web PoToken is enabled; using a direct URL or fallback client instead"
        )
        return true
    }

    private fun codecRank(codec: String?): Int =
        when {
            codec.isNullOrBlank() -> 0
            codec.contains("opus", ignoreCase = true) -> 3
            codec.contains("mp4a", ignoreCase = true) -> 2
            else -> 1
        }
    private fun isLikelyPreview(
        format: PlayerResponse.StreamingData.Format,
        expectedDurationMs: Long,
    ): Boolean {
        val approx = format.approxDurationMs?.toLongOrNull() ?: return false
        if (expectedDurationMs < 90_000L) return false
        return approx in 1L..(minOf(90_000L, (expectedDurationMs * 9L) / 10L))
    }
    /**
     * Checks if the stream url returns a successful status.
     * If this returns true the url is likely to work.
     * If this returns false the url might cause an error during playback.
     */
    private fun validateStatus(url: String, userAgent: String): Boolean {
        Timber.tag(logTag).v("Validating stream URL status")
        try {
            val httpUrl = url.toHttpUrlOrNull()
            val profile = StreamClientUtils.resolveRequestProfile(httpUrl)
            val resolvedUserAgent = profile.userAgent.ifEmpty { userAgent }

            val probeRanges = listOf("bytes=0-0")

            for (range in probeRanges) {
                val rangeRequest =
                    okhttp3.Request.Builder()
                        .get()
                        .header("User-Agent", resolvedUserAgent)
                        .header("Range", range)
                        .apply {
                            profile.origin?.let { header("Origin", it) }
                            profile.referer?.let { header("Referer", it) }
                        }.url(url)
                        .build()

                val code = currentStreamClient().newCall(rangeRequest).execute().use { response -> response.code }
                if (code == 403) return false
                if (code !in 200..399 && code != 416) return false
            }

            return true
        } catch (e: Exception) {
            Timber.tag(logTag).w("Stream URL validation failed with exception: ${e.message}")
        }
        return false
    }
    /**
     * Wrapper around the [NewPipeUtils.getSignatureTimestamp] function which reports exceptions
     */
    private fun getSignatureTimestampOrNull(
        videoId: String
    ): Int? {
        Timber.tag(logTag).i("Getting signature timestamp for videoId: $videoId")
        return NewPipeUtils.getSignatureTimestamp(videoId)
            .onSuccess { Timber.tag(logTag).i("Signature timestamp obtained: $it") }
            .onFailure {
                Timber.tag(logTag).e(it, "Failed to get signature timestamp")
                reportException(it)
            }
            .getOrNull()
    }
    /**
     * Wrapper around the [NewPipeUtils.getStreamUrl] function which reports exceptions.
     * Also patches cver to match the client version.
     */
    private fun findUrlOrNull(
        format: PlayerResponse.StreamingData.Format,
        videoId: String,
        client: YouTubeClient? = null,
        authState: com.arturo254.opentune.innertube.PlaybackAuthState = YouTube.currentPlaybackAuthState(),
    ): String? {
        Timber.tag(logTag).i("Finding stream URL for format: ${format.mimeType}, videoId: $videoId")
        var url = NewPipeUtils.getStreamUrl(format, videoId, client, authState)
            .onSuccess { Timber.tag(logTag).i("Stream URL obtained successfully") }
            .onFailure {
                Timber.tag(logTag).e(it, "Failed to get stream URL")
                reportException(it)
            }
            .getOrNull() ?: return null

        // Patch cver in the URL to match the client we actually used
        if (client != null) {
            url = StreamClientUtils.patchClientVersion(url, client.clientVersion)
        }

        return url
    }

    private fun buildCacheKey(videoId: String, itag: Int): String {
        return "$videoId:$itag"
    }

    private fun isBotDetectionError(reason: String): Boolean {
        val lower = reason.lowercase(Locale.US)
        return "bot" in lower ||
            "unusual traffic" in lower ||
            "automated" in lower ||
            "confirm" in lower && "not a" in lower ||
            "not a robot" in lower ||
            "verify" in lower && "human" in lower
    }

    private fun isLoginRecoveryError(reason: String): Boolean {
        val lower = reason.lowercase(Locale.US)
        return "confirm your age" in lower ||
            "age-restricted" in lower ||
            "age restricted" in lower ||
            "inappropriate for some users" in lower ||
            "mature audiences" in lower ||
            "adult" in lower && "sign in" in lower ||
            "allow" in lower && "youtube music" in lower
    }

    data class VideoQualityOption(
        val label: String,
        val height: Int,
        val videoUrl: String,
    )

    data class ResolvedVideoStream(
        val videoId: String,
        val videoUrl: String,
        val audioUrl: String? = null,
        val userAgent: String = "",
        val qualityLabel: String = "",
        val availableQualities: List<VideoQualityOption> = emptyList(),
    )

    private data class CachedVideoStreamEntry(
        val stream: ResolvedVideoStream,
        val expireAtMs: Long,
    )

    private val videoStreamCache = java.util.concurrent.ConcurrentHashMap<String, CachedVideoStreamEntry>()

    @Volatile private var videoDataSourceFactory: androidx.media3.datasource.DataSource.Factory? = null

    fun createVideoDataSourceFactory(): androidx.media3.datasource.DataSource.Factory {
        val httpFactory = videoDataSourceFactory ?: run {
            val baseClient = currentStreamClient().newBuilder()
                .connectTimeout(12, java.util.concurrent.TimeUnit.SECONDS)
                .readTimeout(20, java.util.concurrent.TimeUnit.SECONDS)
                .addInterceptor { chain ->
                    val request = chain.request()
                    val profile = StreamClientUtils.resolveRequestProfile(request.url)
                    val builder = StreamClientUtils.applyRequestProfile(request.newBuilder(), profile)
                    chain.proceed(builder.build())
                }
                .build()
            androidx.media3.datasource.okhttp.OkHttpDataSource.Factory(baseClient).also {
                videoDataSourceFactory = it
            }
        }
        val maxChunk = 1024L * 1024L
        return androidx.media3.datasource.ResolvingDataSource.Factory(httpFactory) { dataSpec ->
            val len = if (dataSpec.length >= 0L) minOf(dataSpec.length, maxChunk) else maxChunk
            dataSpec.subrange(dataSpec.uriPositionOffset, len)
        }
    }

    fun searchYouTubeVideos(query: String): List<com.arturo254.opentune.innertube.models.SongItem> {
        val clean = query.trim().ifEmpty { "official music video" }
        val results = mutableListOf<com.arturo254.opentune.innertube.models.SongItem>()
        val seenIds = mutableSetOf<String>()

        runCatching {
            val encoded = java.net.URLEncoder.encode(clean, "UTF-8")
            val req = okhttp3.Request.Builder()
                .url("https://www.youtube.com/results?search_query=$encoded")
                .header("User-Agent", YouTubeClient.USER_AGENT_WEB)
                .header("Accept-Language", "en-US,en;q=0.9")
                .get()
                .build()
            val html = currentStreamClient().newCall(req).execute().use { resp ->
                if (resp.isSuccessful) resp.body?.string().orEmpty() else ""
            }
            if (html.isNotEmpty()) {
                val pattern = Regex(""""videoId":"([a-zA-Z0-9_-]{11})".*?"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.)+)"""")
                val ownerPattern = Regex(""""ownerText":\{"runs":\[\{"text":"((?:[^"\\]|\\.)+)"""")
                for (match in pattern.findAll(html)) {
                    val vid = match.groupValues[1]
                    if (!seenIds.add(vid)) continue
                    val titleText = match.groupValues[2]
                        .replace("\\u0026", "&")
                        .replace("\\\"", "\"")
                        .replace("\\/", "/")
                    val sliceEnd = (match.range.last + 1800).coerceAtMost(html.length)
                    val chunk = html.substring(match.range.first, sliceEnd)
                    val artistName = ownerPattern.find(chunk)?.groupValues?.get(1)
                        ?.replace("\\u0026", "&")
                        ?.replace("\\\"", "\"")
                        .orEmpty()
                    results.add(
                        com.arturo254.opentune.innertube.models.SongItem(
                            id = vid,
                            title = titleText,
                            artists = if (artistName.isNotBlank()) listOf(com.arturo254.opentune.innertube.models.Artist(name = artistName, id = null)) else emptyList(),
                            thumbnail = "https://i.ytimg.com/vi/$vid/hqdefault.jpg",
                            explicit = false,
                        )
                    )
                    if (results.size >= 15) break
                }
            }
        }

        if (results.isEmpty()) {
            val ytmHits = kotlinx.coroutines.runBlocking {
                YouTube.search(clean, YouTube.SearchFilter.FILTER_VIDEO)
                    .getOrNull()?.items?.filterIsInstance<com.arturo254.opentune.innertube.models.SongItem>().orEmpty()
            }
            ytmHits.forEach { if (seenIds.add(it.id)) results.add(it) }
        }
        return results
    }

    suspend fun resolveVideoStream(
        title: String,
        artist: String,
        fallbackVideoId: String,
        skipSearch: Boolean = false,
    ): ResolvedVideoStream? = coroutineScope {
        val cacheKey = "${fallbackVideoId.trim()}|${title.trim().lowercase()}|${artist.trim().lowercase()}|$skipSearch"
        val now = System.currentTimeMillis()
        videoStreamCache[cacheKey]?.let { hit ->
            if (hit.expireAtMs > now) return@coroutineScope hit.stream
        }

        val cleanTitle = title.replace(Regex("\\([^)]*\\)|\\[[^]]*]"), "").trim()
        val primaryArtist = artist.split(",", "&", "feat.", "ft.", "|").firstOrNull()?.trim().orEmpty()
        val titleWords = cleanTitle.lowercase(Locale.US).split(Regex("\\s+")).filter { it.length >= 3 }

        val searchDeferred = async {
            val ids = mutableListOf<String>()
            if (!skipSearch && cleanTitle.isNotBlank()) {
                val q = "$cleanTitle $primaryArtist".trim()
                val hits = searchYouTubeVideos(q)
                val ranked = hits.sortedByDescending { item ->
                    val t = item.title.lowercase(Locale.US)
                    var score = 0
                    val matchedWords = titleWords.count { it in t }
                    if (cleanTitle.lowercase(Locale.US) in t) score += 80
                    else if (matchedWords > 0) score += matchedWords * 25
                    else score -= 100
                    if ("official music video" in t || "official video" in t) score += 40
                    else if ("music video" in t || "video" in t) score += 15
                    if (primaryArtist.isNotBlank() && primaryArtist.lowercase(Locale.US) in t) score += 15
                    if ("remix" in t || "bass boosted" in t || "lyrics" in t || "slowed" in t || "reverb" in t || "lofi" in t || "8d" in t || "cover" in t || "reaction" in t || "#shorts" in t) score -= 120
                    score
                }
                ranked.take(3).forEach { if (it.id.isNotBlank() && it.id !in ids) ids.add(it.id) }
            }
            ids
        }
        val noAuthState = com.arturo254.opentune.innertube.PlaybackAuthState.EMPTY
        val fallbackRespDeferred = async {
            if (fallbackVideoId.isNotBlank()) {
                YouTube.player(fallbackVideoId, client = IOS, setLogin = false, authState = noAuthState).getOrNull()
            } else null
        }

        val searchedIds = searchDeferred.await()
        val candidateIds = (if (skipSearch) listOf(fallbackVideoId) else (searchedIds + listOf(fallbackVideoId)))
            .filter { it.isNotBlank() }.distinct()
        val clients = listOf(IOS, ANDROID_VR_1_61_48, ANDROID_VR_1_43_32, VISIONOS, TVHTML5_SIMPLY_EMBEDDED_PLAYER)

        for (targetId in candidateIds) {
            for (client in clients) {
                val resp = if (targetId == fallbackVideoId && client == IOS) {
                    fallbackRespDeferred.await()
                } else {
                    YouTube.player(targetId, client = client, setLogin = false, authState = noAuthState).getOrNull()
                } ?: continue
                if (resp.playabilityStatus.status != "OK") continue
                val sd = resp.streamingData ?: continue

                val muxed = sd.formats.orEmpty()
                    .filter { it.mimeType.startsWith("video/") }
                    .sortedByDescending { it.height ?: 0 }
                for (fmt in muxed) {
                    val url = findUrlOrNull(fmt, targetId, client, noAuthState)
                    if (!url.isNullOrBlank() && validateStatus(url, client.userAgent)) {
                        val qLabel = "${fmt.height ?: 360}p"
                        val resolved = ResolvedVideoStream(
                            videoId = targetId,
                            videoUrl = url,
                            userAgent = client.userAgent,
                            qualityLabel = qLabel,
                            availableQualities = listOf(VideoQualityOption(qLabel, fmt.height ?: 360, url)),
                        )
                        videoStreamCache[cacheKey] = CachedVideoStreamEntry(resolved, System.currentTimeMillis() + 45L * 60L * 1000L)
                        return@coroutineScope resolved
                    }
                }

                val adaptiveVideos = sd.adaptiveFormats
                    .filter { it.mimeType.startsWith("video/mp4") && (it.height ?: 0) in 144..1080 }
                    .sortedWith(
                        compareByDescending<PlayerResponse.StreamingData.Format> { it.mimeType.contains("avc1", ignoreCase = true) }
                            .thenByDescending { it.height ?: 0 }
                    )
                val aFmt = sd.adaptiveFormats
                    .filter { it.mimeType.startsWith("audio/mp4") || it.mimeType.startsWith("audio/") }
                    .maxByOrNull { it.bitrate }
                if (adaptiveVideos.isNotEmpty() && aFmt != null) {
                    val aUrl = findUrlOrNull(aFmt, targetId, client, noAuthState)
                    if (!aUrl.isNullOrBlank() && validateStatus(aUrl, client.userAgent)) {
                        val qualities = mutableListOf<VideoQualityOption>()
                        val seenHeights = mutableSetOf<Int>()
                        for (vFmt in adaptiveVideos) {
                            val h = vFmt.height ?: continue
                            if (!seenHeights.add(h)) continue
                            val vUrl = findUrlOrNull(vFmt, targetId, client, noAuthState) ?: continue
                            qualities.add(VideoQualityOption("${h}p", h, vUrl))
                        }
                        val sortedQualities = qualities.sortedByDescending { it.height }
                        val preferredOrder = sortedQualities.filter { it.height <= 720 } + sortedQualities.filter { it.height > 720 }
                        val validDefault = preferredOrder.firstOrNull { validateStatus(it.videoUrl, client.userAgent) }
                        if (validDefault != null) {
                            val resolved = ResolvedVideoStream(
                                videoId = targetId,
                                videoUrl = validDefault.videoUrl,
                                audioUrl = aUrl,
                                userAgent = client.userAgent,
                                qualityLabel = validDefault.label,
                                availableQualities = sortedQualities,
                            )
                            videoStreamCache[cacheKey] = CachedVideoStreamEntry(resolved, System.currentTimeMillis() + 45L * 60L * 1000L)
                            return@coroutineScope resolved
                        }
                    }
                }
            }
        }

        val primaryTarget = candidateIds.firstOrNull() ?: return@coroutineScope null
        val webExtracted = YouTubeVideoWebExtractor.extractVideoStream(primaryTarget)
        if (webExtracted != null) {
            videoStreamCache[cacheKey] = CachedVideoStreamEntry(webExtracted, System.currentTimeMillis() + 45L * 60L * 1000L)
            return@coroutineScope webExtracted
        }
        null
    }

    fun isBotDetectionException(error: PlaybackException): Boolean {
        val message = error.message.orEmpty()
        if (isBotDetectionError(message)) return true
        var cause: Throwable? = error.cause
        while (cause != null) {
            if (isBotDetectionError(cause.message.orEmpty())) return true
            cause = cause.cause
        }
        return false
    }
}
