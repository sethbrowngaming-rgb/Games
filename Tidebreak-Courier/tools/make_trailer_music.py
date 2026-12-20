"""Synthesizes the trailer score (no samples, no external assets): build/trailer_music.wav, 48 kHz stereo, ~68 s.

Sections are cut to the trailer plan in scripts/film.gd (96 BPM, 2.5 s bars):
  0.0  intro   plucked sea-shanty arpeggio over a soft pad (harbor, trim)
 10.0  build   percussion enters, strings swell (bow, side)
 22.5  drive   key lift, full drums and bass (gale, squalls, wreck)
 40.0  bridge  open and warm (fog, docking, lighthouse)
 52.5  finale  triumphant, then a long ring-out under the end card
"""
import os, sys, wave
import numpy as np

SR = 48000
BPM = 96.0
BAR = 4 * 60.0 / BPM            # 2.5 s
BEAT = 60.0 / BPM
TOTAL = 68.0
N = int(TOTAL * SR)
rng = np.random.default_rng(2026)

def mtof(m):
    return 440.0 * 2.0 ** ((np.asarray(m, dtype=np.float64) - 69.0) / 12.0)

def tvec(dur):
    return np.arange(int(dur * SR)) / SR

def add(buf, start, sig, gain=1.0, pan=0.0):
    i = int(start * SR)
    if i >= buf.shape[0] or i < 0:
        return
    sig = sig[: buf.shape[0] - i]
    l = gain * (1.0 - max(pan, 0.0))
    r = gain * (1.0 + min(pan, 0.0))
    buf[i:i + len(sig), 0] += sig * l
    buf[i:i + len(sig), 1] += sig * r

def pluck(freq, dur=1.4, bright=1.0):
    t = tvec(dur)
    out = np.zeros_like(t)
    for k in range(1, 9):
        f = freq * k
        if f > 9000:
            break
        amp = (1.0 / k ** 1.3) * (bright if k > 1 else 1.0)
        out += amp * np.sin(2 * np.pi * f * t) * np.exp(-t * (3.0 + 2.6 * k))
    out *= np.minimum(t / 0.004, 1.0)
    return out

def bell(freq, dur=3.0):
    t = tvec(dur)
    out = np.zeros_like(t)
    for ratio, amp, dec in [(1.0, 1.0, 1.3), (2.0, 0.45, 1.9), (2.76, 0.3, 2.6), (4.07, 0.18, 3.4), (5.4, 0.1, 4.5)]:
        out += amp * np.sin(2 * np.pi * freq * ratio * t) * np.exp(-t * dec)
    return out * np.minimum(t / 0.003, 1.0)

def pad(freqs, dur, att=0.9, rel=1.2, vib=0.0):
    t = tvec(dur)
    out = np.zeros_like(t)
    for f in freqs:
        for det in (-0.004, 0.0, 0.004):
            ff = f * (1.0 + det)
            ph = 2 * np.pi * ff * t + (vib * np.sin(2 * np.pi * 5.1 * t) if vib else 0.0)
            for k in range(1, 7):
                if ff * k > 7000:
                    break
                out += (1.0 / k ** 1.5) * np.sin(ph * k + det * 40.0)
    env = np.minimum(t / att, 1.0) * np.minimum((dur - t) / rel, 1.0)
    return out * np.clip(env, 0.0, 1.0) / (len(freqs) * 3.0)

def bass(freq, dur):
    t = tvec(dur)
    out = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(4 * np.pi * freq * t) + 0.12 * np.sin(6 * np.pi * freq * t)
    env = np.minimum(t / 0.01, 1.0) * np.exp(-t * 1.4) * np.minimum((dur - t) / 0.05, 1.0)
    return out * np.clip(env, 0.0, 1.0)

def kick(dur=0.45):
    t = tvec(dur)
    f = 48.0 + 120.0 * np.exp(-t * 28.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t * 9.0) * np.minimum(t / 0.002, 1.0)

def taiko(dur=1.6):
    t = tvec(dur)
    f = 58.0 + 70.0 * np.exp(-t * 14.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t * 3.2)
    skin = rng.standard_normal(len(t)) * np.exp(-t * 55.0) * 0.25
    return (body + skin) * np.minimum(t / 0.002, 1.0)

def snare(dur=0.3):
    t = tvec(dur)
    n = rng.standard_normal(len(t))
    n = n - np.concatenate([[0.0], n[:-1]]) * 0.55
    tone = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 28.0)
    return (n * np.exp(-t * 17.0) * 0.8 + tone * 0.5) * np.minimum(t / 0.001, 1.0)

