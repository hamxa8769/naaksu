package com.naaksu.naaksu

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.os.SystemClock
import java.nio.FloatBuffer

/**
 * The network behind [AiVoice]: LLVC by Koe AI (MIT), a woman's voice. Each run
 * gives back the memory that the next one needs.
 */
class AiVoiceModel(context: Context) : AiVoice.Model, AutoCloseable {
    private val env = OrtEnvironment.getEnvironment()
    private val session: OrtSession
    private var last: OrtSession.Result? = null
    private var closed = false

    /** Milliseconds for one block (39 ms of sound), measured once at the start. */
    val blockMs: Double

    init {
        val bytes = context.assets.open("voice_woman.onnx").use { it.readBytes() }
        session = OrtSession.SessionOptions().use { o ->
            o.setIntraOpNumThreads(2)
            o.setInterOpNumThreads(1)
            env.createSession(bytes, o)
        }
        val x = FloatArray(AiVoice.CONTEXT + AiVoice.BLOCK)
        val y = FloatArray(AiVoice.BLOCK)
        repeat(3) { run(x, y) }
        val from = SystemClock.elapsedRealtimeNanos()
        repeat(10) { run(x, y) }
        blockMs = (SystemClock.elapsedRealtimeNanos() - from) / 1e7
        forget()
    }

    /** A new call starts without the memory of the last one. */
    @Synchronized fun forget() {
        last?.close()
        last = null
    }

    @Synchronized override fun run(input: FloatArray, output: FloatArray) {
        check(!closed)
        val before = last
        val made = ArrayList<OnnxTensor>()
        fun zeros(vararg shape: Long): OnnxTensor =
            OnnxTensor.createTensor(env, FloatBuffer.allocate(shape.fold(1L) { a, b -> a * b }.toInt()), shape).also { made.add(it) }
        try {
            val x = OnnxTensor.createTensor(env, FloatBuffer.wrap(input), longArrayOf(1, 1, input.size.toLong())).also { made.add(it) }
            val result = session.run(
                mapOf(
                    "x" to x,
                    "enc" to (before?.get(1) as OnnxTensor? ?: zeros(1, 512, 510)),
                    "dec" to (before?.get(2) as OnnxTensor? ?: zeros(1, 2, 13, 256)),
                    "out" to (before?.get(3) as OnnxTensor? ?: zeros(1, 512, 4)),
                    "pre" to (before?.get(4) as OnnxTensor? ?: zeros(1, 1, 24)),
                ),
            )
            (result.get(0) as OnnxTensor).floatBuffer.get(output)
            last = result
            before?.close()
        } finally {
            made.forEach { it.close() }
        }
    }

    @Synchronized override fun close() {
        if (closed) return
        closed = true
        forget()
        session.close()
    }
}
