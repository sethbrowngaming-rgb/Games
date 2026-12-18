# Builds Echo-Bell-itch-package/ (and a .zip of it) next to the project folder's media/ and build/ outputs.
# Usage: powershell -File tools\make_package.ps1 -Root "C:\GoDot Active Projects\echo-bell-(deep-ocean-salvage)"
param([Parameter(Mandatory = $true)][string]$Root)
$ErrorActionPreference = "Stop"
$pkg = Join-Path $Root "Echo-Bell-itch-package"
if (Test-Path $pkg) { Remove-Item $pkg -Recurse -Force }
foreach ($d in "game", "videos", "screenshots", "descriptions") { New-Item -ItemType Directory -Force (Join-Path $pkg $d) | Out-Null }

# game: the exported Windows build (this is the file to upload to itch.io) and the project source
Copy-Item (Join-Path $Root "build\Echo-Bell-Windows.zip") (Join-Path $pkg "game")
$stage = Join-Path $env:TEMP "echo-bell-src"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force "$stage\Echo-Bell" | Out-Null
$keep = "project.godot", "icon.svg", "export_presets.cfg", "README.md", "scenes", "scripts", "shaders", "tests", "film", "tools", "copy"
foreach ($k in $keep) {
    $src = Join-Path $Root $k
    if (Test-Path $src) { Copy-Item $src "$stage\Echo-Bell" -Recurse -Force }
}
Remove-Item "$stage\Echo-Bell\override.cfg" -Force -ErrorAction SilentlyContinue
Compress-Archive -Path "$stage\Echo-Bell" -DestinationPath (Join-Path $pkg "game\Echo-Bell-Godot-Source.zip") -Force
Remove-Item $stage -Recurse -Force

# videos, screenshots, descriptions
$m = Join-Path $Root "media"
Copy-Item "$m\Echo-Bell-Trailer.mp4", "$m\Echo-Bell-Walkthrough.mp4", "$m\walkthrough.srt" (Join-Path $pkg "videos")
Rename-Item (Join-Path $pkg "videos\walkthrough.srt") "Echo-Bell-Walkthrough.srt"
Copy-Item "$m\screenshots\*.png" (Join-Path $pkg "screenshots")
Copy-Item "$Root\copy\*" (Join-Path $pkg "descriptions")

@"
ECHO BELL (Deep Ocean Salvage) - itch.io upload package

game\Echo-Bell-Windows.zip       Upload this to itch.io (kind: Downloadable, platform: Windows).
game\Echo-Bell-Godot-Source.zip  The Godot 4.7 project (open project.godot in Godot 4.7).
videos\                          Trailer (music only), narrated walkthrough, subtitles (.srt).
screenshots\                     17 screenshots, 1920x1080. Use 01_title or 05_twilight_wreck for the cover.
descriptions\                    itch.io page text and suggested settings, plus the trailer and walkthrough
                                 video descriptions. The game link is already filled in:
                                 https://o2cool168.itch.io/echo-bell-deep-ocean-salvage

Not tested yet: a real phone, sound on real speakers, and play by a person (only a bot has played it).
"@ | Set-Content -Path (Join-Path $pkg "README.txt") -Encoding UTF8

$zip = Join-Path $Root "Echo-Bell-itch-package.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path "$pkg\*" -DestinationPath $zip -CompressionLevel NoCompression
Get-ChildItem $pkg -Recurse -File | Measure-Object Length -Sum | ForEach-Object { "package files: {0}, {1:N1} MB" -f $_.Count, ($_.Sum / 1MB) }
"zip: {0:N1} MB" -f ((Get-Item $zip).Length / 1MB)
