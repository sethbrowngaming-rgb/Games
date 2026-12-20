# Re-records ONE scene of the walkthrough or trailer so it can be spliced over the same scene in the long recording.
# Usage: powershell -File tools\render_segment.ps1 -Mode walkthrough -Scene w12-relay -Name seg_w12
param([string]$Mode = "walkthrough", [string]$Scene = "", [string]$Name = "seg")
$ErrorActionPreference = "Stop"
$proj = Split-Path -Parent $PSScriptRoot
$godot = "C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$out = Join-Path $proj "_media\video"
Copy-Item (Join-Path $proj "tools\film_override.cfg") (Join-Path $proj "override.cfg") -Force
$env:THAW_ONLY = $Scene
if ($Mode -eq "walkthrough") { $env:THAW_CUES = Join-Path $proj "film\walkthrough_cues.json" }
try {
    & $godot --path $proj --rendering-driver opengl3 --write-movie (Join-Path $out "$Name.avi") --fixed-fps 30 -- --film $Mode 2>&1 | Out-File (Join-Path $out "$Name.log.txt")
} finally {
    Remove-Item (Join-Path $proj "override.cfg") -ErrorAction SilentlyContinue
    Remove-Item Env:\THAW_ONLY -ErrorAction SilentlyContinue
    Remove-Item Env:\THAW_CUES -ErrorAction SilentlyContinue
}
