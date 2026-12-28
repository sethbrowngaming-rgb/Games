"""Final MP4s from the raw recordings:  python tools/assemble_videos.py trailer|portrait|walk
Trailer: synthesized score only. Walkthrough: narration at the logged beat times, game audio ducked under it, plus .srt."""
import shutil, json, os, re, subprocess, sys, textwrap
FF = shutil.which("ffmpeg") or "ffmpeg"
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); RAW = R + r"\build\raw"; OUT = R + r"\build\video"; NAME = "Dead-Air-Switchboard"
for d in (OUT, R + r"\build\video_small"): os.makedirs(d, exist_ok=True)
V = ["-vf", "scale=1920:1080:out_range=tv:out_color_matrix=bt709,format=yuv420p", "-c:v", "libx264", "-preset", "fast", "-maxrate", "12M", "-bufsize", "24M", "-pix_fmt", "yuv420p", "-color_range", "tv",
     "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-r", "30", "-movflags", "+faststart", "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2"]
def run(c):
    r = subprocess.run(c, capture_output=True, text=True)
    if r.returncode: print(r.stderr[-2500:]); sys.exit(1)
    return r.stderr
def two_pass(chain, inputs, I, tail):             # measured loudnorm: hits the target without pumping
    e = run([FF, "-hide_banner"] + inputs + ["-filter_complex", chain + "loudnorm=I=%s:TP=-1.5:LRA=11:print_format=json[a]" % I, "-map", "[a]", "-f", "null", "-"])
    m = json.loads(e[e.rindex("{"):e.rindex("}") + 1])
    ln = "loudnorm=I=%s:TP=-1.5:LRA=11:measured_I=%s:measured_TP=%s:measured_LRA=%s:measured_thresh=%s:offset=%s:linear=true[a]" % (I, m["input_i"], m["input_tp"], m["input_lra"], m["input_thresh"], m["target_offset"])
    run([FF, "-y", "-hide_banner"] + inputs + ["-filter_complex", chain + ln, "-map", "0:v", "-map", "[a]"] + V + tail)
def ts(x): m = int(round(x * 1000)); return "%02d:%02d:%02d,%03d" % (m // 3600000, m // 60000 % 60, m // 1000 % 60, m % 1000)
which = sys.argv[1]; T0 = {}; end = 0.0
if which == "portrait":          # 9:16 for phones, recorded upright into build/raw_p; one file, sized for social apps
    V = [x.replace("1920:1080", "1080:1920") for x in V]; V[V.index("12M")] = "8M"; V[V.index("192k")] = "128k"
    two_pass("[1:a]anull,", ["-i", R + r"\build\raw_p\trailer.avi", "-i", R + r"\build\trailer_music.wav"], -14, ["-t", "68.4", "-crf", "19", "-g", "60", "-bf", "2", OUT + "\\" + NAME + "-Trailer-Portrait.mp4"])
    print("ok portrait"); sys.exit()
for part in (["trailer"] if which == "trailer" else ["walk1", "walk2"]):
    for x in json.load(open(RAW + r"\beats_%s.json" % part))["beats"]: T0[x["id"]] = end + x["t0"]
    e = subprocess.run([FF, "-hide_banner", "-i", RAW + "\\" + part + ".avi"], capture_output=True, text=True).stderr
    h, m, q = re.search(r"Duration: (\d+):(\d+):([\d.]+)", e).groups(); end += int(h) * 3600 + int(m) * 60 + float(q)

if which == "trailer":
    two_pass("[1:a]anull,", ["-i", RAW + r"\trailer.avi", "-i", R + r"\build\trailer_music.wav"], -14, ["-t", str(end), "-crf", "18", OUT + "\\" + NAME + "-Trailer.mp4"])
else:
    S = json.load(open(R + r"\tools\walkthrough_script.json", encoding="utf-8")); D = json.load(open(R + r"\build\narration.json")); at = {"cole": .2, "echo": 10.6}
    open(RAW + r"\walk.txt", "w").write("file 'walk1.avi'\nfile 'walk2.avi'\n"); inp = ["-f", "concat", "-i", RAW + r"\walk.txt"]; f = []; cues = []
    for i, (k, x) in enumerate(S.items(), 1):
        s = T0[k] + at.get(k, .3); inp += ["-i", R + r"\build\narration\%s.wav" % k]
        f.append("[%d:a]aresample=48000,aformat=channel_layouts=mono,adelay=%d,apad[n%d]" % (i, s * 1000, i)); parts = []
        for q in re.split(r"(?<=[.!?])\s+", x):
            parts += textwrap.wrap(q, 84)
        tot = sum(map(len, parts)); c = s
        for q in parts: d = D[k] * len(q) / tot; cues.append((c, c + d - .05, "\n".join(textwrap.wrap(q, 44)))); c += d
    n = len(S); f.append("".join("[n%d]" % i for i in range(1, n + 1)) + "amix=inputs=%d:normalize=0,atrim=0:%.2f,asplit=2[nv][ns]" % (n, end))
    f.append("[nv]aformat=channel_layouts=stereo,volume=3dB[v];[0:a]aresample=48000,aformat=channel_layouts=stereo,volume=0dB[g];[g][ns]sidechaincompress=threshold=0.012:ratio=9:attack=15:release=350[gd]")
    f.append("[v][gd]amix=inputs=2:normalize=0:duration=first,afade=t=out:st=%.2f:d=1.5," % (end - 1.6))
    two_pass(";".join(f), inp, -16, ["-t", str(end), "-crf", "19", OUT + "\\" + NAME + "-Walkthrough.mp4"])
    with open(OUT + "\\" + NAME + "-Walkthrough.srt", "w", encoding="utf-8", newline="\n") as h:
        for i, (a, z, x) in enumerate(cues, 1): h.write("%d\n%s --> %s\n%s\n\n" % (i, ts(a), ts(z), x))
big = OUT + "\\" + NAME + ("-Trailer" if which == "trailer" else "-Walkthrough"); rate = "6M" if which == "trailer" else "2300k"     # GitHub refuses files of 100 MB
run([FF, "-y", "-hide_banner", "-i", big + ".mp4", "-vf", "scale=-2:%d" % (1080 if which == "trailer" else 720), "-c:v", "libx264", "-preset", "fast", "-b:v", rate, "-maxrate", rate, "-bufsize", "8M", "-pix_fmt", "yuv420p", "-c:a", "copy", "-movflags", "+faststart", big.replace("video", "video_small", 1) + ".mp4"])
print("ok", which, round(end, 2))
