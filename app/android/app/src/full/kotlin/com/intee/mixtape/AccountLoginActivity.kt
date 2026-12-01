package com.intee.mixtape

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout

/**
 * A site's sign-in page, in a WebView. The app sees neither the username
 * nor the password: it waits for the site's session cookie to show up,
 * stores the cookies (see [Accounts.save]) and closes.
 */
class AccountLoginActivity : Activity() {
    companion object {
        private const val EXTRA_SITE = "site"

        /** What is waiting for the result of the open screen, if there is one. */
        private var pending: ((Boolean) -> Unit)? = null

        fun start(activity: Activity, site: Accounts.Site, done: (Boolean) -> Unit) {
            pending?.invoke(false)
            pending = done
            activity.startActivity(
                Intent(activity, AccountLoginActivity::class.java).putExtra(EXTRA_SITE, site.id),
            )
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var site: Accounts.Site? = null
    private var web: WebView? = null
    private var saved = false

    /** These pages change screens without reloading: we also check every second. */
    private val poll = object : Runnable {
        override fun run() {
            check()
            if (!saved) handler.postDelayed(this, 1000)
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val site = Accounts.site(intent.getStringExtra(EXTRA_SITE))
        if (site == null) {
            finish()
            return
        }
        this.site = site
        // A password is typed here: no screenshot, no preview in recent apps.
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)

        val view = WebView(this)
        web = view
        view.settings.javaScriptEnabled = true
        view.settings.domStorageEnabled = true
        // Without "wv", the page shows as it does in Chrome.
        view.settings.userAgentString = view.settings.userAgentString.replace("; wv", "")
        view.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) = check()
            override fun doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Boolean) = check()
        }

        // The screen is edge to edge: the page stays between the bars and above the keyboard.
        val root = FrameLayout(this)
        root.setBackgroundColor(Color.BLACK)
        root.addView(view, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
        root.setOnApplyWindowInsetsListener { v, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime())
            v.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            WindowInsets.CONSUMED
        }
        setContentView(root)

        // Start with no cookies: an old session must not pass for a new sign-in.
        val cookies = CookieManager.getInstance()
        cookies.setAcceptCookie(true)
        cookies.setAcceptThirdPartyCookies(view, true)
        cookies.removeAllCookies {
            view.loadUrl(site.loginUrl)
            handler.postDelayed(poll, 1000)
        }
    }

    /** Is the session there? If so, store it and close. */
    private fun check() {
        val site = site ?: return
        if (saved || isFinishing) return
        // Vimeo lives on vimeo.com, Instagram and TikTok on www.: both addresses.
        val manager = CookieManager.getInstance()
        val cookies = listOf("https://www.${site.domain}", "https://${site.domain}")
            .mapNotNull { manager.getCookie(it) }
            .flatMap { it.split(';') }
            .mapNotNull {
                val pair = it.trim()
                val cut = pair.indexOf('=')
                if (cut <= 0) null else pair.substring(0, cut) to pair.substring(cut + 1)
            }.toMap()
        if (cookies[site.sessionCookie].isNullOrEmpty()) return
        Accounts.save(this, site, cookies)
        saved = true
        finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        val view = web
        if (view != null && view.canGoBack()) view.goBack() else finish()
    }

    override fun onDestroy() {
        handler.removeCallbacks(poll)
        web?.apply {
            stopLoading()
            destroy()
        }
        web = null
        if (isFinishing) {
            Accounts.clearWebCookies()
            pending?.invoke(saved)
            pending = null
        }
        super.onDestroy()
    }
}
