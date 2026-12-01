package com.intee.mixtape

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException

/**
 * Media item images, read by Android Auto (list of collections, player card
 * in split screen) and by the lock screen: they run outside Mixtape and
 * cannot read its private folder.
 *
 * `content://<app>.art/<name>.jpg` gives, read-only, the file
 * `thumbs/<name>.jpg` and nothing else. Nothing can be listed: one has to know
 * the name, derived from a random id. Dart only hands out these addresses for
 * the main side (see `artUri` in audio_handler.dart): an image from the hidden
 * side never has an address outside the app.
 */
class ArtProvider : ContentProvider() {
    private val name = Regex("[A-Za-z0-9_-]+\\.jpg")

    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("read-only")
        val segments = uri.pathSegments
        val file = segments.singleOrNull()?.takeIf { name.matches(it) }
            ?.let { File(File(context!!.filesDir, "thumbs"), it) }
        if (file == null || !file.isFile) throw FileNotFoundException(uri.toString())
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri) = "image/jpeg"

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor? = null

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0

    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
}
