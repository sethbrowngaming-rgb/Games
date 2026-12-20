# Speaks each line of film\walkthrough_script.json with the Windows voice and writes film\narration\<name>.wav (22.05 kHz mono) and lengths.json.
param([string]$Voice = "Microsoft David Desktop", [int]$Rate = -1)
$ErrorActionPreference = "Stop"
$proj = Split-Path -Parent $PSScriptRoot
Add-Type -AssemblyName System.Speech
$script = Get-Content (Join-Path $proj "film\walkthrough_script.json") -Raw | ConvertFrom-Json
$outDir = Join-Path $proj "film\narration"
New-Item -ItemType Directory -Force $outDir | Out-Null
$lengths = [ordered]@{}
foreach ($seg in $script) {
    $synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
    $synth.SelectVoice($Voice)
    $synth.Rate = $Rate
    $wav = Join-Path $outDir ($seg.name + ".wav")
    $fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(22050, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)
    $synth.SetOutputToWaveFile($wav, $fmt)
    $synth.Speak($seg.text)
    $synth.SetOutputToNull()
    $synth.Dispose()
    $len = [math]::Round(((Get-Item $wav).Length - 44) / (22050 * 2), 3)
    $lengths[$seg.name] = $len
    Write-Host ("{0} {1}s" -f $seg.name, $len)
}
$lengths | ConvertTo-Json | Set-Content (Join-Path $outDir "lengths.json")
