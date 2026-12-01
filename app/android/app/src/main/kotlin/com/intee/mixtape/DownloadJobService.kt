package com.intee.mixtape

import android.app.job.JobParameters
import android.app.job.JobService
import android.media.MediaMetadataRetriever
import android.os.StatFs
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.thread

/**
 * Downloads one video. Started by the system, with the app open or closed.
 *
 * Never reads the library: it receives a request and writes a result,
 * which Dart then files away (see Downloads.kt).
 */
class DownloadJobService : JobService() {
    companion object {
        /** One download at a time. */
        private val turn = ReentrantLock(true)
        private const val MAX_ATTEMPTS = 3
        private val retryable = setOf("network", "blocked")
        private const val TAG = "MixtapeDownload"
    }

    private val threads = ConcurrentHashMap<Int, Thread>()

    override fun onStartJob(params: JobParameters): Boolean {
        val id = params.extras.getString(Downloads.EXTRA_ID) ?: return false
        // Required quickly for a user-initiated data transfer.
        try {
            setNotification(
                params, Downloads.jobId(id), Downloads.progressNotification(this, null, null),
                JOB_END_NOTIFICATION_POLICY_REMOVE,
            )
        } catch (e: Exception) {
            // Notifications denied: download anyway.
        }
        threads[params.jobId] = thread(name = "mixtape-download") {
            val retry = try {
                turn.lockInterruptibly()
                try {
                    download(id)
                } finally {
                    turn.unlock()
                }
            } catch (e: InterruptedException) {
                true // stopped by the system: it will retry
            }
            threads.remove(params.jobId)
            jobFinished(params, retry)
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        val id = params.extras.getString(Downloads.EXTRA_ID)
        if (id != null) YtDlp.stop(id)
        threads.remove(params.jobId)?.interrupt()
        // Network lost, system timeout: to be resumed. A cancellation requested
        // by the app removes the job, so this return value has no effect then.
        return true
    }

    /** Returns true if it should be retried later. */
    private fun download(id: String): Boolean {
        val dir = Downloads.jobDir(this, id)
        val request = Downloads.readJson(File(dir, "request.json")) ?: return false // deleted in the meantime
        val url = request.optString("url")
        val audioOnly = request.optBoolean("audio_only")
        val folder = request.optString("folder")
        val hidden = request.optBoolean("hidden")
        // Hidden side: no title and no link in the notifications.
        val secret = request.optBoolean("private")
        val collectionId = request.optString("collection_id").ifEmpty { null }

        val attemptsFile = File(dir, "attempts")
        val attempt = (try { attemptsFile.readText().trim().toInt() } catch (e: Exception) { 0 }) + 1
        attemptsFile.writeText(attempt.toString())
        Log.i(TAG, "start $id attempt $attempt audio=$audioOnly $url")

        val work = File(File(cacheDir, "work"), id)
        work.deleteRecursively()
        var title: String? = null
        try {
            state(dir, "downloading", 0f)
            YtDlp.ensureInit(this)
            YtDlp.updateIfStale(this)

            val info = YtDlp.extract(this, url, id)
            title = YtDlp.siteTitle(info) ?: info.optString("uploader").ifEmpty { null }
            checkSpace(info)

            // Picture and sound often come as two files, one after the other:
            // yt-dlp then counts from 0 to 100 twice. We turn it into a single progress.
            val parts = if (audioOnly) 1 else (info.optJSONArray("requested_formats")?.length() ?: 1).coerceAtLeast(1)
            var part = 0
            var lastPercent = 0f
            var lastWrite = 0L
            val media = YtDlp.download(this, info, work, audioOnly, id) { raw ->
                val percent = raw.coerceIn(0f, 100f)
                if (percent < lastPercent - 50f && part < parts - 1) part++
                lastPercent = percent
                val now = System.currentTimeMillis()
                if (now - lastWrite > 400) {
                    lastWrite = now
                    val overall = (part + percent / 100f) / parts
                    state(dir, "downloading", overall)
                    Downloads.updateProgress(this, id, if (secret) null else title, (overall * 100).toInt().coerceIn(0, 100))
                }
            }
            if (!File(dir, "request.json").exists()) return false // deleted during the download

            val source = YtDlp.sourceName(info)
            val sourceId = info.optString("id")
            val safeId = sourceId.replace(Regex("[^A-Za-z0-9_-]"), "_").take(80)
            val name = "${source ?: "web"}-$safeId.${media.extension}"
            val duration = if (info.has("duration") && !info.isNull("duration")) info.optDouble("duration") else probeDuration(media)
            val size = media.length()

            var thumbPath: String? = null
            val thumb = File(work, "media.jpg")
            if (thumb.exists() && thumb.length() > 0) {
                val target = File(File(filesDir, "thumbs").apply { mkdirs() }, "$id.jpg")
                thumb.copyTo(target, overwrite = true)
                thumbPath = target.absolutePath
            }

            val path = MediaFiles.publish(this, media, audioOnly, folder, name, title, hidden)
            Downloads.writeJson(File(dir, "result.json"), JSONObject().apply {
                put("ok", true)
                put("media_path", path)
                put("thumb_path", thumbPath ?: JSONObject.NULL)
                put("folder", folder)
                put("hidden", MediaFiles.isHidden(path))
                put("source", source ?: JSONObject.NULL)
                put("source_id", sourceId)
                put("title", YtDlp.siteTitle(info) ?: JSONObject.NULL)
                put("uploader", firstOf(info, "uploader", "channel", "uploader_id") ?: JSONObject.NULL)
                put("caption", info.optString("description").ifEmpty { null } ?: JSONObject.NULL)
                put("duration_s", duration ?: JSONObject.NULL)
                put("size_bytes", size)
            })
            File(dir, "state.json").delete()
            Log.i(TAG, "done $id: $path ($size bytes)")
            return false
        } catch (e: InterruptedException) {
            File(dir, "state.json").delete()
            throw e
        } catch (e: Throwable) {
            val error = e as? DownloadError ?: DownloadError("unknown", (e.message ?: e.javaClass.simpleName).take(500))
            File(dir, "state.json").delete()
            Log.w(TAG, "failed $id attempt $attempt: ${error.code} ${error.message}")
            if (error.code in retryable && attempt <= MAX_ATTEMPTS) return true
            if (error.code == "unknown" && attempt == 1 && BuildConfig.YTDLP_UPDATE) {
                // Broken extraction: often the site has changed. Update yt-dlp and try again.
                try { YtDlp.update(this) } catch (ignored: Throwable) { }
                return true
            }
            Downloads.writeJson(File(dir, "result.json"), JSONObject().apply {
                put("ok", false)
                put("error_code", error.code)
                put("error_message", error.message ?: "")
            })
            Downloads.notifyFailure(this, id, collectionId, error.code, if (secret) "" else title ?: url)
            return false
        } finally {
            work.deleteRecursively()
        }
    }

    private fun state(dir: File, phase: String, progress: Float) {
        if (!dir.exists()) return
        Downloads.writeJson(File(dir, "state.json"), JSONObject().apply {
            put("phase", phase)
            put("progress", progress.toDouble().coerceIn(0.0, 1.0))
        })
    }

    /** The file goes through the cache, then the visible folder: it needs twice its size. */
    private fun checkSpace(info: JSONObject) {
        val size = listOf("filesize", "filesize_approx").map { info.optLong(it, 0) }.firstOrNull { it > 0 } ?: return
        val free = StatFs(cacheDir.absolutePath).availableBytes
        if (free < size * 2 + 50L * 1024 * 1024) {
            throw DownloadError("storage", "about ${size * 2 / (1024 * 1024)} MB of free space needed")
        }
    }

    private fun probeDuration(file: File): Double? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLong()?.div(1000.0)
        } catch (e: Exception) {
            null
        } finally {
            try { retriever.release() } catch (e: Exception) { }
        }
    }

    private fun firstOf(info: JSONObject, vararg keys: String): String? =
        keys.map { info.optString(it) }.firstOrNull { it.isNotEmpty() && it != "null" }
}
