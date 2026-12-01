package com.intee.mixtape

import android.app.Activity
import android.content.Context
import android.net.Uri
import android.webkit.CookieManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Connected accounts, `full` flavor only (the `play` flavor has an empty
 * file with the same name). The user signs in themselves on the site's page
 * (see [AccountLoginActivity]); the app only keeps the session cookies, in
 * its private folder, and only hands them to yt-dlp if the site refused the
 * download without an account (see `YtDlp.extract`).
 *
 * These files never leave the private folder: no log, no backup.
 */
object Accounts {
    /** A site one can sign in to. To add one: one line here. */
    enum class Site(
        val id: String,
        val label: String,
        val loginUrl: String,
        /** Domain of the cookies, and of the links the session applies to. */
        val domain: String,
        /** The cookie whose presence says the sign-in succeeded. */
        val sessionCookie: String,
    ) {
        INSTAGRAM("instagram", "Instagram", "https://www.instagram.com/accounts/login/", "instagram.com", "sessionid"),
        TIKTOK("tiktok", "TikTok", "https://www.tiktok.com/login/phone-or-email/email", "tiktok.com", "sessionid"),
        // yt-dlp considers the Vimeo session open when this cookie is there.
        VIMEO("vimeo", "Vimeo", "https://vimeo.com/log_in", "vimeo.com", "vimeo"),
    }

    fun site(id: String?): Site? = Site.entries.firstOrNull { it.id == id }

    private fun siteOf(url: String): Site? {
        val host = Uri.parse(url).host?.lowercase() ?: return null
        if (host == "instagr.am") return Site.INSTAGRAM
        return Site.entries.firstOrNull { host == it.domain || host.endsWith(".${it.domain}") }
    }

    private fun file(context: Context, site: Site) = File(File(context.filesDir, "accounts"), "${site.id}.txt")

    private fun connected(context: Context, site: Site) = file(context, site).length() > 0

    /** The session file of the site of [url], in yt-dlp's format, or null. */
    fun cookiesFor(context: Context, url: String): File? {
        val site = siteOf(url) ?: return null
        return file(context, site).takeIf { connected(context, site) }
    }

    /** Stores the session the WebView just got ([cookies]: name → value). */
    fun save(context: Context, site: Site, cookies: Map<String, String>) {
        // Netscape format. The WebView does not say when a cookie expires: one year,
        // the site will refuse a session it closed earlier anyway.
        val expires = System.currentTimeMillis() / 1000 + 365L * 24 * 60 * 60
        val lines = cookies.map { (name, value) -> ".${site.domain}\tTRUE\t/\tTRUE\t$expires\t$name\t$value" }
        val target = file(context, site)
        target.parentFile?.mkdirs()
        target.writeText("# Netscape HTTP Cookie File\n" + lines.joinToString("\n") + "\n")
    }

    /** The WebView's cookies are only for signing in: nothing stays there. */
    fun clearWebCookies() {
        CookieManager.getInstance().apply {
            removeAllCookies(null)
            flush()
        }
    }

    /** Label of account-specific failures, or null for the others. */
    fun errorLabel(context: Context, code: String): String? =
        if (code == "session") context.getString(R.string.error_session) else null

    /** The calls from Dart that concern accounts. Returns false for the others. */
    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result): Boolean {
        val context = activity.applicationContext
        when (call.method) {
            "accounts" -> result.success(
                Site.entries.map { mapOf("id" to it.id, "name" to it.label, "connected" to connected(context, it)) },
            )
            "accountLogin" -> {
                val site = site(call.argument<String>("site"))
                if (site == null) result.success(false)
                else AccountLoginActivity.start(activity, site) { ok -> result.success(ok) }
            }
            "accountLogout" -> {
                site(call.argument<String>("site"))?.let { file(context, it).delete() }
                clearWebCookies()
                result.success(null)
            }
            else -> return false
        }
        return true
    }
}
