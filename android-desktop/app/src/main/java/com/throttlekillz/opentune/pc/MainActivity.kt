package com.throttlekillz.opentune.pc

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.OnBackPressedCallback
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.WindowCompat
import androidx.webkit.WebViewAssetLoader
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

class MainActivity : AppCompatActivity() {
    private lateinit var webView: WebView
    private lateinit var api: YtMusicApi
    private lateinit var proxy: LocalProxyServer
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @Volatile private var pendingLoginCallId: String? = null
    @Volatile private var pendingLoginSite: String = "google"

    private val loginLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val callId = pendingLoginCallId ?: return@registerForActivityResult
        pendingLoginCallId = null
        val site = pendingLoginSite
        if (result.resultCode == Activity.RESULT_OK) {
            val cookie = result.data?.getStringExtra(WebLoginActivity.EXTRA_COOKIE) ?: ""
            if (cookie.isNotBlank()) {
                scope.launch {
                    if (site == "spotify") {
                        api.setSpotifyCookie(cookie)
                        resolveCall(callId, JSONObject().put("success", true))
                    } else {
                        api.setCookie(cookie)
                        val profile = api.getAccountProfile()
                        resolveCall(callId, JSONObject().put("success", true).put("profile", profile))
                    }
                }
                return@registerForActivityResult
            }
        }
        resolveCall(callId, JSONObject().put("success", false).put("cancelled", true))
    }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, true)
        api = YtMusicApi(this)
        proxy = LocalProxyServer { api.ensureVisitorData() }
        proxy.start()

        webView = WebView(this)
        setContentView(webView)

        val assetLoader = WebViewAssetLoader.Builder()
            .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(this))
            .build()

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            mediaPlaybackRequiresUserGesture = false
            allowFileAccess = true
            mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
            useWideViewPort = true
            loadWithOverviewMode = true
        }

        webView.addJavascriptInterface(JsBridge(), "AndroidBridge")

        webView.webChromeClient = WebChromeClient()
        webView.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(view: WebView?, request: WebResourceRequest): WebResourceResponse? {
                return assetLoader.shouldInterceptRequest(request.url)
            }
        }

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                webView.evaluateJavascript(
                    "(function(){ if(window.__handleAndroidBack) return window.__handleAndroidBack(); return false; })()"
                ) { handled ->
                    if (handled != "true") {
                        moveTaskToBack(true)
                    }
                }
            }
        })

        webView.loadUrl("https://appassets.androidplatform.net/assets/web/index.html")
    }

    private fun resolveCall(callId: String, payload: Any?) {
        val encoded = JSONObject.quote(payload?.toString() ?: "null")
        runOnUiThread {
            if (!isDestroyed) {
                webView.evaluateJavascript("window.__resolveAndroidCall && window.__resolveAndroidCall(${JSONObject.quote(callId)}, $encoded, null)", null)
            }
        }
    }

    private fun rejectCall(callId: String, errMsg: String) {
        runOnUiThread {
            if (!isDestroyed) {
                webView.evaluateJavascript("window.__resolveAndroidCall && window.__resolveAndroidCall(${JSONObject.quote(callId)}, null, ${JSONObject.quote(errMsg)})", null)
            }
        }
    }

    inner class JsBridge {
        @JavascriptInterface
        fun getAppVersion(): String = BuildConfig.VERSION_NAME

        @JavascriptInterface
        fun invoke(callId: String, method: String, argsJson: String) {
            scope.launch {
                try {
                    val args = runCatching { JSONArray(argsJson) }.getOrElse { JSONArray() }
                    val arg0 = args.opt(0)
                    val res: Any = when (method) {
                        "getAppVersion" -> BuildConfig.VERSION_NAME
                        "getHomeFeed" -> api.getHomeFeed()
                        "searchMusic" -> {
                            val q = args.optString(0, "")
                            val f = args.optString(1, "all")
                            api.searchMusic(q, f)
                        }
                        "getSearchSuggestions" -> api.getSearchSuggestions(args.optString(0, ""))
                        "getPlaylistDetails" -> api.getPlaylistDetails(args.optString(0, ""))
                        "getAlbumDetails" -> api.getAlbumDetails(args.optString(0, ""))
                        "getArtistDetails" -> api.getArtistDetails(args.optString(0, ""))
                        "getLibrary" -> api.getLibrary()
                        "getLibraryPlaylists" -> api.getLibraryPlaylists()
                        "getLikedSongs" -> api.getLikedSongs()
                        "addToYtPlaylist" -> {
                            val obj = arg0 as? JSONObject
                            val pid = obj?.optString("playlistId", "") ?: ""
                            val arr = obj?.optJSONArray("videoIds") ?: JSONArray()
                            val vids = mutableListOf<String>()
                            for (i in 0 until arr.length()) vids.add(arr.optString(i, ""))
                            api.addToYtPlaylist(pid, vids)
                        }
                        "removeFromYtPlaylist" -> {
                            val obj = arg0 as? JSONObject
                            val pid = obj?.optString("playlistId", "") ?: ""
                            val arr = obj?.optJSONArray("videoIds") ?: JSONArray()
                            val sarr = obj?.optJSONArray("setVideoIds") ?: JSONArray()
                            val vids = mutableListOf<String>()
                            val svids = mutableListOf<String>()
                            for (i in 0 until arr.length()) vids.add(arr.optString(i, ""))
                            for (i in 0 until sarr.length()) svids.add(sarr.optString(i, ""))
                            api.removeFromYtPlaylist(pid, vids, svids)
                        }
                        "getAccountProfile", "getSavedSession" -> api.getAccountProfile()
                        "logout" -> {
                            api.clearCookie()
                            JSONObject().put("success", true)
                        }
                        "getStreamUrl" -> {
                            val obj = arg0 as? JSONObject
                            val id = obj?.optString("id", "") ?: args.optString(0, "")
                            val q = obj?.optString("quality", "max") ?: "max"
                            val force = obj?.optBoolean("forceRefresh", false) ?: false
                            val url = proxy.getStreamProxyUrl(id, q, force)
                            JSONObject().put("success", true).put("url", url)
                        }
                        "getVideoStreamUrl" -> {
                            val obj = arg0 as? JSONObject
                            val id = obj?.optString("id", "") ?: args.optString(0, "")
                            val r = obj?.optString("resolution", "1080") ?: "1080"
                            val url = proxy.getVideoStreamProxyUrl(id, r)
                            JSONObject().put("success", true).put("url", url).put("resolvedVideoId", id)
                        }
                        "getTrackComments" -> {
                            val obj = arg0 as? JSONObject
                            val id = obj?.optString("id", "") ?: args.optString(0, "")
                            val resolved = obj?.optString("resolvedVideoId", "") ?: ""
                            val title = obj?.optString("title", "") ?: ""
                            val artist = obj?.optString("artist", "") ?: ""
                            val preferOfficial = obj?.optBoolean("preferOfficialVideo", false) ?: false
                            api.getTrackComments(id, resolved, title, artist, preferOfficial)
                        }
                        "postTrackComment" -> {
                            val obj = arg0 as? JSONObject
                            val videoId = obj?.optString("videoId", "") ?: args.optString(0, "")
                            val text = obj?.optString("text", "") ?: args.optString(1, "")
                            val title = obj?.optString("title", "") ?: ""
                            val artist = obj?.optString("artist", "") ?: ""
                            api.postTrackComment(videoId, text, title, artist)
                        }
                        "getLyrics" -> {
                            val obj = arg0 as? JSONObject
                            val title = obj?.optString("title", "") ?: args.optString(1, "")
                            val artist = obj?.optString("artist", "") ?: args.optString(2, "")
                            val dur = obj?.optInt("duration", 0) ?: 0
                            api.getLyrics(title, artist, dur)
                        }
                        "openLoginWindow" -> {
                            pendingLoginCallId = callId
                            pendingLoginSite = "google"
                            runOnUiThread {
                                loginLauncher.launch(Intent(this@MainActivity, WebLoginActivity::class.java).putExtra(WebLoginActivity.EXTRA_SITE, "google"))
                            }
                            return@launch
                        }
                        "spotifyLogin" -> {
                            pendingLoginCallId = callId
                            pendingLoginSite = "spotify"
                            runOnUiThread {
                                loginLauncher.launch(Intent(this@MainActivity, WebLoginActivity::class.java).putExtra(WebLoginActivity.EXTRA_SITE, "spotify"))
                            }
                            return@launch
                        }
                        "spotifyGetStatus" -> {
                            val sp = api.getSpotifyCookie()
                            JSONObject().put("loggedIn", sp.contains("sp_dc="))
                        }
                        "spotifyLogout" -> {
                            api.clearSpotifyCookie()
                            JSONObject().put("success", true)
                        }
                        "checkForUpdates" -> api.checkForUpdates()
                        "downloadUpdate" -> {
                            val obj = arg0 as? JSONObject
                            val url = obj?.optString("apkUrl", "") ?: args.optString(0, "")
                            val name = obj?.optString("apkName", "OpenTune-PC-update.apk") ?: "OpenTune-PC-update.apk"
                            api.downloadAndInstallApk(url, name)
                        }
                        "setPlaybackNotification" -> {
                            val obj = arg0 as? JSONObject
                            val playing = obj?.optBoolean("playing", false) ?: false
                            val title = obj?.optString("title", "OpenTune PC") ?: "OpenTune PC"
                            val artist = obj?.optString("artist", "") ?: ""
                            if (playing) {
                                AudioKeepAliveService.start(this@MainActivity, title, artist)
                            } else {
                                AudioKeepAliveService.stop(this@MainActivity)
                            }
                            JSONObject().put("ok", true)
                        }
                        else -> JSONObject().put("ok", true)
                    }
                    resolveCall(callId, res)
                } catch (e: Exception) {
                    rejectCall(callId, e.message ?: "Bridge error")
                }
            }
        }
    }

    override fun onDestroy() {
        AudioKeepAliveService.stop(this)
        proxy.stop()
        scope.cancel()
        super.onDestroy()
    }
}
