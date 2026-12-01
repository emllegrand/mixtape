package com.intee.mixtape

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.PersistableBundle
import android.util.Log
import org.json.JSONObject
import java.io.File

/**
 * Scheduling of downloads, and the files exchanged with Dart.
 *
 * For each video, a `jobs/<id>` folder in the app's private folder:
 * `request.json` (the request), `state.json` (the progress), `result.json` (the
 * result, which Dart files into the library before deleting the folder).
 */
object Downloads {
    const val EXTRA_ID = "id"
    const val EXTRA_COLLECTION = "com.intee.mixtape.collection"
    private const val CHANNEL_PROGRESS = "downloads"
    private const val CHANNEL_FAILURES = "failures"

    fun jobDir(context: Context, id: String) = File(File(context.filesDir, "jobs"), id)

    /** Stable, positive job id for a video. */
    fun jobId(id: String): Int = id.hashCode() and 0x7fffffff

    fun writeJson(file: File, json: JSONObject) {
        file.parentFile?.mkdirs()
        val tmp = File(file.path + ".tmp")
        tmp.writeText(json.toString())
        tmp.renameTo(file)
    }

    fun readJson(file: File): JSONObject? = try {
        if (file.exists()) JSONObject(file.readText()) else null
    } catch (e: Exception) {
        null
    }

    /**
     * Schedules the download as a "user-initiated data transfer": it goes on
     * with the app closed, with no time limit. Android only accepts it while a
     * screen of the app is visible, which is always the case here (share sheet
     * or app). Otherwise, falls back to an ordinary job.
     */
    fun schedule(
        context: Context,
        id: String,
        url: String,
        audioOnly: Boolean,
        folder: String,
        collectionId: String,
        wifiOnly: Boolean,
        hidden: Boolean,
        secret: Boolean,
    ) {
        val dir = jobDir(context, id)
        dir.deleteRecursively()
        writeJson(File(dir, "request.json"), JSONObject().apply {
            put("url", url)
            put("audio_only", audioOnly)
            put("folder", folder)
            put("hidden", hidden)
            // Hidden-side collection: the notifications say nothing about it.
            put("private", secret)
            put("collection_id", collectionId)
        })

        val scheduler = context.getSystemService(JobScheduler::class.java)
        fun builder() = JobInfo.Builder(jobId(id), ComponentName(context, DownloadJobService::class.java))
            .setExtras(PersistableBundle().apply { putString(EXTRA_ID, id) })
            .setRequiredNetworkType(if (wifiOnly) JobInfo.NETWORK_TYPE_UNMETERED else JobInfo.NETWORK_TYPE_ANY)

        val attempts = listOf<() -> JobInfo>(
            { builder().setUserInitiated(true).setBackoffCriteria(60_000, JobInfo.BACKOFF_POLICY_EXPONENTIAL).build() },
            { builder().setUserInitiated(true).build() },
            { builder().setBackoffCriteria(60_000, JobInfo.BACKOFF_POLICY_EXPONENTIAL).build() },
        )
        for ((index, attempt) in attempts.withIndex()) {
            val scheduled = try {
                scheduler.schedule(attempt()) == JobScheduler.RESULT_SUCCESS
            } catch (e: Exception) {
                Log.w("MixtapeDownload", "scheduling $index refused for $id: ${e.message}")
                false
            }
            if (scheduled) {
                Log.i("MixtapeDownload", "scheduled $id (mode $index)")
                return
            }
        }
        Log.w("MixtapeDownload", "no scheduling possible for $id")
        // Nothing worked: Dart will reschedule the next time the app opens.
    }

    fun cancel(context: Context, id: String) {
        context.getSystemService(JobScheduler::class.java).cancel(jobId(id))
        YtDlp.stop(id)
    }

    /** Videos whose job is scheduled or running. */
    fun pending(context: Context): List<String> =
        context.getSystemService(JobScheduler::class.java).allPendingJobs
            .mapNotNull { it.extras.getString(EXTRA_ID) }

    // ---- notifications ------------------------------------------------------

    private fun manager(context: Context): NotificationManager {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_PROGRESS, context.getString(R.string.channel_progress), NotificationManager.IMPORTANCE_LOW,
            ).apply { description = context.getString(R.string.channel_progress_description) },
        )
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_FAILURES, context.getString(R.string.channel_failures), NotificationManager.IMPORTANCE_DEFAULT,
            ).apply { description = context.getString(R.string.channel_failures_description) },
        )
        return manager
    }

    fun progressNotification(context: Context, title: String?, percent: Int?): Notification {
        manager(context)
        return Notification.Builder(context, CHANNEL_PROGRESS)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(context.getString(R.string.notification_downloading))
            .setContentText(title)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, percent ?: 0, percent == null)
            .build()
    }

    fun updateProgress(context: Context, id: String, title: String?, percent: Int?) {
        try {
            manager(context).notify(jobId(id), progressNotification(context, title, percent))
        } catch (e: SecurityException) {
            // Notifications denied: the download goes on without them.
        }
    }

    /**
     * No share may be lost silently. [what] (title or link) is empty for a
     * video from the hidden side: only the reason is shown then.
     */
    fun notifyFailure(context: Context, id: String, collectionId: String?, code: String, what: String) {
        val open = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_COLLECTION, collectionId)
        }
        val pending = PendingIntent.getActivity(
            context, jobId(id), open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val label = Errors.label(context, code)
        val notification = Notification.Builder(context, CHANNEL_FAILURES)
            .setSmallIcon(android.R.drawable.stat_notify_error)
            .setContentTitle(context.getString(R.string.notification_failed))
            .setContentText(label)
            .setStyle(
                Notification.BigTextStyle()
                    .bigText(if (what.isEmpty()) label else "$label\n$what"),
            )
            .setContentIntent(pending)
            .setAutoCancel(true)
            .build()
        try {
            // Id distinct from the progress one, which the system removes when the job ends.
            manager(context).notify("failure", jobId(id), notification)
        } catch (e: SecurityException) {
            // Notifications denied: the failure stays visible in the grid.
        }
    }
}
