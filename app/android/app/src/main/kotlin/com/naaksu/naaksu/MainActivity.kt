package com.naaksu.naaksu

import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "naaksu/window")
            .setMethodCallHandler { call, result ->
                if (call.method == "overLockScreen") {
                    overLockScreen(call.arguments as Boolean)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    // On only while a call is on screen, so that chats are never shown on a
    // locked phone.
    private fun overLockScreen(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
        } else {
            @Suppress("DEPRECATION")
            val flag = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
            if (on) window.addFlags(flag) else window.clearFlags(flag)
        }
        val awake = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (on) window.addFlags(awake) else window.clearFlags(awake)
    }
}
