package io.github.k6ndgwhm5m_bit.piptrainer

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import pulseband.buddy.BuddyPlugin

/** The trainer's only native parts: the buddy's camera and voice, and the wake flag. */
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(BuddyPlugin())
        // Dart side: lib/gps/screen_wake.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "openstrap/edge_tracking")
            .setMethodCallHandler { call, result ->
                if (call.method == "keepAwake") {
                    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.argument<Boolean>("on") == true) window.addFlags(flag)
                    else window.clearFlags(flag)
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }
}
