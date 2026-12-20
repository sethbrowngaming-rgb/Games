# Collects everything for the itch.io upload into itch-package\ (and a zip of it).
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$pkg = "$root\itch-package"
Remove-Item $pkg -Recurse -Force -ErrorAction SilentlyContinue
foreach ($d in "game", "videos", "screenshots", "descriptions") { New-Item -ItemType Directory -Force "$pkg\$d" | Out-Null }
New-Item -ItemType File -Force "$pkg\.gdignore" | Out-Null

Copy-Item "build\release\Tidebreak-Courier-Windows.zip" "$pkg\game\"
Copy-Item "build\video\Tidebreak-Courier-Trailer.mp4", "build\video\Tidebreak-Courier-Walkthrough.mp4", "build\video\Tidebreak-Courier-Walkthrough.srt" "$pkg\videos\"
Copy-Item "build\screenshots\[0-9][0-9]_*.png" "$pkg\screenshots\"
Copy-Item "build\Tidebreak-Courier-Cover-630x500.png" "$pkg\screenshots\"
Copy-Item "build\copy\*" "$pkg\descriptions\"

@"
TIDEBREAK COURIER - itch.io upload package
==========================================

game\Tidebreak-Courier-Windows.zip     Upload as the Windows download (about 37 MB). Run TidebreakCourier.exe.
videos\Tidebreak-Courier-Trailer.mp4   Trailer, 1080p, music only. Embed on the itch page and post to socials.
videos\Tidebreak-Courier-Walkthrough.mp4  Narrated walkthrough, 1080p. Upload to YouTube; subtitles in the .srt.
screenshots\01..16_*.png               1920x1080 screenshots, in the order they should appear on the page.
screenshots\Tidebreak-Courier-Cover-630x500.png   Cover image for the itch.io page.
descriptions\itch-description.md       Paste into the itch.io page description.
descriptions\itch-page-settings.txt    Title, short description, tags, platforms and pricing.
descriptions\video-description-*.txt   Video descriptions. Replace <<PASTE ITCH.IO LINK>> once the page is live.

Order: create the itch page (draft), upload the zip (tick Windows), add cover and screenshots, paste the
description, embed the trailer, publish, then paste the page link into both video descriptions.
"@ | Set-Content "$pkg\README.txt" -Encoding UTF8

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = "$root\Tidebreak-Courier-itch-package.zip"
Remove-Item $zip -ErrorAction SilentlyContinue
[IO.Compression.ZipFile]::CreateFromDirectory($pkg, $zip, [IO.Compression.CompressionLevel]::Fastest, $true)
Get-ChildItem $pkg -Recurse -File | Select-Object @{n = "File"; e = { $_.FullName.Substring($pkg.Length + 1) }}, @{n = "MiB"; e = { [math]::Round($_.Length / 1MB, 1) }} | Format-Table -AutoSize
"zip: {0:N1} MiB" -f ((Get-Item $zip).Length / 1MB)
