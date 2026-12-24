package com.naaksu.naaksu;

import java.util.Arrays;

/**
 * Magic voice by a small neural network (LLVC): it keeps the words and the way
 * they are said, and speaks them in another person's voice, on the phone.
 *
 * The network takes longer than one 10 ms piece of a call, so it works on a
 * thread of its own while the call hears what it finished just before: about
 * 80 ms behind. If the phone cannot keep up, {@link #slow} turns true and the
 * simpler {@link VoiceShifter} takes over. Plain Java without Android, so it is
 * tested on a computer.
 */
public final class AiVoice {
    /** The network: CONTEXT + BLOCK samples in (16 kHz, -1 to 1), BLOCK out. It remembers what came before. */
    public interface Model {
        void run(float[] in, float[] out) throws Exception;
    }

    public static final int RATE = 16000, BLOCK = 624, CONTEXT = 32;
    private static final int SPARE = 640; // 40 ms for the network to think
    private static final int TAPS = 32; // of the filter, for each step between the rates

    public volatile boolean slow;

    private final int times; // the call's rate, in 16 kHz
    private final float[] fir, downPast, upPast;
    private final Queue heard = new Queue(), spoken = new Queue();
    private final Object lock = new Object();
    private boolean closed;
    private float[] small = new float[480];
    private double inLoud, outLoud, gain = 1;
    private int late, calls;

    public static boolean fits(int rate) { return rate >= RATE && rate <= 48000 && rate % RATE == 0; }

    public AiVoice(int rate, Model model) {
        times = rate / RATE;
        fir = new float[times == 1 ? 1 : TAPS * times + 1];
        double sum = 0, mid = (fir.length - 1) / 2.0;
        for (int i = 0; i < fir.length; i++) {
            double t = (i - mid) / times, x = Math.PI * t * 0.92;
            double w = fir.length == 1 ? 1 : 0.42 + 0.5 * Math.cos(Math.PI * (i - mid) / mid) + 0.08 * Math.cos(2 * Math.PI * (i - mid) / mid);
            fir[i] = (float) (w * (Math.abs(x) < 1e-9 ? 1 : Math.sin(x) / x));
            sum += fir[i];
        }
        for (int i = 0; i < fir.length; i++) fir[i] /= (float) sum;
        downPast = new float[fir.length - 1];
        upPast = new float[(fir.length - 1) / times];
        spoken.add(new float[BLOCK + SPARE], BLOCK + SPARE);
        Thread t = new Thread(() -> work(model), "naaksu-voice");
        t.setDaemon(true);
        t.setPriority(Thread.MAX_PRIORITY);
        t.start();
    }

    public void close() {
        synchronized (lock) {
            closed = true;
            lock.notifyAll();
        }
    }

    private void work(Model model) {
        float[] in = new float[CONTEXT + BLOCK], out = new float[BLOCK];
        try {
            while (true) {
                System.arraycopy(in, BLOCK, in, 0, CONTEXT);
                synchronized (lock) {
                    while (!closed && heard.size < BLOCK) lock.wait();
                    if (closed) return;
                    heard.take(in, CONTEXT, BLOCK);
                }
                model.run(in, out);
                synchronized (lock) { spoken.add(out, BLOCK); }
            }
        } catch (Exception e) {
            slow = true; // this phone cannot; the simple voice goes on
        }
    }

    /** Changes n samples (WebRTC's scale, about ±32768) in place. Never waits for the network. */
    public void process(float[] x, int n) {
        int k = n / times;
        if (small.length < k) small = new float[k];
        down(x, k);
        double li = 0, lo = 0;
        for (int i = 0; i < k; i++) {
            small[i] /= 32768f;
            li += small[i] * small[i];
        }
        synchronized (lock) {
            heard.add(small, k);
            if (heard.size >= BLOCK) lock.notifyAll();
            if (heard.size > 5 * BLOCK) slow = true;
            if (spoken.size >= k) {
                spoken.take(small, 0, k);
            } else {
                Arrays.fill(small, 0, k, 0f);
                late++;
            }
        }
        // A hiccup is fine; a phone that is late again and again is too slow.
        if (late > 25) slow = true;
        if (++calls % 1000 == 0) late = 0;
        // As loud as the real voice, slowly.
        for (int i = 0; i < k; i++) lo += small[i] * small[i];
        inLoud += 0.02 * (li - inLoud);
        outLoud += 0.02 * (lo - outLoud);
        double want = outLoud > 1e-7 * k ? Math.max(0.5, Math.min(2.5, Math.sqrt(inLoud / outLoud))) : 1, from = gain;
        gain += 0.05 * (want - gain);
        for (int i = 0; i < k; i++) {
            double y = small[i] * (from + (gain - from) * i / k);
            small[i] = (float) (Math.max(-1, Math.min(1, y)) * 32767);
        }
        up(x, k);
    }

    /** The call's sound at 16 kHz, without what 16 kHz cannot hold. */
    private void down(float[] x, int k) {
        int past = downPast.length;
        for (int i = 0; i < k; i++) {
            float y = 0;
            int at = i * times;
            for (int j = 0; j <= past; j++) {
                int p = at - j;
                y += fir[j] * (p >= 0 ? x[p] : downPast[past + p]);
            }
            small[i] = y;
        }
        keep(downPast, x, k * times);
    }

    /** And back to the call's rate. */
    private void up(float[] x, int k) {
        int past = upPast.length;
        for (int i = 0; i < k * times; i++) {
            float y = 0;
            int at = i / times;
            for (int j = i % times, b = 0; j < fir.length; j += times, b++) {
                int p = at - b;
                y += fir[j] * (p >= 0 ? small[p] : upPast[past + p]);
            }
            x[i] = y * times;
        }
        keep(upPast, small, k);
    }

    /** past becomes the last samples of (past, then the first n of x). */
    private static void keep(float[] past, float[] x, int n) {
        int m = past.length;
        if (n >= m) {
            System.arraycopy(x, n - m, past, 0, m);
        } else {
            System.arraycopy(past, n, past, 0, m - n);
            System.arraycopy(x, 0, past, m - n, n);
        }
    }

    /** Samples waiting in line; the oldest fall out when it is full. */
    private static final class Queue {
        private final float[] a = new float[8192];
        private int first;
        int size;

        void add(float[] x, int n) {
            for (int i = 0; i < n; i++) {
                a[(first + size) & 8191] = x[i];
                if (size < 8192) size++; else first = (first + 1) & 8191;
            }
        }

        void take(float[] to, int at, int n) {
            for (int i = 0; i < n; i++) to[at + i] = a[(first + i) & 8191];
            first = (first + n) & 8191;
            size -= n;
        }
    }
}
