# Records the narrated walkthrough (video + the game's own audio) to _media\video\walkthrough_raw.avi.
# Needs film\walkthrough_cues.json (tools\make_timeline.py). Takes a few minutes. Usage: powershell -File tools\render_walkthrough.ps1
$ErrorActionPreference = "Stop"
$proj = Split-Path -Parent $PSScriptRoot
$godot = "C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$out = Join-Path $proj "_media\video"
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item (Join-Path $proj "tools\film_override.cfg") (Join-Path $proj "override.cfg") -Force
$env:THAW_CUES = Join-Path $proj "film\walkthrough_cues.json"
try {
    & $godot --path $proj --rendering-driver opengl3 --write-movie (Join-Path $out "walkthrough_raw.avi") --fixed-fps 30 -- --film walkthrough 2>&1 | Out-File (Join-Path $out "walkthrough_log.txt")
} finally {
    Remove-Item (Join-Path $proj "override.cfg") -ErrorAction SilentlyContinue
    Remove-Item Env:\THAW_CUES -ErrorAction SilentlyContinue
}
