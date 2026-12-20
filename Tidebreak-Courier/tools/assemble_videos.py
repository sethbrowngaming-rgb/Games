"""Assembles the final MP4s from the raw Movie Maker recordings.

  python tools/assemble_videos.py trailer     -> build/video/Tidebreak-Courier-Trailer.mp4
  python tools/assemble_videos.py walk        -> build/video/Tidebreak-Courier-Walkthrough.mp4 (+ .srt)
  python tools/assemble_videos.py srt         -> only rewrites the .srt

Trailer: game ambience (low) under the synthesized score, no narration.
Walkthrough: SAPI narration clips placed at the *actual* beat start times logged by the film director
(build/raw/beats_walk.json), game audio ducked under the voice.
Output is limited-range BT.709 yuv420p H.264 with 48 kHz AAC, loudness-normalized.
"""
import json, os, subprocess, sys

FFMPEG = r"C:\Users\SethB\AppData\Local\Microsoft\WinGet\Links\ffmpeg.exe"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "build", "raw")
OUT = os.path.join(ROOT, "build", "video")
NARR = os.path.join(ROOT, "build", "narration")
os.makedirs(OUT, exist_ok=True)

VIDEO = ["-vf", "scale=1920:1080:flags=lanczos:out_range=tv:out_color_matrix=bt709,format=yuv420p",
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
         "-r", "30", "-movflags", "+faststart"]
AUDIO = ["-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2"]


def run(cmd):
    print(" ".join('"%s"' % c if " " in c else c for c in cmd)[:400], flush=True)
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stderr[-3000:])
        sys.exit(r.returncode)


def duration(path):
    r = subprocess.run([FFMPEG, "-hide_banner", "-i", path], capture_output=True, text=True)
    for line in r.stderr.splitlines():
        if "Duration:" in line:
            h, m, s = line.split("Duration:")[1].split(",")[0].strip().split(":")
            return int(h) * 3600 + int(m) * 60 + float(s)
    raise RuntimeError("no duration for " + path)


def srt_time(t):
    ms = int(round(t * 1000))
    return "%02d:%02d:%02d,%03d" % (ms // 3600000, ms // 60000 % 60, ms // 1000 % 60, ms % 1000)


def trailer():
    src = os.path.join(RAW, "trailer.avi")
    music = os.path.join(ROOT, "build", "trailer_music.wav")
    dur = duration(src)
    fade = 3.0
    fc = ("[0:a]aformat=channel_layouts=stereo,volume=-20dB[g];"
          "[1:a]aformat=channel_layouts=stereo[m];"
          "[m][g]amix=inputs=2:normalize=0:duration=first,"
          "afade=t=out:st=%.2f:d=%.2f,loudnorm=I=-16:TP=-1.5:LRA=11[a]" % (dur - fade, fade))
    out = os.path.join(OUT, "Tidebreak-Courier-Trailer.mp4")
    run([FFMPEG, "-y", "-hide_banner", "-i", src, "-i", music, "-filter_complex", fc,
         "-map", "0:v", "-map", "[a]", "-t", "%.3f" % dur] + VIDEO + AUDIO + [out])
    print("trailer", round(duration(out), 2), "s ->", out)


def captions():
    """Writes the .srt next to the walkthrough: sentence-sized captions of at most two short lines."""
    import re, textwrap
    beats = {b["id"]: b for b in json.load(open(os.path.join(RAW, "beats_walk.json"), encoding="utf-8"))["beats"]}
    tl = json.load(open(os.path.join(ROOT, "build", "walkthrough_timeline.json"), encoding="utf-8"))
    cues = []
    for c in tl["clips"]:
        a = float(beats[c["beat"]]["t0"]) + float(c["offset"]) + 0.35
        b = a + float(c["dur"])
        chunks = []
        for sent in re.split(r"(?<=[.!?])\s+", c["text"].strip()):
            parts = [sent]
            while len(parts[-1]) > 84:
                last = parts.pop()
                cut = last.rfind(",", 20, len(last) - 20)
                if cut < 0:
                    cut = last.rfind(" ", 30, len(last) - 20)
                parts += [last[:cut + 1].strip(), last[cut + 1:].strip()]
            chunks += parts
        total = float(sum(len(x) for x in chunks))
        t = a
        for x in chunks:
            d = (b - a) * len(x) / total
            cues.append((t, t + d, "\n".join(textwrap.wrap(x, 44))))
            t += d
    with open(os.path.join(OUT, "Tidebreak-Courier-Walkthrough.srt"), "w", encoding="utf-8", newline="\n") as f:
        for i, (a, b, text) in enumerate(cues, 1):
            f.write("%d\n%s --> %s\n%s\n\n" % (i, srt_time(a), srt_time(b - 0.06), text))
    print("captions:", len(cues))


def walk():
    src = os.path.join(RAW, "walk.avi")
    beats = {b["id"]: b for b in json.load(open(os.path.join(RAW, "beats_walk.json"), encoding="utf-8"))["beats"]}
    tl = json.load(open(os.path.join(ROOT, "build", "walkthrough_timeline.json"), encoding="utf-8"))
    dur = duration(src)

    inputs = [src]
    labels = []
    placed = []
    for c in tl["clips"]:
        t0 = float(beats[c["beat"]]["t0"]) + float(c["offset"]) + 0.35
        inputs.append(os.path.join(NARR, c["id"] + ".wav"))
        labels.append((len(inputs) - 1, t0))
        placed.append((t0, t0 + float(c["dur"]), c["text"]))

    parts = []
    names = []
    for idx, t0 in labels:
        ms = int(round(t0 * 1000))
        parts.append("[%d:a]aformat=sample_rates=48000:channel_layouts=mono,adelay=%d,apad[n%d]" % (idx, ms, idx))
        names.append("[n%d]" % idx)
    parts.append("%samix=inputs=%d:normalize=0:duration=longest,atrim=0:%.3f,asplit=2[nv][ns]" % ("".join(names), len(names), dur))
    parts.append("[nv]aformat=channel_layouts=stereo,volume=2.2dB[nvs]")
    parts.append("[0:a]aformat=channel_layouts=stereo,volume=-9dB[g]")
    parts.append("[g][ns]sidechaincompress=threshold=0.015:ratio=7:attack=20:release=450:makeup=1[gd]")
    parts.append("[nvs][gd]amix=inputs=2:normalize=0:duration=first,afade=t=out:st=%.2f:d=1.6,loudnorm=I=-16:TP=-1.5:LRA=11[a]" % (dur - 1.8))
    fc = ";".join(parts)
    script_path = os.path.join(OUT, "walkthrough_filter.txt")
    open(script_path, "w", encoding="utf-8").write(fc)

    out = os.path.join(OUT, "Tidebreak-Courier-Walkthrough.mp4")
    cmd = [FFMPEG, "-y", "-hide_banner"]
    for p in inputs:
        cmd += ["-i", p]
    cmd += ["-/filter_complex", script_path, "-map", "0:v", "-map", "[a]", "-t", "%.3f" % dur] + VIDEO + AUDIO + [out]
    run(cmd)

    captions()
    print("walkthrough", round(duration(out), 2), "s ->", out)


if __name__ == "__main__":
    which = sys.argv[1] if len(sys.argv) > 1 else ""
    if which == "trailer":
        trailer()
    elif which == "walk":
        walk()
    elif which == "srt":
        captions()
    else:
        print(__doc__)
