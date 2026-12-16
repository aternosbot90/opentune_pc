package com.throttlekillz.opentune.pc

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.appcompat.app.AppCompatActivity

class WebLoginActivity : AppCompatActivity() {
    companion object {
        const val EXTRA_SITE = "site"
        const val EXTRA_COOKIE = "cookie"
    }

    private lateinit var webView: WebView
    private var resolved = false

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val site = intent.getStringExtra(EXTRA_SITE) ?: "google"
        webView = WebView(this)
        setContentView(webView)

        val cm = CookieManager.getInstance()
        cm.setAcceptCookie(true)
        cm.setAcceptThirdPartyCookies(webView, true)

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            userAgentString = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Mobile Safari/537.36"
        }

        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean = false

            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                checkCookies(site, url ?: "")
            }
        }

        val startUrl = if (site == "spotify") {
            "https://accounts.spotify.com/en/login?continue=https%3A%2F%2Fopen.spotify.com%2F"
        } else {
            "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F"
        }
        webView.loadUrl(startUrl)
    }

    private fun checkCookies(site: String, url: String) {
        if (resolved) return
        val cm = CookieManager.getInstance()
        if (site == "spotify") {
            if (!url.startsWith("https://open.spotify.com")) return
            val cookie = cm.getCookie("https://open.spotify.com/") ?: ""
            if (cookie.contains("sp_dc=")) {
                resolved = true
                setResult(Activity.RESULT_OK, Intent().putExtra(EXTRA_COOKIE, cookie))
                finish()
            }
        } else {
            if (!url.startsWith("https://music.youtube.com") && !url.startsWith("https://www.youtube.com")) return
            val cookie = cm.getCookie("https://music.youtube.com/") ?: ""
            if (cookie.contains("SAPISID=") || cookie.contains("__Secure-3PAPISID=") || cookie.contains("__Secure-1PAPISID=")) {
                resolved = true
                cm.flush()
                setResult(Activity.RESULT_OK, Intent().putExtra(EXTRA_COOKIE, cookie))
                finish()
            }
        }
    }

    override fun onDestroy() {
        try { webView.destroy() } catch (_: Exception) {}
        super.onDestroy()
    }
}
