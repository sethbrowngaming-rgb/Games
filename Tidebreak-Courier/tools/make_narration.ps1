# Synthesizes one WAV per narration beat with Windows SAPI (Microsoft David) and writes durations.json.
param(
  [string]$Script = "$PSScriptRoot\walkthrough_script.json",
  [string]$OutDir = "$PSScriptRoot\..\build\narration"
)
Add-Type -AssemblyName System.Speech
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$voice = $synth.GetInstalledVoices() | Where-Object { $_.VoiceInfo.Name -like "*David*" } | Select-Object -First 1
if ($voice) { $synth.SelectVoice($voice.VoiceInfo.Name) }
$synth.Rate = -1
$synth.Volume = 100
$fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(48000, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)
$j = Get-Content $Script -Raw | ConvertFrom-Json
$out = @{ voice = $synth.Voice.Name; beats = @() }
foreach ($b in $j.beats) {
  $path = Join-Path $OutDir ($b.id + ".wav")
  $synth.SetOutputToWaveFile($path, $fmt)
  $synth.Speak($b.text)
  $synth.SetOutputToNull()
  $bytes = (Get-Item $path).Length - 44
  $dur = [math]::Round($bytes / (48000 * 2), 3)
  $out.beats += @{ id = $b.id; dur = $dur }
  Write-Output ("{0,-10} {1,6:N2}s" -f $b.id, $dur)
}
$synth.Dispose()
($out | ConvertTo-Json -Depth 5) | Set-Content -Path (Join-Path $OutDir "durations.json") -Encoding UTF8
Write-Output "voice: $($out.voice)"
