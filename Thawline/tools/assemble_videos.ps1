# Turns the raw Godot recordings into the final MP4s. Needs ffmpeg on PATH.
#   walkthrough: game sound ducked under the narration, loudness -16 LUFS
#   trailer:     the score plus the game's own sounds kept low underneath, loudness -14 LUFS, no voice
param([string]$What = "both")
$ErrorActionPreference = "Stop"
$proj = Split-Path -Parent $PSScriptRoot
$raw = Join-Path $proj "_media\video"
$film = Join-Path $proj "film"

if ($What -eq "both" -or $What -eq "walkthrough") {
    $fc = "[0:a]aformat=sample_rates=48000:channel_layouts=stereo,volume=0.6[g];" +
          "[1:a]aformat=sample_rates=48000:channel_layouts=stereo,volume=1.0,asplit=2[n][nsc];" +
          "[g][nsc]sidechaincompress=threshold=0.02:ratio=9:attack=25:release=450[gd];" +
          "[gd][n]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-16:TP=-1.5:LRA=11[a]"
    & ffmpeg -y -hide_banner -loglevel error -i (Join-Path $raw "walkthrough_raw.avi") -i (Join-Path $film "narration_full.wav") `
        -filter_complex $fc -map 0:v -map "[a]" -vf "scale=1920:1080:flags=lanczos:in_range=pc:out_range=tv,format=yuv420p" -color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709 -ar 48000 `
        -c:v libx264 -preset veryfast -crf 23 -r 30 -c:a aac -b:a 192k -movflags +faststart (Join-Path $raw "Thawline-Walkthrough.mp4")
    Copy-Item (Join-Path $film "walkthrough.srt") (Join-Path $raw "Thawline-Walkthrough.srt") -Force
}
if ($What -eq "both" -or $What -eq "trailer") {
    $fc = "[0:a]aformat=sample_rates=48000:channel_layouts=stereo,lowpass=f=7000,volume=0.32[g];" +
          "[1:a]aformat=sample_rates=48000:channel_layouts=stereo[m];" +
          "[m][g]amix=inputs=2:normalize=0:duration=first,loudnorm=I=-14:TP=-1.0:LRA=9[a]"
    & ffmpeg -y -hide_banner -loglevel error -i (Join-Path $raw "trailer_raw.avi") -i (Join-Path $film "trailer_music.wav") `
        -filter_complex $fc -map 0:v -map "[a]" -t 57.5 -vf "scale=1920:1080:flags=lanczos:in_range=pc:out_range=tv,format=yuv420p" -color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709 -ar 48000 `
        -c:v libx264 -preset veryfast -crf 19 -r 30 -c:a aac -b:a 192k -movflags +faststart (Join-Path $raw "Thawline-Trailer.mp4")
}
Get-ChildItem $raw -Filter "Thawline-*" | Select-Object Name, Length
