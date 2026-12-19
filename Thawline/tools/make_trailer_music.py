"""Synthesises the trailer score (no samples, no voice): 120 bpm, A minor, cut to the 14-shot timeline.
Usage: python3 tools/make_trailer_music.py <project root>   ->  film/trailer_music.wav (44.1 kHz stereo)"""
import json, sys, wave
import numpy as np
from scipy import signal

root = sys.argv[1]
tl = json.load(open(f"{root}/film/trailer_timeline.json"))
TOTAL = sum(e["dur"] for e in tl)
SR = 44100
N = int(TOTAL * SR)
BEAT = 0.5
rng = np.random.default_rng(7)
T = np.arange(N) / SR

dry = np.zeros((N, 2), dtype=np.float32)
wet = np.zeros((N, 2), dtype=np.float32)


def hz(note):                       # midi -> Hz
    return 440.0 * 2 ** ((note - 69) / 12.0)


def add(buf, start, sig, gain=1.0, pan=0.0):
    i = int(start * SR)
    if i >= N or i + len(sig) <= 0:
        return
    a = max(0, -i)
    sig = sig[a:]
    i = max(i, 0)
    n = min(len(sig), N - i)
    l = np.cos((pan + 1) * np.pi / 4) * gain
    r = np.sin((pan + 1) * np.pi / 4) * gain
    buf[i:i + n, 0] += sig[:n] * l
    buf[i:i + n, 1] += sig[:n] * r


def env(n, a, d, s, r, hold=None):
    """ADSR over n samples (times in seconds)."""
    e = np.ones(n)
    na, nd, nr = int(a * SR), int(d * SR), int(r * SR)
    na = min(na, n)
    e[:na] = np.linspace(0, 1, na, endpoint=False) if na else 1
    nd = min(nd, n - na)
    if nd > 0:
        e[na:na + nd] = np.linspace(1, s, nd)
        e[na + nd:] = s
    nr = min(nr, n)
    if nr > 0:
        e[n - nr:] *= np.linspace(1, 0, nr)
    return e


def lp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "lp", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "hp", fs=SR, output="sos"), x)


def bp(x, f0, f1, order=2):
    return signal.sosfilt(signal.butter(order, [f0, f1], "bp", fs=SR, output="sos"), x)


def saw(f, dur, detune=(0.0,)):
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for c in detune:
        ff = f * 2 ** (c / 1200.0)
        out += signal.sawtooth(2 * np.pi * ff * t + rng.random() * 6.28)
    return out / len(detune)


def sine(f, dur, ph=0.0):
    n = int(dur * SR)
    return np.sin(2 * np.pi * f * np.arange(n) / SR + ph)


def noise(dur):
    return rng.standard_normal(int(dur * SR))


# ----------------------------------------------------------------- drums
def kick(t0, gain=1.0):
    n = int(0.5 * SR)
    t = np.arange(n) / SR
    f = 45 + 110 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.sin(ph) * np.exp(-t * 7.5)
    s += 0.25 * hp(noise(0.5)[:n], 2500) * np.exp(-t * 90)
    add(dry, t0, s, 0.95 * gain)


def tom(t0, f0=110, gain=0.8, pan=0.0):
    n = int(0.55 * SR)
    t = np.arange(n) / SR
    f = f0 * (1 + 1.1 * np.exp(-t * 18))
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 5.5)
    s += 0.2 * bp(noise(0.55)[:n], 400, 3000) * np.exp(-t * 40)
    add(dry, t0, s, gain, pan)
    add(wet, t0, s, gain * 0.25, pan)


def snare(t0, gain=0.7):
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    s = bp(noise(0.35)[:n], 1500, 7500) * np.exp(-t * 18) + 0.5 * np.sin(2 * np.pi * 190 * t) * np.exp(-t * 28)
    add(dry, t0, s, gain)
    add(wet, t0, s, gain * 0.5)


def hat(t0, gain=0.25, pan=0.3):
    n = int(0.08 * SR)
    t = np.arange(n) / SR
    s = hp(noise(0.08)[:n], 7000) * np.exp(-t * 55)
    add(dry, t0, s, gain, pan)


# ----------------------------------------------------------------- tonal
def pad(t0, dur, notes, gain=0.16, cutoff=1100, att=1.0, rel=1.2):
    for k, nt in enumerate(notes):
        s = saw(hz(nt), dur + rel, (-9, 0, 9))
        s = lp(s, cutoff)
        n = len(s)
        s = s * env(n, att, 0.2, 0.85, rel)
        pan = ((k % 3) - 1) * 0.35
        add(dry, t0, s, gain, pan)
        add(wet, t0, s, gain * 0.7, pan)


