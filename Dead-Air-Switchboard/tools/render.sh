#!/bin/bash
# Records one cut from the real game: tools/render.sh stills|trailer|walk1|walk2 [extra film args]
cd "$(dirname "$0")/.."; R="$(cygpath -m "$PWD")"
GD="${GODOT:-/c/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"   # set GODOT to your own copy
CUT=$1; shift; A=(--film --cut=${CUT%[12]} --seed=3)
[ "${CUT%[12]}" = walk ] && A+=(--part=${CUT#walk})   # the walkthrough records in two halves, side by side
M=()
if [ "$CUT" = stills ]; then A+=(--shots="$R/build/screenshots"); else A+=(--shots="$R/build/raw"); M=(--write-movie "$R/build/raw/$CUT.avi"); fi
[ "${CUT%[12]}" = walk ] && A+=(--timeline="$R/build/narration.json")
cp tools/film_override.cfg override.cfg      # delete it when every recording is finished
"$GD" --path . --fixed-fps 30 --disable-vsync "${M[@]}" -- "${A[@]}" "$@" 2>&1 | grep -E "FILM|BEAT|ERROR|Parse|at:"