def hat(dur=0.09):
    t = tvec(dur)
    n = rng.standard_normal(len(t))
    n = n - np.concatenate([[0.0], n[:-1]])
    return n * np.exp(-t * 60.0)

def shaker(dur=0.12):
    t = tvec(dur)
    n = rng.standard_normal(len(t))
    n = n - np.concatenate([[0.0], n[:-1]]) * 0.9
    return n * np.exp(-t * 38.0) * np.minimum(t / 0.01, 1.0)

def riser(dur, f0=200.0, f1=2400.0):
    t = tvec(dur)
    n = rng.standard_normal(len(t))
    k = int(SR / 900)
    smooth = np.convolve(n, np.ones(k) / k, mode="same")      # dark noise
    f = f0 * (f1 / f0) ** (t / dur)
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR)
    env = (t / dur) ** 2.2
    return (smooth * 3.0 * 0.6 + tone * 0.35) * env

def reverb(x, length=2.2, wet=0.28, decay=3.2):
    n = int(length * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-t * decay)
        ir[: int(0.012 * SR)] *= np.linspace(0.0, 1.0, int(0.012 * SR))
        k = int(SR / 5000)
        ir = np.convolve(ir, np.ones(k) / k, mode="same")
        size = 1 << int(np.ceil(np.log2(len(x) + n)))
        y = np.fft.irfft(np.fft.rfft(x[:, ch], size) * np.fft.rfft(ir, size), size)[: len(x)]
        out[:, ch] = y
    out *= np.max(np.abs(x)) / (np.max(np.abs(out)) + 1e-9)
    return x * (1.0 - wet * 0.5) + out * wet

# ---------------------------------------------------------------- score
D2, E2, F2, G2, A2, B2, C3 = 38, 40, 41, 43, 45, 47, 48
# (bar start second, section, chord (midi triad), bass root)
def tri(root, minor=True, add9=False):
    third = 3 if minor else 4
    n = [root, root + third, root + 7]
    if add9:
        n.append(root + 14)
    return n

sections = [
    # name,    start bar, bars, chords
    ("intro", 0, 4, [(50, True), (46, False), (53, False), (48, False)]),                                # Dm Bb F C
    ("build", 4, 5, [(50, True), (46, False), (53, False), (48, False), (50, True)]),                    # Dm Bb F C Dm
    ("drive", 9, 7, [(52, True), (48, False), (43, False), (50, False), (52, True), (48, False), (50, False)]),   # Em C G D Em C D
    ("bridge", 16, 5, [(43, False), (50, False), (52, True), (48, False), (43, False)]),                  # G D Em C G
    ("finale", 21, 6, [(50, False), (45, False), (47, True), (43, False), (50, False), (50, False)]),     # D A Bm G D D
]

mix = np.zeros((N, 2))
drums = np.zeros((N, 2))
music = np.zeros((N, 2))

