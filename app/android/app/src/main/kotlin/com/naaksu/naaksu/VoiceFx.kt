package com.naaksu.naaksu

import android.content.Context
import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.min
import kotlin.math.tanh

/**
 * Magic voice: changes my voice in a call before it is encrypted and sent.
 * [VoiceShifter] does the work, on WebRTC's audio thread, 10 ms at a time;
 * "none" leaves the sound untouched. "woman_ai" is [AiVoice]; until it is
 * loaded, and on phones too slow for it, the plain "woman" speaks instead.
 */
object VoiceFx : AudioProcessingAdapter.ExternalAudioFrameProcessing {
    @Volatile var effect: String = "none"

    private var rate = 48000
    private var shifter = VoiceShifter(rate)
    private var block = FloatArray(480)
    private val echo = FloatArray(4096) // the robot's metal chest
    private var echoAt = 0
    private var installed = false

    private const val AI = "woman_ai"
    private const val AI_MS = 26.0 // of the 39 ms a block lasts; the rest is for the call
    @Volatile private var model: AiVoiceModel? = null
    /** This phone cannot run the AI voice (seen at loading, or in a call). */
    @Volatile var tooSlow = false
        private set
    private var loading = false
    private var ai: AiVoice? = null // the audio thread's own, and the model it runs
    private var aiModel: AiVoiceModel? = null

    /** Hooks into WebRTC once it has started; false if it has not yet. */
    fun install(): Boolean {
        if (installed) return true
        val controller = FlutterWebRTCPlugin.sharedSingleton?.audioProcessingController ?: return false
        controller.capturePostProcessing.addProcessor(this)
        installed = true
        return true
    }

    /** Changes the voice from now on. */
    fun set(context: Context, id: String) {
        effect = id
        if (id == AI) {
            load(context.applicationContext)
        } else {
            model?.close()
            model = null
        }
    }

    @Synchronized private fun load(context: Context) {
        if (loading || tooSlow || model != null) return
        loading = true
        Thread {
            try {
                val m = AiVoiceModel(context)
                Log.i("Naaksu", "AI voice: a 39 ms block takes %.1f ms".format(m.blockMs))
                tooSlow = m.blockMs > AI_MS
                if (tooSlow || effect != AI) m.close() else model = m
            } catch (e: Throwable) {
                Log.w("Naaksu", "AI voice: $e")
                tooSlow = true
            }
            synchronized(this) { loading = false }
        }.start()
    }

    /** True if the network changed the block; false if the plain voice must. */
    private fun aiVoice(n: Int): Boolean {
        val m = model
        if (m !== aiModel) stopAi() // closed, or loaded again
        if (tooSlow || m == null || !AiVoice.fits(rate)) return false
        val a = ai ?: AiVoice(rate, m.also { it.forget() }).also {
            ai = it
            aiModel = m
        }
        if (a.slow) {
            // A model closed because another voice was picked is not a slow phone.
            if (model === m) tooSlow = true
            return false
        }
        a.process(block, n)
        return true
    }

    private fun stopAi() {
        ai?.close()
        ai = null
        aiModel = null
    }

    /** The pitch to sound like, and how much smaller or bigger a throat. */
    private fun voiceOf(e: String) = when (e) {
        "kid" -> 300.0 to 1.04
        "girl" -> 245.0 to 1.02
        "woman", AI -> 205.0 to 1.0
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
        stopAi()
    }

    override fun process(numBands: Int, numFrames: Int, buffer: ByteBuffer) {
        val e = effect
        if (e != AI && ai != null) stopAi()
        if (e == "none") return
        val samples = buffer.order(ByteOrder.nativeOrder()).asFloatBuffer()
        val n = min(numFrames, samples.capacity())
        if (block.size < n) block = FloatArray(n)
        samples.get(block, 0, n)
        val (hz, throat) = voiceOf(e)
        if (e != AI || !aiVoice(n)) {
            shifter.voice(hz, throat)
            shifter.process(block, n)
        }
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
