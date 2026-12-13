package com.bigpay.mobile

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
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}
