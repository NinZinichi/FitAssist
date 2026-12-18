package com.fitassist.fitassist

import android.media.AudioAttributes
import android.media.RingtoneManager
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

        // Workout timers (step 2.6): when a rest timer or a hold countdown
        // ends, play the phone's own notification sound. It is a
        // notification sound, so it stays quiet when the phone is on silent.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fitassist/sound")
            .setMethodCallHandler { call, result ->
                if (call.method == "ring") {
                    try {
                        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                        val ringtone = RingtoneManager.getRingtone(applicationContext, uri)
                        ringtone?.audioAttributes = AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build()
                        ringtone?.play()
                        result.success(ringtone != null)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }
}