def sub(t0, dur, note, gain=0.4):
    s = sine(hz(note), dur + 0.6)
    s = s * (1 + 0.15 * np.sin(2 * np.pi * 0.2 * np.arange(len(s)) / SR))
    s = s * env(len(s), 1.0, 0.1, 1.0, 0.6)
    add(dry, t0, s, gain)


def pluck(t0, note, gain=0.18, pan=0.0, bright=2600, dur=0.5):
    s = saw(hz(note), dur, (-5, 5))
    s = lp(s, bright) * np.exp(-np.arange(len(s)) / SR * 6.0)
    add(dry, t0, s, gain, pan)
    add(wet, t0, s, gain * 0.6, pan)


def bell(t0, note, gain=0.12, pan=0.0):
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    f = hz(note)
    mod = np.sin(2 * np.pi * f * 3.5 * t) * 2.2 * np.exp(-t * 3)
    s = np.sin(2 * np.pi * f * t + mod) * np.exp(-t * 1.3)
    add(dry, t0, s, gain, pan)
    add(wet, t0, s, gain * 1.6, pan)


def stab(t0, notes, dur=1.2, gain=0.22, cutoff=3200):
    for k, nt in enumerate(notes):
        s = saw(hz(nt), dur, (-7, 0, 7))
        s = lp(s, cutoff) * env(len(s), 0.005, 0.25, 0.5, 0.6)
        add(dry, t0, s, gain, ((k % 3) - 1) * 0.4)
        add(wet, t0, s, gain * 0.8, ((k % 3) - 1) * 0.4)


def riser(t0, dur, gain=0.3):
    n = int(dur * SR)
    x = noise(dur)
    parts = hp(x, 600) * 0.5 + hp(x, 2500) * 0.5
    ramp = (np.arange(n) / n) ** 2.2
    # opening high-pass sweep, approximated by crossfading three filtered copies
    a = bp(x, 300, 900); b = bp(x, 1000, 3000); c = hp(x, 4000)
    k = np.arange(n) / n
    s = a * np.clip(1 - 2 * k, 0, 1) + b * (1 - np.abs(2 * k - 1)) + c * np.clip(2 * k - 1, 0, 1)
    add(dry, t0, s * ramp, gain)
    add(wet, t0, s * ramp, gain * 0.6)


def boom(t0, gain=1.0, tail=3.5):
    n = int(tail * SR)
    t = np.arange(n) / SR
    f = 28 + 70 * np.exp(-t * 3.0)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 1.1)
    s += 0.6 * lp(noise(tail)[:n], 700) * np.exp(-t * 3.5)
    s += 0.35 * hp(noise(tail)[:n], 3000) * np.exp(-t * 7)
    add(dry, t0, s, 0.9 * gain)
    add(wet, t0, s, 0.5 * gain)


def braam(t0, note, dur=2.2, gain=0.3):
    s = saw(hz(note), dur, (-20, -10, 0, 10, 20)) + saw(hz(note + 7), dur, (-12, 12)) * 0.6
    n = len(s)
    k = np.linspace(0, 1, n)
    out = lp(s, 500) * (1 - k) + lp(s, 2400) * k * 0.0 + lp(s, 1400) * k
    out *= env(n, 0.04, 0.3, 0.8, 0.8)
    add(dry, t0, out, gain)
    add(wet, t0, out, gain * 0.7)


