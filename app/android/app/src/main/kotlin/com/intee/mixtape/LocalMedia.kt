package com.intee.mixtape

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.graphics.Bitmap
import android.media.ThumbnailUtils
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread

/**
 * Videos and sounds already on the phone, added to a collection: read
 * from MediaStore, linked (they stay where they are) or copied into the
 * collection's folder, then their originals deleted by Android, when Dart
 * asks for it.
 *
 * This code never reads the library. It never touches the original of a
 * copy: deleting the originals is a separate request, which Dart only makes
 * once all copies of the batch are filed away.
 */
object LocalMedia {
    private const val REQUEST_ACCESS = 4201
    private const val REQUEST_DELETE = 4202
    private val main = Handler(Looper.getMainLooper())

    /** Mixtape's own folders are not offered to itself. */
    private val mixtapeFolders = arrayOf("Movies/Mixtape/%", "Music/Mixtape/%")

    // One request of each kind at a time. Read and written on the main thread.
    private var accessRequest: Pair<Boolean, (String) -> Unit>? = null
    private var deleteRequest: ((Boolean) -> Unit)? = null

    /** The paths of the current request, and whether they were all found in MediaStore. */
    private var deletePaths: List<String> = emptyList()
    private var deleteComplete = false

    // ---- access ------------------------------------------------------------