for name, b0, nb, chords in sections:
    for bi in range(nb):
        root, minor = chords[bi]
        t0 = (b0 + bi) * BAR
        tri_notes = [root + 12 + x for x in tri(0, minor)]               # triad up an octave
        bassf = float(mtof(root - 12))
        notes_up = tri(root + 12, minor, add9=(name in ("bridge", "finale")))
        # pad / strings
        padgain = {"intro": 0.30, "build": 0.40, "drive": 0.38, "bridge": 0.52, "finale": 0.56}[name]
        add(music, t0, pad(mtof([n - 12 for n in tri(root + 12, minor)] + [root + 24]), BAR + 0.9, att=0.7, rel=1.0, vib=(0.6 if name in ("bridge", "finale") else 0.0)), padgain)
        # arpeggio (eighths) - pluck
        pat = [0, 1, 2, 1, 0, 1, 2, 3] if name in ("intro", "build") else [0, 2, 1, 2, 0, 2, 1, 3]
        arp = tri(root + 12, minor, add9=True)
        arp = [arp[0], arp[1], arp[2], arp[3] if len(arp) > 3 else arp[0] + 12]
        again = {"intro": 0.46, "build": 0.42, "drive": 0.34, "bridge": 0.30, "finale": 0.30}[name]
        for e in range(8):
            nt = arp[pat[e]] + (12 if name in ("bridge", "finale") and e % 4 == 0 else 0)
            tt = t0 + e * BEAT / 2
            add(music, tt, pluck(float(mtof(nt)), 1.3, 1.0), again * (1.0 if e % 2 == 0 else 0.72), pan=(-0.28 if e % 2 else 0.28))
        # bass
        if name != "intro":
            for q in range(4):
                if name in ("drive", "finale"):
                    add(music, t0 + q * BEAT, bass(bassf, BEAT * 0.95), 0.44)
                    add(music, t0 + q * BEAT + BEAT / 2, bass(bassf * (1.5 if q % 2 else 1.0), BEAT * 0.4), 0.22)
                elif q in (0, 2):
                    add(music, t0 + q * BEAT, bass(bassf, BEAT * 1.9), 0.4)
        else:
            add(music, t0, bass(bassf, BAR * 0.98), 0.28)
        # bell accents
        if name in ("bridge", "finale") and bi % 2 == 0:
            add(music, t0 + 0.0, bell(float(mtof(notes_up[0] + 12)), 3.2), 0.18, pan=0.35)
            add(music, t0 + BEAT * 2.5, bell(float(mtof(notes_up[2] + 12)), 3.0), 0.14, pan=-0.35)
        # drums
        if name == "build":
            for q in range(4):
                add(drums, t0 + q * BEAT, kick(), 0.5 if q in (0, 2) else 0.26)
            for e in range(8):
                add(drums, t0 + e * BEAT / 2, shaker(), 0.14)
            if bi >= 2:
                for q in (1, 3):
                    add(drums, t0 + q * BEAT, snare(), 0.26)
        elif name in ("drive", "finale"):
            g = 1.0 if name == "drive" else 0.9
            for q in range(4):
                add(drums, t0 + q * BEAT, kick(), 0.78 * g)
            for q in (1, 3):
                add(drums, t0 + q * BEAT, snare(), 0.50 * g)
            for e in range(8):
                add(drums, t0 + e * BEAT / 2, hat(), 0.12 * (1.0 if e % 2 else 0.7))
            add(drums, t0 + BEAT * 3.5, kick(), 0.4 * g)
            if bi % 2 == 1:
                add(drums, t0 + BEAT * 2.75, snare(), 0.22)
                add(drums, t0 + BEAT * 3.25, snare(), 0.26)
        elif name == "bridge":
            for q in (0, 2):
                add(drums, t0 + q * BEAT, kick(), 0.34)
            for e in range(8):
                add(drums, t0 + e * BEAT / 2, shaker(), 0.07)

# section hits and risers
add(drums, 10.0, taiko(), 0.9)
add(music, 10.0 - 2.4, riser(2.4), 0.22)
add(drums, 22.5, taiko(), 1.1)
add(music, 22.5 - 2.5, riser(2.5), 0.30)
add(drums, 40.0, taiko(), 0.6)
add(music, 40.0 - 2.5, riser(2.5, 300.0, 1800.0), 0.18)
add(drums, 52.5, taiko(), 1.1)
add(music, 52.5 - 2.5, riser(2.5, 220.0, 3200.0), 0.32)
# end: big chord + long bell
add(drums, 63.0, taiko(2.8), 1.0)
add(music, 63.0, pad(mtof([50 - 12, 50, 57, 62, 66, 69]), 5.0, att=0.15, rel=3.2, vib=0.5), 0.8)
add(music, 63.0, bell(float(mtof(74)), 4.5), 0.34, pan=0.2)
add(music, 63.5, bell(float(mtof(81)), 4.0), 0.22, pan=-0.3)
add(music, 63.0, bass(float(mtof(38)), 3.0), 0.5)

# sidechain-ish ducking of the music by the kick for punch in the loud sections
duck = np.ones(N)
for name, b0, nb, chords in sections:
    if name in ("drive", "finale"):
        for bi in range(nb):
            for q in range(4):
                s = int(((b0 + bi) * BAR + q * BEAT) * SR)
                L = int(0.16 * SR)
                if s + L < N:
                    duck[s:s + L] *= 1.0 - 0.22 * np.exp(-np.arange(L) / (0.05 * SR))
music *= duck[:, None]

mix = music + drums
mix = reverb(mix, wet=0.30)

# gentle soft clip + master
mix = np.tanh(mix * 1.15) / np.tanh(1.15)
t = np.arange(N) / SR
mix *= np.minimum(t / 0.6, 1.0)[:, None]
mix *= np.clip((TOTAL - t) / 2.2, 0.0, 1.0)[:, None]
peak = np.max(np.abs(mix))
mix = mix / peak * 0.89

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "build", "trailer_music.wav")
if len(sys.argv) > 1:
    out = sys.argv[1]
os.makedirs(os.path.dirname(out), exist_ok=True)
pcm = (mix * 32767.0).astype("<i2")
with wave.open(out, "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print("wrote", out, "%.1f s" % TOTAL, "peak %.3f" % (np.max(np.abs(mix))))
