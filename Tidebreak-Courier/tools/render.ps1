# Records one cut from the real game at 1920x1080.
#   powershell -File tools\render.ps1 -Cut stills|trailer|walk
# Needs build\walkthrough_timeline.json for the walkthrough (tools\make_timeline.py).
param([Parameter(Mandatory = $true)][ValidateSet("stills", "trailer", "walk")][string]$Cut)

$root = Split-Path -Parent $PSScriptRoot
$godot = "C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
Set-Location $root
New-Item -ItemType Directory -Force -Path "build\raw", "build\screenshots" | Out-Null
Copy-Item "tools\film_override.cfg" "override.cfg" -Force
try {
  $shots = if ($Cut -eq "stills") { "$root\build\screenshots" } else { "$root\build\raw" }
  $shots = $shots -replace "\\", "/"
  $godotArgs = @("--path", ".", "--fixed-fps", "30", "--disable-vsync")
  if ($Cut -ne "stills") { $godotArgs += @("--write-movie", "$root\build\raw\$Cut.avi") }
  $godotArgs += @("--", "--film", "--cut=$Cut", "--fresh", "--shots=$shots")
  if ($Cut -eq "walk") { $godotArgs += "--timeline=$($root -replace '\\','/')/build/walkthrough_timeline.json" }
  & $godot @godotArgs 2>&1 | Select-String -Pattern "FILM|BEAT|SHOT|ERROR|SCRIPT|Parse|MAXHEEL"
} finally {
  Remove-Item "override.cfg" -Force -ErrorAction SilentlyContinue
}
