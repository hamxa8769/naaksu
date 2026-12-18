package com.naaksu.naaksu

import android.app.Application
import android.content.Intent
import android.os.Bundle
import com.hiennv.flutter_callkit_incoming.CallkitEventCallback
import com.hiennv.flutter_callkit_incoming.CallkitIncomingActivity
import com.hiennv.flutter_callkit_incoming.FlutterCallkitIncomingPlugin

/**
 * Closes the full-screen incoming call when the call is over.
 *
 * The call library (3.1.6) means to do this itself, but addresses its "ended"
 * broadcast to the activity class, and Android never hands such a broadcast to
 * the receiver the activity registers. So we send it again, unaddressed.
 */
class NaaksuApplication : Application() {
    // The library keeps only a weak reference.
    private val onCallEvent = object : CallkitEventCallback {
        override fun onCallEvent(event: CallkitEventCallback.CallEvent, callData: Bundle) {
            val ended = CallkitIncomingActivity.getIntentEnded(
                this@NaaksuApplication,
                event == CallkitEventCallback.CallEvent.ACCEPT,
            )
            sendBroadcast(Intent(ended).setComponent(null).setPackage(packageName))
        }
    }

    override fun onCreate() {
        super.onCreate()
        FlutterCallkitIncomingPlugin.registerEventCallback(onCallEvent)
    }
}
