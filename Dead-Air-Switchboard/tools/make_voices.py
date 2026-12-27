"""Renders every spoken line in data/calls.json with Kokoro (open TTS model, Apache 2.0) and
treats it to sound like a 1970s phone line, or like something pretending to be on one.
  python -X utf8 tools/make_voices.py            -> assets/voice/*.ogg + data/voices.json
"""
import shutil, json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from scipy.signal import butter, sosfilt, resample_poly, stft, istft
from scipy.io import wavfile
from kokoro_onnx import Kokoro

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
M = os.environ.get("KOKORO_DIR", "models/kokoro")
FF = shutil.which("ffmpeg") or "ffmpeg"
SR = 24000
OUT = os.path.join(ROOT, "assets", "voice")
TMP = os.path.join(ROOT, "build", "voice_raw")
os.makedirs(OUT, exist_ok=True); os.makedirs(TMP, exist_ok=True)
D = json.load(open(os.path.join(ROOT, "data", "calls.json"), encoding="utf-8"))
K = Kokoro(os.path.join(M, "kokoro-v1.0.onnx"), os.path.join(M, "voices-v1.0.bin"))
rng = np.random.default_rng(9)

def say(text, voice, speed=1.0):
    lang = "en-gb" if voice[0] == "b" else "en-us"
    a, sr = K.create(text, voice=voice, speed=speed, lang=lang)
    return np.asarray(a, dtype=np.float64)

def bp(x, lo=280, hi=3300):
    return sosfilt(butter(3, [lo, hi], "bandpass", fs=SR, output="sos"), x)

def norm(x, rms=0.12):
    v = np.abs(x) > 0.02 * np.max(np.abs(x))
    x = x * rms / (np.sqrt(np.mean(x[v] ** 2)) + 1e-9)
    return np.tanh(x * 1.4) / 1.4

def slow(x, f):                       # f<1: slower and lower
    n = int(len(x) / f)
    return np.interp(np.arange(n) * f, np.arange(len(x)), x)

def whisper(x):                       # keep the mouth shape, throw away the pitch
    f, t, Z = stft(x, SR, nperseg=512, noverlap=384)
    Z = np.abs(Z) * np.exp(2j * np.pi * rng.random(Z.shape))
    y = istft(Z, SR, nperseg=512, noverlap=384)[1]
    return sosfilt(butter(2, 900, "highpass", fs=SR, output="sos"), y)

def mixin(a, b, at, g):
    i = int(at * SR); n = max(len(a), i + len(b))
    o = np.zeros(n); o[:len(a)] += a; o[i:i + len(b)] += b * g
    return o

def phone(x): return norm(bp(x))

def fx_echo(x):
    x = np.concatenate([x, np.zeros(int(.6 * SR))])
    g = slow(x, 0.985)                # the copy drifts out of sync as it goes on
    return mixin(mixin(x, g, 0.17, 0.55), slow(x, 1.03), 0.36, 0.28)

def fx_dead(x):
    x = slow(x, 0.95)
    return mixin(x, slow(x, 0.997), 0.011, 0.55)     # hollow, comb-filtered

def job(name, text, voice, fx=None, special=None, speed=1.0):
    raw = say(text, voice, speed)
    if special == "tape":
        base = slow(raw, 0.5)
        sec = norm(whisper(say(D_SECRET[name], voice, 0.85)), .16)
        y = norm(bp(base, 120, 2600), .09); t = 1.2
        while t + len(sec) / SR < len(y) / SR:
            y = mixin(y, sec, t, 1.0); t += len(sec) / SR + 1.1
        y = norm(y, .13)
    elif special == "ghost":
        low = slow(raw, 0.80)
        y = phone(fx_echo(low)); y = mixin(y, norm(whisper(raw), .1), .08, .7)
    else:
        if fx == "echo": raw = fx_echo(raw)
        elif fx == "dead": raw = fx_dead(raw)
        y = phone(raw)
    p = os.path.join(TMP, name + ".wav")
    wavfile.write(p, SR, (np.clip(y, -1, 1) * 32000).astype(np.int16))
    subprocess.run([FF, "-y", "-loglevel", "error", "-i", p, "-c:a", "libvorbis", "-q:a", "3", os.path.join(OUT, name + ".ogg")], check=True)
    hop = SR // 30
    env = [round(float(np.sqrt(np.mean(y[i:i + hop] ** 2))) * 4, 2) for i in range(0, len(y), hop)]
    return name, {"text": text, "len": round(len(y) / SR, 3), "env": env}

D_SECRET, jobs = {}, []
for c in D["calls"]:
    fx = c.get("fx"); i = c["id"]; v = c["voice"]
    sp = 1.08 if c["bpm"] > 110 and not fx else 1.0
    for k in ("open", "again", "see"):
        if k in c: jobs.append((i + "_" + k, c[k], v, fx, None, sp))
    for k in ("ok", "cut"):
        jobs.append((i + "_" + k, c[k], v, fx, "ghost" if fx else None, sp))
    if "tape" in c["tells"]:
        D_SECRET[i + "_tape"] = c["secret"]; jobs.append((i + "_tape", c["open"], v, fx, "tape", 1.0))
for k, t in D["bev"].items(): jobs.append(("bev_" + k, t, "af_heart", None, None, 1.05))
for n, l in enumerate(D["logs"]): jobs.append(("log_%d" % n, l["text"], l["voice"], None, None, .95))
if len(sys.argv) > 1: jobs = [j for j in jobs if any(j[0].startswith(a) for a in sys.argv[1:])]
dst = os.path.join(ROOT, "data", "voices.json")
res = json.load(open(dst, encoding="utf-8")) if os.path.exists(dst) and len(sys.argv) > 1 else {}
with ThreadPoolExecutor(3) as ex:
    for n, r in ex.map(lambda j: job(*j), jobs):
        res[n] = r; print(n, r["len"], flush=True)
json.dump(res, open(dst, "w", encoding="utf-8"), separators=(",", ":"))
print("total", len(res), round(sum(r["len"] for r in res.values())), "s")
