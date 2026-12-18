"""Trailer MP4 = Movie Maker picture + synthesised score (no game audio, no narration).
usage: python assemble_trailer.py PROJECT_ROOT
"""
import json, os, subprocess, sys
root = sys.argv[1]
tl = json.load(open(os.path.join(root, "film", "trailer_timeline.json")))
FPS = tl["fps"]; PRE = 2
frames = sum(int(round(s["dur"] * FPS)) for s in tl["shots"])
dur = frames / float(FPS)
src = os.path.join(root, "media", "render", "trailer.avi")
music = os.path.join(root, "media", "trailer_music.wav")
out = os.path.join(root, "media", "Echo-Bell-Trailer.mp4")
cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src, "-i", music,
       "-filter_complex",
       "[0:v]trim=start_frame=%d:end_frame=%d,setpts=PTS-STARTPTS,fps=30,format=yuv420p[v];"
       "[1:a]aresample=48000,atrim=duration=%.4f,asetpts=PTS-STARTPTS,loudnorm=I=-14:TP=-1.5:LRA=9[a]" % (PRE, PRE + frames, dur),
       "-map", "[v]", "-map", "[a]", "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-r", "30",
       "-movflags", "+faststart", "-c:a", "aac", "-b:a", "192k", "-ar", "48000", out]
r = subprocess.run(cmd, capture_output=True, text=True)
print(r.returncode, r.stderr[-1200:])
print(out, os.path.getsize(out) / 1e6 if os.path.exists(out) else "missing", "MB", "frames", frames, "dur", dur)
