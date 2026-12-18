"""Synthesises the trailer score (no samples, no downloads) and writes media/trailer_music.wav.
Cuts and hits are placed from film/trailer_timeline.json, so the music stays on the picture.
usage: python make_trailer_music.py PROJECT_ROOT
"""
import json, os, sys, wave
import numpy as np
from scipy import signal

root = sys.argv[1]
tl = json.load(open(os.path.join(root, "film", "trailer_timeline.json")))
FPS = tl["fps"]
starts, t = {}, 0.0
for s in tl["shots"]:
    starts[s["id"]] = t
    t += round(s["dur"] * FPS) / FPS
TOTAL = t
SR = 48000
N = int(SR * (TOTAL + 1.5))
rng = np.random.default_rng(7)
dry = np.zeros((2, N)); wet = np.zeros((2, N))
BEAT = 60.0 / tl["bpm"]


def tv(d):
    return np.arange(int(d * SR)) / SR


def place(bus, t0, x, gain=1.0, pan=0.0):
    i0 = int(t0 * SR)
    if i0 >= N or i0 + len(x) <= 0:
        return
    a = max(0, -i0); i0 = max(0, i0)
    x = x[a:]
    i1 = min(N, i0 + len(x))
    x = x[: i1 - i0]
    gl = np.cos((pan + 1) * np.pi / 4) * gain; gr = np.sin((pan + 1) * np.pi / 4) * gain
    bus[0, i0:i1] += x * gl
    bus[1, i0:i1] += x * gr


def lp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "low", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi):
    return signal.sosfilt(signal.butter(2, [lo, hi], "band", fs=SR, output="sos"), x)


def noise(d):
    return rng.standard_normal(int(d * SR))


def saw(f, d, dets=(0.0,)):
    t = tv(d); x = np.zeros_like(t)
    for dt in dets:
        ph = rng.random()
        x += 2.0 * ((f * (1.0 + dt) * t + ph) % 1.0) - 1.0
    return x / len(dets)


def env(n, a, r):
    e = np.ones(n)
    na = int(a * SR); nr = int(r * SR)
    if na > 0: e[:na] = np.linspace(0, 1, na) ** 1.5
    if nr > 0: e[-nr:] *= np.linspace(1, 0, nr) ** 1.5
    return e


def curve(points):
    tt = np.arange(N) / SR
    return np.interp(tt, [p[0] for p in points], [p[1] for p in points])


# ------------------------------------------------------------------ instruments
def kick(vol=1.0):
    t = tv(0.55)
    f = 44 + 100 * np.exp(-t * 30)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 8.5)
    x += 0.25 * hp(noise(0.55), 2000) * np.exp(-t * 260)
    return x * vol


def tom(vol=1.0, f0=62):
    t = tv(0.9)
    f = f0 + 55 * np.exp(-t * 18)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 4.8)
    x += 0.3 * bp(noise(0.9), 200, 900) * np.exp(-t * 20)
    return x * vol


def clap(vol=1.0):
    t = tv(0.35)
    x = bp(noise(0.35), 1200, 7500) * (np.exp(-t * 14) + 0.6 * np.exp(-((t - 0.012) ** 2) * 9000))
    x += 0.35 * np.sin(2 * np.pi * 185 * t) * np.exp(-t * 28)
    return x * vol * 0.5


def hat(vol=1.0):
    t = tv(0.08)
    return hp(noise(0.08), 7000) * np.exp(-t * 60) * vol * 0.35


def ping(f=1700.0, d=3.0, vol=1.0):
    t = tv(d)
    fm = f * (1.0 + 0.12 * np.exp(-t * 90))
    x = np.sin(2 * np.pi * np.cumsum(fm) / SR) * np.exp(-t * 3.0)
    x += 0.28 * np.sin(2 * np.pi * f * 2.005 * t) * np.exp(-t * 6.5)
    x += 0.12 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 10)
    x *= np.minimum(1.0, t / 0.003)
    return x * vol


