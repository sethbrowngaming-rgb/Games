"""Trailer score, synthesized: build/trailer_music.wav. Cues follow build/raw/beats_trailer.json so hits land on the cuts.
A heartbeat, a detuned drone, a cracked music-box figure, and it stops dead before the last voice."""
import json, os
import numpy as np
from scipy.signal import butter, sosfilt, fftconvolve
from scipy.io import wavfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); SR = 48000; rng = np.random.default_rng(12)
B = json.load(open(os.path.join(R, "build", "raw", "beats_trailer.json"))); T0 = {b["id"]: b["t0"] for b in B["beats"]}; END = B["end"]
N = int((END + .5) * SR); L = np.zeros(N); Rr = np.zeros(N); wet = np.zeros(N)
def t(d): return np.arange(int(d * SR)) / SR
def f(m): return 440 * 2 ** ((m - 69) / 12)
def flt(x, k, c, o=2): return sosfilt(butter(o, c, k, fs=SR, output="sos"), x)
def add(at, x, g=1.0, pan=0.0, rev=.3):
    i = int(at * SR)
    if i < 0 or i >= N: return
    x = x[:N - i] * g; L[i:i + len(x)] += x * (1 - max(pan, 0)); Rr[i:i + len(x)] += x * (1 + min(pan, 0)); wet[i:i + len(x)] += x * rev
def box(m, d=3.0): q = t(d); return sum(a * np.sin(2 * np.pi * f(m) * r * q) * np.exp(-q * k) for r, a, k in ((1, 1, 1.6), (2.01, .35, 2.6), (3.9, .25, 5), (6.8, .1, 9))) * np.minimum(q * 400, 1)
def boom(d=3.5): q = t(d); p = np.cumsum(34 + 70 * np.exp(-q * 9)) / SR; return np.sin(2 * np.pi * p) * np.exp(-q * 1.5) + .35 * flt(rng.standard_normal(len(q)), "lowpass", 500) * np.exp(-q * 5)
def heart(g=1): q = t(.5); a = np.sin(2 * np.pi * 56 * q) * np.exp(-q * 18); b = np.roll(a, int(.17 * SR)); b[:int(.17 * SR)] = 0; return g * (a + .7 * b)
def drone(m, d, det=.006, br=700):
    q = t(d); o = np.zeros(len(q))
    for dd in (-det, 0, det * 1.4):
        ph = 2 * np.pi * f(m) * (1 + dd) * q
        for k in range(1, 12): o += np.sin(ph * k + dd * 900 * k) / k ** 1.25
    return flt(o / 6, "lowpass", br) * np.minimum(q / 1.2, 1) * np.minimum((d - q) / .8, 1).clip(0)
def riser(d): q = t(d); n = flt(rng.standard_normal(len(q)), "bandpass", [500, 4000]); p = np.cumsum(180 * 2 ** (q / d * 2.6)) / SR; return (n * .8 + .5 * np.sin(2 * np.pi * p) + .4 * np.sin(2 * np.pi * p * 1.06)) * (q / d) ** 2.5
def scrape(d=1.6): q = t(d); return flt(sum(np.sin(2 * np.pi * x * q + 3 * np.sin(2 * np.pi * 7 * q)) for x in (1244, 1318, 1397, 1481)), "highpass", 900) * np.exp(-q * 2.2) * np.minimum(q * 60, 1) * .3
def tick(): q = t(.05); return flt(rng.standard_normal(len(q)), "highpass", 4000) * np.exp(-q * 120)
# wind bed under everything
n = flt(rng.standard_normal(N), "bandpass", [180, 620]); m = np.interp(np.arange(N) / SR, np.arange(0, END + 4, 1.7), rng.uniform(.3, 1, len(np.arange(0, END + 4, 1.7))))
add(0, n * m, .20, rev=.1)
quiet = T0["hal"]
tune = [69, 72, 76, 75, 72, 68, 69, 64]
for i in range(int((T0["cole"]) / 1.25)): add(1.0 + i * 1.25, box(tune[i % 8] + 12), .26, (-.3, .3)[i % 2], .6)
add(0, drone(33, T0["cole"] + 1), .5); add(T0["ring"], drone(45, T0["cole"] - T0["ring"] + .5, br=500), .3)
sect = [("cole", 32), ("compass", 31), ("tape", 29), ("lever", 32), ("heat", 33), ("choir", 34), ("blackout", 27), ("figure", 26), ("door", 25)]
for i, (k, m) in enumerate(sect):
    e = T0[sect[i + 1][0]] if i + 1 < len(sect) else quiet
    d = e - T0[k]; add(T0[k], boom(), .85); add(T0[k], drone(m, d + .6, .009, 600 + 130 * i), .55); add(T0[k], drone(m + 13, d + .6, .012, 500 + 160 * i), .16 + .02 * i)
    if i % 2: add(T0[k], scrape(), .5, .3, .7)
for k in ("ring", "drag", "map"): add(T0[k], boom(2), .5)
x = T0["cole"]; bpm = 66
while x < quiet - .3:
    add(x, heart(), .9, rev=.05); u = (x - T0["cole"]) / (quiet - T0["cole"]); 
    if u > .28:
        for q in range(4): add(x + q * 15 / bpm, tick(), .10 + .12 * u, (-.5, .5)[q % 2], .15)
    x += 60 / bpm; bpm = 66 + 74 * u
for i in range(6): add(T0["tape"] + .4 + i * .95, box(tune[i] + 7, 2.4)[::-1], .22, rev=.8)
add(T0["choir"] - 2, riser(T0["blackout"] - T0["choir"] + 2), .5); add(T0["blackout"], boom(4.5), 1.1)
q = t(quiet - T0["figure"]); ch = sum(np.sin(2 * np.pi * np.cumsum(f(m) * (1 + .007 * np.sin(2 * np.pi * v * q))) / SR) for m, v in ((57, 4.4), (58, 5.1), (63, 4.8), (64, 5.6), (69, 4.1))) / 5
add(T0["figure"], flt(ch, "bandpass", [400, 1600]) * (q / q[-1]) ** 1.3, .9, rev=.7); add(quiet - 3.2, riser(3.2), .75)
fade = np.ones(N); a = int(quiet * SR); fade[a:a + int(.05 * SR)] = np.linspace(1, 0, int(.05 * SR)); fade[a + int(.05 * SR):] = 0
L *= fade; Rr *= fade; wet *= fade
for i in range(4): add(quiet + 1.2 + i * 1.35, heart(), .75 - .1 * i, rev=.05)       # alone with him
add(quiet + .2, drone(21, 6.2, .004, 260), .35)
add(T0["end"] + .2, boom(5), 1.1); add(T0["end"] + .2, drone(33, END - T0["end"]), .4)
for i, m in enumerate((69, 72, 76, 75, 68)): add(T0["end"] + .5 + i * .95, box(m + 12, 4), .30, (-.3, .3)[i % 2], .7)
ir = rng.standard_normal((int(3 * SR), 2)) * np.exp(-t(3) * 2.1)[:, None]; ir /= np.sqrt((ir ** 2).sum(0))
out = np.stack([L + .55 * fftconvolve(wet, ir[:, 0])[:N], Rr + .55 * fftconvolve(wet, ir[:, 1])[:N]], 1)
out = np.tanh(out / np.percentile(np.abs(out), 99.7) * .8); e = int(1.5 * SR); out[-e:] *= np.linspace(1, 0, e)[:, None]
wavfile.write(os.path.join(R, "build", "trailer_music.wav"), SR, (out * 30000).astype(np.int16)); print("music", round(N / SR, 1), "s")
