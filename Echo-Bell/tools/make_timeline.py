"""Reads narration WAVs and writes film/walkthrough_timeline.json + media/walkthrough.srt."""
import json, sys, wave, os
root = sys.argv[1]
cfg = json.load(open(os.path.join(root, "film", "walkthrough_script.json")))
lead, tail = cfg["lead"], cfg["tail"]
t = 0.0
segs = []
srt = []
def ts(x):
    h = int(x // 3600); m = int((x % 3600) // 60); s = x % 60
    return ("%02d:%02d:%06.3f" % (h, m, s)).replace(".", ",")
for i, sg in enumerate(cfg["segments"]):
    with wave.open(os.path.join(root, "media", "narration", sg["id"] + ".wav")) as w:
        nd = w.getnframes() / float(w.getframerate())
    dur = max(sg["min"], nd + lead + tail)
    dur = round(dur * 30) / 30.0
    segs.append({"id": sg["id"], "start": round(t, 3), "dur": round(dur, 3), "narr": round(nd, 3), "lead": lead})
    a, b = t + lead, t + lead + nd
    # split text into two caption lines-blocks at sentence boundaries when long
    sents = [x.strip() for x in sg["text"].replace("? ", "?|").replace(". ", ".|").split("|") if x.strip()]
    total = sum(len(x) for x in sents)
    cur = a
    for x in sents:
        d = nd * len(x) / total
        srt.append((cur, cur + d, x))
        cur += d
    t += dur
json.dump({"segments": segs, "total": round(t, 3)}, open(os.path.join(root, "film", "walkthrough_timeline.json"), "w"), indent=1)
with open(os.path.join(root, "media", "walkthrough.srt"), "w", encoding="utf-8") as f:
    for n, (a, b, x) in enumerate(srt, 1):
        f.write("%d\n%s --> %s\n%s\n\n" % (n, ts(a), ts(b), x))
print("total", round(t, 2), "s;", len(segs), "segments")
for s in segs: print(s)