    /**
     * "full" if the permission for the type is granted; for videos,
     * "partial" if only Android 14's selection is. Sounds have no partial
     * access.
     */
    fun access(context: Context, audio: Boolean): String {
        fun granted(permission: String) = context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        return when {
            audio -> if (granted(Manifest.permission.READ_MEDIA_AUDIO)) "full" else "none"
            granted(Manifest.permission.READ_MEDIA_VIDEO) -> "full"
            granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) -> "partial"
            else -> "none"
        }
    }

    /**
     * Shows Android's dialog, then gives the resulting access to [done]. For
     * videos, it also offers to pick only some of them; it comes back even if
     * that partial access is already granted, to widen it.
     */
    fun requestAccess(activity: Activity, audio: Boolean, done: (String) -> Unit) {
        val current = access(activity, audio)
        if (current == "full" || accessRequest != null) {
            done(current)
            return
        }
        accessRequest = audio to done
        val permissions =
            if (audio) arrayOf(Manifest.permission.READ_MEDIA_AUDIO)
            else arrayOf(Manifest.permission.READ_MEDIA_VIDEO, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
        try {
            activity.requestPermissions(permissions, REQUEST_ACCESS)
        } catch (e: Exception) {
            accessRequest = null
            done(current)
        }
    }

    /** Answer of the permissions dialog. Returns false if it is not meant for us. */
    fun onPermissionsResult(context: Context, requestCode: Int): Boolean {
        if (requestCode != REQUEST_ACCESS) return false
        val (audio, done) = accessRequest ?: return true
        accessRequest = null
        // The results received can be empty (interrupted request): read the state again.
        done(access(context, audio))
        return true
    }

    fun canManageMedia(context: Context): Boolean = MediaStore.canManageMedia(context)

    /** Android's "Media management" setting for Mixtape (`full` flavor). */
    fun openManageMedia(activity: Activity) {
        open(activity, Settings.ACTION_REQUEST_MANAGE_MEDIA)
    }

    /** Mixtape's page in Android's settings, to give back an access that was denied. */
    fun openAppSettings(activity: Activity) {
        open(activity, Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
    }

    private fun open(activity: Activity, action: String) {
        try {
            activity.startActivity(Intent(action, Uri.parse("package:${activity.packageName}")))
        } catch (e: Exception) {
            // Screen missing on this phone: nothing to do.
        }
    }

    // ---- lists -------------------------------------------------------------

    /**
     * The folders that hold videos (or sounds), the most recently fed one
     * first, with the four most recent files.
     */
    fun folders(context: Context, audio: Boolean): List<Map<String, Any?>> {
        class Folder(val id: String, val name: String, val path: String) {
            var count = 0
            val covers = mutableListOf<String>()
        }
        val folders = LinkedHashMap<Long, Folder>()
        val columns = arrayOf(
            MediaStore.MediaColumns.DATA,
            MediaStore.MediaColumns.BUCKET_ID,
            MediaStore.MediaColumns.BUCKET_DISPLAY_NAME,
            MediaStore.MediaColumns.RELATIVE_PATH,
        )
        // Most recent first: each folder takes the place of its most recent file.
        query(context, audio, null, columns)?.use { cursor ->
            while (cursor.moveToNext()) {
                val path = cursor.getString(0) ?: continue
                if (cursor.isNull(1)) continue
                val bucket = cursor.getLong(1)
                val folder = folders.getOrPut(bucket) {
                    Folder(
                        id = bucket.toString(),
                        name = cursor.getString(2) ?: File(path).parentFile?.name ?: "",
                        // "DCIM/Camera/" -> "DCIM/Camera"
                        path = cursor.getString(3)?.trimEnd('/') ?: "",
                    )
                }
                folder.count++
                if (folder.covers.size < 4) folder.covers += path
            }
        }
        return folders.values.map {
            mapOf("id" to it.id, "name" to it.name, "path" to it.path, "count" to it.count, "covers" to it.covers)
        }
    }

    /** The files of a folder ([bucket] null: all of them), most recent first. */
    fun files(context: Context, audio: Boolean, bucket: String?): List<Map<String, Any?>> {
        val columns = mutableListOf(
            MediaStore.MediaColumns.DATA,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.DURATION,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_ADDED,
        )
        if (audio) columns += listOf(MediaStore.Audio.Media.TITLE, MediaStore.Audio.Media.ARTIST)
        val files = mutableListOf<Map<String, Any?>>()
        query(context, audio, bucket, columns.toTypedArray())?.use { cursor ->
            while (cursor.moveToNext()) {
                val path = cursor.getString(0) ?: continue
                // MediaStore gives the duration in milliseconds.
                val duration = if (cursor.isNull(2)) null else cursor.getLong(2).takeIf { it > 0 }?.div(1000.0)
                files += mapOf(
                    "path" to path,
                    "audio" to audio,
                    "name" to (cursor.getString(1) ?: File(path).name),
                    "title" to if (audio) cursor.getString(5)?.takeIf { it.isNotBlank() } else null,
                    "artist" to if (audio) cursor.getString(6)
                        ?.takeIf { it.isNotBlank() && it != MediaStore.UNKNOWN_STRING } else null,
                    "durationS" to duration,
                    "sizeBytes" to if (cursor.isNull(3)) null else cursor.getLong(3),
                    "addedAt" to cursor.getLong(4),
                )
            }
        }
        return files
    }

    /**
     * The files of the type, outside Mixtape's folders, most recent first. With
     * partial access, MediaStore only returns the granted selection.
     */
    private fun query(context: Context, audio: Boolean, bucket: String?, columns: Array<String>): Cursor? {
        val relative = MediaStore.MediaColumns.RELATIVE_PATH
        var selection = "($relative IS NULL OR ($relative NOT LIKE ? AND $relative NOT LIKE ?))"
        val args = mixtapeFolders.toMutableList()
        if (bucket != null) {
            selection += " AND ${MediaStore.MediaColumns.BUCKET_ID} = ?"
            args += bucket
        }
        return context.contentResolver.query(
            MediaFiles.collection(audio), columns, selection, args.toTypedArray(),
            "${MediaStore.MediaColumns.DATE_ADDED} DESC",
        )
    }

    // ---- thumbnails --------------------------------------------------------

    /**
     * JPEG thumbnail, at most [size] pixels per side, or null (sound without
     * cover). A file MediaStore doesn't know (a video chosen in the photo
     * picker, copied into the cache, see PickedVideos) is read directly.
     */
    fun thumb(context: Context, path: String, audio: Boolean, size: Int): ByteArray? {
        return try {
            val uri = MediaFiles.find(context, path, audio)
            val bitmap = when {
                uri != null -> context.contentResolver.loadThumbnail(uri, Size(size, size), null)
                !File(path).isFile -> return null
                audio -> ThumbnailUtils.createAudioThumbnail(File(path), Size(size, size), null)
                else -> ThumbnailUtils.createVideoThumbnail(File(path), Size(size, size), null)
            }
            try {
                ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, 85, it) }.toByteArray()
            } finally {
                bitmap.recycle()
            }
        } catch (e: Exception) {
            null
        }
    }

    /** Writes the thumbnail to `thumbs/<id>.jpg`, like that of a download. */
    fun saveThumb(context: Context, path: String, audio: Boolean, id: String): String? {
        if (!id.matches(Regex("[A-Za-z0-9_-]+"))) return null
        val bytes = thumb(context, path, audio, 640) ?: return null
        return try {
            val target = File(File(context.filesDir, "thumbs").apply { mkdirs() }, "$id.jpg")
            target.writeBytes(bytes)
            target.absolutePath
        } catch (e: Exception) {
            null
        }
    }

    // ---- copy and delete ---------------------------------------------------

    /**
     * Copies the file into the collection's folder, hidden if [hidden],
     * with no fallback to the visible folder. The original is neither changed
     * nor deleted. Returns the location of the copy, or null (partial copy
     * erased).
     */
    fun copy(context: Context, path: String, audio: Boolean, folder: String, hidden: Boolean): String? {
        val file = File(path)
        if (!file.isFile) return null
        return try {
            MediaFiles.place(context, file, audio, folder, file.name, null, hidden)
        } catch (e: Exception) {
            null
        }
    }

    /**
     * Has Android delete the originals, in a single request: the
     * confirmation dialog, or nothing once media management is granted.
     *
     * [done] receives true only if every path was found in MediaStore and,
     * after consent, none of these files exists any more: Dart then reports
     * "moved" with no original left behind. A path MediaStore does not know
     * is not deleted, and the answer is false; the others are still
     * requested. An empty list (nothing to delete) answers true.
     */
    fun deleteOriginals(activity: Activity, paths: List<String>, done: (Boolean) -> Unit) {
        if (deleteRequest != null) {
            done(false)
            return
        }
        if (paths.isEmpty()) {
            done(true)
            return
        }
        deleteRequest = done
        deletePaths = paths
        val context = activity.applicationContext
        thread(name = "mixtape-originals") {
            val found = try {
                paths.map { MediaFiles.find(context, it, audio = false) ?: MediaFiles.find(context, it, audio = true) }
            } catch (e: Exception) {
                null
            }
            main.post {
                // Already answered (activity closed in the meantime, see cancelPending):
                // the slot is empty, or held by a more recent request.
                if (deleteRequest !== done) return@post
                val uris = found?.filterNotNull()?.distinct()
                deleteComplete = found != null && found.all { it != null }
                when {
                    uris == null -> answerDelete(false)
                    uris.isEmpty() -> answerDelete(false)
                    activity.isDestroyed || activity.isFinishing -> answerDelete(false)
                    else -> try {
                        val request = MediaStore.createDeleteRequest(context.contentResolver, uris)
                        activity.startIntentSenderForResult(request.intentSender, REQUEST_DELETE, null, 0, 0, 0)
                    } catch (e: Exception) {
                        answerDelete(false)
                    }
                }
            }
        }
    }

    /** Answer of the delete dialog. Returns false if it is not meant for us. */
    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_DELETE) return false
        val done = deleteRequest ?: return true
        if (resultCode != Activity.RESULT_OK || !deleteComplete) {
            answerDelete(false)
            return true
        }
        // Granted: check that the files are really gone, off the main thread.
        val paths = deletePaths
        thread(name = "mixtape-originals") {
            val gone = try {
                paths.none { File(it).exists() }
            } catch (e: Exception) {
                false
            }
            main.post {
                if (deleteRequest === done) answerDelete(gone)
            }
        }
        return true
    }

    private fun answerDelete(deleted: Boolean) {
        val done = deleteRequest ?: return
        deleteRequest = null
        deletePaths = emptyList()
        deleteComplete = false
        done(deleted)
    }

    /**
     * The activity is closing for good (swiped from recent apps during a
     * dialog): Android will never return the answer, but the Dart engine
     * survives and waits. So we answer in its place: deletion refused, access
     * as it is. Each request has only one answer: a late answer finds the
     * slot empty and has no effect.
     */
    fun cancelPending(context: Context) {
        answerDelete(false)
        val (audio, done) = accessRequest ?: return
        accessRequest = null
        done(access(context, audio))
    }
}
