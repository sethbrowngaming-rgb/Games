"""Synthesizes every sound effect and loop: assets/sfx/*.ogg. No samples.
  python tools/make_sfx.py"""
import shutil, os, subprocess
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from scipy.signal import butter, sosfilt
from scipy.io import wavfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FF = shutil.which("ffmpeg") or "ffmpeg"
OUT = os.path.join(ROOT, "assets", "sfx"); TMP = os.path.join(ROOT, "build", "sfx_raw")
os.makedirs(OUT, exist_ok=True); os.makedirs(TMP, exist_ok=True)
SR = 44100
R = np.random.default_rng(74)
def T(d): return np.arange(int(d * SR)) / SR
def N(d): return R.standard_normal(int(d * SR))
def flt(x, kind, f, o=2): return sosfilt(butter(o, f, kind, fs=SR, output="sos"), x)
def sin(f, t): return np.sin(2 * np.pi * f * t)
def loop(x, x_s=1.0):                    # crossfade the tail into the head
    n = int(x_s * SR); w = np.linspace(0, 1, n); y = x[:-n].copy()
    y[:n] = y[:n] * np.sqrt(w) + x[-n:] * np.sqrt(1 - w); return y
def slowmod(d, rate, lo, hi):
    k = int(d * rate) + 3; return np.interp(T(d) * rate, np.arange(k), R.uniform(lo, hi, k))
def hit(d, f, dec, nz=.5, nf=2500, ndec=80):
    t = T(d); return sin(f, t) * np.exp(-t * dec) + nz * flt(N(d), "highpass", nf) * np.exp(-t * ndec)
def at(tot, items):
    o = np.zeros(int(tot * SR))
    for s, x in items:
        i = int(s * SR); x = x[:len(o) - i]; o[i:i + len(x)] += x
    return o
S = {}
def wind(d, base, bw):
    n = N(d); lo = flt(n, "bandpass", [base, base * bw]); hi = flt(n, "bandpass", [base * 3, base * 3.6])
    return lo * slowmod(d, .5, .3, 1) + hi * slowmod(d, .35, 0, .5) ** 2 * 3
S["wind_loop"] = (loop(wind(17, 160, 3)), .5)
S["linewind_loop"] = (loop(wind(11, 420, 2.4) * slowmod(11, 1.6, .5, 1)), .5)
t = T(9)
gen = sum(sin(27.5 * k, t) / k ** .8 for k in (1, 2, 3, 4, 6, 8)) * (1 + .35 * np.sign(sin(13.75, t)) * .3)
S["generator_loop"] = (loop(flt(gen, "lowpass", 420) + .25 * flt(N(9), "bandpass", [90, 400]) * (1 + .6 * sin(13.75, t))), .5)
cr = (R.random(int(9 * SR)) > .9993) * R.uniform(-9, 9, int(9 * SR))
S["static_loop"] = (loop(flt(N(9), "bandpass", [700, 5200]) * slowmod(9, 5, .5, 1) + flt(cr, "bandpass", [900, 6000]) * 2), .5)
S["heater_loop"] = (loop(flt(N(7), "bandpass", [180, 900]) + .5 * sin(120, T(7))), .4)
ring = sin(1050, T(.55)) * np.sign(sin(22, T(.55))).clip(0) * .5 + .3 * sin(2100, T(.55)) * np.sign(sin(22, T(.55))).clip(0)
S["ring"] = (ring * np.exp(-T(.55) * 2), .45)
S["plug_in"] = (at(.4, [(0, hit(.2, 240, 40)), (.05, hit(.3, 1900, 60, .7)), (.055, hit(.3, 130, 25))]), .8)
S["plug_out"] = (at(.3, [(0, hit(.2, 1500, 80, .8)), (.03, hit(.2, 300, 50))]), .6)
S["switch"] = (at(.2, [(0, hit(.1, 2300, 120, .9)), (.03, hit(.15, 600, 70))]), .6)
S["button"] = (at(.16, [(0, hit(.1, 900, 90)), (.04, hit(.1, 1700, 140))]), .45)
S["lever"] = (at(.9, [(0, hit(.3, 180, 18, .6)), (.09, hit(.7, 74, 7, .9, 1500, 30)), (.1, hit(.6, 510, 14, .2))]), .95)
S["breaker"] = (at(.7, [(0, hit(.4, 110, 14, 1, 1200, 40)), (.02, hit(.3, 860, 40))]), .95)
S["power_down"] = (sin(1, np.cumsum(220 * np.exp(-T(1.8) * 1.7) + 20) / SR) * np.exp(-T(1.8) * 1.3) + at(1.8, [(0, hit(.5, 90, 10, 1, 900, 30))]), .9)
S["power_up"] = (sin(1, np.cumsum(30 + 140 * (1 - np.exp(-T(1.6) * 2.2))) / SR) * np.minimum(T(1.6) * 3, 1) * np.clip((1.6 - T(1.6)) * 2, 0, 1), .6)
b = np.sign(sin(118, T(4))) * (.6 + .4 * np.sign(sin(17, T(4)))) * slowmod(4, 6, .4, 1)
S["buzz_loop"] = (loop(flt(b, "bandpass", [100, 3500]), .3), .5)
S["heart"] = (at(.5, [(0, sin(58, T(.18)) * np.exp(-T(.18) * 22)), (.16, .7 * sin(50, T(.2)) * np.exp(-T(.2) * 24))]), .9)
S["short"] = (at(1, [(x, hit(.2, 200, 30, 1.3, 1800, 25)) for x in (0, .07, .11, .22, .3)]), .9)
kn = lambda g: g * (hit(.4, 82, 18, .3, 700, 60) + .5 * hit(.4, 165, 26))
S["knock"] = (at(2.2, [(0, kn(1)), (.55, kn(.9)), (1.1, kn(1.1))]), .95)
S["knock_one"] = (at(.8, [(0, kn(1))]), .8)
rt = at(1.6, [(x, hit(.1, R.uniform(1200, 2600), 60, .8) * R.uniform(.4, 1)) for x in np.sort(R.uniform(0, 1.3, 26))])
S["rattle"] = (rt, .7)
S["ice"] = (at(1.4, [(x, hit(.25, R.uniform(1800, 5200), 35, .9, 4000, 70) * R.uniform(.3, 1)) for x in np.sort(R.uniform(0, 1.0, 34))]), .7)
S["chip"] = (at(.4, [(0, hit(.2, 3200, 45, 1, 4000, 60)), (.05, hit(.2, 2300, 55))]), .7)
S["flare"] = (at(3.2, [(0, hit(.4, 120, 9, 1.5, 600, 12))]) + flt(N(3.2), "bandpass", [1500, 7000]) * np.minimum(T(3.2) * 6, 1) * np.exp(-T(3.2) * .8) * .8, .8)
S["tape_loop"] = (loop(flt(N(3), "bandpass", [300, 1400]) * .4 + .3 * sin(96, T(3)) * (1 + .4 * sin(6, T(3))), .3), .35)
S["paper"] = (flt(N(.45), "bandpass", [1400, 8000]) * slowmod(.45, 24, 0, 1) * np.sin(np.pi * T(.45) / .45), .4)
S["tick"] = (hit(.06, 2600, 160, .4), .25)
S["dread"] = (sum(sin(f, T(4.5)) for f in (41, 43.6, 61.7, 87.1)) * np.minimum(T(4.5) * 4, 1) * np.exp(-T(4.5) * .9) + .3 * flt(N(4.5), "lowpass", 220) * np.exp(-T(4.5)), .9)
ch = lambda f, d=3.5: sum(a * sin(f * r, T(d)) * np.exp(-T(d) * k) for r, a, k in ((1, 1, 1.2), (2, .4, 2), (2.76, .2, 3)))
S["dawn"] = (at(6, [(i * .32, ch(f)) for i, f in enumerate((261.6, 329.6, 392, 493.9, 587.3))]), .6)
S["cash"] = (at(1.2, [(0, hit(.1, 1200, 70)), (.1, ch(1568, 1.0) * .6), (.16, ch(2093, 1.0) * .5)]), .5)
S["stamp"] = (at(.5, [(0, hit(.4, 95, 20, .6, 700, 50))]), .8)
# The Drift: a soft hum plus tapping. The tapping is Morse for HAL.
d = 13; t = T(d); vib = 1 + .012 * sin(4.3, t) + .01 * sin(.7, t)
ph = np.cumsum(196 * vib) / SR
hum = sum(np.sin(2 * np.pi * ph * k) * a for k, a in ((1, 1), (2, .25), (3, .12))) * (.55 + .45 * sin(.23, t))
taps, x = [], .5
for ltr in ("....", ".-", ".-..", "....", ".-", ".-.."):
    for c in ltr:
        ln = .1 if c == "." else .3
        taps.append((x, at(ln + .05, [(0, sin(690, T(ln)) * .8), (0, hit(.05, 1500, 90, .5))]))); x += ln + .13
    x += .42
