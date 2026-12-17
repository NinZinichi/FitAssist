package com.fitassist.fitassist

import android.os.SystemClock
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // PIN waits (SPEC section 2) use the "time since the phone was turned
        // on" counter, which the user cannot change (unlike the clock), and
        // the restart count, to see whether the phone was restarted.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fitassist/device_clock")
            .setMethodCallHandler { call, result ->
                if (call.method == "read") {
                    val bootCount = Settings.Global.getInt(
                        contentResolver, Settings.Global.BOOT_COUNT, -1
                    )
                    result.success(
                        mapOf(
                            "sinceBootMs" to SystemClock.elapsedRealtime(),
                            "bootCount" to bootCount,
                        )
                    )
                } else {
                    result.notImplemented()
                }
            }
    }
}
