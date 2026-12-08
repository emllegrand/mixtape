package com.intee.mixtape

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import java.io.File
import kotlin.concurrent.thread

/**
 * Videos chosen in Android's photo picker (`play` flavor, which has no
 * access to the phone's videos: Google Play keeps that access for galleries
 * and file managers). The picker asks for no permission and only lets the
 * app read what was chosen, for a while: each video is copied at once into
 * the app's cache (`cache/picked/`), and Dart then adds these copies like
 * files of the phone, always copied into the collection. The originals
 * are never touched. [clear] empties the cache once the batch is filed.
 */
object PickedVideos {
    private const val REQUEST_PICK = 4204
    private val main = Handler(Looper.getMainLooper())

    // One request at a time. Read and written on the main thread.
    private var request: ((List<Map<String, Any?>>?) -> Unit)? = null

    private fun dir(context: Context) = File(context.cacheDir, "picked")

    /**
     * Opens the picker on videos. [done] receives the copies, described like
     * [LocalMedia.files] with `picked` set; an empty list if nothing was
     * chosen; null if the picker could not open.
     */
    fun pick(activity: Activity, done: (List<Map<String, Any?>>?) -> Unit) {
        if (request != null) {
            done(null)
            return
        }
        request = done
        try {
            val intent = Intent(MediaStore.ACTION_PICK_IMAGES).setType("video/*")
            val limit = MediaStore.getPickImagesMaxLimit()
            if (limit > 1) intent.putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, limit)
            activity.startActivityForResult(intent, REQUEST_PICK)
        } catch (e: Exception) {
            answer(null)
        }
    }

    /** The picker's answer. Returns false if it is not meant for us. */
    fun onActivityResult(context: Context, requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK) return false
        val done = request ?: return true
        val uris = mutableListOf<Uri>()
        data?.clipData?.let { clip -> for (i in 0 until clip.itemCount) uris += clip.getItemAt(i).uri }
        if (uris.isEmpty()) data?.data?.let { uris += it }
        if (resultCode != Activity.RESULT_OK || uris.isEmpty()) {
            answer(emptyList())
            return true
        }
        thread(name = "mixtape-picked") {
            // In the order of the picker; a video that can't be read is left out.
            val files = uris.mapIndexedNotNull { index, uri ->
                try {
                    copy(context, uri, index)
                } catch (e: Throwable) {
                    null
                }
            }
            main.post {
                if (request === done) answer(files)
            }
        }
        return true
    }

    private fun copy(context: Context, uri: Uri, index: Int): Map<String, Any?> {
        val resolver = context.contentResolver
        var name: String? = null
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst() && !cursor.isNull(0)) name = cursor.getString(0)
        }
        // One folder per video: two videos with the same name don't overwrite each other.
        val folder = File(dir(context), "${System.currentTimeMillis()}-$index").apply { mkdirs() }
        val safe = (name ?: "video-${index + 1}.mp4").replace('/', '_')
        val target = File(folder, safe)
        try {
            resolver.openInputStream(uri).use { input ->
                requireNotNull(input) { "unreadable" }
                target.outputStream().use { input.copyTo(it) }
            }
        } catch (e: Throwable) {
            folder.deleteRecursively()
            throw e
        }
        val duration = try {
            MediaMetadataRetriever().run {
                try {
                    setDataSource(target.path)
                    extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                } finally {
                    release()
                }
            }
        } catch (e: Exception) {
            null
        }
        return mapOf(
            "path" to target.absolutePath,
            "audio" to false,
            "name" to target.name,
            "durationS" to duration?.takeIf { it > 0 }?.div(1000.0),
            "sizeBytes" to target.length(),
            "addedAt" to System.currentTimeMillis() / 1000,
            "picked" to true,
        )
    }

    /** Deletes the copies of the last batches (they are in the collections by now). */
    fun clear(context: Context): Boolean = dir(context).deleteRecursively()

    private fun answer(files: List<Map<String, Any?>>?) {
        val done = request ?: return
        request = null
        done(files)
    }

    /** The activity is closing for good: Dart must not wait for an answer that will never come. */
    fun cancelPending() = answer(emptyList())
}