# ----------------------------------------------------------------- score
A, B, C, D, E, F_, G = 57, 59, 60, 62, 64, 65, 67        # A3 B3 C4 D4 E4 F4 G4
chords = [  # (start, end, bass midi, pad notes)
    (0.0, 12.5, 33, [45, 52, 57, 60]),        # Am
    (12.5, 16.0, 29, [41, 48, 53, 57]),       # F
    (16.0, 20.5, 36, [48, 55, 60, 64]),       # C  (furnace: warmth)
    (20.5, 24.5, 33, [45, 52, 57, 58]),       # Am + b9 tension (static)
    (24.5, 28.0, 34, [46, 53, 58, 62]),       # Bb
    (28.0, 32.0, 33, [45, 52, 57]),           # Am, hushed (shroud)
    (32.0, 35.5, 33, [45, 52, 57, 60]),       # Am
    (35.5, 40.0, 29, [41, 48, 53, 57]),       # F
    (40.0, 43.5, 31, [43, 50, 55, 59]),       # G
    (43.5, 45.5, 29, [41, 48, 53, 60]),       # F  (relay: release)
    (45.5, 47.5, 36, [48, 55, 60, 64]),       # C
    (47.5, 49.5, 33, [45, 52, 57, 64]),       # Am  (title)
    (49.5, 51.0, 29, [41, 48, 53, 60]),       # F
    (51.0, 52.0, 36, [48, 55, 60, 64]),       # C
    (52.0, 53.0, 31, [43, 50, 55, 62]),       # G
    (53.0, 57.5, 33, [45, 52, 57, 60]),       # Am tail
]
levels = {  # section gains for the pad
    (0.0, 5.0): 0.7, (5.0, 20.5): 1.0, (20.5, 28.0): 0.9, (28.0, 32.0): 0.5,
    (32.0, 43.5): 1.1, (43.5, 47.5): 1.0, (47.5, 53.0): 1.3, (53.0, 57.5): 0.8,
}


def lvl(t):
    for (a, b), g in levels.items():
        if a <= t < b:
            return g
    return 1.0


for (a, b, bass, notes) in chords:
    d = b - a
    pad(a, d, notes, gain=0.15 * lvl(a), cutoff=900 if a < 47.5 else 1700)
    sub(a, d, bass, gain=0.42 * lvl(a) * (0.55 if 28.0 <= a < 32.0 else 1.0))

# --- 0-5 open: ice and wind
for tt, nt, pn in [(0.9, 93, -0.5), (1.8, 88, 0.4), (2.9, 96, -0.2), (3.7, 81, 0.6)]:
    bell(tt, nt, 0.09, pn)
riser(2.0, 3.0, 0.22)

# --- beat grid features
beats = np.arange(0, TOTAL, BEAT)
for bt in beats:
    # kick
    if 5.0 <= bt < 20.5 or 32.0 <= bt < 43.5 or 47.5 <= bt < 53.0:
        if 40.0 <= bt < 43.5 or 47.5 <= bt < 53.0 or 5.0 <= bt < 20.5:
            kick(bt, 0.7 if bt < 20.5 else 1.0)
    # toms driving the middle
    if 32.0 <= bt < 40.0 and int(round(bt / BEAT)) % 2 == 0:
        tom(bt, 95, 0.55, -0.2)
    if 40.0 <= bt < 43.5:
        tom(bt, 90 + 10 * ((int(round(bt / BEAT))) % 3), 0.75, 0.2)
        tom(bt + 0.25, 120, 0.5, -0.3)
    # hats
    if 9.0 <= bt < 20.5 or 32.0 <= bt < 43.5 or 48.0 <= bt < 53.0:
        hat(bt + 0.25, 0.2, 0.35)
        if bt >= 32.0:
            hat(bt, 0.1, -0.3)
    # snare on 2 and 4
    k = int(round(bt / BEAT)) % 4
    if k in (1, 3) and (20.5 <= bt < 24.0 or 32.0 <= bt < 43.5 or 48.0 <= bt < 53.0):
        snare(bt, 0.55 if bt < 32 else 0.7)

# --- arps
def arp(a, b, notes, step, gain, bright):
    t = a
    i = 0
    while t < b - 1e-6:
        nt = notes[i % len(notes)] + 12
        pluck(t, nt, gain, ((i % 4) - 1.5) * 0.3, bright)
        t += step
        i += 1


arp(12.5, 20.5, [57, 60, 64, 67, 64, 60], 0.25, 0.10, 2200)       # Am-ish arp over F / C
arp(32.0, 43.5, [57, 60, 64, 60, 69, 64, 60, 57], 0.125, 0.085, 3000)
arp(43.5, 47.5, [60, 64, 67, 72, 67, 64], 0.25, 0.12, 3600)
arp(47.5, 53.0, [57, 64, 69, 72, 69, 64], 0.25, 0.13, 4200)

