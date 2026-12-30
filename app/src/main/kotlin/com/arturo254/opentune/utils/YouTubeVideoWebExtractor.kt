package com.arturo254.opentune.utils

import android.annotation.SuppressLint
import android.net.Uri
import android.webkit.JavascriptInterface
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import com.arturo254.opentune.App
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume

object YouTubeVideoWebExtractor {
    @SuppressLint("SetJavaScriptEnabled")
    suspend fun extractVideoStream(videoId: String): YTPlayerUtils.ResolvedVideoStream? =
        withTimeoutOrNull(9_000L) {
            withContext(Dispatchers.Main) {
                suspendCancellableCoroutine { cont ->
                    var finished = false
                    var capturedVideo: String? = null
                    var capturedAudio: String? = null
                    var capturedUA = ""

                    val webView = WebView(App.instance)

                    fun finish(result: YTPlayerUtils.ResolvedVideoStream?) {
                        if (finished) return
                        finished = true
                        runCatching {
                            webView.stopLoading()
                            webView.loadUrl("about:blank")
                            webView.destroy()
                        }
                        if (cont.isActive) cont.resume(result)
                    }

                    cont.invokeOnCancellation {
                        runCatching {
                            webView.stopLoading()
                            webView.destroy()
                        }
                    }

                    fun stripRangeParams(raw: String): String {
                        val uri = runCatching { Uri.parse(raw) }.getOrNull() ?: return raw
                        val builder = uri.buildUpon().clearQuery()
                        for (name in uri.queryParameterNames) {
                            val lower = name.lowercase()
                            if (lower == "range" || lower == "rn" || lower == "rbuf") continue
                            uri.getQueryParameters(name).forEach { v ->
                                builder.appendQueryParameter(name, v)
                            }
                        }
                        return builder.build().toString()
                    }

                    val bridge = object {
                        @JavascriptInterface
                        fun onStream(type: String, rawUrl: String, ua: String) {
                            if (finished || rawUrl.length < 20) return
                            if (ua.isNotBlank()) capturedUA = ua
                            when (type) {
                                "hls", "muxed" -> {
                                    val clean = if (type == "muxed") stripRangeParams(rawUrl) else rawUrl
                                    finish(
                                        YTPlayerUtils.ResolvedVideoStream(
                                            videoId = videoId,
                                            videoUrl = clean,
                                            audioUrl = null,
                                            userAgent = capturedUA,
                                        )
                                    )
                                }
                                "video" -> {
                                    capturedVideo = stripRangeParams(rawUrl)
                                    if (capturedVideo != null && capturedAudio != null) {
                                        finish(
                                            YTPlayerUtils.ResolvedVideoStream(
                                                videoId = videoId,
                                                videoUrl = capturedVideo!!,
                                                audioUrl = capturedAudio,
                                                userAgent = capturedUA,
                                            )
                                        )
                                    }
                                }
                                "audio" -> {
                                    capturedAudio = stripRangeParams(rawUrl)
                                    if (capturedVideo != null && capturedAudio != null) {
                                        finish(
                                            YTPlayerUtils.ResolvedVideoStream(
                                                videoId = videoId,
                                                videoUrl = capturedVideo!!,
                                                audioUrl = capturedAudio,
                                                userAgent = capturedUA,
                                            )
                                        )
                                    }
                                }
                            }
                        }
                    }

                    webView.settings.apply {
                        javaScriptEnabled = true
                        domStorageEnabled = true
                        mediaPlaybackRequiresUserGesture = false
                        mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
                    }
                    capturedUA = webView.settings.userAgentString
                    webView.addJavascriptInterface(bridge, "OpenTuneBridge")

                    val hookJs = """
                        (function() {
                            if (window.__otVidHooked) return;
                            window.__otVidHooked = true;
                            const post = (t, u) => { try { OpenTuneBridge.onStream(t, u, navigator.userAgent); } catch(e){} };
                            const checkUrl = (u) => {
                                if (typeof u !== 'string') return;
                                if (u.includes('.m3u8')) { post('hls', u); return; }
                                if (u.includes('googlevideo.com/videoplayback')) {
                                    if (u.includes('itag=18')) post('muxed', u);
                                    else if (u.includes('mime=video%2Fmp4') || u.includes('mime=video/mp4')) post('video', u);
                                    else if (u.includes('mime=audio%2Fmp4') || u.includes('mime=audio/mp4') || u.includes('itag=140')) post('audio', u);
                                }
                            };
                            const ofetch = window.fetch;
                            window.fetch = function(i) { try { checkUrl(typeof i === 'string' ? i : i?.url); } catch(e){} return ofetch.apply(this, arguments); };
                            const oxhr = XMLHttpRequest.prototype.open;
                            XMLHttpRequest.prototype.open = function(m, u) { try { checkUrl(u); } catch(e){} return oxhr.apply(this, arguments); };
                            setInterval(() => {
                                try {
                                    document.querySelectorAll('video,audio').forEach(el => {
                                        el.muted = true; el.volume = 0;
                                        if (el.src && !el.src.startsWith('blob:')) checkUrl(el.src);
                                        if (el.paused) el.play().catch(()=>{});
                                    });
                                    const sd = window.ytInitialPlayerResponse?.streamingData;
                                    if (sd?.hlsManifestUrl) post('hls', sd.hlsManifestUrl);
                                    const f18 = (sd?.formats || []).find(f => f.itag === 18 && f.url);
                                    if (f18?.url) post('muxed', f18.url);
                                } catch(e){}
                            }, 350);
                        })();
                    """.trimIndent()

                    webView.webViewClient = object : WebViewClient() {
                        override fun onPageFinished(view: WebView?, url: String?) {
                            super.onPageFinished(view, url)
                            view?.evaluateJavascript(hookJs, null)
                        }
                    }
                    webView.loadUrl("https://m.youtube.com/watch?v=$videoId")
                }
            }
        }
}
