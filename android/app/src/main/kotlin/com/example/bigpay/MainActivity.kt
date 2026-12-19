package com.bigpay.mobile

import android.content.pm.ApplicationInfo
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity

// FlutterFragmentActivity is required by local_auth for biometric prompts.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Block screenshots and screen recording of the app — the balances,
        // card numbers and transactions shown here must not be exfiltratable
        // through the OS capture APIs.
        //
        // Debug builds are exempt so UI work and automated visual checks
        // (`adb exec-out screencap`, the `uiux` skill) can capture screens;
        // a debuggable build is never shipped, and secure-flag behaviour is
        // still exercised by profile/release builds.
        if (!isDebuggable()) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    /// True for debug builds only (`debuggable true`); false for profile and
    /// release, which keep the secure flag on.
    private fun isDebuggable(): Boolean =
        (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
}
