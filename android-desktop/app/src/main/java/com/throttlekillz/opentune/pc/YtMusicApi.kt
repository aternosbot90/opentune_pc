package com.throttlekillz.opentune.pc

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.net.URLEncoder
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

class YtMusicApi(private val context: Context) {
    private val prefs = context.getSharedPreferences("opentune_pc_prefs", Context.MODE_PRIVATE)
    private val http = OkHttpClient.Builder()
        .connectTimeout(12, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .followRedirects(true)
        .build()

    @Volatile private var visitorData: String = prefs.getString("visitor_data", "") ?: ""

    fun getCookie(): String = prefs.getString("yt_cookie", "") ?: ""
    fun setCookie(c: String) {
        prefs.edit().putString("yt_cookie", c).apply()
    }
    fun clearCookie() {
        prefs.edit().remove("yt_cookie").remove("profile_json").apply()
    }

    fun getSpotifyCookie(): String = prefs.getString("sp_cookie", "") ?: ""
    fun setSpotifyCookie(c: String) {
        prefs.edit().putString("sp_cookie", c).apply()
    }
    fun clearSpotifyCookie() {
        prefs.edit().remove("sp_cookie").apply()
    }

    fun ensureVisitorData(): String {
        if (visitorData.isNotBlank()) return visitorData
        try {
            val req = Request.Builder()
                .url("https://music.youtube.com/youtubei/v1/visitor_id?prettyPrint=false")
                .post(
                    JSONObject()
                        .put("context", JSONObject().put("client", clientObj()))
                        .toString()
                        .toRequestBody("application/json".toMediaType())
                )
                .header("Content-Type", "application/json")
                .header("Origin", "https://music.youtube.com")
                .header("User-Agent", DESKTOP_UA)
                .build()
            http.newCall(req).execute().use { resp ->
                if (resp.isSuccessful) {
                    val vd = JSONObject(resp.body?.string() ?: "{}")
                        .optJSONObject("responseContext")
                        ?.optString("visitorData", "") ?: ""
                    if (vd.isNotBlank()) {
                        visitorData = vd
                        prefs.edit().putString("visitor_data", vd).apply()
                    }
                }
            }
        } catch (_: Exception) {}
        return visitorData
    }

    private fun clientObj(): JSONObject = JSONObject()
        .put("clientName", "WEB_REMIX")
        .put("clientVersion", "1.20241127.01.00")
        .put("hl", "en")
        .put("gl", "US")

    private fun buildHeaders(withCookie: Boolean = true): Map<String, String> {
        val h = mutableMapOf(
            "Content-Type" to "application/json",
            "User-Agent" to DESKTOP_UA,
            "Origin" to "https://music.youtube.com",
            "Referer" to "https://music.youtube.com/",
            "X-YouTube-Client-Name" to "67",
            "X-YouTube-Client-Version" to "1.20241127.01.00"
        )
        val vd = ensureVisitorData()
        if (vd.isNotBlank()) h["X-Goog-Visitor-Id"] = vd
        val cookie = if (withCookie) getCookie() else ""
        if (cookie.isNotBlank()) {
            h["Cookie"] = cookie
            val sapisid = Regex("(?:__Secure-3PAPISID|SAPISID)=([^;\\s]+)").find(cookie)?.groupValues?.getOrNull(1)
            if (!sapisid.isNullOrBlank()) {
                val ts = System.currentTimeMillis() / 1000L
                val raw = "$ts $sapisid https://music.youtube.com"
                val sha1 = MessageDigest.getInstance("SHA-1").digest(raw.toByteArray()).joinToString("") { "%02x".format(it) }
                h["Authorization"] = "SAPISIDHASH ${ts}_$sha1"
            }
        }
        return h
    }

    private fun postMusic(endpoint: String, body: JSONObject, withCookie: Boolean = true): JSONObject? {
        val fullBody = JSONObject(body.toString()).put("context", JSONObject().put("client", clientObj()))
        val reqBuilder = Request.Builder()
            .url("https://music.youtube.com/youtubei/v1/$endpoint?prettyPrint=false")
            .post(fullBody.toString().toRequestBody("application/json".toMediaType()))
        for ((k, v) in buildHeaders(withCookie)) reqBuilder.header(k, v)
        return try {
            http.newCall(reqBuilder.build()).execute().use { resp ->
                if (!resp.isSuccessful) {
                    if (withCookie && getCookie().isNotBlank() && (resp.code == 401 || resp.code == 403 || resp.code == 400)) {
                        return postMusic(endpoint, body, false)
                    }
                    return null
                }
                JSONObject(resp.body?.string() ?: return null)
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun postWeb(endpoint: String, body: JSONObject, withCookie: Boolean = true): JSONObject? {
        val webClient = JSONObject()
            .put("clientName", "WEB")
            .put("clientVersion", "2.20241126.01.00")
            .put("hl", "en")
            .put("gl", "US")
        val fullBody = JSONObject(body.toString()).put("context", JSONObject().put("client", webClient))
        val reqBuilder = Request.Builder()
            .url("https://www.youtube.com/youtubei/v1/$endpoint?prettyPrint=false")
            .post(fullBody.toString().toRequestBody("application/json".toMediaType()))
            .header("Content-Type", "application/json")
            .header("User-Agent", DESKTOP_UA)
            .header("Origin", "https://www.youtube.com")
            .header("Referer", "https://www.youtube.com/")
            .header("X-YouTube-Client-Name", "1")
            .header("X-YouTube-Client-Version", "2.20241126.01.00")
        val cookie = if (withCookie) getCookie() else ""
        if (cookie.isNotBlank()) {
            reqBuilder.header("Cookie", cookie)
            reqBuilder.header("X-Goog-AuthUser", "0")
            val sapisid = Regex("(?:__Secure-3PAPISID|SAPISID)=([^;\\s]+)").find(cookie)?.groupValues?.getOrNull(1)
            if (!sapisid.isNullOrBlank()) {
                val ts = System.currentTimeMillis() / 1000L
                val raw = "$ts $sapisid https://www.youtube.com"
                val sha1 = MessageDigest.getInstance("SHA-1").digest(raw.toByteArray()).joinToString("") { "%02x".format(it) }
                reqBuilder.header("Authorization", "SAPISIDHASH ${ts}_$sha1")
            }
        }
        return try {
            http.newCall(reqBuilder.build()).execute().use { resp ->
                val text = resp.body?.string() ?: return null
                if (!resp.isSuccessful) {
                    if (withCookie && getCookie().isNotBlank() && (resp.code == 401 || resp.code == 403 || resp.code == 400)) {
                        return postWeb(endpoint, body, false)
                    }
                    return null
                }
                JSONObject(text)
            }
        } catch (_: Exception) {
            null
        }
    }

    fun getAccountProfile(): JSONObject {
        val cookie = getCookie()
        if (cookie.isBlank()) return JSONObject().put("isLoggedIn", false)
        val res = postMusic("account/account_menu", JSONObject())
        val header = findKey(res, "activeAccountHeaderRenderer") as? JSONObject
        val name = runsText(header?.optJSONObject("accountName")).ifBlank { "YouTube User" }
        val email = runsText(header?.optJSONObject("email"))
        val avatar = bestThumb(header?.optJSONObject("accountPhoto"))
        return JSONObject()
            .put("isLoggedIn", true)
            .put("name", name)
            .put("email", email)
            .put("avatar", avatar.ifBlank { "assets/icon.png" })
    }

    fun getHomeFeed(): JSONArray {
        val shelves = JSONArray()
        val res = postMusic("browse", JSONObject().put("browseId", "FEmusic_home"))
        if (res != null) {
            val allCarousels = mutableListOf<JSONObject>()
            collectObjects(res, "musicCarouselShelfRenderer", allCarousels)
            if (allCarousels.isEmpty()) {
                collectObjects(res, "musicShelfRenderer", allCarousels)
            }
            for (carousel in allCarousels) {
                val title = runsText(carousel.optJSONObject("header")?.optJSONObject("musicCarouselShelfBasicHeaderRenderer")?.optJSONObject("title"))
                    .ifBlank { runsText(carousel.optJSONObject("title")) }
                    .ifBlank { "Recommended" }
                val items = parseShelfItems(carousel.optJSONArray("contents") ?: JSONArray())
                if (items.length() > 0) {
                    shelves.put(JSONObject().put("title", title).put("items", items))
                }
            }
        }
        if (shelves.length() == 0) {
            val fallback = searchMusic("Top trending music hits", "songs").optJSONArray("results") ?: JSONArray()
            if (fallback.length() > 0) {
                shelves.put(JSONObject().put("title", "Quick picks").put("items", fallback))
            }
        }
        return shelves
    }

    private fun parseCardShelfItem(card: JSONObject): JSONObject? {
        val header = card.optJSONObject("header")?.optJSONObject("musicCardShelfHeaderBasicRenderer")
        val title = runsText(card.optJSONObject("title"))
        if (title.isBlank()) return null
        val sub = runsText(card.optJSONObject("subtitle"))
        val ep = card.optJSONObject("onTap") ?: card.optJSONObject("title")?.optJSONArray("runs")?.optJSONObject(0)?.optJSONObject("navigationEndpoint")
        val videoId = ep?.optJSONObject("watchEndpoint")?.optString("videoId", "")
            ?: (findKey(card.optJSONObject("buttons"), "videoId") as? String)
            ?: ""
        val browseId = ep?.optJSONObject("browseEndpoint")?.optString("browseId", "") ?: ""
        val thumb = bestThumb(card.optJSONObject("thumbnail")?.optJSONObject("musicThumbnailRenderer")?.optJSONObject("thumbnail"))
        val type = when {
            videoId.isNotBlank() -> "song"
            browseId.startsWith("MPREb") || browseId.startsWith("OLAK") -> "album"
            browseId.startsWith("UC") -> "artist"
            browseId.startsWith("VL") || browseId.startsWith("PL") -> "playlist"
            else -> "song"
        }
        val id = videoId.ifBlank { browseId }
        if (id.isBlank()) return null
        val obj = JSONObject()
            .put("id", id)
            .put("browseId", browseId)
            .put("playlistId", if (type == "playlist") browseId else "")
            .put("title", title)
            .put("name", title)
            .put("artist", sub)
            .put("author", sub)
            .put("thumbnail", thumb)
            .put("type", type)
            .put("itemType", type)
        if (header != null) {
            val hTitle = runsText(header.optJSONObject("title"))
            if (hTitle.isNotBlank()) obj.put("isTopResult", true)
        }
        return obj
    }

    fun search(query: String, filter: String = "all"): JSONObject {
        val normFilter = filter.lowercase().trim()
        if (normFilter == "all") {
            val songs = JSONArray()
            val albums = JSONArray()
            val artists = JSONArray()
            val playlists = JSONArray()
            val seenIds = HashSet<String>()

            fun addItem(item: JSONObject, prepend: Boolean = false) {
                val id = item.optString("id", "")
                if (id.isBlank() || !seenIds.add(id)) return
                val t = item.optString("type", "song")
                val target = when (t) {
                    "album" -> albums
                    "artist" -> artists
                    "playlist" -> playlists
                    else -> songs
                }
                if (prepend && target.length() > 0) {
                    val copy = mutableListOf<Any>()
                    copy.add(item)
                    for (i in 0 until target.length()) copy.add(target.get(i))
                    while (target.length() > 0) target.remove(target.length() - 1)
                    for (el in copy) target.put(el)
                } else {
                    target.put(item)
                }
            }

            // 1. Untyped search gives Top Result (musicCardShelfRenderer) + top shelves
            val resAll = postMusic("search", JSONObject().put("query", query))
            if (resAll != null) {
                val cards = mutableListOf<JSONObject>()
                collectObjects(resAll, "musicCardShelfRenderer", cards)
                for (c in cards) {
                    parseCardShelfItem(c)?.let { addItem(it, prepend = true) }
                }
                val shelves = mutableListOf<JSONObject>()
                collectObjects(resAll, "musicShelfRenderer", shelves)
                for (shelf in shelves) {
                    val parsed = parseShelfItems(shelf.optJSONArray("contents") ?: JSONArray())
                    for (k in 0 until parsed.length()) addItem(parsed.getJSONObject(k))
                }
            }

            // 2. Also fetch dedicated Songs shelf so exact song matches are never missing
            val songParams = java.net.URLDecoder.decode("EgWKAQIIAWoKEAMQBBAJEAoQBQ%3D%3D", "UTF-8")
            val resSongs = postMusic("search", JSONObject().put("query", query).put("params", songParams))
            if (resSongs != null) {
                val shelves = mutableListOf<JSONObject>()
                collectObjects(resSongs, "musicShelfRenderer", shelves)
                for (shelf in shelves) {
                    val parsed = parseShelfItems(shelf.optJSONArray("contents") ?: JSONArray())
                    for (k in 0 until parsed.length()) addItem(parsed.getJSONObject(k))
                }
            }

            val buckets = JSONObject()
                .put("songs", songs)
                .put("albums", albums)
                .put("artists", artists)
                .put("playlists", playlists)
            return JSONObject().put("success", true).put("items", buckets)
        }

        val mapped = when (normFilter) {
            "song", "songs" -> "songs"
            "video", "videos" -> "videos"
            "album", "albums" -> "albums"
            "artist", "artists" -> "artists"
            "playlist", "playlists" -> "playlists"
            else -> normFilter
        }
        val arr = searchMusic(query, mapped).optJSONArray("results") ?: JSONArray()
        return JSONObject().put("success", true).put("items", arr)
    }

    fun searchMusic(query: String, filter: String = "all"): JSONObject {
        val body = JSONObject().put("query", query)
        val params = when (filter.lowercase()) {
            "song", "songs" -> "EgWKAQIIAWoKEAMQBBAJEAoQBQ%3D%3D"
            "video", "videos" -> "EgWKAQIQAWoKEAMQBBAJEAoQBQ%3D%3D"
            "album", "albums" -> "EgWKAQIYAWoKEAMQBBAJEAoQBQ%3D%3D"
            "artist", "artists" -> "EgWKAQIgAWoKEAMQBBAJEAoQBQ%3D%3D"
            "playlist", "playlists" -> "EgWKAQIoAWoKEAMQBBAJEAoQBQ%3D%3D"
            else -> ""
        }
        if (params.isNotBlank()) body.put("params", java.net.URLDecoder.decode(params, "UTF-8"))
        val res = postMusic("search", body) ?: return JSONObject().put("results", JSONArray())
        val results = JSONArray()
        val cards = mutableListOf<JSONObject>()
        collectObjects(res, "musicCardShelfRenderer", cards)
        for (c in cards) {
            parseCardShelfItem(c)?.let { results.put(it) }
        }
        val allShelves = mutableListOf<JSONObject>()
        collectObjects(res, "musicShelfRenderer", allShelves)
        for (shelf in allShelves) {
            val parsed = parseShelfItems(shelf.optJSONArray("contents") ?: JSONArray())
            for (k in 0 until parsed.length()) results.put(parsed.getJSONObject(k))
        }
        return JSONObject().put("results", results)
    }

    fun getSearchSuggestions(query: String): JSONObject {
        val res = postMusic("music/get_search_suggestions", JSONObject().put("input", query))
            ?: return JSONObject().put("queries", JSONArray()).put("items", JSONArray())
        val queries = JSONArray()
        val items = JSONArray()
        val sugSections = mutableListOf<JSONObject>()
        collectObjects(res, "searchSuggestionsSectionRenderer", sugSections)
        for (sec in sugSections) {
            val arr = sec.optJSONArray("contents") ?: continue
            for (i in 0 until arr.length()) {
                val c = arr.optJSONObject(i) ?: continue
                c.optJSONObject("searchSuggestionRenderer")?.let { sr ->
                    val q = runsText(sr.optJSONObject("suggestion"))
                    if (q.isNotBlank()) queries.put(q)
                }
                c.optJSONObject("musicResponsiveListItemRenderer")?.let { m ->
                    parseResponsiveItem(m)?.let { items.put(it) }
                }
            }
        }
        return JSONObject().put("queries", queries).put("items", items)
    }

    private fun extractContinuationToken(container: JSONObject?): String {
        if (container == null) return ""
        val conts = container.optJSONArray("continuations")
        if (conts != null && conts.length() > 0) {
            val tok = conts.optJSONObject(0)?.optJSONObject("nextContinuationData")?.optString("continuation", "") ?: ""
            if (tok.isNotBlank()) return tok
        }
        val items = container.optJSONArray("contents") ?: container.optJSONArray("continuationItems")
        if (items != null) {
            for (i in 0 until items.length()) {
                val cir = items.optJSONObject(i)?.optJSONObject("continuationItemRenderer") ?: continue
                val tok = cir.optJSONObject("continuationEndpoint")?.optJSONObject("continuationCommand")?.optString("token", "") ?: ""
                if (tok.isNotBlank()) return tok
            }
        }
        return ""
    }

    fun getPlaylistDetails(playlistId: String): JSONObject {
        val browseId = if (playlistId.startsWith("VL")) playlistId else "VL$playlistId"
        val res = postMusic("browse", JSONObject().put("browseId", browseId))
            ?: return JSONObject().put("tracks", JSONArray())
        val header = findKey(res, "musicResponsiveHeaderRenderer") as? JSONObject
            ?: findKey(res, "musicDetailHeaderRenderer") as? JSONObject
        val title = runsText(header?.optJSONObject("title")).ifBlank { "Playlist" }
        val subtitle = runsText(header?.optJSONObject("subtitle"))
        val thumb = bestThumb(header?.optJSONObject("thumbnail")?.optJSONObject("musicThumbnailRenderer")?.optJSONObject("thumbnail"))
        val tracks = JSONArray()
        val shelves = mutableListOf<JSONObject>()
        collectObjects(res, "musicPlaylistShelfRenderer", shelves)
        collectObjects(res, "musicShelfRenderer", shelves)
        var nextToken = ""
        for (s in shelves) {
            val arr = parseShelfItems(s.optJSONArray("contents") ?: JSONArray())
            for (i in 0 until arr.length()) tracks.put(arr.getJSONObject(i))
            if (nextToken.isBlank()) nextToken = extractContinuationToken(s)
        }
        if (nextToken.isBlank()) {
            val secLists = mutableListOf<JSONObject>()
            collectObjects(res, "sectionListRenderer", secLists)
            for (sl in secLists) {
                nextToken = extractContinuationToken(sl)
                if (nextToken.isNotBlank()) break
            }
        }
        if (nextToken.isBlank()) {
            nextToken = (findKey(res, "nextContinuationData") as? JSONObject)?.optString("continuation", "") ?: ""
        }
        var pages = 0
        while (nextToken.isNotBlank() && pages < 20) {
            pages++
            val contRes = postMusic("browse", JSONObject().put("continuation", nextToken)) ?: break
            var added = 0
            val contShelves = mutableListOf<JSONObject>()
            collectObjects(contRes, "musicPlaylistShelfContinuation", contShelves)
            collectObjects(contRes, "musicShelfContinuation", contShelves)
            collectObjects(contRes, "musicPlaylistShelfRenderer", contShelves)
            var newToken = ""
            for (cs in contShelves) {
                val arr = parseShelfItems(cs.optJSONArray("contents") ?: JSONArray())
                for (i in 0 until arr.length()) {
                    tracks.put(arr.getJSONObject(i))
                    added++
                }
                if (newToken.isBlank()) newToken = extractContinuationToken(cs)
            }
            val actions = contRes.optJSONArray("onResponseReceivedActions")
            if (actions != null) {
                for (a in 0 until actions.length()) {
                    val cItems = actions.optJSONObject(a)
                        ?.optJSONObject("appendContinuationItemsAction")
                        ?.optJSONArray("continuationItems") ?: continue
                    val arr = parseShelfItems(cItems)
                    for (i in 0 until arr.length()) {
                        tracks.put(arr.getJSONObject(i))
                        added++
                    }
                    if (newToken.isBlank()) {
                        for (i in 0 until cItems.length()) {
                            val tok = cItems.optJSONObject(i)
                                ?.optJSONObject("continuationItemRenderer")
                                ?.optJSONObject("continuationEndpoint")
                                ?.optJSONObject("continuationCommand")
                                ?.optString("token", "") ?: ""
                            if (tok.isNotBlank()) { newToken = tok; break }
                        }
                    }
                }
            }
            if (newToken.isBlank()) {
                newToken = (findKey(contRes, "nextContinuationData") as? JSONObject)?.optString("continuation", "") ?: ""
            }
            if (newToken == nextToken || (added == 0 && newToken.isBlank())) break
            nextToken = newToken
        }
        return JSONObject()
            .put("id", playlistId)
            .put("title", title)
            .put("subtitle", subtitle)
            .put("thumbnail", thumb)
            .put("tracks", tracks)
    }

    fun getAlbumDetails(browseId: String): JSONObject {
        val res = postMusic("browse", JSONObject().put("browseId", browseId))
            ?: return JSONObject().put("tracks", JSONArray())
        val header = findKey(res, "musicResponsiveHeaderRenderer") as? JSONObject
            ?: findKey(res, "musicDetailHeaderRenderer") as? JSONObject
        val title = runsText(header?.optJSONObject("title")).ifBlank { "Album" }
        val subtitle = runsText(header?.optJSONObject("subtitle"))
        val thumb = bestThumb(header?.optJSONObject("thumbnail")?.optJSONObject("musicThumbnailRenderer")?.optJSONObject("thumbnail"))
        val tracks = JSONArray()
        val shelves = mutableListOf<JSONObject>()
        collectObjects(res, "musicShelfRenderer", shelves)
        for (s in shelves) {
            val arr = parseShelfItems(s.optJSONArray("contents") ?: JSONArray())
            for (i in 0 until arr.length()) {
                val t = arr.getJSONObject(i)
                if (t.optString("thumbnail").isBlank() && thumb.isNotBlank()) t.put("thumbnail", thumb)
                if (t.optString("album").isBlank()) t.put("album", title)
                tracks.put(t)
            }
        }
        return JSONObject()
            .put("id", browseId)
            .put("title", title)
            .put("artist", subtitle)
            .put("thumbnail", thumb)
            .put("tracks", tracks)
    }

    fun getArtistDetails(channelId: String): JSONObject {
        val cleanId = channelId.trim()
        val res = postMusic("browse", JSONObject().put("browseId", cleanId))
            ?: return JSONObject().put("topSongs", JSONArray()).put("songs", JSONArray())
        val header = findKey(res, "musicImmersiveHeaderRenderer") as? JSONObject
            ?: findKey(res, "musicVisualHeaderRenderer") as? JSONObject
            ?: findKey(res, "musicResponsiveHeaderRenderer") as? JSONObject
            ?: findKey(res, "c4TabbedHeaderRenderer") as? JSONObject
        val name = runsText(header?.optJSONObject("title")).ifBlank { "Artist" }
        val desc = runsText(header?.optJSONObject("description"))
        val subs = runsText(
            header?.optJSONObject("subscriptionButton")
                ?.optJSONObject("subscribeButtonRenderer")
                ?.optJSONObject("subscriberCountText")
        ).ifBlank { runsText(header?.optJSONObject("subscriberCountText")) }
        val thumb = bestThumb(
            header?.optJSONObject("thumbnail")?.optJSONObject("musicThumbnailRenderer")?.optJSONObject("thumbnail")
                ?: header?.optJSONObject("avatar")
        )

        val songs = JSONArray()
        val shelves = mutableListOf<JSONObject>()
        collectObjects(res, "musicShelfRenderer", shelves)
        for (s in shelves) {
            val arr = parseShelfItems(s.optJSONArray("contents") ?: JSONArray())
            for (i in 0 until arr.length()) songs.put(arr.getJSONObject(i))
        }

        val albums = JSONArray()
        val singles = JSONArray()
        val relatedArtists = JSONArray()
        val carousels = mutableListOf<JSONObject>()
        collectObjects(res, "musicCarouselShelfRenderer", carousels)
        for (c in carousels) {
            val hTitle = runsText(
                c.optJSONObject("header")
                    ?.optJSONObject("musicCarouselShelfBasicHeaderRenderer")
                    ?.optJSONObject("title")
            ).lowercase()
            val contents = c.optJSONArray("contents") ?: JSONArray()
            val parsed = parseShelfItems(contents)
            for (i in 0 until parsed.length()) {
                val item = parsed.getJSONObject(i)
                val t = item.optString("type", "")
                when {
                    hTitle.contains("single") || hTitle.contains("ep") -> singles.put(item)
                    hTitle.contains("album") -> albums.put(item)
                    hTitle.contains("fan") || hTitle.contains("similar") || hTitle.contains("artist") || t == "artist" -> relatedArtists.put(item)
                    t == "album" -> albums.put(item)
                }
            }
        }

        return JSONObject()
            .put("id", cleanId)
            .put("name", name)
            .put("subscribers", subs)
            .put("description", desc)
            .put("thumbnail", thumb)
            .put("topSongs", songs)
            .put("songs", songs)
            .put("albums", albums)
            .put("singles", singles)
            .put("relatedArtists", relatedArtists)
    }

    private val officialVideoCache = java.util.concurrent.ConcurrentHashMap<String, String>()
    private val ownerLabelCache = java.util.concurrent.ConcurrentHashMap<String, String>()

    private fun getSongOwnerLabel(videoId: String): String {
        val cleanId = videoId.trim()
        if (cleanId.isBlank()) return ""
        ownerLabelCache[cleanId]?.let { return it }
        var label = ""
        try {
            val clientObj = JSONObject()
                .put("clientName", "WEB")
                .put("clientVersion", "2.20250101.00.00")
                .put("hl", "en")
                .put("gl", "US")
            val body = JSONObject()
                .put("context", JSONObject().put("client", clientObj))
                .put("videoId", cleanId)
            val req = Request.Builder()
                .url("https://www.youtube.com/youtubei/v1/player?prettyPrint=false")
                .post(body.toString().toRequestBody("application/json".toMediaType()))
                .header("Content-Type", "application/json")
                .header("Origin", "https://www.youtube.com")
                .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36")
                .build()
            http.newCall(req).execute().use { resp ->
                if (resp.isSuccessful) {
                    val json = JSONObject(resp.body?.string() ?: "{}")
                    val desc = json.optJSONObject("videoDetails")?.optString("shortDescription", "") ?: ""
                    val pMatch = Regex("(?:℗|©|\\(P\\)|\\(C\\))\\s*(?:19|20)\\d{2}\\s+([^\\r\\n]+)", RegexOption.IGNORE_CASE).find(desc)
                    val provMatch = Regex("Provided to YouTube by\\s+([^\\r\\n]+)", RegexOption.IGNORE_CASE).find(desc)
                    val raw = (pMatch?.groupValues?.getOrNull(1) ?: provMatch?.groupValues?.getOrNull(1) ?: "").trim()
                    label = raw
                        .replace(Regex("\\s*(?:Auto-generated by YouTube\\.|under exclusive license.*|,\\s*a division of.*)$", RegexOption.IGNORE_CASE), "")
                        .trimEnd('.')
                        .trim()
                }
            }
        } catch (_: Exception) {}
        ownerLabelCache[cleanId] = label
        return label
    }

    fun getPairedMusicVideo(songId: String): String? {
        val cleanId = songId.trim()
        if (cleanId.isBlank()) return null
        try {
            val body = JSONObject()
                .put("videoId", cleanId)
                .put("isAudioOnly", true)
                .put("enablePersistentPlaylistPanel", true)
            val data = postMusic("next", body) ?: return null
            val wrappers = mutableListOf<JSONObject>()
            collectObjects(data, "playlistPanelVideoWrapperRenderer", wrappers)
            for (w in wrappers) {
                val primaryId = w.optJSONObject("primaryRenderer")
                    ?.optJSONObject("playlistPanelVideoRenderer")
                    ?.optString("videoId", "") ?: ""
                if (primaryId.isNotBlank() && primaryId != cleanId) continue
                val counterparts = w.optJSONArray("counterpart") ?: continue
                for (i in 0 until counterparts.length()) {
                    val vid = counterparts.optJSONObject(i)
                        ?.optJSONObject("counterpartRenderer")
                        ?.optJSONObject("playlistPanelVideoRenderer")
                        ?.optString("videoId", "") ?: ""
                    if (vid.matches(Regex("^[a-zA-Z0-9_-]{11}$"))) {
                        return vid
                    }
                }
            }
        } catch (_: Exception) {}
        return null
    }

    fun findOfficialMusicVideo(videoId: String, title: String = "", artist: String = ""): String {
        val cleanTitle = title
            .replace(Regex("\\([^)]*\\)|\\[[^\\]]*\\]"), " ")
            .replace(Regex("\\s+[-|]\\s+(?:from|feat\\.?|ft\\.?).*$", RegexOption.IGNORE_CASE), "")
            .replace(Regex("\\s+"), " ")
            .trim()
        val cleanArtist = artist
            .split(Regex("[,&•]"))
            .take(2)
            .joinToString(" ")
            .replace(Regex("\\b(vevo|official|topic|records|music)\\b", RegexOption.IGNORE_CASE), "")
            .replace(Regex("\\s+"), " ")
            .trim()
        if (cleanTitle.isBlank()) return videoId

        val cacheKey = "${videoId.trim()}|${cleanTitle.lowercase()}|${cleanArtist.lowercase()}"
        officialVideoCache[cacheKey]?.let { return it }

        // 1. Try YouTube Music's native Song <-> Video counterpart first (exact match)
        val paired = getPairedMusicVideo(videoId)
        if (!paired.isNullOrBlank()) {
            officialVideoCache[cacheKey] = paired
            return paired
        }

        val ownerLabel = getSongOwnerLabel(videoId)
        val ownerLabelLower = ownerLabel.lowercase()
        val ownerTokens = ownerLabelLower.split(Regex("[^a-z0-9]+")).filter { it.length >= 2 }

        val candidates = mutableListOf<Triple<String, String, String>>() // id, title, owner
        val candIndexById = HashMap<String, Int>()
        val videoIdRegex = Regex("^[a-zA-Z0-9_-]{11}$")

        fun addCand(id: String, t: String, o: String) {
            val clean = id.trim()
            if (!videoIdRegex.matches(clean)) return
            val existingIdx = candIndexById[clean]
            if (existingIdx == null) {
                candIndexById[clean] = candidates.size
                candidates.add(Triple(clean, t, o))
            } else if (o.isNotBlank()) {
                val cur = candidates[existingIdx]
                if (!cur.third.contains(o, ignoreCase = true)) {
                    candidates[existingIdx] = Triple(cur.first, cur.second, "${cur.third} $o".trim())
                }
            }
        }

        val query = if (ownerLabel.isNotBlank()) "$cleanTitle $ownerLabel".trim() else "$cleanTitle $cleanArtist official video".trim()
        // 2. Search YouTube Music videos FIRST (returns romanized titles & official MV cards)
        try {
            val ytmPlain = searchMusic("$cleanTitle $cleanArtist".trim(), "videos").optJSONArray("results")
            if (ytmPlain != null) {
                for (i in 0 until minOf(ytmPlain.length(), 10)) {
                    val item = ytmPlain.optJSONObject(i) ?: continue
                    addCand(item.optString("id", ""), item.optString("title", ""), item.optString("artist", ""))
                }
            }
            val ytmVids = searchMusic(query, "videos").optJSONArray("results")
            if (ytmVids != null) {
                for (i in 0 until minOf(ytmVids.length(), 10)) {
                    val item = ytmVids.optJSONObject(i) ?: continue
                    addCand(item.optString("id", ""), item.optString("title", ""), item.optString("artist", ""))
                }
            }
        } catch (_: Exception) {}

        // 3. Also search YouTube Web videos as backup
        try {
            val clientObj = JSONObject()
                .put("clientName", "WEB")
                .put("clientVersion", "2.20250101.00.00")
                .put("hl", "en")
                .put("gl", "US")
            val vd = ensureVisitorData()
            if (vd.isNotBlank()) clientObj.put("visitorData", vd)
            val body = JSONObject()
                .put("context", JSONObject().put("client", clientObj))
                .put("query", query)
                .put("params", "EgIQAQ%3D%3D")
            val req = Request.Builder()
                .url("https://www.youtube.com/youtubei/v1/search?prettyPrint=false")
                .post(body.toString().toRequestBody("application/json".toMediaType()))
                .header("Content-Type", "application/json")
                .header("Origin", "https://www.youtube.com")
                .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36")
                .build()
            http.newCall(req).execute().use { resp ->
                if (resp.isSuccessful) {
                    val json = JSONObject(resp.body?.string() ?: "{}")
                    val videos = mutableListOf<JSONObject>()
                    collectObjects(json, "videoRenderer", videos)
                    for (v in videos.take(15)) {
                        if (v.optJSONObject("navigationEndpoint")?.has("reelWatchEndpoint") == true) continue
                        addCand(
                            v.optString("videoId", ""),
                            runsText(v.optJSONObject("title")),
                            runsText(v.optJSONObject("ownerText"))
                        )
                    }
                    val lockups = mutableListOf<JSONObject>()
                    collectObjects(json, "lockupViewModel", lockups)
                    for (l in lockups.take(15)) {
                        if (l.optJSONObject("rendererContext")?.optJSONObject("commandContext")?.optJSONObject("onTap")?.optJSONObject("innertubeCommand")?.has("reelWatchEndpoint") == true) continue
                        val cid = l.optString("contentId", "")
                        val meta = l.optJSONObject("metadata")?.optJSONObject("lockupMetadataViewModel")
                        val lTitle = meta?.optJSONObject("title")?.optString("content", "") ?: ""
                        val avatarLabel = meta?.optJSONObject("image")
                            ?.optJSONObject("decoratedAvatarViewModel")
                            ?.optJSONObject("rendererContext")
                            ?.optJSONObject("accessibilityContext")
                            ?.optString("label", "") ?: ""
                        val owner = avatarLabel.replace(Regex("^Go to channel\\s+", RegexOption.IGNORE_CASE), "").trim()
                        addCand(cid, lTitle, owner)
                    }
                }
            }
        } catch (_: Exception) {}

        if (candidates.isEmpty()) return videoId

        val titleLower = cleanTitle.lowercase()
        val stopWords = setOf("ke", "ki", "ka", "ko", "se", "me", "mein", "pe", "par", "hai", "ho", "the", "of", "in", "to", "on", "at", "is", "a", "an", "and", "or", "by", "for", "with", "from")
        val rawTitleTokens = titleLower.split(Regex("[^a-z0-9\\u0900-\\u0DFF]+")).filter { it.length >= 2 }
        val titleTokens = rawTitleTokens.filter { !stopWords.contains(it) }.ifEmpty { rawTitleTokens }
        val artistLower = cleanArtist.lowercase()
        val officialLabelRe = Regex("t-series|wave music|speed records|white hill|zee music|sony music|yrf|yash raj|tips|times music|saga|vevo|official|records|music", RegexOption.IGNORE_CASE)
        val badRe = Regex("audio only|official audio|slowed|reverb|lofi|lo-fi|cover|remix|status|whatsapp|shorts|karaoke|instrumental|reaction|teaser|trailer", RegexOption.IGNORE_CASE)
        val lyricRe = Regex("\\blyric(s|al)?\\b", RegexOption.IGNORE_CASE)
        val officialRe = Regex("official music video|official video|full video|music video|\\bmv\\b", RegexOption.IGNORE_CASE)

        var bestId = ""
        var bestScore = Int.MIN_VALUE
        for ((idx, cand) in candidates.withIndex()) {
            val (vid, rawT, rawO) = cand
            val vTitle = rawT.lowercase()
            val vOwner = rawO.lowercase()
            if (titleTokens.isNotEmpty()) {
                val hits = titleTokens.count { vTitle.contains(it) }
                if (titleTokens.size >= 2 && hits * 4 < titleTokens.size * 3) continue
                if (titleTokens.size == 1 && hits == 0) continue
            }
            val isOfficialChan = officialLabelRe.containsMatchIn(vOwner)
            val matchesOwnerLabel = ownerLabelLower.isNotBlank() && (
                vOwner.contains(ownerLabelLower) ||
                (ownerTokens.isNotEmpty() && ownerTokens.all { vOwner.contains(it) })
            )
            var score = if (idx == 0) 8 else if (idx <= 2) 4 else 0
            if (vTitle == titleLower) score += 40
            else if (vTitle.contains(titleLower)) score += 26
            if (officialRe.containsMatchIn(vTitle)) score += 24
            if (artistLower.isNotBlank() && (vOwner.contains(artistLower) || vTitle.contains(artistLower))) score += 20
            if (isOfficialChan) score += 12
            if (matchesOwnerLabel) score += 65
            if (badRe.containsMatchIn(vTitle) && !badRe.containsMatchIn(titleLower)) score -= 45
            else if (lyricRe.containsMatchIn(vTitle) && !lyricRe.containsMatchIn(titleLower) && !isOfficialChan) score -= 20
            if (vOwner.contains(" - topic")) score -= 45
            if (score > bestScore) {
                bestScore = score
                bestId = vid
            }
        }

        val resolved = if (bestId.isNotBlank() && bestScore > -10) bestId else videoId
        officialVideoCache[cacheKey] = resolved
        return resolved
    }

    private fun parseCommentsPage(page: JSONObject, videoId: String): Pair<JSONObject, String> {
        val mutations = page.optJSONObject("frameworkUpdates")?.optJSONObject("entityBatchUpdate")?.optJSONArray("mutations") ?: JSONArray()
        val entities = mutableMapOf<String, JSONObject>()
        for (i in 0 until mutations.length()) {
            val m = mutations.optJSONObject(i) ?: continue
            val k = m.optString("entityKey", "")
            val p = m.optJSONObject("payload")
            if (k.isNotBlank() && p != null) entities[k] = p
        }
        val items = findKey(page, "continuationItems") as? JSONArray ?: JSONArray()
        var totalCount = "0"
        var createCommentParams = (findKey(page, "createCommentParams") as? String) ?: ""
        val comments = JSONArray()
        for (i in 0 until items.length()) {
            val item = items.optJSONObject(i) ?: continue
            item.optJSONObject("commentsHeaderRenderer")?.let { h ->
                totalCount = runsText(h.optJSONObject("countText")).ifBlank { totalCount }
                if (createCommentParams.isBlank()) {
                    createCommentParams = (findKey(h, "createCommentParams") as? String) ?: ""
                }
            }
            val vm = item.optJSONObject("commentThreadRenderer")?.optJSONObject("commentViewModel")?.optJSONObject("commentViewModel") ?: continue
            val payload = entities[vm.optString("commentKey")]?.optJSONObject("commentEntityPayload") ?: continue
            val props = payload.optJSONObject("properties") ?: continue
            val author = payload.optJSONObject("author") ?: JSONObject()
            val toolbar = payload.optJSONObject("toolbar") ?: JSONObject()
            val text = props.optJSONObject("content")?.optString("content", "") ?: ""
            if (text.isNotBlank()) {
                comments.put(
                    JSONObject()
                        .put("id", props.optString("commentId", ""))
                        .put("author", author.optString("displayName", "YouTube User"))
                        .put("authorAvatar", author.optString("avatarThumbnailUrl", "assets/icon.png"))
                        .put("text", text)
                        .put("publishedTime", props.optString("publishedTime", ""))
                        .put("likeCount", toolbar.optString("likeCountNotliked", "0"))
                )
            }
        }
        val out = JSONObject()
            .put("videoId", videoId)
            .put("totalCount", if (totalCount == "0" && comments.length() > 0) comments.length().toString() else totalCount)
            .put("comments", comments)
            .put("hasMore", false)
        return Pair(out, createCommentParams)
    }

    private fun fetchCommentsForId(videoId: String): Pair<JSONObject, String> {
        if (videoId.isBlank()) {
            return Pair(JSONObject().put("videoId", "").put("totalCount", "0").put("comments", JSONArray()).put("hasMore", false), "")
        }
        // 1. Try WEB_REMIX next comments tab
        val watch = postMusic("next", JSONObject().put("videoId", videoId).put("isAudioOnly", true))
        val tabs = watch?.optJSONObject("contents")
            ?.optJSONObject("singleColumnMusicWatchNextResultsRenderer")
            ?.optJSONObject("tabbedRenderer")
            ?.optJSONObject("watchNextTabbedResultsRenderer")
            ?.optJSONArray("tabs") ?: JSONArray()
        var token = ""
        for (i in 0 until tabs.length()) {
            val tr = tabs.optJSONObject(i)?.optJSONObject("tabRenderer") ?: continue
            val t = tr.optString("title", "").lowercase()
            if (t.contains("comment")) {
                token = (findKey(tr, "continuation") as? String) ?: (findKey(tr, "token") as? String) ?: ""
                if (token.isNotBlank()) break
            }
        }
        if (token.isNotBlank()) {
            val page = postMusic("next", JSONObject().put("continuation", token))
            if (page != null) {
                val parsed = parseCommentsPage(page, videoId)
                if (parsed.first.optJSONArray("comments")?.length() ?: 0 > 0) return parsed
            }
        }
        // 2. Fallback to www.youtube.com WEB engagementPanels (also provides createCommentParams)
        val webWatch = postWeb("next", JSONObject().put("videoId", videoId))
        val panels = webWatch?.optJSONArray("engagementPanels") ?: JSONArray()
        var webToken = ""
        for (i in 0 until panels.length()) {
            val panel = panels.optJSONObject(i)?.optJSONObject("engagementPanelSectionListRenderer") ?: continue
            if (panel.optString("panelIdentifier", "").contains("comment")) {
                webToken = (findKey(panel, "token") as? String) ?: ""
                if (webToken.isNotBlank()) break
            }
        }
        if (webToken.isNotBlank()) {
            val webPage = postWeb("next", JSONObject().put("continuation", webToken))
            if (webPage != null) return parseCommentsPage(webPage, videoId)
        }
        return Pair(JSONObject().put("videoId", videoId).put("totalCount", "0").put("comments", JSONArray()).put("hasMore", false), "")
    }

    fun getTrackComments(
        videoId: String,
        resolvedVideoId: String = "",
        title: String = "",
        artist: String = "",
        preferOfficialVideo: Boolean = false
    ): JSONObject {
        val candidates = linkedSetOf<String>()
        if (preferOfficialVideo && resolvedVideoId.isNotBlank()) candidates.add(resolvedVideoId)
        if (videoId.isNotBlank()) candidates.add(videoId)
        if (resolvedVideoId.isNotBlank()) candidates.add(resolvedVideoId)

        for (cand in candidates) {
            val (res, _) = fetchCommentsForId(cand)
            if ((res.optJSONArray("comments")?.length() ?: 0) > 0) return res
        }

        if (title.isNotBlank()) {
            val q = "$title $artist official music video".trim()
            val vids = searchMusic(q, "videos").optJSONArray("results")
            val topVid = vids?.optJSONObject(0)?.optString("id", "") ?: ""
            if (topVid.isNotBlank() && !candidates.contains(topVid)) {
                val (res, _) = fetchCommentsForId(topVid)
                if ((res.optJSONArray("comments")?.length() ?: 0) > 0) return res
            }
        }

        return JSONObject().put("videoId", videoId).put("totalCount", "0").put("comments", JSONArray()).put("hasMore", false)
    }

    fun postTrackComment(videoId: String, text: String, title: String = "", artist: String = ""): JSONObject {
        val cookie = getCookie()
        if (cookie.isBlank()) {
            return JSONObject().put("success", false).put("error", "Please sign in with Google to post comments")
        }
        val trimmed = text.trim()
        if (trimmed.isBlank()) {
            return JSONObject().put("success", false).put("error", "Please enter a comment")
        }

        val candidates = linkedSetOf<String>()
        if (videoId.isNotBlank()) candidates.add(videoId)
        if (title.isNotBlank()) {
            val vids = searchMusic("$title $artist official music video".trim(), "videos").optJSONArray("results")
            val topVid = vids?.optJSONObject(0)?.optString("id", "") ?: ""
            if (topVid.isNotBlank()) candidates.add(topVid)
        }

        for (cand in candidates) {
            val webWatch = postWeb("next", JSONObject().put("videoId", cand))
            val panels = webWatch?.optJSONArray("engagementPanels") ?: JSONArray()
            var webToken = ""
            for (i in 0 until panels.length()) {
                val panel = panels.optJSONObject(i)?.optJSONObject("engagementPanelSectionListRenderer") ?: continue
                if (panel.optString("panelIdentifier", "").contains("comment")) {
                    webToken = (findKey(panel, "token") as? String) ?: ""
                    if (webToken.isNotBlank()) break
                }
            }
            if (webToken.isBlank()) continue
            val webPage = postWeb("next", JSONObject().put("continuation", webToken)) ?: continue
            val createParams = (findKey(webPage, "createCommentParams") as? String) ?: ""
            if (createParams.isBlank()) continue

            val postBody = JSONObject()
                .put("createCommentParams", createParams)
                .put("commentText", trimmed)
            val posted = postWeb("comment/create_comment", postBody)
            if (posted != null && !posted.has("error")) {
                return JSONObject().put("success", true).put("videoId", cand)
            }
        }

        return JSONObject().put("success", false).put("error", "Could not post comment on this video")
    }

    private fun stripLrcTags(lrc: String): String {
        return lrc.replace(Regex("\\[\\d{1,2}:\\d{2}(?:[.:]\\d{1,3})?]"), "")
            .lines()
            .map { it.trim() }
            .filter { it.isNotBlank() && !it.startsWith("[") }
            .joinToString("\n")
    }

    private fun parseTtmlToLrc(ttml: String): Pair<String, String> {
        val synced = mutableListOf<String>()
        val plain = mutableListOf<String>()
        val regex = Regex("<p\\b[^>]*begin=\"([^\"]+)\"[^>]*>(.*?)</p>", setOf(RegexOption.DOT_MATCHES_ALL, RegexOption.IGNORE_CASE))
        for (m in regex.findAll(ttml)) {
            val beginStr = m.groupValues[1].trim()
            val text = m.groupValues[2].replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim()
            if (text.isBlank()) continue
            plain.add(text)
            val sec = run {
                val parts = beginStr.replace(",", ".").split(":")
                when (parts.size) {
                    3 -> (parts[0].toDoubleOrNull() ?: 0.0) * 3600 + (parts[1].toDoubleOrNull() ?: 0.0) * 60 + (parts[2].toDoubleOrNull() ?: 0.0)
                    2 -> (parts[0].toDoubleOrNull() ?: 0.0) * 60 + (parts[1].toDoubleOrNull() ?: 0.0)
                    else -> beginStr.removeSuffix("s").toDoubleOrNull() ?: -1.0
                }
            }
            if (sec >= 0.0) {
                val mins = (sec / 60).toInt()
                val rem = sec - mins * 60
                synced.add(String.format(java.util.Locale.US, "[%02d:%05.2f]%s", mins, rem, text))
            }
        }
        return synced.joinToString("\n") to plain.joinToString("\n")
    }

    private fun fetchKuGouList(kw: String, trackName: String, artistName: String): List<JSONObject> {
        val out = mutableListOf<JSONObject>()
        if (kw.isBlank()) return out
        val candidates = mutableListOf<JSONObject>()
        try {
            val enc = URLEncoder.encode(kw, "UTF-8")
            val songReq = Request.Builder()
                .url("http://mobilecdn.kugou.com/api/v3/search/song?format=json&keyword=$enc&page=1&pagesize=3")
                .header("User-Agent", "OpenTunePC/3.1.35")
                .build()
            http.newCall(songReq).execute().use { resp ->
                if (resp.isSuccessful) {
                    val info = JSONObject(resp.body?.string() ?: "{}").optJSONObject("data")?.optJSONArray("info") ?: JSONArray()
                    for (i in 0 until minOf(info.length(), 3)) {
                        val hash = info.optJSONObject(i)?.optString("hash", "") ?: ""
                        if (hash.isBlank()) continue
                        try {
                            val lReq = Request.Builder().url("https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&hash=${URLEncoder.encode(hash, "UTF-8")}").build()
                            http.newCall(lReq).execute().use { lr ->
                                if (lr.isSuccessful) {
                                    val cands = JSONObject(lr.body?.string() ?: "{}").optJSONArray("candidates") ?: JSONArray()
                                    for (j in 0 until minOf(cands.length(), 2)) {
                                        cands.optJSONObject(j)?.let { candidates.add(it) }
                                    }
                                }
                            }
                        } catch (_: Exception) {}
                    }
                }
            }
        } catch (_: Exception) {}

        if (candidates.isEmpty()) {
            try {
                val enc = URLEncoder.encode(kw, "UTF-8")
                val sReq = Request.Builder().url("https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword=$enc").build()
                http.newCall(sReq).execute().use { sr ->
                    if (sr.isSuccessful) {
                        val cands = JSONObject(sr.body?.string() ?: "{}").optJSONArray("candidates") ?: JSONArray()
                        for (j in 0 until minOf(cands.length(), 3)) {
                            cands.optJSONObject(j)?.let { candidates.add(it) }
                        }
                    }
                }
            } catch (_: Exception) {}
        }

        val seen = HashSet<String>()
        for (cand in candidates) {
            val cid = cand.optString("id", "")
            val key = cand.optString("accesskey", "")
            if (cid.isBlank() || key.isBlank() || !seen.add(cid)) continue
            if (out.size >= 3) break
            try {
                val dlReq = Request.Builder()
                    .url("https://lyrics.kugou.com/download?ver=1&client=pc&id=$cid&accesskey=$key&fmt=lrc&charset=utf8")
                    .build()
                http.newCall(dlReq).execute().use { dr ->
                    if (!dr.isSuccessful) return@use
                    val b64 = JSONObject(dr.body?.string() ?: "{}").optString("content", "")
                    if (b64.isBlank()) return@use
                    val rawLrc = String(android.util.Base64.decode(b64, android.util.Base64.DEFAULT), Charsets.UTF_8)
                    val plain = stripLrcTags(rawLrc)
                    if (plain.isBlank()) return@use
                    val hasSynced = Regex("\\[\\d{1,2}:\\d{2}").containsMatchIn(rawLrc)
                    out.add(
                        JSONObject()
                            .put("id", "kugou:$cid")
                            .put("provider", "KuGou")
                            .put("source", "KuGou")
                            .put("trackName", cand.optString("song", trackName.ifBlank { kw }))
                            .put("artistName", cand.optString("singer", artistName.ifBlank { "Unknown Artist" }))
                            .put("albumName", "KuGou Music")
                            .put("duration", (cand.optLong("duration", 0L) / 1000L).toInt())
                            .put("hasSynced", hasSynced)
                            .put("syncedLyrics", if (hasSynced) rawLrc else "")
                            .put("plainLyrics", plain)
                    )
                }
            } catch (_: Exception) {}
        }
        return out
    }

    private fun fetchNetEaseList(kw: String, trackName: String, artistName: String): List<JSONObject> {
        val out = mutableListOf<JSONObject>()
        if (kw.isBlank()) return out
        try {
            val enc = URLEncoder.encode(kw, "UTF-8")
            val req = Request.Builder()
                .url("https://music.163.com/api/search/get?type=1&limit=3&s=$enc")
                .header("Referer", "https://music.163.com/")
                .header("User-Agent", "Mozilla/5.0")
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return out
                val songs = JSONObject(resp.body?.string() ?: "{}").optJSONObject("result")?.optJSONArray("songs") ?: JSONArray()
                for (i in 0 until minOf(songs.length(), 3)) {
                    val song = songs.optJSONObject(i) ?: continue
                    val sid = song.optLong("id", 0L)
                    if (sid <= 0L) continue
                    try {
                        val lReq = Request.Builder()
                            .url("https://music.163.com/api/song/lyric?os=pc&id=$sid&lv=-1")
                            .header("Referer", "https://music.163.com/")
                            .build()
                        http.newCall(lReq).execute().use { lr ->
                            if (!lr.isSuccessful) return@use
                            val rawLrc = JSONObject(lr.body?.string() ?: "{}").optJSONObject("lrc")?.optString("lyric", "") ?: ""
                            val plain = stripLrcTags(rawLrc)
                            if (plain.length < 20) return@use
                            val hasSynced = Regex("\\[\\d{1,2}:\\d{2}").containsMatchIn(rawLrc)
                            out.add(
                                JSONObject()
                                    .put("id", "netease:$sid")
                                    .put("provider", "NetEase")
                                    .put("source", "NetEase")
                                    .put("trackName", song.optString("name", trackName.ifBlank { kw }))
                                    .put("artistName", artistName.ifBlank { "Unknown Artist" })
                                    .put("albumName", song.optJSONObject("album")?.optString("name", "NetEase Cloud") ?: "NetEase Cloud")
                                    .put("duration", (song.optLong("duration", 0L) / 1000L).toInt())
                                    .put("hasSynced", hasSynced)
                                    .put("syncedLyrics", if (hasSynced) rawLrc else "")
                                    .put("plainLyrics", plain)
                            )
                        }
                    } catch (_: Exception) {}
                }
            }
        } catch (_: Exception) {}
        return out
    }

    private fun fetchBetterLyricsList(trackName: String, artistName: String): List<JSONObject> {
        val out = mutableListOf<JSONObject>()
        if (trackName.isBlank()) return out
        try {
            val req = Request.Builder()
                .url("https://lyrics-api.boidu.dev/getLyrics?s=${URLEncoder.encode(trackName, "UTF-8")}&a=${URLEncoder.encode(artistName, "UTF-8")}")
                .header("User-Agent", "OpenTunePC/3.1.35")
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return out
                val ttml = JSONObject(resp.body?.string() ?: "{}").optString("ttml", "")
                if (ttml.isBlank()) return out
                val (synced, plain) = parseTtmlToLrc(ttml)
                if (synced.isBlank() && plain.isBlank()) return out
                out.add(
                    JSONObject()
                        .put("id", "betterlyrics:$trackName:$artistName")
                        .put("provider", "BetterLyrics")
                        .put("source", "BetterLyrics")
                        .put("trackName", trackName)
                        .put("artistName", artistName.ifBlank { "Unknown Artist" })
                        .put("albumName", "Apple Music TTML")
                        .put("duration", 0)
                        .put("hasSynced", synced.isNotBlank())
                        .put("syncedLyrics", synced)
                        .put("plainLyrics", plain)
                )
            }
        } catch (_: Exception) {}
        return out
    }

    fun getLyrics(title: String, artist: String, durationSec: Int = 0): JSONObject {
        val cleanTitle = title.replace(Regex("\\(.*?\\)|\\[.*?]"), "").trim()
        val cleanArtist = artist.split(Regex("[,&]|feat\\.?", RegexOption.IGNORE_CASE))[0].trim()
        val q = URLEncoder.encode("$cleanTitle $cleanArtist".trim(), "UTF-8")
        var fallbackPlain = ""
        var fallbackProvider = ""

        try {
            val req = Request.Builder()
                .url("https://lrclib.net/api/search?q=$q")
                .header("User-Agent", "OpenTunePC/3.1.35")
                .build()
            http.newCall(req).execute().use { resp ->
                if (resp.isSuccessful) {
                    val arr = JSONArray(resp.body?.string() ?: "[]")
                    var bestSynced: JSONObject? = null
                    var bestPlain: JSONObject? = null
                    for (i in 0 until arr.length()) {
                        val item = arr.optJSONObject(i) ?: continue
                        if (item.optString("syncedLyrics", "").isNotBlank() && bestSynced == null) {
                            bestSynced = item
                            break
                        }
                        if (item.optString("plainLyrics", "").isNotBlank() && bestPlain == null) {
                            bestPlain = item
                        }
                    }
                    if (bestSynced != null) {
                        return JSONObject()
                            .put("synced", bestSynced.optString("syncedLyrics", ""))
                            .put("plain", bestSynced.optString("plainLyrics", ""))
                            .put("provider", "LRCLIB")
                    }
                    if (bestPlain != null) {
                        fallbackPlain = bestPlain.optString("plainLyrics", "")
                        fallbackProvider = "LRCLIB"
                    }
                }
            }
        } catch (_: Exception) {}

        val bl = fetchBetterLyricsList(cleanTitle, cleanArtist).firstOrNull()
        if (bl != null && bl.optString("syncedLyrics").isNotBlank()) {
            return JSONObject().put("synced", bl.optString("syncedLyrics")).put("plain", bl.optString("plainLyrics")).put("provider", "BetterLyrics")
        }

        val kg = fetchKuGouList("$cleanTitle $cleanArtist".trim(), cleanTitle, cleanArtist).firstOrNull()
        if (kg != null && kg.optString("syncedLyrics").isNotBlank()) {
            return JSONObject().put("synced", kg.optString("syncedLyrics")).put("plain", kg.optString("plainLyrics")).put("provider", "KuGou")
        }

        val ne = fetchNetEaseList("$cleanTitle $cleanArtist".trim(), cleanTitle, cleanArtist).firstOrNull()
        if (ne != null && ne.optString("syncedLyrics").isNotBlank()) {
            return JSONObject().put("synced", ne.optString("syncedLyrics")).put("plain", ne.optString("plainLyrics")).put("provider", "NetEase")
        }

        if (fallbackPlain.isNotBlank()) {
            return JSONObject().put("synced", "").put("plain", fallbackPlain).put("provider", fallbackProvider)
        }
        return JSONObject().put("synced", "").put("plain", "").put("provider", "")
    }

    private fun fetchYouTubeMusicLyricsList(videoId: String, trackName: String, artistName: String): List<JSONObject> {
        val out = mutableListOf<JSONObject>()
        val vid = videoId.trim()
        if (vid.isBlank()) return out
        try {
            val nextRes = postMusic("next", JSONObject().put("videoId", vid)) ?: return out
            val tabs = mutableListOf<JSONObject>()
            collectObjects(nextRes, "tabRenderer", tabs)
            var lyricsBrowseId = ""
            for (t in tabs) {
                val ep = t.optJSONObject("endpoint")?.optJSONObject("browseEndpoint") ?: continue
                val bId = ep.optString("browseId", "")
                val pt = ep.optJSONObject("browseEndpointContextSupportedConfigs")
                    ?.optJSONObject("browseEndpointContextMusicConfig")
                    ?.optString("pageType", "") ?: ""
                if (bId.startsWith("MPLYt") || pt.contains("LYRICS")) {
                    lyricsBrowseId = bId
                    break
                }
            }
            if (lyricsBrowseId.isBlank()) return out
            val lyrRes = postMusic("browse", JSONObject().put("browseId", lyricsBrowseId)) ?: return out
            val desc = findKey(lyrRes, "musicDescriptionShelfRenderer") as? JSONObject
            val plain = runsText(desc?.optJSONObject("description")).trim()
            if (plain.isNotBlank()) {
                out.add(
                    JSONObject()
                        .put("id", "ytm:$vid")
                        .put("provider", "YouTube Music")
                        .put("source", "YouTube Music")
                        .put("trackName", trackName.ifBlank { "YouTube Music" })
                        .put("artistName", artistName.ifBlank { "Unknown Artist" })
                        .put("albumName", "YouTube Music")
                        .put("duration", 0)
                        .put("hasSynced", false)
                        .put("syncedLyrics", "")
                        .put("plainLyrics", plain)
                )
            }
        } catch (_: Exception) {}
        return out
    }

    fun searchLyrics(query: String, title: String = "", artist: String = "", videoId: String = ""): JSONObject {
        val cleanQ = query.replace(Regex("\\(.*?\\)|\\[.*?]"), "").trim()
        val cleanTitle = title.replace(Regex("\\(.*?\\)|\\[.*?]"), "").trim().ifBlank { cleanQ }
        val cleanArtist = artist.split(Regex("[,&]|feat\\.?", RegexOption.IGNORE_CASE))[0].trim()
        val searchKw = cleanQ.ifBlank { "$cleanTitle $cleanArtist".trim() }

        val executor = java.util.concurrent.Executors.newFixedThreadPool(6)
        val lrclibFuture = java.util.concurrent.CompletableFuture.supplyAsync({
            val out = mutableListOf<JSONObject>()
            if (searchKw.isBlank()) return@supplyAsync out
            try {
                val encoded = URLEncoder.encode(searchKw, "UTF-8")
                val req = Request.Builder()
                    .url("https://lrclib.net/api/search?q=$encoded")
                    .header("User-Agent", "OpenTunePC/3.1.35")
                    .build()
                http.newCall(req).execute().use { resp ->
                    if (resp.isSuccessful) {
                        val arr = JSONArray(resp.body?.string() ?: "[]")
                        for (i in 0 until arr.length()) {
                            val item = arr.optJSONObject(i) ?: continue
                            val synced = item.optString("syncedLyrics", "")
                            val plain = item.optString("plainLyrics", "")
                            if (synced.isBlank() && plain.isBlank()) continue
                            out.add(
                                JSONObject()
                                    .put("id", "lrclib_${item.optLong("id", i.toLong())}")
                                    .put("provider", "LRCLIB")
                                    .put("source", "LRCLIB")
                                    .put("trackName", item.optString("trackName", cleanTitle))
                                    .put("artistName", item.optString("artistName", artist))
                                    .put("albumName", item.optString("albumName", ""))
                                    .put("duration", item.optDouble("duration", 0.0))
                                    .put("hasSynced", synced.isNotBlank())
                                    .put("syncedLyrics", synced)
                                    .put("plainLyrics", plain)
                            )
                        }
                    }
                }
            } catch (_: Exception) {}
            out
        }, executor)
        val blFuture = java.util.concurrent.CompletableFuture.supplyAsync({ fetchBetterLyricsList(cleanTitle, cleanArtist) }, executor)
        val kgFuture = java.util.concurrent.CompletableFuture.supplyAsync({ fetchKuGouList(searchKw, cleanTitle, cleanArtist) }, executor)
        val neFuture = java.util.concurrent.CompletableFuture.supplyAsync({ fetchNetEaseList(searchKw, cleanTitle, cleanArtist) }, executor)
        val ytmFuture = java.util.concurrent.CompletableFuture.supplyAsync({ fetchYouTubeMusicLyricsList(videoId, cleanTitle, cleanArtist) }, executor)
        val ovhFuture = java.util.concurrent.CompletableFuture.supplyAsync({
            val out = mutableListOf<JSONObject>()
            if (cleanTitle.isBlank() || cleanArtist.isBlank()) return@supplyAsync out
            try {
                val encA = URLEncoder.encode(cleanArtist, "UTF-8").replace("+", "%20")
                val encT = URLEncoder.encode(cleanTitle, "UTF-8").replace("+", "%20")
                val req = Request.Builder()
                    .url("https://api.lyrics.ovh/v1/$encA/$encT")
                    .header("User-Agent", "OpenTunePC/3.1.35")
                    .build()
                http.newCall(req).execute().use { resp ->
                    if (resp.isSuccessful) {
                        val obj = JSONObject(resp.body?.string() ?: "{}")
                        val plain = obj.optString("lyrics", "").trim()
                        if (plain.isNotBlank()) {
                            out.add(
                                JSONObject()
                                    .put("id", "lyricsovh_${cleanTitle.hashCode()}")
                                    .put("provider", "Lyrics.ovh")
                                    .put("source", "Lyrics.ovh")
                                    .put("trackName", cleanTitle)
                                    .put("artistName", artist)
                                    .put("albumName", "")
                                    .put("duration", 0)
                                    .put("hasSynced", false)
                                    .put("syncedLyrics", "")
                                    .put("plainLyrics", plain)
                            )
                        }
                    }
                }
            } catch (_: Exception) {}
            out
        }, executor)

        val allItems = mutableListOf<JSONObject>()
        for (f in listOf(lrclibFuture, blFuture, kgFuture, neFuture, ytmFuture, ovhFuture)) {
            try {
                allItems.addAll(f.get(7, java.util.concurrent.TimeUnit.SECONDS))
            } catch (_: Exception) {}
        }
        executor.shutdownNow()

        allItems.sortWith(compareByDescending<JSONObject> { it.optBoolean("hasSynced", false) })
        val results = JSONArray()
        for (item in allItems) results.put(item)
        return JSONObject().put("results", results)
    }

    private fun searchLyricsLegacyUnused(query: String, title: String = "", artist: String = ""): JSONObject {
        val results = JSONArray()
        val cleanQ = query.replace(Regex("\\(.*?\\)|\\[.*?]"), "").trim()
        val cleanTitle = title.replace(Regex("\\(.*?\\)|\\[.*?]"), "").trim().ifBlank { cleanQ }
        val cleanArtist = artist.split(Regex("[,&]|feat\\.?", RegexOption.IGNORE_CASE))[0].trim()
        val searchKw = cleanQ.ifBlank { "$cleanTitle $cleanArtist".trim() }

        if (searchKw.isNotBlank()) {
            try {
                val encoded = URLEncoder.encode(searchKw, "UTF-8")
                val req = Request.Builder()
                    .url("https://lrclib.net/api/search?q=$encoded")
                    .header("User-Agent", "OpenTunePC/3.1.35")
                    .build()
                http.newCall(req).execute().use { resp ->
                    if (resp.isSuccessful) {
                        val arr = JSONArray(resp.body?.string() ?: "[]")
                        for (i in 0 until arr.length()) {
                            val item = arr.optJSONObject(i) ?: continue
                            val synced = item.optString("syncedLyrics", "")
                            val plain = item.optString("plainLyrics", "")
                            if (synced.isBlank() && plain.isBlank()) continue
                            results.put(
                                JSONObject()
                                    .put("id", "lrclib_${item.optLong("id", i.toLong())}")
                                    .put("provider", "LRCLIB")
                                    .put("source", "LRCLIB")
                                    .put("trackName", item.optString("trackName", cleanTitle))
                                    .put("artistName", item.optString("artistName", artist))
                                    .put("albumName", item.optString("albumName", ""))
                                    .put("duration", item.optDouble("duration", 0.0))
                                    .put("hasSynced", synced.isNotBlank())
                                    .put("syncedLyrics", synced)
                                    .put("plainLyrics", plain)
                            )
                        }
                    }
                }
            } catch (_: Exception) {}
        }

        for (item in fetchBetterLyricsList(cleanTitle, cleanArtist)) results.put(item)
        for (item in fetchKuGouList(searchKw, cleanTitle, cleanArtist)) results.put(item)
        for (item in fetchNetEaseList(searchKw, cleanTitle, cleanArtist)) results.put(item)

        if (cleanTitle.isNotBlank() && cleanArtist.isNotBlank()) {
            try {
                val encA = URLEncoder.encode(cleanArtist, "UTF-8").replace("+", "%20")
                val encT = URLEncoder.encode(cleanTitle, "UTF-8").replace("+", "%20")
                val req = Request.Builder()
                    .url("https://api.lyrics.ovh/v1/$encA/$encT")
                    .header("User-Agent", "OpenTunePC/3.1.35")
                    .build()
                http.newCall(req).execute().use { resp ->
                    if (resp.isSuccessful) {
                        val obj = JSONObject(resp.body?.string() ?: "{}")
                        val plain = obj.optString("lyrics", "").trim()
                        if (plain.isNotBlank()) {
                            results.put(
                                JSONObject()
                                    .put("id", "lyricsovh_${cleanTitle.hashCode()}")
                                    .put("provider", "Lyrics.ovh")
                                    .put("source", "Lyrics.ovh")
                                    .put("trackName", cleanTitle)
                                    .put("artistName", artist)
                                    .put("albumName", "")
                                    .put("duration", 0)
                                    .put("hasSynced", false)
                                    .put("syncedLyrics", "")
                                    .put("plainLyrics", plain)
                            )
                        }
                    }
                }
            } catch (_: Exception) {}
        }

        return JSONObject().put("results", results)
    }

    fun getLibraryPlaylists(): JSONObject {
        if (getCookie().isBlank()) return JSONObject().put("playlists", JSONArray())
        val res = postMusic("browse", JSONObject().put("browseId", "FEmusic_liked_playlists"))
            ?: return JSONObject().put("playlists", JSONArray())
        val items = mutableListOf<JSONObject>()
        collectObjects(res, "musicTwoRowItemRenderer", items)
        val out = JSONArray()
        for (item in items) {
            parseTwoRowItem(item)?.let { out.put(it) }
        }
        if (out.length() == 0) {
            val listItems = mutableListOf<JSONObject>()
            collectObjects(res, "musicResponsiveListItemRenderer", listItems)
            for (item in listItems) {
                parseResponsiveItem(item)?.let { out.put(it) }
            }
        }
        return JSONObject().put("playlists", out)
    }

    fun getLikedSongs(): JSONObject {
        return getPlaylistDetails("LM")
    }

    fun getLibrary(): JSONObject {
        val playlists = getLibraryPlaylists().optJSONArray("playlists") ?: JSONArray()
        val liked = if (getCookie().isNotBlank()) {
            getLikedSongs().optJSONArray("tracks") ?: JSONArray()
        } else {
            JSONArray()
        }
        return JSONObject()
            .put("playlists", playlists)
            .put("likedSongs", liked)
    }

    fun addToYtPlaylist(playlistId: String, videoIds: List<String>): JSONObject {
        if (getCookie().isBlank()) {
            return JSONObject().put("success", false).put("error", "Sign in to Google to add to YouTube Music playlists")
        }
        val cleanId = playlistId.removePrefix("VL").trim()
        if (cleanId.isBlank() || videoIds.isEmpty()) {
            return JSONObject().put("success", false).put("error", "Missing playlistId or videoIds")
        }
        val actions = JSONArray()
        for (vid in videoIds) {
            if (vid.isNotBlank()) {
                actions.put(JSONObject().put("action", "ACTION_ADD_VIDEO").put("addedVideoId", vid))
            }
        }
        val res = postMusic("browse/edit_playlist", JSONObject().put("playlistId", cleanId).put("actions", actions))
        val status = res?.optString("status", "") ?: ""
        val ok = status.equals("STATUS_SUCCEEDED", ignoreCase = true) || (res != null && !res.has("error"))
        return JSONObject().put("success", ok)
    }

    fun removeFromYtPlaylist(playlistId: String, videoIds: List<String>, setVideoIds: List<String>): JSONObject {
        if (getCookie().isBlank()) {
            return JSONObject().put("success", false).put("error", "Sign in to Google to edit YouTube Music playlists")
        }
        val cleanId = playlistId.removePrefix("VL").trim()
        if (cleanId.isBlank() || (videoIds.isEmpty() && setVideoIds.isEmpty())) {
            return JSONObject().put("success", false).put("error", "Missing playlistId or videoIds")
        }
        val actions = JSONArray()
        for (sid in setVideoIds) {
            if (sid.isNotBlank()) {
                actions.put(JSONObject().put("action", "ACTION_REMOVE_VIDEO").put("setVideoId", sid))
            }
        }
        if (actions.length() == 0) {
            for (vid in videoIds) {
                if (vid.isNotBlank()) {
                    actions.put(JSONObject().put("action", "ACTION_REMOVE_VIDEO").put("removedVideoId", vid))
                }
            }
        }
        val res = postMusic("browse/edit_playlist", JSONObject().put("playlistId", cleanId).put("actions", actions))
        val status = res?.optString("status", "") ?: ""
        val ok = status.equals("STATUS_SUCCEEDED", ignoreCase = true) || (res != null && !res.has("error"))
        return JSONObject().put("success", ok)
    }

    fun checkForUpdates(): JSONObject {
        return try {
            val req = Request.Builder()
                .url("https://api.github.com/repos/aternosbot90/opentune_pc/releases?per_page=10")
                .header("Accept", "application/vnd.github+json")
                .header("User-Agent", "OpenTunePC-Android")
                .build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return JSONObject().put("updateAvailable", false).put("error", "HTTP ${resp.code}")
                val arr = JSONArray(resp.body?.string() ?: "[]")
                for (i in 0 until arr.length()) {
                    val rel = arr.getJSONObject(i)
                    val assets = rel.optJSONArray("assets") ?: continue
                    var apkUrl = ""
                    var apkName = ""
                    for (j in 0 until assets.length()) {
                        val a = assets.getJSONObject(j)
                        val name = a.optString("name", "")
                        if (name.endsWith(".apk", ignoreCase = true)) {
                            apkUrl = a.optString("browser_download_url", "")
                            apkName = name
                            break
                        }
                    }
                    if (apkUrl.isNotBlank()) {
                        val tag = rel.optString("tag_name", "").removePrefix("v")
                        val current = BuildConfig.VERSION_NAME
                        val newer = compareSemVer(tag, current) > 0
                        return JSONObject()
                            .put("updateAvailable", newer)
                            .put("currentVersion", current)
                            .put("latestVersion", tag)
                            .put("apkUrl", apkUrl)
                            .put("apkName", apkName)
                            .put("releaseNotes", rel.optString("body", ""))
                    }
                }
                JSONObject().put("updateAvailable", false).put("currentVersion", BuildConfig.VERSION_NAME)
            }
        } catch (e: Exception) {
            JSONObject().put("updateAvailable", false).put("error", e.message ?: "Update check failed")
        }
    }

    fun downloadAndInstallApk(apkUrl: String, fileName: String = "OpenTune-PC-update.apk"): JSONObject {
        return try {
            val outFile = File(context.cacheDir, fileName.ifBlank { "OpenTune-PC-update.apk" })
            val req = Request.Builder().url(apkUrl).header("User-Agent", "OpenTunePC-Android").build()
            http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return JSONObject().put("success", false).put("error", "HTTP ${resp.code}")
                val body = resp.body ?: return JSONObject().put("success", false).put("error", "Empty response")
                FileOutputStream(outFile).use { fos ->
                    body.byteStream().copyTo(fos)
                }
            }
            val uri: Uri = FileProvider.getUriForFile(context, "${context.packageName}.FileProvider", outFile)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            JSONObject().put("success", true)
        } catch (e: Exception) {
            JSONObject().put("success", false).put("error", e.message ?: "Install failed")
        }
    }

