# Renders the screenshots into _media\screenshots. Usage: powershell -File tools\render_stills.ps1 [-Only "01-title,02-snowcat"]
param([string]$Only = "")
$ErrorActionPreference = "Continue"
$proj = Split-Path -Parent $PSScriptRoot
$godot = "C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
$out = Join-Path $proj "_media\screenshots"
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item (Join-Path $proj "tools\film_override.cfg") (Join-Path $proj "override.cfg") -Force
if ($Only -ne "") { $env:THAW_ONLY = $Only }
try {
    & $godot --path $proj --rendering-driver opengl3 -- --film stills --out $out 2>&1 | Out-String
} finally {
    Remove-Item (Join-Path $proj "override.cfg") -ErrorAction SilentlyContinue
    Remove-Item Env:\THAW_ONLY -ErrorAction SilentlyContinue
}
