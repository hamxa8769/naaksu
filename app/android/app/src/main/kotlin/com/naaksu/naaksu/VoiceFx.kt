package com.naaksu.naaksu

import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.min
import kotlin.math.tanh

/**
 * Magic voice: changes my voice in a call before it is encrypted and sent.
 * [VoiceShifter] does the work, on WebRTC's audio thread, 10 ms at a time;
 * "none" leaves the sound untouched.
 */
object VoiceFx : AudioProcessingAdapter.ExternalAudioFrameProcessing {
    @Volatile var effect: String = "none"

    private var rate = 48000
    private var shifter = VoiceShifter(rate)
    private var block = FloatArray(480)
    private val echo = FloatArray(4096) // the robot's metal chest
    private var echoAt = 0
    private var installed = false

    /** Hooks into WebRTC once it has started; false if it has not yet. */
    fun install(): Boolean {
        if (installed) return true
        val controller = FlutterWebRTCPlugin.sharedSingleton?.audioProcessingController ?: return false
        controller.capturePostProcessing.addProcessor(this)
        installed = true
        return true
    }

    /** The pitch to sound like, and how much smaller or bigger a throat. */
    private fun voiceOf(e: String) = when (e) {
        "kid" -> 300.0 to 1.04
        "girl" -> 245.0 to 1.02
        "woman" -> 205.0 to 1.0
        "boy" -> 165.0 to 1.03
        "man" -> 112.0 to 0.98
        "deep" -> 82.0 to 0.92
        else -> 78.0 to 0.86 // robot
    }

    override fun initialize(sampleRateHz: Int, numChannels: Int) = reset(sampleRateHz)

    override fun reset(newRate: Int) {
        rate = if (newRate > 0) newRate else 48000
        shifter = VoiceShifter(rate)
        echo.fill(0f)
    }

    override fun process(numBands: Int, numFrames: Int, buffer: ByteBuffer) {
        val e = effect
        if (e == "none") return
        val samples = buffer.order(ByteOrder.nativeOrder()).asFloatBuffer()
        val n = min(numFrames, samples.capacity())
        if (block.size < n) block = FloatArray(n)
        samples.get(block, 0, n)
        val (hz, throat) = voiceOf(e)
        shifter.voice(hz, throat)
        shifter.process(block, n)
        if (e == "robot") metal(n)
        samples.position(0)
        samples.put(block, 0, n)
    }

    /** A short ringing echo and a little grit: a big machine. */
    private fun metal(n: Int) {
        val back = (rate * 0.0085).toInt().coerceIn(1, echo.size - 1)
        for (i in 0 until n) {
            val y = block[i] + 0.55f * echo[(echoAt - back + echo.size) % echo.size]
            echo[echoAt] = y
            echoAt = (echoAt + 1) % echo.size
            block[i] = (tanh(y / 14000.0) * 14000.0).toFloat()
        }
    }
}
