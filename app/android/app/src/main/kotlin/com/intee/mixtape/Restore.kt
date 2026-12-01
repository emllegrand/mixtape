package com.intee.mixtape

import android.content.Context
import android.os.Environment
import android.util.Log
import org.json.JSONObject
import java.io.File

/**
 * Restores a library staged in the app's private folder, for example when
 * moving from an install under another application ID. Android treats such
 * an install as a different app: it can't take over the old one's files, so
 * they are copied over (adb, `run-as` on a debug build) and published again
 * from here, which makes this install their owner.
 *
 * Layout of `files/restore/`:
 * - `library/` : `collections/`, `items/` and `prefs.json`, as in `files/library`;
 * - `thumbs/`  : the thumbnails and chosen images;
 * - `media/`   : the media files, at their path relative to the shared storage
 *                (`media/Movies/.Mixtape/<folder>/<name>`...).
 *
 * Runs only if the library is empty. Linked media items (left in place by the
 * user) are not touched: only their record is restored. A media file that is
 * missing from `media/` keeps its old path: the app then shows it as missing.
 * Each staged file is deleted once republished; the whole folder at the end.
 */
object Restore {
    private const val TAG = "MixtapeRestore"

    /** An app's private files folder in a path, whatever its application ID. */
    private val privateFiles = Regex("^/data/(user/\\d+|data)/[^/]+/files/")

    fun run(context: Context): Boolean {
        val app = context.applicationContext
        val staged = File(app.filesDir, "restore")
        val stagedLibrary = File(staged, "library")
        if (!File(stagedLibrary, "items").isDirectory) return false

        val library = File(app.filesDir, "library")
        val items = File(library, "items")
        val collections = File(library, "collections")
        // Set during a restore: an interrupted one picks up where it stopped.
        val marker = File(library, ".restoring")
        val empty = items.list().isNullOrEmpty() && collections.list().isNullOrEmpty()
        if (!empty && !marker.exists()) {
            Log.w(TAG, "library not empty: nothing restored")
            return false
        }
        items.mkdirs()
        collections.mkdirs()
        marker.createNewFile()
        val files = app.filesDir.absolutePath + "/"
        fun local(path: String?): String? = path?.replace(privateFiles, files)

        // Thumbnails and chosen images.
        File(staged, "thumbs").listFiles()?.forEach { thumb ->
            val target = File(File(app.filesDir, "thumbs"), thumb.name)
            if (!target.exists()) {
                target.parentFile?.mkdirs()
                thumb.copyTo(target)
            }
        }

        File(stagedLibrary, "collections").listFiles()?.forEach { file ->
            val json = JSONObject(file.readText())
            if (!json.isNull("image_path")) json.put("image_path", local(json.getString("image_path")))
            File(collections, file.name).writeText(json.toString())
        }

        val root = Environment.getExternalStorageDirectory().absolutePath + "/"
        var published = 0
        var missing = 0
        File(stagedLibrary, "items").listFiles()?.forEach { file ->
            if (File(items, file.name).exists()) return@forEach // done before an interruption
            val json = JSONObject(file.readText())
            for (key in listOf("thumb_path", "image_path")) {
                if (!json.isNull(key)) json.put(key, local(json.getString(key)))
            }
            val path = if (json.isNull("media_path")) null else json.getString("media_path")
            if (path != null && json.optBoolean("linked") != true && path.startsWith(root)) {
                val source = File(File(staged, "media"), path.removePrefix(root))
                if (source.isFile) {
                    val relative = path.removePrefix(root)
                    val placed = MediaFiles.place(
                        app,
                        source,
                        audio = relative.startsWith(Environment.DIRECTORY_MUSIC + "/"),
                        folder = File(path).parentFile!!.name,
                        name = source.name,
                        title = null,
                        hidden = MediaFiles.isHidden(path),
                    )
                    json.put("media_path", placed)
                    File(items, file.name).writeText(json.toString())
                    source.delete()
                    published++
                    return@forEach
                }
                missing++
            }
            File(items, file.name).writeText(json.toString())
        }

        File(stagedLibrary, "prefs.json").takeIf { it.isFile }?.copyTo(File(library, "prefs.json"), overwrite = true)
        staged.deleteRecursively()
        marker.delete()
        Log.i(TAG, "restored: $published files published, $missing missing")
        return true
    }
}
