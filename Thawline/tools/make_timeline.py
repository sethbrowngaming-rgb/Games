"""Builds the walkthrough timeline from the narration lengths.
Writes film/walkthrough_cues.json (scene durations for the Godot film director), film/walkthrough_timeline.json,
film/walkthrough.srt, film/walkthrough_chapters.txt and film/narration_full.wav (every line placed on the timeline)."""
import json, re, sys, wave
import numpy as np

root = sys.argv[1]
script = json.load(open(f"{root}/film/walkthrough_script.json"))
nar = f"{root}/film/narration"
lengths = json.load(open(f"{nar}/lengths.json"))
LEAD, TAIL = 0.7, 1.0
SR = 22050

t = 0.0
tl, cues = [], {}
for seg in script:
    n = seg["name"]
    L = float(lengths[n])
    dur = round(L + LEAD + TAIL, 2)
    cues[n] = dur
    tl.append({"name": n, "chapter": seg["chapter"], "start": round(t, 3), "dur": dur, "nar_start": round(t + LEAD, 3), "nar_len": L, "text": seg["text"]})
    t += dur
total = t
json.dump(cues, open(f"{root}/film/walkthrough_cues.json", "w"), indent=1)
json.dump({"total": round(total, 2), "segments": tl}, open(f"{root}/film/walkthrough_timeline.json", "w"), indent=1)

# narration track
buf = np.zeros(int((total + 1.0) * SR), dtype=np.float32)
for seg in tl:
    with wave.open(f"{nar}/{seg['name']}.wav") as w:
        assert w.getframerate() == SR and w.getnchannels() == 1 and w.getsampwidth() == 2
        a = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    i = int(seg["nar_start"] * SR)
    buf[i:i + len(a)] += a
pk = float(np.max(np.abs(buf)))
buf = buf / pk * 0.9
with wave.open(f"{root}/film/narration_full.wav", "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((buf * 32767).astype(np.int16).tobytes())


def ts(x):
    ms = int(round(x * 1000))
    return "%02d:%02d:%02d,%03d" % (ms // 3600000, ms // 60000 % 60, ms // 1000 % 60, ms % 1000)


def tc(x):
    m, s = divmod(int(x), 60)
    return f"{m}:{s:02d}"


# subtitles: split each line into sentences, then into <= 2 lines of ~42 chars; time by character count
def pretty(s):
    s = s.replace("B T U", "BTU").replace("itch dot io", "itch.io").replace("Thaw Haunt", "Thaw-Haunt")
    return s

srt, idx = [], 1
for seg in tl:
    text = pretty(seg["text"])
    sents = re.split(r"(?<=[.!?:])\s+", text)
    chunks = []
    for s in sents:
        words, cur = s.split(), ""
        for wd in words:
            if len(cur) + len(wd) + 1 > 84 and cur:
                chunks.append(cur); cur = wd
            else:
                cur = (cur + " " + wd).strip()
        if cur:
            chunks.append(cur)
    total_chars = sum(len(c) for c in chunks)
    x = seg["nar_start"]
    for c in chunks:
        d = seg["nar_len"] * len(c) / total_chars
        mid = len(c) // 2
        if len(c) > 42:
            sp = c.rfind(" ", 0, mid + 8)
            if sp > 10:
                c = c[:sp] + "\n" + c[sp + 1:]
        srt.append(f"{idx}\n{ts(x)} --> {ts(x + d - 0.05)}\n{c}\n")
        idx += 1
        x += d
open(f"{root}/film/walkthrough.srt", "w", encoding="utf-8").write("\n".join(srt))
open(f"{root}/film/walkthrough_chapters.txt", "w", encoding="utf-8").write("\n".join(f"{tc(s['start'])} {s['chapter']}" for s in tl) + "\n")
print("total", round(total, 1), "scenes", len(tl))
print(open(f"{root}/film/walkthrough_chapters.txt").read())
