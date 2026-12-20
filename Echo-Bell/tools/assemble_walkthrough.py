"""Builds the final narrated walkthrough MP4 from the per-segment AVIs + narration WAVs.
usage: python assemble_walkthrough.py PROJECT_ROOT
"""
import json, os, subprocess, sys
root = sys.argv[1]
tl = json.load(open(os.path.join(root, "film", "walkthrough_timeline.json")))
segs = tl["segments"]
PRE = 2          # frames Godot renders before the first scripted frame
FPS = 30.0
out = os.path.join(root, "media", "Echo-Bell-Walkthrough.mp4")
cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error"]
for s in segs:
    cmd += ["-i", os.path.join(root, "media", "render", "seg_%s.avi" % s["id"])]
for s in segs:
    cmd += ["-i", os.path.join(root, "media", "narration", "%s.wav" % s["id"])]
n = len(segs)
f = []
for i, s in enumerate(segs):
    frames = int(round(s["dur"] * FPS))
    f.append("[%d:v]trim=start_frame=%d:end_frame=%d,setpts=PTS-STARTPTS,fps=30,format=yuv420p[v%d]" % (i, PRE, PRE + frames, i))
    f.append("[%d:a]aresample=48000,atrim=start=%.5f:duration=%.5f,asetpts=PTS-STARTPTS,aformat=sample_rates=48000:channel_layouts=stereo[g%d]" % (i, PRE / FPS, s["dur"], i))
f.append("".join("[v%d]" % i for i in range(n)) + "concat=n=%d:v=1:a=0[vout]" % n)
f.append("".join("[g%d]" % i for i in range(n)) + "concat=n=%d:v=0:a=1[game]" % n)
nl = []
for i, s in enumerate(segs):
    ms = int(round((s["start"] + s["lead"]) * 1000))
    f.append("[%d:a]aresample=48000,aformat=channel_layouts=stereo,adelay=%d|%d[n%d]" % (n + i, ms, ms, i))
    nl.append("[n%d]" % i)
f.append("".join(nl) + "amix=inputs=%d:normalize=0:duration=longest[narr0]" % n)
f.append("[narr0]volume=1.6,asplit=2[narr][narrsc]")
f.append("[game]volume=0.9[game2]")
f.append("[game2][narrsc]sidechaincompress=threshold=0.03:ratio=6:attack=15:release=500[gduck]")
f.append("[gduck][narr]amix=inputs=2:normalize=0,alimiter=limit=0.95,loudnorm=I=-16:TP=-1.5:LRA=11[aout]")
cmd += ["-filter_complex", ";".join(f), "-map", "[vout]", "-map", "[aout]",
        "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-r", "30", "-movflags", "+faststart",
        "-c:a", "aac", "-b:a", "192k", "-ar", "48000", out]
open(os.path.join(root, "media", "assemble_cmd.txt"), "w").write(" ".join(cmd))
r = subprocess.run(cmd, capture_output=True, text=True)
print(r.returncode, r.stderr[-1500:])
print(out, os.path.getsize(out) / 1e6 if os.path.exists(out) else "missing", "MB")
