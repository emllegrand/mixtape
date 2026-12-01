package com.intee.mixtape

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine

/**
 * Target of the "Share" menu. Translucent activity, with its own Flutter
 * engine and its own Dart entry point (shareMain), to show the collections
 * sheet over the source app without opening the whole app.
 */
class ShareActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName(): String = "shareMain"

    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent

    /**
     * No call to super: it would register every plugin, including
     * audio_service, which would quietly start the main engine and so the
     * whole app (player included) on every share. The share screen only
     * needs to find its folder (path_provider, which goes through jni); the
     * download is scheduled by PlatformChannel.
     *
     * If a plugin is added to share_app.dart, register it here too.
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        val plugins = flutterEngine.plugins
        plugins.add(com.github.dart_lang.jni.JniPlugin())
        plugins.add(com.github.dart_lang.jni_flutter.JniFlutterPlugin())
        PlatformChannel.attach(this, flutterEngine, share = readShare(intent))
    }

    private fun readShare(intent: Intent?): Map<String, String?> {
        val isSend = intent?.action == Intent.ACTION_SEND
        return mapOf(
            "text" to if (isSend) intent?.getStringExtra(Intent.EXTRA_TEXT) else null,
            // Present when the user tapped a direct share shortcut:
            // the id is the collection's.
            "shortcutId" to intent?.getStringExtra(Shortcuts.EXTRA_SHORTCUT_ID),
        )
    }
}