def boom(d=3.6, vol=1.0):
    t = tv(d)
    f = 26 + 54 * np.exp(-t * 1.6)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 1.25)
    x += 0.35 * lp(noise(d), 260) * np.exp(-t * 3.0)
    return x * vol


def braam(f=55.0, d=2.6, vol=1.0):
    x = saw(f, d, (-0.012, 0.0, 0.011, 0.5 * 0.0 + 0.007)) + 0.6 * saw(f * 2.0, d, (-0.01, 0.012)) + 0.5 * saw(f * 1.5, d, (0.0, 0.008))
    t = tv(d)
    x = lp(x, 900, 2) * np.minimum(1.0, t / 0.05) * np.exp(-t * 1.15)
    x = np.tanh(x * 2.6) * 0.55
    return x * vol


def whoosh(d=0.5, vol=1.0):
    n = int(d * SR)
    x = noise(d)
    out = np.zeros(n)
    seg = 8
    for k in range(seg):
        a, b = k * n // seg, (k + 1) * n // seg
        lo = 300 + 3200 * (k / seg) ** 2
        out[a:b] = bp(x[a:b], lo, lo * 2.2)
    return out * np.linspace(0, 1, n) ** 2 * vol


def riser(d, vol=1.0):
    n = int(d * SR)
    t = tv(d)
    x = noise(d)
    out = np.zeros(n)
    seg = 40
    for k in range(seg):
        a, b = k * n // seg, (k + 1) * n // seg
        lo = 200 * (30.0 ** (k / seg))
        out[a:b] = bp(x[a:b], lo, min(lo * 1.8, SR * 0.45))
    f = 90 * (9.0 ** (t / d))
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.5
    return (out * 0.9 + tone) * (t / d) ** 2 * vol


def pad(freqs, d, vol=1.0, bright=1400):
    x = np.zeros(int(d * SR))
    for f in freqs:
        x += saw(f, d, (-0.007, 0.0, 0.006)) / len(freqs)
    t = tv(d)
    x = lp(x, bright, 2) * (1.0 + 0.04 * np.sin(2 * np.pi * 4.8 * t))
    return x * env(len(x), 1.4, 1.6) * vol


# ------------------------------------------------------------------ the score
S = starts
# drone: always present, swells with the picture
tt = np.arange(N) / SR
droneA = lp(sum(saw(f, TOTAL + 1.5, (-0.004, 0.003)) for f in (55.0, 82.41)), 220, 2)
droneB = lp(sum(saw(f, TOTAL + 1.5, (-0.006, 0.005)) for f in (110.0, 164.8, 220.0)), 900, 2)
slow = 0.5 + 0.5 * np.sin(2 * np.pi * tt / 9.0)
gA = curve([(0, 0.0), (2.0, 0.35), (10, 0.5), (29, 0.55), (S["title"] - 0.3, 0.6), (S["title"], 0.25), (S["end"], 0.4), (TOTAL, 0.0)])
gB = curve([(0, 0.0), (S["descent"], 0.05), (S["eel"], 0.2), (S["stalker"], 0.35), (S["title"] - 0.3, 0.45), (S["title"], 0.0), (S["end"], 0.1), (TOTAL, 0.0)])
d0 = droneA[:N] * gA * 0.28 + droneB[:N] * gB * slow * 0.08
dry[0] += d0; dry[1] += d0 * 0.97
wet[0] += d0 * 0.3; wet[1] += d0 * 0.3

# sonar pings (the only melody for the first third)
for tp, f, v in [(S["open"] + 3.2, 1500, 0.9), (S["descent"] + 2.6, 1650, 0.45), (S["reveal"] + 0.3, 1800, 0.9),
                 (S["chase"] + 0.15, 1700, 0.55), (S["eel"] + 0.45, 1900, 0.9), (S["stalker"] + 0.25, 1600, 0.7),
                 (S["caldera"] + 0.3, 1750, 0.7), (S["end"] + 0.9, 1500, 0.8), (S["end"] + 2.9, 1200, 0.6)]:
    p = ping(f, 3.2, 1.0)
    pan = rng.uniform(-0.5, 0.5)
    place(dry, tp, p, 0.32 * v, pan)
    place(wet, tp, p, 0.55 * v, pan)
    for dly, g in ((0.43, 0.42), (0.87, 0.22), (1.3, 0.1)):
        place(dry, tp + dly, lp(p, 3500), 0.32 * v * g, -pan)

