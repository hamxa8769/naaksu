package com.naaksu.naaksu

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.WindowManager
import androidx.activity.OnBackPressedCallback
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A fragment activity: the fingerprint prompt for locked chats needs one.
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Back on the first page puts Naaksu in the background instead of
        // closing it: a call or a shared screen goes on. Added first, so it is
        // asked last, after everything inside the app.
        onBackPressedDispatcher.addCallback(object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                moveTaskToBack(true)
            }
        })
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "naaksu/window")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "overLockScreen" -> overLockScreen(call.arguments as Boolean)
                    "nearEar" -> nearEar(call.arguments as Boolean)
                    // View-once messages: no screenshots or recordings.
                    "secure" -> if (call.arguments as Boolean) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
        // Magic voice in calls, and the service Android needs for screen sharing.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "naaksu/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "voiceFx" -> {
                        VoiceFx.set(this, call.arguments as String)
                        result.success(VoiceFx.install())
                    }
                    "aiVoiceTooSlow" -> result.success(VoiceFx.tooSlow)
                    "screenShare" -> {
                        val intent = Intent(this, ScreenShareService::class.java)
                        if (call.arguments as Boolean) {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(intent) else startService(intent)
                        } else {
                            stopService(intent)
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Screen off when the phone is at the ear (voice calls through the earpiece).
    private var proximity: PowerManager.WakeLock? = null

    private fun nearEar(on: Boolean) {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (on && proximity == null && pm.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) {
            proximity = pm.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "naaksu:call").also { it.acquire(4 * 60 * 60 * 1000L) }
        } else if (!on) {
            proximity?.let { if (it.isHeld) it.release() }
            proximity = null
        }
    }

    override fun onDestroy() {
        nearEar(false)
        super.onDestroy()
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
