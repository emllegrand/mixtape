package com.intee.mixtape

import android.app.Activity
import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Google Play flavor: no account sign-in at all. This file only answers
 * "nothing" to the shared code; the feature itself only exists in the
 * `full` flavor.
 */
object Accounts {
    fun cookiesFor(context: Context, url: String): File? = null

    fun errorLabel(context: Context, code: String): String? = null

    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result): Boolean = false
}
