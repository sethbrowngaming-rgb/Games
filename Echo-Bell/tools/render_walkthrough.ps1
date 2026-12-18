# Renders each walkthrough segment with Godot Movie Maker (one AVI per segment so any scene can be redone alone).
# Needs override.cfg (tools\film_override.cfg copied to the project root) so the movie is 1920x1080.
param([string]$Root, [string]$Only = "")
$g = 'C:\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe'
$tl = Get-Content "$Root\film\walkthrough_timeline.json" -Raw | ConvertFrom-Json
$out = "$Root\media\render"
New-Item -ItemType Directory -Force $out | Out-Null
Copy-Item "$Root\tools\film_override.cfg" "$Root\override.cfg" -Force
$want = @(); if ($Only -ne "") { $want = $Only.Split(",") }
foreach ($seg in $tl.segments) {
  if ($want.Count -gt 0 -and -not ($want -contains $seg.id)) { continue }
  $sw = [Diagnostics.Stopwatch]::StartNew()
  $avi = "$out\seg_$($seg.id).avi"
  if (Test-Path $avi) { Remove-Item $avi -Force }
  $log = & $g --path $Root --write-movie $avi --fixed-fps 30 -- --film walkthrough --out $out --only $seg.id 2>&1 | Where-Object { $_ -match 'SEG|FIRST|ERROR|SCRIPT|Parse|WIN after' }
  "{0}  {1:N0}s  {2}" -f $seg.id, $sw.Elapsed.TotalSeconds, ($log -join ' | ')
}
Remove-Item "$Root\override.cfg" -Force -ErrorAction SilentlyContinue
"RENDER DONE"
