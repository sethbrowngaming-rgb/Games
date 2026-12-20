param([string]$Root)
$g = 'C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$out = "$Root\media\render"
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item "$Root\tools\film_override.cfg" "$Root\override.cfg" -Force
$avi = "$out\trailer.avi"
if (Test-Path $avi) { Remove-Item $avi -Force }
$sw = [Diagnostics.Stopwatch]::StartNew()
& $g --path $Root --write-movie $avi --fixed-fps 30 -- --film trailer --out $out 2>&1 | Where-Object { $_ -match 'SHOT|TRAILER|FIRST|ERROR|SCRIPT|Parse' }
Remove-Item "$Root\override.cfg" -Force -ErrorAction SilentlyContinue
"TRAILER RENDER DONE {0:N0}s" -f $sw.Elapsed.TotalSeconds
