"""Builds walkthrough_timeline.json (beat lengths for film.gd) from the narration clip durations.

A clip belongs to a beat and starts `offset` seconds after that beat starts. A beat lasts at least
`min` seconds and long enough for every one of its clips plus `pad` seconds of breathing room.
"""
import json, os, sys

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(here)
script = json.load(open(os.path.join(here, "walkthrough_script.json"), encoding="utf-8"))
dur = {b["id"]: b["dur"] for b in json.load(open(os.path.join(root, "build", "narration", "durations.json"), encoding="utf-8-sig"))["beats"]}
pad = float(script.get("pad", 1.6))

order, lens = [], {}
for c in script["beats"]:
    bid = c.get("beat", c["id"])
    if bid not in lens:
        order.append(bid)
        lens[bid] = 0.0
    lens[bid] = max(lens[bid], float(c.get("min", 0.0)), float(c.get("offset", 0.0)) + dur[c["id"]] + pad)

out = {"beats": [{"id": b, "len": round(lens[b], 2)} for b in order],
       "clips": [{"id": c["id"], "beat": c.get("beat", c["id"]), "offset": float(c.get("offset", 0.0)), "dur": dur[c["id"]], "text": c["text"]} for c in script["beats"]]}
path = os.path.join(root, "build", "walkthrough_timeline.json")
json.dump(out, open(path, "w", encoding="utf-8"), indent=2)
print("total beat time: %.1f s" % sum(b["len"] for b in out["beats"]))
for b in out["beats"]:
    print("  %-10s %6.2f" % (b["id"], b["len"]))