# --- static tension (20.5-24.5): tremolo cluster
tn = int(4.0 * SR)
trem = (0.5 + 0.5 * np.sin(2 * np.pi * 7.5 * np.arange(tn) / SR)) ** 1.5
cl = lp(saw(hz(69), 4.0, (-3, 3)) + saw(hz(70), 4.0, (-3, 3)), 1800) * trem
add(dry, 20.5, cl * env(tn, 0.4, 0.2, 0.9, 0.3), 0.11, -0.3)
add(wet, 20.5, cl * env(tn, 0.4, 0.2, 0.9, 0.3), 0.12, -0.3)
boom(20.5, 0.55, 2.5)

# --- 24.5 flare stinger: a hole in the music, then a hit
mask = np.ones(N)
i0, i1 = int(24.35 * SR), int(24.75 * SR)
mask[i0:i1] = np.linspace(1, 0, i1 - i0) ** 2 * 0.0
dry *= mask[:, None].astype(np.float32)
wet *= np.where(np.arange(N) >= i0, 1.0, 1.0)[:, None].astype(np.float32)
fl = hp(noise(1.2), 1800) * np.exp(-np.arange(int(1.2 * SR)) / SR * 4.5)
add(dry, 24.75, fl, 0.5)
add(wet, 24.75, fl, 0.5)
boom(24.75, 0.6, 2.0)

# --- 28-32 shroud: hushed, a slow heartbeat
for bt in np.arange(28.0, 32.0, 1.0):
    tom(bt, 60, 0.5)
    tom(bt + 0.3, 55, 0.32)
for tt, nt, pn in [(28.4, 84, -0.4), (30.2, 91, 0.5), (31.2, 88, 0.0)]:
    bell(tt, nt, 0.07, pn)
riser(29.5, 2.5, 0.16)

# --- 32-35.5 mimic / 35.5 walker braam
braam(35.5, 33, 3.2, 0.34)
boom(35.5, 0.8, 3.0)
riser(37.0, 3.0, 0.2)

# --- storm 40-43.5: riser into the impact
riser(40.0, 3.5, 0.42)
boom(43.5, 1.0, 3.5)

# --- relay release: sparkle
for tt, nt, pn in [(44.0, 96, -0.4), (45.0, 100, 0.3), (46.0, 103, -0.1), (46.8, 107, 0.5)]:
    bell(tt, nt, 0.08, pn)

# --- title: drop, then hit
dry[int(47.0 * SR):int(47.5 * SR)] *= np.linspace(1, 0.1, int(0.5 * SR))[:, None].astype(np.float32)
boom(47.5, 1.3, 4.0)
stab(47.5, [45, 52, 57, 64, 69], 2.0, 0.26, 3400)
stab(49.5, [41, 48, 53, 60, 65], 1.5, 0.2, 3400)
stab(51.0, [48, 55, 60, 64, 67], 1.0, 0.2, 3400)
stab(52.0, [43, 50, 55, 62, 67], 1.0, 0.2, 3400)
riser(51.0, 2.0, 0.3)

# --- end: breath, one chime
for tt, nt, pn in [(53.5, 93, -0.3), (54.6, 88, 0.3), (55.9, 81, 0.0)]:
    bell(tt, nt, 0.1, pn)

# ----------------------------------------------------------------- reverb and master
def make_ir(sec=3.2):
    n = int(sec * SR)
    t = np.arange(n) / SR
    ir = np.stack([lp(noise(sec)[:n], 5500) * np.exp(-t * 2.2), lp(noise(sec)[:n], 5500) * np.exp(-t * 2.2)], axis=1)
    ir[:int(0.02 * SR)] *= np.linspace(0, 1, int(0.02 * SR))[:, None]
    return ir / np.sqrt(np.sum(ir ** 2, axis=0, keepdims=True)) * 0.6

ir = make_ir()
rv = np.stack([signal.fftconvolve(wet[:, c], ir[:, c])[:N] for c in range(2)], axis=1)
mix = dry + 0.55 * rv
mix = mix.astype(np.float64)
# gentle low cut and a soft limiter
mix = np.stack([hp(mix[:, c], 28) for c in range(2)], axis=1)
mix = np.tanh(mix * 1.25) / np.tanh(1.25)
fade = np.ones(N)
fi = int(0.6 * SR)
fade[:fi] = np.linspace(0, 1, fi)
fo = int(1.8 * SR)
fade[-fo:] = np.linspace(1, 0, fo) ** 1.5
mix *= fade[:, None]
mix = mix / np.max(np.abs(mix)) * 0.89
with wave.open(f"{root}/film/trailer_music.wav", "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix * 32767).astype(np.int16).tobytes())
print("music", round(TOTAL, 1), "s")