# heartbeat pulse builds under the dive, then drives
def hits(t0, t1, step, fn, vol_a, vol_b, offset=0.0, bus=dry, gain=1.0):
    tcur = t0 + offset
    while tcur < t1 - 1e-6:
        k = (tcur - t0) / max(t1 - t0, 1e-6)
        place(bus, tcur, fn(vol_a + (vol_b - vol_a) * k), gain)
        tcur += step

hits(S["descent"], S["eel"], 2.0, kick, 0.28, 0.4)
hits(S["eel"], S["silent"] + 3.5 - 0.0, 1.0, kick, 0.45, 0.65)
hits(S["silent"] + 3.5, S["stalker"], 0.5, kick, 0.55, 0.8)
MAIN = S["stalker"]
hits(MAIN, S["title"] - 0.5, BEAT, kick, 0.95, 1.0)
hits(MAIN, S["title"] - 0.5, 2 * BEAT, lambda v: tom(v, 58), 0.9, 1.0, offset=BEAT)
hits(MAIN, S["title"] - 0.5, 2 * BEAT, clap, 0.8, 1.0, offset=BEAT, gain=0.8)
hits(MAIN + 2.0, S["title"] - 0.5, BEAT / 2, hat, 0.6, 1.0, offset=BEAT / 4)
for k, tt0 in enumerate(np.arange(S["eel"], MAIN, 4.0)):
    place(dry, tt0, tom(0.5, 52), 0.7)

# chords: Am - F - C - G, one per 4 s from the first heartbeat on
chords = [[110.0, 130.8, 164.8], [87.3, 110.0, 130.8], [130.8, 164.8, 196.0], [98.0, 123.5, 146.8]]
roots = [55.0, 43.65, 65.41, 49.0]
tc, ci = S["descent"], 0
while tc < S["title"] - 0.2:
    pv = np.interp(tc, [S["descent"], S["eel"], MAIN, S["title"]], [0.12, 0.22, 0.32, 0.4])
    pd = pad(chords[ci % 4], 5.6, pv, 1100 if tc < MAIN else 1800)
    place(dry, tc, pd, 1.0, -0.3 if ci % 2 else 0.3)
    place(wet, tc, pd, 0.6)
    # bass pulse from the eel on
    if tc >= S["eel"]:
        r = roots[ci % 4]
        n8 = 0.5 if tc >= MAIN else 1.0
        tb = tc
        while tb < min(tc + 4.0, S["title"] - 0.5):
            b = lp(saw(r, 0.42, (-0.003, 0.003)), 380) * env(int(0.42 * SR), 0.01, 0.1)
            b = np.tanh(b * (1.5 if tb < MAIN else 3.0))
            place(dry, tb, b, 0.5 if tb < MAIN else 0.65)
            tb += n8
    tc += 4.0
    ci += 1

# impacts on the cuts, and a whoosh into each one
for sid, v in [("reveal", 0.5), ("chase", 0.4), ("eel", 0.55), ("silent", 0.4), ("jelly", 0.7), ("stalker", 0.9),
               ("claw", 0.7), ("caldera", 0.8), ("glass", 0.8), ("hatch", 0.8), ("surface", 0.7)]:
    c = S[sid]
    place(dry, c, boom(1.8, 1.0), 0.45 * v)
    place(wet, c, boom(1.8, 1.0), 0.2 * v)
    place(dry, c - 0.5, whoosh(0.5, 1.0), 0.18 * v)
    place(wet, c - 0.5, whoosh(0.5, 1.0), 0.18 * v)
