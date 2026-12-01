package com.intee.mixtape

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG
import android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal

/**
 * The door to the hidden side: the system unlock sheet. Fingerprint first;
 * if that fails, the phone's PIN, pattern or password. Mixtape keeps no
 * code of its own: it is a plain door, tied to no key.
 */
object Lock {
    /** Does the phone have a screen lock? Without one, no hidden side. */
    fun canUnlock(context: Context): Boolean =
        context.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == true

    /** Shows the system sheet. [done] is called only once. */
    fun unlock(activity: Activity, done: (Boolean) -> Unit) {
        var answered = false
        fun answer(granted: Boolean) {
            if (answered) return
            answered = true
            done(granted)
        }
        try {
            BiometricPrompt.Builder(activity)
                .setTitle(activity.getString(R.string.unlock_face_b))
                // No cancel button of our own: the system forbids it as soon
                // as the phone's screen lock is one of the allowed methods.
                .setAllowedAuthenticators(BIOMETRIC_STRONG or DEVICE_CREDENTIAL)
                .build()
                .authenticate(
                    CancellationSignal(),
                    activity.mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) =
                            answer(true)

                        // Cancelled, too many attempts, no screen lock: the hidden side stays closed.
                        override fun onAuthenticationError(errorCode: Int, errString: CharSequence?) =
                            answer(false)

                        // Finger not recognized: the sheet stays open, nothing is decided.
                    },
                )
        } catch (e: Exception) {
            answer(false)
        }
    }
}
