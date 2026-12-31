#!/bin/sh
# The shops behind the city's glass: their shapes, their pictures (taken by Unreal), the two sheets made of them, and those
# as the textures in the game. Needs the card: no other copy of the engine beside it.
# Usage: sh Tools/indoors.sh [numbers, as 0,3]      with numbers: only those pictures, for a look at them
#        UE_ROOT: the engine's folder; PYTHON: one with numpy, scipy and Pillow
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
PY=${PYTHON:-python3}
LOG="$ROOT/Saved/Logs/Indoors.log"
python3 "$ROOT/Tools/make_indoors.py" $1 || exit 1
rm -rf "$ROOT/Content/IndoorsForAWhile"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" -RenderOffscreen -unattended -nosplash -nosound -abslog="$LOG" \
	-ExecCmds="r.VSync 0,py \"$ROOT/Tools/import_indoors.py\"" > /dev/null 2>&1
rm -rf "$ROOT/Content/IndoorsForAWhile"
grep -oE "\[streets\] indoors.*|LogPython: Error.*|Fatal.*|appError.*" "$LOG" | sort -u | cut -c1-240
[ -n "$1" ] && exit 0
"$PY" "$ROOT/Tools/make_indoors.py" sheet && "$UE/Engine/Binaries/Mac/UnrealEditor-Cmd" "$ROOT/WorldOfWarriors.uproject" -run=pythonscript -script="$ROOT/Tools/import_indoors.py sheets" \
	-unattended -nosplash -AllowCommandletRendering -abslog="$ROOT/Saved/Logs/IndoorsSheets.log" > /dev/null 2>&1
grep -oE "\[streets\] indoors.*|LogPython: Error.*" "$ROOT/Saved/Logs/IndoorsSheets.log" | sort -u