    private fun compareSemVer(a: String, b: String): Int {
        val pa = a.split(".").mapNotNull { it.filter(Char::isDigit).toIntOrNull() }
        val pb = b.split(".").mapNotNull { it.filter(Char::isDigit).toIntOrNull() }
        val maxLen = maxOf(pa.size, pb.size)
        for (i in 0 until maxLen) {
            val va = pa.getOrElse(i) { 0 }
            val vb = pb.getOrElse(i) { 0 }
            if (va != vb) return va.compareTo(vb)
        }
        return 0
    }

    private fun parseShelfItems(arr: JSONArray): JSONArray {
        val out = JSONArray()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            obj.optJSONObject("musicResponsiveListItemRenderer")?.let { m ->
                parseResponsiveItem(m)?.let { out.put(it) }
            }
            obj.optJSONObject("musicTwoRowItemRenderer")?.let { m ->
                parseTwoRowItem(m)?.let { out.put(it) }
            }
        }
        return out
    }

    private fun parseResponsiveItem(m: JSONObject): JSONObject? {
        val playlistItemData = m.optJSONObject("playlistItemData")
        val setVideoId = playlistItemData?.optString("playlistSetVideoId", "") ?: ""
        val flex = m.optJSONArray("flexColumns") ?: JSONArray()
        val videoId = (playlistItemData?.optString("videoId", "") ?: "")
            .ifBlank { (findKey(m.optJSONObject("overlay"), "videoId") as? String) ?: "" }
            .ifBlank { (findKey(flex.optJSONObject(0), "videoId") as? String) ?: "" }
            .ifBlank { m.optJSONObject("navigationEndpoint")?.optJSONObject("watchEndpoint")?.optString("videoId", "") ?: "" }
            .ifBlank { (findKey(m.optJSONObject("menu"), "videoId") as? String) ?: "" }
        val navBrowse = m.optJSONObject("navigationEndpoint")?.optJSONObject("browseEndpoint")?.optString("browseId", "") ?: ""
        val title = runsText(flex.optJSONObject(0)?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")?.optJSONObject("text"))
        val sub = runsText(flex.optJSONObject(1)?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")?.optJSONObject("text"))
        if (title.isBlank()) return null

        var artistId = ""
        var albumName = ""
        var albumId = ""
        val artistLinks = JSONArray()
        for (c in 1 until flex.length()) {
            val runs = flex.optJSONObject(c)
                ?.optJSONObject("musicResponsiveListItemFlexColumnRenderer")
                ?.optJSONObject("text")
                ?.optJSONArray("runs") ?: continue
            for (r in 0 until runs.length()) {
                val runObj = runs.optJSONObject(r) ?: continue
                val runText = runObj.optString("text", "").trim()
                val bId = runObj.optJSONObject("navigationEndpoint")?.optJSONObject("browseEndpoint")?.optString("browseId", "") ?: ""
                if (bId.startsWith("UC")) {
                    if (artistId.isBlank()) artistId = bId
                    if (runText.isNotBlank()) {
                        artistLinks.put(JSONObject().put("name", runText).put("id", bId))
                    }
                } else if ((bId.startsWith("MPREb") || bId.startsWith("OLAK")) && albumId.isBlank()) {
                    albumId = bId
                    if (runText.isNotBlank()) albumName = runText
                }
            }
        }

        val thumb = bestThumb(m.optJSONObject("thumbnail")?.optJSONObject("musicThumbnailRenderer")?.optJSONObject("thumbnail"))
        val type = when {
            videoId.isNotBlank() -> "song"
            navBrowse.startsWith("MPREb") || navBrowse.startsWith("OLAK") -> "album"
            navBrowse.startsWith("UC") -> "artist"
            navBrowse.startsWith("VL") || navBrowse.startsWith("PL") -> "playlist"
            else -> "song"
        }
        return JSONObject()
            .put("id", videoId.ifBlank { navBrowse })
            .put("setVideoId", setVideoId)
            .put("browseId", navBrowse)
            .put("playlistId", if (type == "playlist") navBrowse else "")
            .put("title", title)
            .put("name", title)
            .put("artist", sub)
            .put("artistId", artistId)
            .put("artistLinks", artistLinks)
            .put("album", albumName)
            .put("albumId", albumId)
            .put("thumbnail", thumb)
            .put("type", type)
            .put("itemType", type)
    }

    private fun parseTwoRowItem(m: JSONObject): JSONObject? {
        val title = runsText(m.optJSONObject("title"))
        val sub = runsText(m.optJSONObject("subtitle"))
        if (title.isBlank()) return null
        val ep = m.optJSONObject("navigationEndpoint")
        val videoId = ep?.optJSONObject("watchEndpoint")?.optString("videoId", "") ?: ""
        val browseId = ep?.optJSONObject("browseEndpoint")?.optString("browseId", "") ?: ""
        val thumb = bestThumb(m.optJSONObject("thumbnailRenderer")?.optJSONObject("musicThumbnailRenderer")?.optJSONObject("thumbnail"))
        val type = when {
            videoId.isNotBlank() -> "song"
            browseId.startsWith("MPREb") || browseId.startsWith("OLAK") -> "album"
            browseId.startsWith("UC") -> "artist"
            else -> "playlist"
        }
        return JSONObject()
            .put("id", videoId.ifBlank { browseId })
            .put("browseId", browseId)
            .put("playlistId", if (type == "playlist") browseId else "")
            .put("title", title)
            .put("artist", sub)
            .put("thumbnail", thumb)
            .put("type", type)
    }

    private fun runsText(obj: JSONObject?): String {
        if (obj == null) return ""
        val simple = obj.optString("simpleText", "")
        if (simple.isNotBlank()) return simple
        val runs = obj.optJSONArray("runs") ?: return ""
        val sb = StringBuilder()
        for (i in 0 until runs.length()) {
            sb.append(runs.optJSONObject(i)?.optString("text", "") ?: "")
        }
        return sb.toString().trim()
    }

    private fun bestThumb(thumbObj: JSONObject?): String {
        val arr = thumbObj?.optJSONArray("thumbnails") ?: return ""
        if (arr.length() == 0) return ""
        return arr.optJSONObject(arr.length() - 1)?.optString("url", "") ?: ""
    }

    private fun findKey(obj: Any?, key: String, depth: Int = 0): Any? {
        if (obj == null || depth > 14) return null
        when (obj) {
            is JSONObject -> {
                if (obj.has(key)) return obj.get(key)
                val it = obj.keys()
                while (it.hasNext()) {
                    val found = findKey(obj.opt(it.next()), key, depth + 1)
                    if (found != null) return found
                }
            }
            is JSONArray -> {
                for (i in 0 until obj.length()) {
                    val found = findKey(obj.opt(i), key, depth + 1)
                    if (found != null) return found
                }
            }
        }
        return null
    }

    private fun collectObjects(obj: Any?, key: String, out: MutableList<JSONObject>, depth: Int = 0) {
        if (obj == null || depth > 14) return
        when (obj) {
            is JSONObject -> {
                if (obj.has(key)) {
                    obj.optJSONObject(key)?.let { out.add(it) }
                }
                val it = obj.keys()
                while (it.hasNext()) {
                    collectObjects(obj.opt(it.next()), key, out, depth + 1)
                }
            }
            is JSONArray -> {
                for (i in 0 until obj.length()) {
                    collectObjects(obj.opt(i), key, out, depth + 1)
                }
            }
        }
    }

    companion object {
        private const val DESKTOP_UA =
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36"
    }
}
