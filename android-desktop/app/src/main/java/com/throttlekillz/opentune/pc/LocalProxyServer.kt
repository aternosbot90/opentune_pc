package com.throttlekillz.opentune.pc

import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.URLDecoder
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.min

class LocalProxyServer(
    private val getVisitorData: () -> String,
    private val downloadsDir: java.io.File? = null
) {
    private val http = OkHttpClient.Builder()
        .connectTimeout(12, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .followRedirects(true)
        .build()

    private var serverSocket: ServerSocket? = null
    private val pool = Executors.newCachedThreadPool()
    @Volatile var port: Int = 0
        private set

    private data class CachedUrl(val url: String, val expireAt: Long)
    private val urlCache = ConcurrentHashMap<String, CachedUrl>()
    private val chunkCache = object : LinkedHashMap<String, ByteArray>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, ByteArray>?): Boolean = size > 72
    }

    fun start(): Int {
        if (port > 0) return port
        val ss = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
        serverSocket = ss
        port = ss.localPort
        pool.execute {
            while (!ss.isClosed) {
                try {
                    val client = ss.accept()
                    pool.execute { handleClient(client) }
                } catch (_: Exception) {
                    if (ss.isClosed) break
                }
            }
        }
        return port
    }

    fun stop() {
        try { serverSocket?.close() } catch (_: Exception) {}
        pool.shutdownNow()
    }

    fun getStreamProxyUrl(videoId: String, quality: String = "max", forceRefresh: Boolean = false): String {
        val p = start()
        val r = if (forceRefresh) System.currentTimeMillis() else 0L
        return "http://127.0.0.1:$p/stream/$videoId?q=$quality&r=$r"
    }

    fun getVideoStreamProxyUrl(videoId: String, resolution: String = "1080"): String {
        val p = start()
        return "http://127.0.0.1:$p/video-stream/$videoId?res=$resolution"
    }

    fun downloadAudioToFile(videoId: String, destFile: java.io.File): Boolean {
        val cleanId = videoId.trim()
        if (cleanId.isEmpty()) return false
        if (destFile.exists() && destFile.length() > 16384L) return true
        val cacheKey = "play_max:$cleanId"
        val rawUrl = resolveStreamUrl(cleanId, false, "max", "1080", cacheKey) ?: return false
        val tmpFile = java.io.File(destFile.parentFile, "${destFile.name}.part")
        return try {
            val req = Request.Builder()
                .url(rawUrl)
                .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36")
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return false
                val body = resp.body ?: return false
                destFile.parentFile?.mkdirs()
                body.byteStream().use { input ->
                    java.io.FileOutputStream(tmpFile).use { output ->
                        val buf = ByteArray(16384)
                        while (true) {
                            val r = input.read(buf)
                            if (r == -1) break
                            output.write(buf, 0, r)
                        }
                        output.flush()
                    }
                }
            }
            if (tmpFile.exists() && tmpFile.length() > 1024L) {
                if (destFile.exists()) destFile.delete()
                tmpFile.renameTo(destFile)
                true
            } else {
                tmpFile.delete()
                false
            }
        } catch (_: Exception) {
            tmpFile.delete()
            false
        }
    }

    private fun handleClient(socket: Socket) {
        socket.use { sock ->
            try {
                try { sock.sendBufferSize = 262144 } catch (_: Exception) {}
                val input = BufferedInputStream(sock.getInputStream())
                val headerBytes = ByteArrayOutputStream()
                var prev = 0
                var matchCount = 0
                while (true) {
                    val b = input.read()
                    if (b == -1) return
                    headerBytes.write(b)
                    if ((matchCount == 0 && b == '\r'.code) ||
                        (matchCount == 1 && b == '\n'.code) ||
                        (matchCount == 2 && b == '\r'.code) ||
                        (matchCount == 3 && b == '\n'.code)
                    ) {
                        matchCount++
                        if (matchCount == 4) break
                    } else {
                        matchCount = if (b == '\r'.code) 1 else 0
                    }
                    prev = b
                    if (headerBytes.size() > 32768) return
                }

                val rawHeaders = headerBytes.toString("UTF-8")
                val lines = rawHeaders.split("\r\n")
                if (lines.isEmpty()) return
                val parts = lines[0].split(" ")
                if (parts.size < 2) return
                val method = parts[0].uppercase()
                val reqPath = parts[1]

                val out = sock.getOutputStream()
                if (method == "OPTIONS") {
                    out.write(
                        ("HTTP/1.1 204 No Content\r\n" +
                            "Access-Control-Allow-Origin: *\r\n" +
                            "Access-Control-Allow-Methods: GET, HEAD, OPTIONS\r\n" +
                            "Access-Control-Allow-Headers: Range, Content-Type\r\n" +
                            "Access-Control-Expose-Headers: Content-Length, Content-Range, Accept-Ranges\r\n\r\n")
                            .toByteArray()
                    )
                    out.flush()
                    return
                }

                var rangeHeader: String? = null
                for (i in 1 until lines.size) {
                    val line = lines[i]
                    if (line.startsWith("Range:", ignoreCase = true)) {
                        rangeHeader = line.substringAfter(":").trim()
                    }
                }

                val pathOnly = reqPath.substringBefore("?")
                val query = reqPath.substringAfter("?", "")
                val params = parseQuery(query)
                val isVideo = pathOnly.startsWith("/video-stream/")
                val videoId = pathOnly.substringAfterLast("/").trim()
                if (videoId.isEmpty()) {
                    out.write("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n".toByteArray())
                    return
                }

                if (!isVideo && downloadsDir != null) {
                    val localFile = java.io.File(downloadsDir, "$videoId.m4a")
                    if (localFile.exists() && localFile.length() > 1024L) {
                        val fileLen = localFile.length()
                        val hasRange = rangeHeader != null
                        val (rStart, rEndRaw) = parseRange(rangeHeader)
                        val rEnd = if (rEndRaw != null) min(rEndRaw, fileLen - 1) else (fileLen - 1)
                        val len = (rEnd - rStart + 1).coerceAtLeast(0L)
                        val statusLine = if (hasRange) "HTTP/1.1 206 Partial Content" else "HTTP/1.1 200 OK"
                        val hdr = StringBuilder()
                            .append(statusLine).append("\r\n")
                            .append("Content-Type: audio/mp4\r\n")
                            .append("Accept-Ranges: bytes\r\n")
                            .append("Access-Control-Allow-Origin: *\r\n")
                            .append("Content-Length: ").append(len).append("\r\n")
                        if (hasRange) {
                            hdr.append("Content-Range: bytes ").append(rStart).append("-").append(rEnd).append("/").append(fileLen).append("\r\n")
                        }
                        hdr.append("Connection: close\r\n\r\n")
                        out.write(hdr.toString().toByteArray())
                        if (method != "HEAD" && len > 0L) {
                            java.io.RandomAccessFile(localFile, "r").use { raf ->
                                raf.seek(rStart)
                                var remaining = len
                                val buf = ByteArray(16384)
                                while (remaining > 0) {
                                    val toRead = min(buf.size.toLong(), remaining).toInt()
                                    val n = raf.read(buf, 0, toRead)
                                    if (n <= 0) break
                                    out.write(buf, 0, n)
                                    remaining -= n
                                }
                            }
                        }
                        out.flush()
                        return
                    }
                }

                val q = params["q"] ?: "max"
                val resParam = params["res"] ?: "1080"
                val forceRefresh = (params["r"]?.toLongOrNull() ?: 0L) > 0L
                val cacheKey = if (isVideo) "vid_${resParam}:$videoId" else "play_${q}:$videoId"
                if (forceRefresh) urlCache.remove(cacheKey)

                var rawUrl: String = resolveStreamUrl(videoId, isVideo, q, resParam, cacheKey) ?: ""
                if (rawUrl.isBlank()) {
                    out.write("HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n".toByteArray())
                    return
                }

                val hasRange = rangeHeader != null
                val (reqStart, reqEnd) = parseRange(rangeHeader)
                val streamReqBuilder = Request.Builder()
                    .url(rawUrl)
                    .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36")
                if (hasRange) {
                    val rangeVal = if (reqEnd != null) "bytes=$reqStart-$reqEnd" else "bytes=$reqStart-"
                    streamReqBuilder.header("Range", rangeVal)
                }

                var streamedOk = false
                for (attempt in 0 until 2) {
                    val callUrl = if (attempt == 0) rawUrl else {
                        urlCache.remove(cacheKey)
                        resolveStreamUrl(videoId, isVideo, q, resParam, cacheKey) ?: rawUrl
                    }
                    val req = Request.Builder()
                        .url(callUrl)
                        .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36")
                        .apply {
                            if (hasRange) {
                                val rangeVal = if (reqEnd != null) "bytes=$reqStart-$reqEnd" else "bytes=$reqStart-"
                                header("Range", rangeVal)
                            }
                        }
                        .build()
                    try {
                        http.newCall(req).execute().use { resp ->
                            if (resp.code == 403 || resp.code == 410) {
                                return@use
                            }
                            if (!resp.isSuccessful && resp.code != 206) return@use
                            val body = resp.body ?: return@use
                            val ct = resp.header("Content-Type") ?: if (isVideo) "video/mp4" else "audio/webm"
                            val cl = resp.header("Content-Length") ?: ""
                            val cr = resp.header("Content-Range") ?: ""
                            val statusLine = if (resp.code == 206) "HTTP/1.1 206 Partial Content" else "HTTP/1.1 200 OK"
                            val respHeaders = StringBuilder()
                                .append(statusLine).append("\r\n")
                                .append("Content-Type: ").append(ct).append("\r\n")
                                .append("Accept-Ranges: bytes\r\n")
                                .append("Access-Control-Allow-Origin: *\r\n")
                                .append("Access-Control-Expose-Headers: Content-Length, Content-Range, Accept-Ranges\r\n")
                            if (cl.isNotBlank()) respHeaders.append("Content-Length: ").append(cl).append("\r\n")
                            if (cr.isNotBlank()) respHeaders.append("Content-Range: ").append(cr).append("\r\n")
                            respHeaders.append("Connection: close\r\n\r\n")
                            out.write(respHeaders.toString().toByteArray())
                            if (method != "HEAD") {
                                body.byteStream().use { inp ->
                                    val buf = ByteArray(65536)
                                    while (!sock.isClosed) {
                                        val n = inp.read(buf)
                                        if (n <= 0) break
                                        out.write(buf, 0, n)
                                    }
                                }
                            }
                            out.flush()
                            streamedOk = true
                        }
                    } catch (_: Exception) {}
                    if (streamedOk) break
                }
                if (!streamedOk) {
                    try { out.write("HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n".toByteArray()) } catch (_: Exception) {}
                }
            } catch (_: Exception) {
            }
        }
    }

    private data class ChunkResult(val bytes: ByteArray, val totalBytes: Long, val contentType: String, val usedUrl: String)

    private fun fetchBoundedChunk(url: String, start: Long, end: Long, refresh: () -> String): ChunkResult? {
        val key = "${url.substringBefore("&expire=").hashCode()}:$start-$end"
        synchronized(chunkCache) {
            val cached = chunkCache[key]
            if (cached != null) {
                val total = chunkCache["total:${url.hashCode()}"]?.let { String(it).toLongOrNull() } ?: 0L
                if (total > 0) return ChunkResult(cached, total, "audio/webm", url)
            }
        }
        var currentUrl = url
        var reqEnd = end
        for (attempt in 0 until 3) {
            val req = Request.Builder()
                .url(currentUrl)
                .header("Range", "bytes=$start-$reqEnd")
                .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36")
                .build()
            try {
                http.newCall(req).execute().use { resp ->
                    if (resp.code == 403 || resp.code == 410) {
                        if (attempt == 0 && (reqEnd - start + 1) > 262144L) {
                            reqEnd = min(reqEnd, start + 262144L - 1)
                            return@use
                        }
                        currentUrl = refresh()
                        return@use
                    }
                    if (!resp.isSuccessful && resp.code != 206) return null
                    val bodyBytes = resp.body?.bytes() ?: return null
                    val cr = resp.header("Content-Range") ?: ""
                    val total = cr.substringAfterLast("/", "").toLongOrNull() ?: 0L
                    val ct = resp.header("Content-Type") ?: "audio/webm"
                    if (bodyBytes.isNotEmpty() && bodyBytes.size <= 600 * 1024 && total > 0) {
                        synchronized(chunkCache) {
                            chunkCache[key] = bodyBytes
                            chunkCache["total:${currentUrl.hashCode()}"] = total.toString().toByteArray()
                        }
                    }
                    return ChunkResult(bodyBytes, total, ct, currentUrl)
                }
            } catch (_: Exception) {
                currentUrl = refresh()
            }
        }
        return null
    }

    fun resolveStreamUrl(videoId: String, isVideo: Boolean, quality: String, resolution: String, cacheKey: String): String? {
        val now = System.currentTimeMillis()
        urlCache[cacheKey]?.let { if (it.expireAt > now) return it.url }

        val vd = getVisitorData()
        val visionUrl = fetchPlayerFormat(videoId, isVideo, quality, resolution, "VISIONOS", "1.02", "101", vd)
        if (!visionUrl.isNullOrBlank()) {
            urlCache[cacheKey] = CachedUrl(visionUrl, now + 60 * 60 * 1000L)
            return visionUrl
        }
        val vrUrl = fetchPlayerFormat(videoId, isVideo, quality, resolution, "ANDROID_VR", "1.57.29", "28", vd)
        if (!vrUrl.isNullOrBlank()) {
            urlCache[cacheKey] = CachedUrl(vrUrl, now + 60 * 60 * 1000L)
            return vrUrl
        }
        return null
    }

    private fun fetchPlayerFormat(
        videoId: String,
        isVideo: Boolean,
        quality: String,
        resolution: String,
        clientName: String,
        clientVersion: String,
        clientId: String,
        visitorData: String
    ): String? {
        return try {
            val clientObj = JSONObject()
                .put("clientName", clientName)
                .put("clientVersion", clientVersion)
                .put("hl", "en")
                .put("gl", "US")
            if (clientName == "VISIONOS") {
                clientObj.put("deviceMake", "Apple")
                    .put("deviceModel", "RealityDevice17,1")
                    .put("osName", "visionOS")
                    .put("osVersion", "26.5.23O471")
            }
            if (visitorData.isNotBlank()) clientObj.put("visitorData", visitorData)

            val payload = JSONObject()
                .put("context", JSONObject().put("client", clientObj))
                .put("videoId", videoId)
                .put("contentCheckOk", true)
                .put("racyCheckOk", true)

            val reqBuilder = Request.Builder()
                .url("https://www.youtube.com/youtubei/v1/player?prettyPrint=false")
                .post(payload.toString().toRequestBody("application/json".toMediaType()))
                .header("Content-Type", "application/json")
                .header("X-YouTube-Client-Name", clientId)
                .header("X-YouTube-Client-Version", clientVersion)
                .header("Origin", "https://www.youtube.com")
            if (visitorData.isNotBlank()) reqBuilder.header("X-Goog-Visitor-Id", visitorData)

            http.newCall(reqBuilder.build()).execute().use { resp ->
                if (!resp.isSuccessful) return null
                val json = JSONObject(resp.body?.string() ?: return null)
                val status = json.optJSONObject("playabilityStatus")?.optString("status") ?: ""
                if (status.isNotEmpty() && status != "OK") return null
                val sd = json.optJSONObject("streamingData") ?: return null
                val list = mutableListOf<JSONObject>()
                sd.optJSONArray("adaptiveFormats")?.let { arr ->
                    for (i in 0 until arr.length()) list.add(arr.getJSONObject(i))
                }
                sd.optJSONArray("formats")?.let { arr ->
                    for (i in 0 until arr.length()) list.add(arr.getJSONObject(i))
                }
                if (isVideo) {
                    val targetH = if (resolution.equals("auto", ignoreCase = true)) 720 else (resolution.replace("p", "", ignoreCase = true).toIntOrNull() ?: 720)
                    // Prefer progressive muxed formats (e.g. itag 22 720p / itag 18 360p H.264) for fast, smooth hardware-decoded playback
                    val progressive = mutableListOf<JSONObject>()
                    sd.optJSONArray("formats")?.let { arr ->
                        for (i in 0 until arr.length()) progressive.add(arr.getJSONObject(i))
                    }
                    val pickedProg = progressive.filter { f ->
                        val url = f.optString("url", "")
                        val mime = f.optString("mimeType", "").lowercase()
                        val h = f.optInt("height", 0)
                        url.startsWith("http") && !url.contains(".m3u8") && mime.startsWith("video/") && h in 1..targetH
                    }.sortedWith(
                        compareByDescending<JSONObject> { it.optInt("height", 0) }
                            .thenByDescending { it.optLong("bitrate", 0L) }
                    ).firstOrNull()
                    if (pickedProg != null) return pickedProg.optString("url")

                    val picked = list.filter { f ->
                        val url = f.optString("url", "")
                        val mime = f.optString("mimeType", "").lowercase()
                        val h = f.optInt("height", 0)
                        url.startsWith("http") && !url.contains(".m3u8") && mime.startsWith("video/") && h in 1..targetH
                    }.sortedWith(
                        compareByDescending<JSONObject> {
                            val m = it.optString("mimeType", "").lowercase()
                            if (m.contains("avc1")) 1 else 0
                        }
                            .thenByDescending { it.optInt("height", 0) }
                            .thenByDescending { it.optLong("bitrate", 0L) }
                    ).firstOrNull()
                    picked?.optString("url")
                } else {
                    val picked = list.filter { f ->
                        val url = f.optString("url", "")
                        val mime = f.optString("mimeType", "").lowercase()
                        url.startsWith("http") && !url.contains(".m3u8") && mime.startsWith("audio/") &&
                            !mime.contains("ac-3") && !mime.contains("ec-3")
                    }.sortedWith(
                        compareByDescending<JSONObject> {
                            val br = it.optLong("bitrate", 0L)
                            when (quality.lowercase()) {
                                "low" -> if (br >= 45000) -br else -9999999L
                                "standard" -> if (br <= 180000) br else br / 10
                                else -> br
                            }
                        }
                    ).firstOrNull()
                    picked?.optString("url")
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun parseRange(range: String?): Pair<Long, Long?> {
        if (range.isNullOrBlank()) return 0L to null
        val m = Regex("bytes=(\\d+)-(\\d*)").find(range) ?: return 0L to null
        val s = m.groupValues[1].toLongOrNull() ?: 0L
        val e = m.groupValues[2].toLongOrNull()
        return s to e
    }

    private fun parseQuery(q: String): Map<String, String> {
        if (q.isBlank()) return emptyMap()
        return q.split("&").mapNotNull { part ->
            val idx = part.indexOf('=')
            if (idx <= 0) null
            else URLDecoder.decode(part.substring(0, idx), "UTF-8") to URLDecoder.decode(part.substring(idx + 1), "UTF-8")
        }.toMap()
    }
}
