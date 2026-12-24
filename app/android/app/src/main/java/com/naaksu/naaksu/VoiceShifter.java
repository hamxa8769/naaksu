package com.naaksu.naaksu;

/**
 * Turns one voice into another while someone speaks (magic voice).
 *
 * A voice is two things: how fast the vocal cords beat (pitch) and the size of
 * the throat and mouth (formants). Speeding the sound up moves both together,
 * which is why it sounds like a cartoon. Here they move apart: the sound is cut
 * into single beats, each beat is stretched or squeezed a little (the size of
 * the throat), and the beats are laid down closer or further apart (the pitch).
 * This is known as pitch-synchronous overlap-add (PSOLA).
 *
 * It learns the speaker's own pitch, so "woman" is right for a man and barely
 * changes a woman. Plain Java without Android, so it is tested on a computer.
 */
public final class VoiceShifter {
    private static final double LOWEST = 75, HIGHEST = 450; // Hz a voice may have
    private static final int SIZE = 1 << 14, MASK = SIZE - 1; // samples kept

    private final int rate;
    private final int down; // the pitch is looked for at about 8 kHz
    private final float[] in = new float[SIZE], out = new float[SIZE];
    private final float[] low = new float[SIZE]; // in, smoothed for the pitch search
    private final int late; // samples between hearing and speaking
    private final float[] seg;

    private double target, extra = 1; // Hz to sound like; more or less throat
    private long now; // samples heard
    private double lastMark, prevMark; // where the last two beats are
    private double nextGrain; // where the next beat goes
    private double period; // samples per beat, now
    private boolean voiced;
    private double speaker = Math.log(140); // log of the speaker's usual pitch
    private int heard; // voiced steps the speaker was learnt from
    private double inLoud, outLoud, gain = 1;
    private float lp1, lp2;
    private long rnd = 12345;

    public VoiceShifter(int rate) {
        this.rate = rate;
        down = Math.max(1, rate / 8000);
        late = (int) (rate * 0.042);
        seg = new float[(int) (rate * 0.06 / down) + 8];
        period = rate * 0.008;
        lastMark = prevMark = nextGrain = 0;
    }

    /** Sound like a voice of about hz; extra changes the throat further (above 1: smaller). */
    public void voice(double hz, double extra) {
        target = hz;
        this.extra = extra;
    }

    public double speakerHz() { return Math.exp(speaker); }

    /** Changes n samples in place; the result comes a few hundredths of a second late. */
    public void process(float[] x, int n) {
        float a = (float) (1 - Math.exp(-2 * Math.PI * 900 / rate));
        for (int i = 0; i < n; i++) {
            int at = (int) ((now + i) & MASK);
            in[at] = x[i];
            lp1 += a * (x[i] - lp1);
            lp2 += a * (lp1 - lp2);
            low[at] = lp2;
        }
        now += n;
        findPitch();

        double ratio = Math.max(0.45, Math.min(2.6, target / Math.exp(speaker)));
        // A voice twice as high comes from a throat about a fifth shorter.
        double throat = Math.max(0.72, Math.min(1.4, Math.pow(ratio, 0.30) * extra));

        long ready = now - late; // everything before this is spoken after this call
        while (true) {
            double half = period / throat;
            if (nextGrain - half > ready) break;
            // The beat of the original nearest to this moment.
            while (lastMark < nextGrain) step();
            double mark = nextGrain - prevMark < lastMark - nextGrain ? prevMark : lastMark;
            if (!voiced) mark = nextGrain + (random() - 0.5) * period * 0.25; // hiss has no beats
            lay(mark, nextGrain, period, half, throat, voiced ? Math.min(1, Math.sqrt(throat / ratio)) : 1);
            nextGrain += voiced ? period / ratio : half;
        }

        double li = 0, lo = 0;
        for (int i = 0; i < n; i++) {
            int at = (int) ((ready - n + i) & MASK);
            float y = ready - n + i < 0 ? 0 : out[at];
            out[at] = 0;
            float was = ready - n + i < 0 ? 0 : in[at];
            li += was * was;
            lo += y * y;
            x[i] = y;
        }
        // As loud as the real voice.
        inLoud += 0.06 * (li - inLoud);
        outLoud += 0.06 * (lo - outLoud);
        double want = outLoud > 1e-9 ? Math.max(0.4, Math.min(2.5, Math.sqrt(inLoud / outLoud))) : 1;
        double from = gain;
        gain += 0.2 * (want - gain);
        for (int i = 0; i < n; i++) x[i] *= (float) (from + (gain - from) * i / n);
    }

