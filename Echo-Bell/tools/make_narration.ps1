# Renders each walkthrough segment to a WAV with the built-in Windows voice (no downloads needed).
param([string]$Root)
Add-Type -AssemblyName System.Speech
$cfg = Get-Content "$Root\film\walkthrough_script.json" -Raw | ConvertFrom-Json
$out = "$Root\media\narration"
New-Item -ItemType Directory -Force $out | Out-Null
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.SelectVoice($cfg.voice)
$s.Rate = [int]$cfg.rate
$s.Volume = 100
foreach ($seg in $cfg.segments) {
  $p = "$out\$($seg.id).wav"
  $s.SetOutputToWaveFile($p)
  $s.Speak($seg.text)
  $s.SetOutputToNull()
  "OK $($seg.id) $p"
}
$s.Dispose()