S["drift_loop"] = (flt(hum * .45 + at(d, taps), "bandpass", [150, 3000]), .6)
# The Static Choir: vowel-shaped voices smeared through static.
d = 12; t = T(d); o = np.zeros(len(t))
for f in (146.8, 174.6, 220, 233.1, 293.7, 440):
    p = np.cumsum(f * (1 + .008 * sin(R.uniform(4, 6), t + R.random()) + .004 * slowmod(d, 2, -1, 1))) / SR
    v = sum(np.sin(2 * np.pi * p * k) / k for k in range(1, 14))
    o += (flt(v, "bandpass", [520, 900]) + .5 * flt(v, "bandpass", [1000, 1300])) * slowmod(d, .6, .2, 1)
S["choir_loop"] = (loop(o / np.max(np.abs(o)) + .18 * flt(N(d), "bandpass", [700, 5000]) * slowmod(d, 7, .1, 1)), .6)
# Night bed: a low drone with a slow, lonely electric-piano figure.
d = 49; t = T(d); o = sum(sin(f, t) * slowmod(d, .2, .2, 1) for f in (55, 82.4, 110.3, 164.8)) * .22
def ep(f, dd=6): q = T(dd); return (sin(f, q) + .35 * np.sin(2 * np.pi * 2 * f * q + 1.2 * sin(f, q) * np.exp(-q * 3))) * np.exp(-q * .8) * np.minimum(q * 200, 1) * (1 + .15 * sin(4.5, q))
for i, m in enumerate((57, 64, 60, 59, 52, 60, 57, 65, 64, 60, 59, 56)):
    o += at(d, [(i * 4.0, ep(440 * 2 ** ((m - 69) / 12)) * .33)])
S["night_loop"] = (loop(o), .5)
def out(kv):
    n, (x, g) = kv; x = x / (np.max(np.abs(x)) + 1e-9) * g
    if not n.endswith("_loop"): x[-300:] *= np.linspace(1, 0, 300)
    p = os.path.join(TMP, n + ".wav"); wavfile.write(p, SR, (x * 32000).astype(np.int16))
    subprocess.run([FF, "-y", "-loglevel", "error", "-i", p, "-c:a", "libvorbis", "-q:a", "4", os.path.join(OUT, n + ".ogg")], check=True)
with ThreadPoolExecutor(6) as ex: list(ex.map(out, S.items()))
print(len(S), "sounds")
