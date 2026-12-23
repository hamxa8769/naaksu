package com.naaksu.naaksu

import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.tanh

/**
 * Magic voice: changes my voice in a call before it is encrypted and sent.
 *
 * A pitch shifter with two read heads moving through a short delay line at a
 * different speed than it is written, cross-faded so the jumps are not heard.
 * "robot" adds a ring modulator and a little grit for a big metallic voice.
 * Runs on WebRTC's audio thread, 10 ms at a time; "none" leaves it untouched.
 */
object VoiceFx : AudioProcessingAdapter.ExternalAudioFrameProcessing {
    @Volatile var effect: String = "none"

    private const val RING = 8192
    private val ring = FloatArray(RING)
    private var writeAt = 0
    private var delay = 0.0
    private var window = 2048.0 // samples in one cross-fade (about 40 ms at 48 kHz)
    private var rate = 48000
    private var phase = 0.0
    private var installed = false

    /** Hooks into WebRTC once it has started; false if it has not yet. */
    fun install(): Boolean {
        if (installed) return true
        val controller = FlutterWebRTCPlugin.sharedSingleton?.audioProcessingController ?: return false
        controller.capturePostProcessing.addProcessor(this)
        installed = true
        return true
    }

    private fun ratioOf(e: String) = when (e) {
        "kid" -> 1.75
        "girl" -> 1.42
        "woman" -> 1.22
        "boy" -> 1.12
        "man" -> 0.84
        "deep" -> 0.68
        "robot" -> 0.76
        else -> 1.0
    }

    override fun initialize(sampleRateHz: Int, numChannels: Int) = reset(sampleRateHz)

    override fun reset(newRate: Int) {
        rate = if (newRate > 0) newRate else 48000
        window = (rate * 0.042).coerceIn(256.0, RING / 2.0 - 4)
        ring.fill(0f)
        writeAt = 0
        delay = 0.0
    }

    private fun tap(d: Double): Float {
        var pos = writeAt - 1 - d
        while (pos < 0) pos += RING
        val i = pos.toInt() % RING
        val frac = (pos - pos.toInt()).toFloat()
        return ring[i] * (1 - frac) + ring[(i + 1) % RING] * frac
    }

    override fun process(numBands: Int, numFrames: Int, buffer: ByteBuffer) {
        val e = effect
        if (e == "none") return
        val ratio = ratioOf(e)
        val samples = buffer.order(ByteOrder.nativeOrder()).asFloatBuffer()
        val n = min(numFrames, samples.capacity())
        val step = 1.0 - ratio
        val ringHz = 2 * PI * 62.0 / rate
        for (i in 0 until n) {
            ring[writeAt] = samples.get(i)
            writeAt = (writeAt + 1) % RING

            delay += step
            if (delay < 0) delay += window
            if (delay >= window) delay -= window
            var d2 = delay + window / 2
            if (d2 >= window) d2 -= window
            // Equal-power cross-fade between the two heads.
            val g1 = sin(PI * delay / window).toFloat()
            val g2 = sin(PI * d2 / window).toFloat()
            var y = tap(delay) * g1 + tap(d2) * g2

            if (e == "robot") {
                phase += ringHz
                if (phase > 2 * PI) phase -= 2 * PI
                y *= (0.3f + 0.7f * sin(phase).toFloat())
                // Soft clipping, whatever the scale of the samples.
                val peak = if (abs(y) > 2f) 16000f else 0.6f
                y = (tanh((y / peak * 1.6f).toDouble()) * peak).toFloat()
            }
            samples.put(i, y)
        }
    }
}
