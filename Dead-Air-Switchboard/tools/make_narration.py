"""Narration for the walkthrough (Kokoro am_onyx): build/narration/*.wav + build/narration.json (lengths)."""
import json, os, sys, numpy as np
from scipy.io import wavfile
from kokoro_onnx import Kokoro
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); M = os.environ.get("KOKORO_DIR", "models/kokoro")
K = Kokoro(M + r"\kokoro-v1.0.onnx", M + r"\voices-v1.0.bin"); O = os.path.join(R, "build", "narration"); os.makedirs(O, exist_ok=True)
S = json.load(open(os.path.join(R, "tools", "walkthrough_script.json"), encoding="utf-8")); L = {}
for k, t in S.items():
    a, sr = K.create(t, voice="am_onyx", speed=1.0, lang="en-us"); a = np.asarray(a); a = a / np.max(np.abs(a)) * .85
    wavfile.write(os.path.join(O, k + ".wav"), sr, (a * 32000).astype(np.int16)); L[k] = round(len(a) / sr, 2)
json.dump(L, open(os.path.join(R, "build", "narration.json"), "w")); print(L, sum(L.values()))
