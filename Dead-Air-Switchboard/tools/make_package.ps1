# Zips the exported build and gathers everything itch.io needs into one folder (plus a zip of that folder).
#   powershell -ExecutionPolicy Bypass -File tools\make_package.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$root = Split-Path $PSScriptRoot -Parent; $b = "$root\build"; $name = 'Dead-Air-Switchboard'
$pkg = "$root\_package\$name-itch-package"
foreach ($d in "$b\release", "$pkg\1-game", "$pkg\2-videos", "$pkg\3-screenshots", "$pkg\4-cover", "$pkg\5-descriptions") { [void][IO.Directory]::CreateDirectory($d) }
[IO.File]::WriteAllText("$root\_package\.gdignore", '')
# Compress-Archive trips over a freshly built exe, so the zip is written with .NET.
function Write-Zip($out, $pairs, $level) {
    $fs = [IO.File]::Create($out); $z = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
    foreach ($p in $pairs) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $p[0], $p[1], $level) }
    $z.Dispose(); $fs.Dispose()
}
$game = "$b\release\$name-Windows.zip"
Write-Zip $game @(@("$b\export\DeadAirSwitchboard.exe", 'DeadAirSwitchboard.exe'), @("$root\copy\game-readme.txt", 'README.txt')) 'Optimal'
Copy-Item $game "$pkg\1-game" -Force
Copy-Item "$b\video\$name-*" "$pkg\2-videos" -Force
# itch.io refuses images over 3 MB, and the film grain makes the PNGs bigger than that.
Get-ChildItem "$b\screenshots\*.png" | ForEach-Object { & ffmpeg.exe -v error -y -i $_.FullName -q:v 2 -pix_fmt yuvj444p "$pkg\3-screenshots\$($_.BaseName).jpg"; if ($LASTEXITCODE) { throw "ffmpeg failed on $($_.Name)" } }
Copy-Item "$b\$name-Cover-630x500.png" "$pkg\4-cover" -Force
Copy-Item "$root\copy\itch-description.html", "$root\copy\itch-description.md", "$root\copy\itch-page-settings.txt", "$root\copy\video-description-trailer.txt", "$root\copy\video-description-walkthrough.txt", "$root\copy\social-captions.txt" "$pkg\5-descriptions" -Force
Copy-Item "$root\copy\upload-steps.txt" "$pkg\START-HERE.txt" -Force
if ((Get-ChildItem "$pkg\3-screenshots\*.jpg").Count -lt 15) { throw 'screenshots are missing from the package' }
$files = Get-ChildItem $pkg -Recurse -File
$pairs = foreach ($f in $files) { , @($f.FullName, $f.FullName.Substring((Split-Path $pkg -Parent).Length + 1).Replace('\', '/')) }
Write-Zip "$root\_package\$name-itch-package.zip" $pairs 'Fastest'
$files | ForEach-Object { '{0,8:N1} MB  {1}' -f ($_.Length / 1MB), $_.FullName.Substring($pkg.Length + 1) }
