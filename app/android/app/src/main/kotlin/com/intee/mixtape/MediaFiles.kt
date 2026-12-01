package com.intee.mixtape

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import java.io.File

/**
 * The visible folder: `Movies/Mixtape/<collection>` for videos,
 * `Music/Mixtape/<collection>` for sounds.
 *
 * Everything there goes through MediaStore. Files created by this install of
 * the app belong to it: it moves and deletes them without permission. The
 * real location is always read back from MediaStore, never computed: if a
 * name is already taken, Android picks another one.
 *
 * With the "Hide media" setting, the same files go into `Movies/.Mixtape`
 * and `Music/.Mixtape`. Android does not show the contents of a folder whose
 * name starts with a dot: no gallery, no music player. MediaStore cannot
 * file a file into such a folder; so we write and move the files there
 * directly, picking a free name ourselves. The location returned is still
 * where the file really is. The other way round, a file leaving the hidden
 * folder is republished through MediaStore, to become an ordinary visible
 * file again.
 */
object MediaFiles {
    private const val VISIBLE = "Mixtape"
    private const val HIDDEN = ".Mixtape"

    fun collection(audio: Boolean): Uri =
        if (audio) MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        else MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)

    private fun root(audio: Boolean): String =
        if (audio) Environment.DIRECTORY_MUSIC else Environment.DIRECTORY_MOVIES

    private fun relativePath(audio: Boolean, folder: String): String = "${root(audio)}/$VISIBLE/$folder/"

    private fun hiddenDir(audio: Boolean, folder: String): File =
        File(File(Environment.getExternalStoragePublicDirectory(root(audio)), HIDDEN), folder)

    /** Is the file in a hidden folder? */
    fun isHidden(path: String): Boolean = path.contains("/$HIDDEN/")

    /**
     * Is the file in one of Mixtape's folders (`Movies/Mixtape`,
     * `Music/Mixtape` or their hidden twins `.Mixtape`)? Everything Mixtape
     * owns is filed there. [move] and [delete] refuse the rest: a linked
     * media item (left in place on the phone) is never there, and so cannot
     * be moved or deleted by this code, even if Dart's guard were missing or
     * media management let the call through. Copying and deleting the
     * originals, in LocalMedia, go through other paths.
     */
    private fun isMixtapeFile(path: String): Boolean =
        listOf(Environment.DIRECTORY_MOVIES, Environment.DIRECTORY_MUSIC).any { root ->
            path.contains("/$root/$VISIBLE/") || path.contains("/$root/$HIDDEN/")
        }

    /**
     * MediaStore refuses a type that does not match the collection (a video
     * among the sounds): so a sound in `.mp4` is `audio/mp4`. Files on the
     * phone have all sorts of extensions (`.3gp`, `.amr`, `.wav`...): beyond
     * those of downloads, we ask Android.
     */
    private fun mime(file: File, audio: Boolean): String = when (val extension = file.extension.lowercase()) {
        "mp4", "m4v" -> if (audio) "audio/mp4" else "video/mp4"
        "webm" -> if (audio) "audio/webm" else "video/webm"
        "mkv" -> "video/x-matroska"
        "mov" -> "video/quicktime"
        "m4a" -> "audio/mp4"
        "mp3" -> "audio/mpeg"
        "opus", "ogg" -> "audio/ogg"
        "aac" -> "audio/aac"
        else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
            ?.takeIf { it.startsWith(if (audio) "audio/" else "video/") }
            ?: if (audio) "audio/*" else "video/*"
    }

    /**
     * Copies [file] into the collection's folder, hidden if [hidden].
     * Returns its location. If the hidden folder refuses the file, it goes
     * into the visible folder: Dart will move it when it files the result.
     */
    fun publish(
        context: Context,
        file: File,
        audio: Boolean,
        folder: String,
        name: String,
        title: String?,
        hidden: Boolean,
    ): String {
        if (hidden) {
            try {
                return place(context, file, audio, folder, name, title, hidden = true)
            } catch (e: Exception) {
                if (Errors.classify(e.message ?: "") == "storage") {
                    throw DownloadError("storage", "cannot write to the Mixtape folder: ${e.message}")
                }
            }
        }
        return place(context, file, audio, folder, name, title, hidden = false)
    }

    /**
     * Copies [file] into the collection's folder, hidden if [hidden], with no
     * fallback: if writing fails, the partial copy is erased and the
     * exception is rethrown. [file] is never changed. Returns the location.
     */
    fun place(
        context: Context,
        file: File,
        audio: Boolean,
        folder: String,
        name: String,
        title: String?,
        hidden: Boolean,
    ): String {
        if (hidden) {
            val target = free(hiddenDir(audio, folder), name)
            try {
                target.parentFile?.mkdirs()
                file.copyTo(target)
                return target.absolutePath
            } catch (e: Exception) {
                target.delete()
                throw e
            }
        }
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime(file, audio))
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath(audio, folder))
            put(MediaStore.MediaColumns.IS_PENDING, 1)
            if (audio && title != null) put(MediaStore.Audio.Media.TITLE, title)
        }
        val uri = resolver.insert(collection(audio), values)
            ?: throw DownloadError("storage", "the phone refused to create the file")
        try {
            resolver.openOutputStream(uri)?.use { out -> file.inputStream().use { it.copyTo(out, 1 shl 16) } }
                ?: throw DownloadError("storage", "cannot write to the Mixtape folder")
            resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            if (e is DownloadError) throw e
            throw DownloadError(if (Errors.classify(e.message ?: "") == "storage") "storage" else "unknown",
                "cannot write to the Mixtape folder: ${e.message}")
        }
        return pathOf(context, uri) ?: throw DownloadError("unknown", "file stored but not found")
    }

    /**
     * Puts the file in a collection's folder, hidden if [hidden].
     * Returns its location, or null if that is not possible.
     */
    fun move(context: Context, path: String, audio: Boolean, folder: String, hidden: Boolean): String? {
        if (!isMixtapeFile(path)) return null
        val file = File(path)
        return try {
            if (hidden) {
                val dir = hiddenDir(audio, folder)
                if (file.parentFile == dir) path else hide(context, file, free(dir, file.name))
            } else if (isHidden(path)) {
                // A file merely renamed out of the hidden folder would stay
                // unknown to MediaStore: no gallery, and no way to move it
                // afterwards. So we republish it like a fresh download.
                if (!file.exists()) return null
                val published = publish(context, file, audio, folder, file.name, null, hidden = false)
                file.delete()
                removeIfEmpty(file.parentFile)
                published
            } else {
                val uri = find(context, path, audio) ?: return null
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath(audio, folder))
                }
                if (context.contentResolver.update(uri, values, null, null) < 1) return null
                removeIfEmpty(file.parentFile)
                pathOf(context, uri)
            }
        } catch (e: Exception) {
            null // file from another install: Android refuses without the user's consent
        }
    }

    /** Deletes a Mixtape file. Outside its folders: nothing (see [isMixtapeFile]). */
    fun delete(context: Context, path: String) {
        if (!isMixtapeFile(path)) return
        try {
            val uri = find(context, path, audio = false) ?: find(context, path, audio = true)
            if (uri != null) context.contentResolver.delete(uri, null, null) else File(path).delete()
            removeIfEmpty(File(path).parentFile)
        } catch (e: Exception) {
            // Already deleted, or not ours.
        }
    }

    /**
     * Puts the file in a hidden folder: renamed if Android accepts it
     * (instant), otherwise copied then deleted.
     */
    private fun hide(context: Context, file: File, target: File): String? {
        if (!file.exists()) return null
        target.parentFile?.mkdirs()
        if (!file.renameTo(target)) {
            try {
                file.copyTo(target)
            } catch (e: Exception) {
                target.delete()
                return null
            }
            if (isHidden(file.path)) file.delete() else delete(context, file.path)
            if (file.exists()) {
                // Not ours: do not keep two copies.
                target.delete()
                return null
            }
        }
        removeIfEmpty(file.parentFile)
        return target.absolutePath
    }

    /** A name nothing takes up in [dir]: `name.mp4`, otherwise `name (1).mp4`... */
    private fun free(dir: File, name: String): File {
        var candidate = File(dir, name)
        val base = name.substringBeforeLast('.')
        val extension = name.substringAfterLast('.', "")
        var n = 1
        while (candidate.exists()) {
            candidate = File(dir, if (extension.isEmpty()) "$base ($n)" else "$base ($n).$extension")
            n++
        }
        return candidate
    }

    /** The MediaStore address of the file [path], or null if it does not know it. */
    fun find(context: Context, path: String, audio: Boolean): Uri? {
        val base = collection(audio)
        context.contentResolver.query(
            base, arrayOf(MediaStore.MediaColumns._ID),
            "${MediaStore.MediaColumns.DATA} = ?", arrayOf(path), null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) return ContentUris.withAppendedId(base, cursor.getLong(0))
        }
        return null
    }

    private fun pathOf(context: Context, uri: Uri): String? {
        context.contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.DATA), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) return cursor.getString(0)
        }
        return null
    }

    /** An emptied collection folder must not linger, nor must the hidden folder. */
    private fun removeIfEmpty(dir: File?) {
        try {
            val parent = dir?.parentFile ?: return
            if (parent.name != VISIBLE && parent.name != HIDDEN) return
            if (dir.list()?.isEmpty() == true) dir.delete()
            if (parent.name == HIDDEN && parent.list()?.isEmpty() == true) parent.delete()
        } catch (e: Exception) {
            // Does not matter.
        }
    }
}
