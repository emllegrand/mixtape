package com.intee.mixtape

import android.content.Intent
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Main activity. Extends AudioServiceActivity so that the player and the
 * playback notification share the same Flutter engine.
 */
class MainActivity : AudioServiceActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        PlatformChannel.noteLaunch(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        PlatformChannel.noteLaunch(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PlatformChannel.attach(this, flutterEngine, share = null)
    }

    /**
     * Once closed for good, the activity will never get the answer of an open
     * dialog: we answer Dart in its place. When recreated (rotation...), it
     * will get it: leave it alone.
     */
    override fun onDestroy() {
        if (isFinishing) {
            LocalMedia.cancelPending(applicationContext)
            Images.cancelPending()
            PickedVideos.cancelPending()
        }
        super.onDestroy()
    }

    /** Access dialog for videos or sounds (see LocalMedia.requestAccess). */
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        LocalMedia.onPermissionsResult(this, requestCode)
    }

    /**
     * Dialog for deleting the originals (see LocalMedia.deleteOriginals),
     * photo picker (see Images.pick and PickedVideos.pick).
     */
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (!LocalMedia.onActivityResult(requestCode, resultCode) &&
            !PickedVideos.onActivityResult(applicationContext, requestCode, resultCode, data)
        ) {
            Images.onActivityResult(applicationContext, requestCode, resultCode, data)
        }
    }
}
