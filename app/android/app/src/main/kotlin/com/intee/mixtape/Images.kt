package com.intee.mixtape

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import java.io.File
import kotlin.concurrent.thread
import kotlin.math.max

/**
 * The image one gives a media item or a collection oneself: picked in
 * Android's photo picker, which asks for no permission, then scaled down
 * and written as JPEG into the app's private folder (`thumbs/`). The
 * original photo is not touched.
 */
object Images {
    private const val REQUEST_PICK = 4203

    /** Longest side of the kept image. */
    private const val MAX_SIDE = 1080
    private val main = Handler(Looper.getMainLooper())

    // One request at a time. Read and written on the main thread.
    private var request: Pair<File, (String?) -> Unit>? = null

    /**
     * Opens the picker. [done] receives the written path, "" if nothing was
     * picked, null if the image could not be read or if [target] is not
     * in `thumbs/`.
     */
    fun pick(activity: Activity, target: String, done: (String?) -> Unit) {
        val file = File(target)
        val thumbs = File(activity.filesDir, "thumbs").canonicalFile
        if (file.canonicalFile.parentFile != thumbs || !file.name.endsWith(".jpg") || request != null) {
            done(null)
            return
        }
        request = file to done
        try {
            val intent = Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
            activity.startActivityForResult(intent, REQUEST_PICK)
        } catch (e: Exception) {
            answer(null)
        }
    }

    /** The picker's answer. Returns false if it is not meant for us. */
    fun onActivityResult(context: Context, requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_PICK) return false
        val (file, done) = request ?: return true
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            answer("")
            return true
        }
        thread(name = "mixtape-image") {
            val written = try {
                write(context, uri, file)
            } catch (e: Throwable) {
                file.delete()
                null
            }
            main.post {
                if (request?.second === done) answer(written)
            }
        }
        return true
    }

    private fun write(context: Context, uri: Uri, file: File): String {
        val source = ImageDecoder.createSource(context.contentResolver, uri)
        val bitmap = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            val side = max(info.size.width, info.size.height)
            if (side > MAX_SIDE) {
                val scale = MAX_SIDE.toDouble() / side
                decoder.setTargetSize(
                    max(1, (info.size.width * scale).toInt()),
                    max(1, (info.size.height * scale).toInt()),
                )
            }
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }
        try {
            file.parentFile?.mkdirs()
            val tmp = File(file.path + ".tmp")
            tmp.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 88, it) }
            if (!tmp.renameTo(file)) {
                tmp.delete()
                throw IllegalStateException("cannot write")
            }
        } finally {
            bitmap.recycle()
        }
        return file.absolutePath
    }

    private fun answer(path: String?) {
        val (_, done) = request ?: return
        request = null
        done(path)
    }

    /** The activity is closing for good: Dart must not wait for an answer that will never come. */
    fun cancelPending() = answer("")
}
