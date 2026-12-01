package com.intee.mixtape

import android.content.Context
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLException
import com.yausername.youtubedl_android.YoutubeDLRequest
import org.json.JSONObject
import java.io.File

/**
 * A download failure, with its reason (see [Errors]). [needsAccount]:
 * the site answered that one has to be signed in.
 */
class DownloadError(val code: String, message: String, val needsAccount: Boolean = false) : Exception(message)

/**
 * Embedded yt-dlp (Python, yt-dlp and FFmpeg shipped in the app).
 * Project rule: never any credentials, and cookies only when the user has
 * connected their account and the site refused the download without an
 * account (see [extract] and `Accounts.kt`).
 */
object YtDlp {
    private const val PREFS = "ytdlp"
    private const val UPDATED_AT = "updated_at"
    private const val BUNDLED = "bundled"
    private const val DAY_MS = 24 * 60 * 60 * 1000L

    @Volatile
    private var ready = false

    @Synchronized
    fun ensureInit(context: Context) {
        if (ready) return
        val app = context.applicationContext
        try {
            refreshBundled(app)
            YoutubeDL.getInstance().init(app)
            FFmpeg.getInstance().init(app)
            if (!BuildConfig.YTDLP_UPDATE) {
                prefs(app).edit().putString(BUNDLED, BuildConfig.YTDLP_BUNDLED).apply()
            }
            ready = true
        } catch (e: Throwable) {
            // Can reach the screen (Settings → "Update yt-dlp"): in the app's language.
            throw DownloadError("unknown", app.getString(R.string.error_ytdlp_start, e.message ?: ""))
        }
    }

    /**
     * `play` flavor only. The library only copies the APK's yt-dlp if there is
     * none on the phone yet: after an app update from Google Play, the old one
     * would stay. So when the APK ships a different one, we erase the installed
     * copy, and [YoutubeDL.init] puts the new one in place. The path is that of
     * youtubedl-android 0.18.1 (`noBackupFilesDir`).
     */
    private fun refreshBundled(app: Context) {
        if (BuildConfig.YTDLP_UPDATE) return
        if (prefs(app).getString(BUNDLED, null) == BuildConfig.YTDLP_BUNDLED) return
        File(app.noBackupFilesDir, "youtubedl-android/yt-dlp/yt-dlp").delete()
    }

    private fun prefs(context: Context) =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** The `play` flavor knows the version it ships; the library does not. */
    fun version(context: Context): String? = try {
        if (!BuildConfig.YTDLP_UPDATE) {
            BuildConfig.YTDLP_BUNDLED
        } else {
            ensureInit(context)
            YoutubeDL.getInstance().version(context.applicationContext)
        }
    } catch (e: Throwable) {
        null
    }

    /** Updates yt-dlp. Forbidden in the Google Play flavor. */
    fun update(context: Context): String? {
        if (!BuildConfig.YTDLP_UPDATE) return version(context)
        ensureInit(context)
        val app = context.applicationContext
        YoutubeDL.getInstance().updateYoutubeDL(app, YoutubeDL.UpdateChannel.STABLE)
        app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putLong(UPDATED_AT, System.currentTimeMillis()).apply()
        return version(app)
    }

    /** At most once a day, before a download. A failure does not block anything. */
    fun updateIfStale(context: Context) {
        if (!BuildConfig.YTDLP_UPDATE) return
        val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (System.currentTimeMillis() - prefs.getLong(UPDATED_AT, 0) < DAY_MS) return
        try {
            update(context)
        } catch (e: Throwable) {
            // No network, repository unreachable: download with the version in place.
        }
    }

    private fun base(context: Context, request: YoutubeDLRequest) {
        request.addOption("--ignore-config")
        request.addOption("--no-warnings")
        request.addOption("--no-mtime")
        request.addOption("--socket-timeout", "30")
        request.addOption("--retries", "3")
        request.addOption("--extractor-retries", "3")
        // JavaScript engine shipped with the library, required by yt-dlp for YouTube.
        val quickjs = File(context.applicationInfo.nativeLibraryDir, "libqjs.so")
        if (quickjs.exists()) request.addOption("--js-runtimes", "quickjs:${quickjs.absolutePath}")
    }