place(dry, S["stalker"], braam(55.0, 2.4, 1.0), 0.55)
place(wet, S["stalker"], braam(55.0, 2.4, 1.0), 0.3)
for sid in ("claw", "glass", "surface"):
    place(dry, S[sid], braam(55.0 if sid != "glass" else 43.65, 1.8, 1.0), 0.42)

# the build into the title, the drop, the hit
place(dry, S["title"] - 4.0, riser(4.0, 1.0), 0.55)
place(wet, S["title"] - 4.0, riser(4.0, 1.0), 0.45)
for k in range(8):
    place(dry, S["title"] - 2.0 + k * 0.25, tom(0.8, 70), 0.5)
place(dry, S["title"], boom(5.0, 1.0), 1.0)
place(wet, S["title"], boom(5.0, 1.0), 0.4)
for f0, g in ((55.0, 0.9), (110.0, 0.5), (82.4, 0.5)):
    b = braam(f0, 3.6, 1.0)
    place(dry, S["title"], b, 0.6 * g)
    place(wet, S["title"], b, 0.5 * g)
place(dry, S["title"], np.tanh(hp(noise(3.0), 3000) * np.exp(-tv(3.0) * 1.6) * 2) * 0.35, 0.5)
place(wet, S["title"], hp(noise(3.0), 3000) * np.exp(-tv(3.0) * 1.6), 0.4)

# title and end card: open, bright chord that settles
for ch, tt0, v in (([87.3, 130.8, 174.6, 261.6], S["title"] + 0.3, 0.38), ([110.0, 164.8, 220.0, 329.6], S["end"] - 0.2, 0.3)):
    p_ = pad(ch, 6.0, v, 2600)
    place(dry, tt0, p_, 1.0)
    place(wet, tt0, p_, 0.8)
place(dry, S["title"], ping(2100, 4.0, 1.0), 0.35)
place(wet, S["title"], ping(2100, 4.0, 1.0), 0.6)

# reverb on the wet bus
ir_n = int(2.8 * SR)
tir = np.arange(ir_n) / SR
irs = [rng.standard_normal(ir_n) * np.exp(-tir * 2.3) * np.minimum(1.0, tir / 0.02) for _ in range(2)]
irs = [lp(i, 7000) for i in irs]
wl = signal.fftconvolve(wet[0], irs[0])[:N] * 0.05
wr = signal.fftconvolve(wet[1], irs[1])[:N] * 0.05
mix = np.stack([dry[0] + wl, dry[1] + wr])

# master
mix = np.stack([hp(mix[0], 28), hp(mix[1], 28)])
mix = np.tanh(mix * 0.9)
fade = np.ones(N)
nf = int(1.6 * SR)
end_i = int(TOTAL * SR)
fade[end_i - nf : end_i] = np.linspace(1, 0, nf)
fade[end_i:] = 0.0
fade[: int(0.05 * SR)] = np.linspace(0, 1, int(0.05 * SR))
mix *= fade
peak = np.abs(mix).max()
mix *= 0.89 / max(peak, 1e-9)
pcm = (mix[:, : int(TOTAL * SR)].T * 32767).astype(np.int16)
out = os.path.join(root, "media", "trailer_music.wav")
os.makedirs(os.path.dirname(out), exist_ok=True)
with wave.open(out, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
rms = np.sqrt((mix[:, : int(TOTAL * SR)] ** 2).mean())
print("trailer length %.2f s, peak %.2f, rms %.3f ->" % (TOTAL, np.abs(mix).max(), rms), out)
# loudness by section, as a sanity check against the picture
for sid in ("open", "descent", "eel", "stalker", "caldera", "surface", "title", "end"):
    a = int(S[sid] * SR); b = int(min(S[sid] + 2.5, TOTAL) * SR)
    print("%-8s %5.1fs  rms %.3f" % (sid, S[sid], np.sqrt((mix[:, a:b] ** 2).mean())))
