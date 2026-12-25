"""Makes Naaksu's own sounds (no samples from anywhere). Needs ffmpeg.
Run: py -I tool/make_sounds.py <work folder>   (from the app folder)"""
import math, shutil, struct, subprocess, sys, wave
from pathlib import Path

R = 44100
def note(buf, at, f, vol=0.5, decay=0.18, dur=None, bright=0.35):
    """A soft marimba-like knock: the tone, and a quicker overtone four times up."""
    dur = dur or decay * 6
    s = int(at * R)
    for i in range(int(dur * R)):
        if s + i >= len(buf): break
        t = i / R
        a = min(1, t / 0.004) * min(1, (dur - t) / 0.01)
        buf[s + i] += vol * a * (math.exp(-t / decay) * math.sin(2 * math.pi * f * t)
                                 + bright * math.exp(-t / (decay * 0.25)) * math.sin(2 * math.pi * f * 3.93 * t))

def tone(buf, at, dur, fs, vol):
    s = int(at * R)
    for i in range(int(dur * R)):
        t = i / R
        a = min(1, t / 0.02, (dur - t) / 0.02)
        buf[s + i] += vol * a * sum(math.sin(2 * math.pi * f * t) for f in fs) / len(fs)

def save(name, buf, peak):
    top = max(map(abs, buf)); k = peak / top
    w = work / f'{name}.wav'
    with wave.open(str(w), 'wb') as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(R)
        f.writeframes(b''.join(struct.pack('<h', int(32767 * k * v)) for v in buf))
    out = Path('assets/sounds') / f'{name}.mp3'
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', str(w), '-b:a', '96k', '-map_metadata', '-1', str(out)], check=True)
    if name in ('message', 'ring'):
        shutil.copy(out, Path('android/app/src/main/res/raw') / f'naaksu_{name}.mp3')
    print(name, round(len(buf) / R, 2), 's', out.stat().st_size, 'bytes')

work = Path(sys.argv[1])
b = [0.0] * int(R * 1.0)                      # a new message: three quick steps up
for at, f in ((0, 659.26), (0.10, 880.0), (0.20, 1318.51)): note(b, at, f, decay=0.16)
save('message', b, 0.85)
b = [0.0] * int(R * 0.35)                     # in the open chat: received
note(b, 0, 740, decay=0.05); note(b, 0.07, 988, decay=0.06)
save('received', b, 0.35)
b = [0.0] * int(R * 0.25)                     # in the open chat: sent
note(b, 0, 1175, decay=0.035, bright=0.15)
save('sent', b, 0.28)
b = [0.0] * int(R * 4.0)                      # an incoming call, looped
E, G, A, B, D, E2 = 659.26, 783.99, 880.0, 987.77, 1174.66, 1318.51
for start, tune in ((0, (E, B, A, E2, D, B)), (1.35, (G, D, B, E2, B, A))):
    for i, f in enumerate(tune):
        note(b, start + i * 0.17, f, decay=0.22)
        if i % 2 == 0: note(b, start + i * 0.17, f / 2, vol=0.3, decay=0.3, bright=0.1)
save('ring', b, 0.95)
b = [0.0] * int(R * 4.0)                      # what the caller hears, looped
tone(b, 0.0, 1.2, (440, 480), 0.5)
save('ringback', b, 0.35)
b = [0.0] * int(R * 0.6)                      # the call is over
note(b, 0, 523.25, decay=0.09); note(b, 0.16, 392, decay=0.12)
save('ended', b, 0.45)