    private fun run(request: YoutubeDLRequest, processId: String, onProgress: ((Float) -> Unit)?): String {
        try {
            val response = YoutubeDL.getInstance().execute(request, processId) { percent, _, _ ->
                onProgress?.invoke(percent)
            }
            return response.out
        } catch (e: YoutubeDL.CanceledException) {
            throw InterruptedException("download stopped")
        } catch (e: YoutubeDLException) {
            val text = e.message ?: ""
            throw DownloadError(Errors.classify(text), Errors.lastLine(text), Errors.needsAccount(text))
        }
    }

    /**
     * Information about the link's video, after checking that it can be
     * downloaded. Always without an account first; a connected account's
     * session is only used if the site answered that one is needed.
     */
    fun extract(context: Context, url: String, processId: String): JSONObject {
        try {
            return extract(context, url, processId, cookies = null)
        } catch (e: DownloadError) {
            if (!e.needsAccount) throw e
            val session = Accounts.cookiesFor(context, url) ?: throw e
            // yt-dlp rewrites the file it is given: it works on a copy.
            val copy = File(context.cacheDir, "cookies-$processId.txt")
            try {
                session.copyTo(copy, overwrite = true)
                return extract(context, url, processId, copy)
            } catch (again: DownloadError) {
                // Same answer with the account: its session is no longer any good.
                if (again.needsAccount) throw DownloadError("session", again.message ?: "")
                throw again
            } finally {
                copy.delete()
            }
        }
    }

    private fun extract(context: Context, url: String, processId: String, cookies: File?): JSONObject {
        val request = YoutubeDLRequest(url)
        base(context, request)
        if (cookies != null) request.addOption("--cookies", cookies.absolutePath)
        // A "video in a playlist" link gives the video; a whole playlist is
        // refused below, without going through all of it.
        request.addOption("-J")
        request.addOption("--no-playlist")
        request.addOption("--playlist-end", "2")
        val out = run(request, processId, null)
        var info = try {
            JSONObject(out.substring(out.indexOf('{').coerceAtLeast(0)))
        } catch (e: Exception) {
            throw DownloadError("unknown", "unreadable yt-dlp response")
        }
        if (info.optString("_type") == "playlist") {
            val entries = info.optJSONArray("entries")
            val real = (0 until (entries?.length() ?: 0)).mapNotNull { entries?.optJSONObject(it) }
            if (real.size != 1) {
                throw DownloadError("unsupported", "this link holds several media items, only one is accepted")
            }
            info = real[0]
        }
        val live = info.optString("live_status")
        if (info.optBoolean("is_live") || live == "is_live" || live == "is_upcoming") {
            throw DownloadError("unsupported", "live streams are not supported")
        }
        if (info.optJSONArray("formats") == null && info.optString("url").isEmpty()) {
            throw DownloadError("unsupported", "this link holds no video")
        }
        if (info.optString("id").isEmpty()) {
            throw DownloadError("unknown", "video id not found")
        }
        if (BuildConfig.BLOCK_YOUTUBE && sourceName(info)?.startsWith("youtube") == true) {
            throw DownloadError("unsupported", "YouTube is not supported")
        }
        return info
    }

    /** Downloads into [workdir]: `media.mp4` or `media.m4a`, and `media.jpg` if possible. */
    fun download(
        context: Context,
        info: JSONObject,
        workdir: File,
        audioOnly: Boolean,
        processId: String,
        onProgress: (Float) -> Unit,
    ): File {
        workdir.mkdirs()
        val infoFile = File(workdir, "info.json").apply { writeText(info.toString()) }
        val request = YoutubeDLRequest(emptyList())
        base(context, request)
        request.addOption("--load-info-json", infoFile.absolutePath)
        if (audioOnly) {
            request.addOption("-f", "bestaudio/best")
            request.addOption("-x")
            request.addOption("--audio-format", "m4a")
        } else {
            request.addOption("-S", "res:720")
            request.addOption("--merge-output-format", "mp4")
        }
        request.addOption("--write-thumbnail")
        request.addOption("--convert-thumbnails", "jpg")
        request.addOption("-o", "${workdir.absolutePath}/media.%(ext)s")
        run(request, processId, onProgress)

        val wanted = File(workdir, if (audioOnly) "media.m4a" else "media.mp4")
        if (wanted.exists()) return wanted
        val extensions = if (audioOnly) listOf("m4a", "mp3", "opus", "ogg", "aac", "webm") else listOf("mkv", "webm", "mov", "m4v")
        return extensions.map { File(workdir, "media.$it") }.firstOrNull { it.exists() }
            ?: throw DownloadError("unknown", "yt-dlp produced no file")
    }

