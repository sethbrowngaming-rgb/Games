# Collects everything for itch.io into _package\Thawline-itch-package (and a zip next to it).
$ErrorActionPreference = "Stop"

# Zips a folder with .NET, opening files with shared access (Compress-Archive fails on a freshly built exe that Defender is scanning).
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
function New-Zip([string]$srcDir, [string]$zipPath, [bool]$keepTopFolder, [string]$level = "Optimal") {
    if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
    $base = if ($keepTopFolder) { Split-Path $srcDir -Parent } else { $srcDir }
    $lvl = [System.IO.Compression.CompressionLevel]::$level
    $zs = [System.IO.File]::Open($zipPath, [System.IO.FileMode]::Create)
    $za = New-Object System.IO.Compression.ZipArchive($zs, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($f in Get-ChildItem $srcDir -Recurse -File) {
            $name = $f.FullName.Substring($base.Length).TrimStart('\').Replace('\', '/')
            $e = $za.CreateEntry($name, $lvl)
            $es = $e.Open()
            $fs = $null
            for ($i = 0; $i -lt 20 -and $fs -eq $null; $i++) {
                try { $fs = New-Object System.IO.FileStream($f.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite) }
                catch { Start-Sleep -Seconds 3 }
            }
            if ($fs -eq $null) { throw "cannot read $($f.FullName)" }
            $fs.CopyTo($es); $fs.Dispose(); $es.Dispose()
        }
    } finally { $za.Dispose(); $zs.Dispose() }
}
$proj = Split-Path -Parent $PSScriptRoot
$pkg = Join-Path $proj "_package\Thawline-itch-package"
if (Test-Path $pkg) { Remove-Item $pkg -Recurse -Force }
New-Item -ItemType Directory -Force (Join-Path $pkg "game"), (Join-Path $pkg "videos"), (Join-Path $pkg "screenshots"), (Join-Path $pkg "descriptions") | Out-Null

# game: a zip with the exe at its top level (this is the file to upload to itch.io)
$stage = Join-Path $proj "_package\_stage\Thawline"
if (Test-Path (Split-Path $stage)) { Remove-Item (Split-Path $stage) -Recurse -Force }
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item (Join-Path $proj "build\windows\Thawline.exe") $stage
@"
THAWLINE - free demo (Sector 1 / Relay 1)
Run Thawline.exe. No installer needed.
Controls: WASD move, Shift run, Space probe, hold E drill/feed/use, F flare, C craft flare, G shroud, Q/R camera, H help.
https://o2cool168.itch.io/thawline
"@ | Set-Content (Join-Path $stage "README.txt")
New-Zip $stage (Join-Path $pkg "game\Thawline-demo-windows.zip") $true "Optimal"
Remove-Item (Split-Path $stage) -Recurse -Force

Copy-Item (Join-Path $proj "_media\video\Thawline-Trailer.mp4") (Join-Path $pkg "videos")
Copy-Item (Join-Path $proj "_media\video\Thawline-Walkthrough.mp4") (Join-Path $pkg "videos")
Copy-Item (Join-Path $proj "_media\video\Thawline-Walkthrough.srt") (Join-Path $pkg "videos")
Copy-Item (Join-Path $proj "_media\screenshots\*.png") (Join-Path $pkg "screenshots")
Copy-Item (Join-Path $proj "copy\*") (Join-Path $pkg "descriptions")
Copy-Item (Join-Path $proj "copy\README-package.txt") (Join-Path $pkg "README.txt")
Remove-Item (Join-Path $pkg "descriptions\README-package.txt") -ErrorAction SilentlyContinue

$zip = Join-Path $proj "_package\Thawline-itch-package.zip"
if (Test-Path $zip) { Remove-Item $zip }
New-Zip $pkg $zip $true "Fastest"
Get-ChildItem $pkg -Recurse -File | Select-Object @{n="Path";e={$_.FullName.Substring($pkg.Length)}}, Length | Format-Table -AutoSize | Out-String -Width 200
(Get-Item $zip).Length
