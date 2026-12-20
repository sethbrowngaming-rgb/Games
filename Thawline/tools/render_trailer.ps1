# Records the music-only trailer shots to _media\video\trailer_raw.avi (the game's own sounds are the low bed under the music).
$ErrorActionPreference = "Stop"
$proj = Split-Path -Parent $PSScriptRoot
$godot = "C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$out = Join-Path $proj "_media\video"
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item (Join-Path $proj "tools\film_override.cfg") (Join-Path $proj "override.cfg") -Force
try {
    & $godot --path $proj --rendering-driver opengl3 --write-movie (Join-Path $out "trailer_raw.avi") --fixed-fps 30 -- --film trailer 2>&1 | Out-File (Join-Path $out "trailer_log.txt")
} finally {
    Remove-Item (Join-Path $proj "override.cfg") -ErrorAction SilentlyContinue
}