    fun stop(processId: String) {
        try {
            YoutubeDL.getInstance().destroyProcessById(processId)
        } catch (e: Throwable) {
            // Nothing was running.
        }
    }

    /** "Instagram" -> "instagram". The generic extractor names no site. */
    fun sourceName(info: JSONObject): String? {
        val key = info.optString("extractor_key").lowercase().replace(Regex("[^a-z0-9]"), "")
        return if (key.isEmpty() || key == "generic" || key == "html5") null else key
    }

    /** Instagram has no title: yt-dlp makes one up ("Video by ...") that is of no use. */
    fun siteTitle(info: JSONObject): String? {
        val source = sourceName(info)
        if (source == null || source == "instagram") return null
        return info.optString("title").trim().ifEmpty { null }
    }
}

/** Classification of yt-dlp errors, ported from the server (`server/app/ytdlp.py`). */
object Errors {
    /** Instagram answers this for a video it only shows to signed-in accounts;
     *  Vimeo, for any video, since it started refusing anonymous visitors. */
    private val login = listOf("empty media response", "only works when logged-in")

    /** The page itself is refused: the site turns away anything that is not a browser. */
    private val refused = listOf("unable to download webpage: http error 403")
    private val blocked = listOf(
        "login required", "login_required", "rate-limit", "rate limit", "not granting access",
        "checkpoint", "please wait a few minutes", "http error 429", "http error 401",
        "http error 403", "private", "log in", "sign in",
        "ip address is blocked", "not available in your country", "geo restrict",
    )
    private val unsupported = listOf(
        "there is no video in this post", "no video formats found", "unsupported url",
        "drm", "no media found", "is not a valid url",
    )
    private val unavailable = listOf(
        "http error 404", "does not exist", "has been removed", "video unavailable",
        "page not found", "post was removed",
    )
    private val network = listOf(
        "timed out", "timeout", "connection", "name resolution", "getaddrinfo",
        "network is unreachable", "http error 5", "unable to download webpage", "ssl",
        "incompleteread", "bytes read", "no address associated", "temporary failure",
    )
    private val storage = listOf("no space left", "enospc", "disk quota")

    /** What yt-dlp says when the site asks for an account. A connected account is then tried. */
    private val account = listOf(
        "login required", "login_required", "log in", "logged in", "logged-in", "sign in", "cookies",
    )

    fun needsAccount(stderr: String): Boolean {
        val text = stderr.lowercase()
        return (login + account).any { text.contains(it) }
    }

    /** Without an account, a site often answers "login required" for a private video
     *  as well as for a block: any ambiguous case is `blocked`, so retried.
     *  `login` and `refused` are the two cases recognized for sure: retrying does
     *  not change anything, they fail right away with their own label. */
    fun classify(stderr: String): String {
        val text = stderr.lowercase()
        for ((markers, code) in listOf(
            storage to "storage",
            login to "login",
            refused to "refused",
            blocked to "blocked",
            unsupported to "unsupported",
            unavailable to "unavailable",
            network to "network",
        )) {
            if (markers.any { text.contains(it) }) return code
        }
        return "unknown"
    }

    fun lastLine(stderr: String): String {
        val lines = stderr.lines().map { it.trim() }.filter { it.isNotEmpty() }
        val errors = lines.filter { it.uppercase().startsWith("ERROR") }
        return (errors.ifEmpty { lines }.lastOrNull() ?: "unknown error").take(500)
    }

    /** Label of a failure reason, in the phone's language. */
    fun label(context: Context, code: String): String = Accounts.errorLabel(context, code) ?: context.getString(
        when (code) {
            "unavailable" -> R.string.error_unavailable
            "login" -> R.string.error_login
            "refused" -> R.string.error_refused
            "blocked" -> R.string.error_blocked
            "unsupported" -> R.string.error_unsupported
            "network" -> R.string.error_network
            "storage" -> R.string.error_storage
            else -> R.string.error_unknown
        },
    )
}
