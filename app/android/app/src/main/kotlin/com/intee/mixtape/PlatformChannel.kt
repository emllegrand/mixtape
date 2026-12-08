package com.intee.mixtape

import android.Manifest
import android.app.Activity
import android.app.LocaleManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Handler
import android.os.LocaleList
import android.os.Looper
import android.view.WindowManager
import android.widget.Toast
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Channel between Dart and Android, shared by the app and the share screen. */
object PlatformChannel {
    private const val NAME = "mixtape/platform"
    private val main = Handler(Looper.getMainLooper())

    /** Collection to open: the app was just launched from a failure notification. */
    @Volatile
    private var launchCollection: String? = null

    fun noteLaunch(intent: Intent?) {
        val id = intent?.getStringExtra(Downloads.EXTRA_COLLECTION) ?: return
        launchCollection = id
        intent.removeExtra(Downloads.EXTRA_COLLECTION)
    }

    fun attach(activity: Activity, engine: FlutterEngine, share: Map<String, String?>?) {
        val context = activity.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, NAME).setMethodCallHandler { call, result ->
            /** Work off the main thread; the answer comes back to it. */
            fun background(work: () -> Any?) = thread {
                try {
                    // Work with no answer (Unit) answers null: the channel can't
                    // carry Unit, and the app would crash.
                    val value = work().takeUnless { it === Unit }
                    main.post { result.success(value) }
                } catch (e: Throwable) {
                    main.post { result.error("failed", e.message, null) }
                }
            }

            when (call.method) {
                "getShare" -> result.success(share)
                "toast" -> {
                    val text = call.argument<String>("text") ?: ""
                    Toast.makeText(context, text, Toast.LENGTH_SHORT).show()
                    result.success(null)
                }
                "finish" -> {
                    result.success(null)
                    activity.finishAndRemoveTask()
                }
                "setShortcuts" -> {
                    val collections = call.argument<List<Map<String, String>>>("collections") ?: emptyList()
                    Shortcuts.publish(context, collections, call.argument<List<String>>("removed") ?: emptyList())
                    result.success(null)
                }
                "enqueueDownload" -> {
                    Downloads.schedule(
                        context,
                        id = call.argument<String>("id")!!,
                        url = call.argument<String>("url")!!,
                        audioOnly = call.argument<Boolean>("audioOnly") ?: false,
                        folder = call.argument<String>("folder")!!,
                        collectionId = call.argument<String>("collectionId") ?: "",
                        wifiOnly = call.argument<Boolean>("wifiOnly") ?: false,
                        hidden = call.argument<Boolean>("hidden") ?: false,
                        secret = call.argument<Boolean>("private") ?: false,
                    )
                    result.success(null)
                }
                "cancelDownload" -> {
                    Downloads.cancel(context, call.argument<String>("id")!!)
                    result.success(null)
                }
                "pendingDownloads" -> result.success(Downloads.pending(context))
                "moveMedia" -> background {
                    MediaFiles.move(
                        context,
                        call.argument<String>("path")!!,
                        call.argument<Boolean>("audioOnly") ?: false,
                        call.argument<String>("folder")!!,
                        call.argument<Boolean>("hidden") ?: false,
                    )
                }
                "deleteMedia" -> background {
                    MediaFiles.delete(context, call.argument<String>("path")!!)
                    null
                }
                "shareLink" -> {
                    // Android's Share menu, like the Instagram or TikTok button.
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, call.argument<String>("url") ?: "")
                        call.argument<String>("title")?.let { putExtra(Intent.EXTRA_TITLE, it) }
                    }
                    val chooser = Intent.createChooser(send, null).apply {
                        // Mixtape does not offer itself.
                        putExtra(
                            Intent.EXTRA_EXCLUDE_COMPONENTS,
                            arrayOf(ComponentName(activity, ShareActivity::class.java)),
                        )
                    }
                    try {
                        activity.startActivity(chooser)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "canUnlock" -> result.success(Lock.canUnlock(context))
                "unlockFaceB" -> Lock.unlock(activity) { granted -> result.success(granted) }
                "setSecure" -> {
                    // Hidden side open: black preview in recent apps, screenshots blocked.
                    val flag = WindowManager.LayoutParams.FLAG_SECURE
                    if (call.argument<Boolean>("secure") == true) activity.window.addFlags(flag)
                    else activity.window.clearFlags(flag)
                    result.success(null)
                }
                "setLanguage" -> {
                    // Language picked in the settings: the Android texts
                    // (notifications) follow it too. Empty: the phone's language.
                    val code = call.argument<String>("code")
                    context.getSystemService(LocaleManager::class.java).applicationLocales =
                        if (code.isNullOrEmpty()) LocaleList.getEmptyLocaleList() else LocaleList.forLanguageTags(code)
                    result.success(null)
                }
                "appVersion" -> result.success(
                    context.packageManager.getPackageInfo(context.packageName, 0).versionName,
                )
                "restore" -> background { Restore.run(context) }
                "ytdlpVersion" -> background { YtDlp.version(context) }
                "updateYtdlp" -> background { YtDlp.update(context) }
                "takeLaunchCollection" -> {
                    result.success(launchCollection)
                    launchCollection = null
                }
                "requestNotifications" -> {
                    val permission = Manifest.permission.POST_NOTIFICATIONS
                    if (activity.checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
                        activity.requestPermissions(arrayOf(permission), 1)
                    }
                    result.success(null)
                }
                // ---- files already on the phone (see LocalMedia.kt) ----
                "mediaAccess" -> result.success(LocalMedia.access(context, call.argument<Boolean>("audio") ?: false))
                "requestMediaAccess" -> {
                    // The answer arrives in MainActivity: not from the share screen.
                    if (activity !is MainActivity) result.error("unavailable", "main screen only", null)
                    else LocalMedia.requestAccess(activity, call.argument<Boolean>("audio") ?: false) { result.success(it) }
                }
                "localFolders" -> background { LocalMedia.folders(context, call.argument<Boolean>("audio") ?: false) }
                "localFiles" -> background {
                    LocalMedia.files(context, call.argument<Boolean>("audio") ?: false, call.argument<String>("bucket"))
                }
                "localThumb" -> background {
                    LocalMedia.thumb(
                        context,
                        call.argument<String>("path")!!,
                        call.argument<Boolean>("audio") ?: false,
                        call.argument<Int>("size") ?: 256,
                    )
                }
                "saveLocalThumb" -> background {
                    LocalMedia.saveThumb(
                        context,
                        call.argument<String>("path")!!,
                        call.argument<Boolean>("audio") ?: false,
                        call.argument<String>("id")!!,
                    )
                }
                "copyLocal" -> background {
                    LocalMedia.copy(
                        context,
                        call.argument<String>("path")!!,
                        call.argument<Boolean>("audio") ?: false,
                        call.argument<String>("folder")!!,
                        call.argument<Boolean>("hidden") ?: false,
                    )
                }
                "deleteOriginals" -> {
                    if (activity !is MainActivity) result.error("unavailable", "main screen only", null)
                    else LocalMedia.deleteOriginals(activity, call.argument<List<String>>("paths") ?: emptyList()) {
                        result.success(it)
                    }
                }
                "pickImage" -> {
                    // The answer arrives in MainActivity: not from the share screen.
                    if (activity !is MainActivity) result.error("unavailable", "main screen only", null)
                    else Images.pick(activity, call.argument<String>("target") ?: "") { result.success(it) }
                }
                "pickVideos" -> {
                    // The answer arrives in MainActivity: not from the share screen.
                    if (activity !is MainActivity) result.error("unavailable", "main screen only", null)
                    else PickedVideos.pick(activity) { result.success(it) }
                }
                "clearPickedVideos" -> background { PickedVideos.clear(context) }
                "canManageMedia" -> result.success(LocalMedia.canManageMedia(context))
                "openManageMedia" -> {
                    LocalMedia.openManageMedia(activity)
                    result.success(null)
                }
                "openAppSettings" -> {
                    LocalMedia.openAppSettings(activity)
                    result.success(null)
                }
                // Connected accounts: nothing of the kind in the `play` flavor.
                else -> if (!Accounts.handle(activity, call, result)) result.notImplemented()
            }
        }
    }
}