    private double random() {
        rnd = rnd * 6364136223846793005L + 1442695040888963407L;
        return (rnd >>> 40) / (double) (1 << 24);
    }

    /** The next beat: one period on, moved to where the wave repeats best. */
    private void step() {
        double guess = lastMark + period;
        if (voiced) {
            int reach = Math.max(1, (int) (period * 0.18)), len = (int) (period * 0.5);
            int stride = Math.max(1, down / 2);
            double best = -2;
            int shift = 0;
            for (int d = -reach; d <= reach; d += stride) {
                double c = 0, e1 = 1e-6, e2 = 1e-6;
                for (int j = -len; j <= len; j += down) {
                    double p = low[(int) (((long) lastMark + j) & MASK)], q = low[(int) (((long) guess + d + j) & MASK)];
                    c += p * q;
                    e1 += p * p;
                    e2 += q * q;
                }
                double s = c / Math.sqrt(e1 * e2) - 0.08 * Math.abs(d) / reach;
                if (s > best) { best = s; shift = d; }
            }
            guess += shift;
        }
        prevMark = lastMark;
        lastMark = guess;
    }

    /** One beat of the original around mark, put at time to. */
    private void lay(double mark, double to, double full, double half, double throat, double g) {
        long first = (long) Math.ceil(to - half), last = (long) Math.floor(to + half);
        for (long t = first; t <= last; t++) {
            double j = t - to;
            double w = 0.5 + 0.5 * Math.cos(Math.PI * j / half);
            double p = mark + j * throat;
            long k = (long) Math.floor(p);
            if (k < 1 || k + 2 >= now || k < now - SIZE + 2) continue;
            float f = (float) (p - k);
            float a = in[(int) ((k - 1) & MASK)], b = in[(int) (k & MASK)], c = in[(int) ((k + 1) & MASK)], d = in[(int) ((k + 2) & MASK)];
            // Smooth (cubic) reading between the samples.
            float y = b + 0.5f * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a)));
            out[(int) (t & MASK)] += (float) (y * w * g);
        }
    }

    /** How fast the vocal cords beat right now, or that they do not (s, sh, f…). */
    private void findPitch() {
        int most = (int) (rate / LOWEST / down), least = (int) (rate / HIGHEST / down);
        int win = (int) (rate * 0.022 / down), all = win + most;
        if (now < (long) (all + 2) * down) return;
        for (int i = 0; i < all; i++) seg[i] = low[(int) ((now - (long) (all - i) * down) & MASK)];
        double e0 = 1e-6;
        for (int i = most; i < all; i++) e0 += seg[i] * seg[i];
        double[] r = new double[most + 1];
        double top = 0;
        for (int lag = least; lag <= most; lag++) {
            double c = 0, e = 1e-6;
            for (int i = most; i < all; i++) {
                c += seg[i] * seg[i - lag];
                e += seg[i - lag] * seg[i - lag];
            }
            r[lag] = c / Math.sqrt(e0 * e);
            top = Math.max(top, r[lag]);
        }
        boolean was = voiced;
        double strong = was ? 0.55 : 0.68;
        // The shortest repeat that is nearly as good as the best: not an octave too low.
        int at = 0;
        for (int lag = least + 1; lag < most; lag++) {
            if (r[lag] >= top * 0.9 && r[lag] >= r[lag - 1] && r[lag] >= r[lag + 1]) { at = lag; break; }
        }
        voiced = at > 0 && top > strong && e0 / win > 1e-7 * (1 + inLoud);
        if (!voiced) {
            period = rate * 0.008;
            return;
        }
        double den = r[at - 1] - 2 * r[at] + r[at + 1];
        double exact = at + (Math.abs(den) < 1e-9 ? 0 : 0.5 * (r[at - 1] - r[at + 1]) / den);
        double p = exact * down;
        // One wild step inside a word is a mistake, not a melody.
        if (was && (p > period * 1.6 || p < period * 0.62)) p = period;
        period = was ? period + 0.7 * (p - period) : p;
        double learn = Math.max(0.004, 1.0 / (4 + heard));
        speaker += learn * (Math.log(rate / period) - speaker);
        heard++;
    }
}
