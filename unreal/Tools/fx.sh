#!/bin/sh
# Strips of pictures of the effects as they happen (Source/WorldOfWarriors/Tests/WowFxTests.cpp).
# Build the editor target first; the effects themselves are made by Tools/import_fx.py.
# Usage: sh Tools/fx.sh [map, default Test] [only the scenes whose names hold one of these, e.g. "frag,smoke"]
#   AT="x,y,z,tx,ty,tz": where they are played, looking at what, in the map's metres.  HOUR: the hour of day.
#   WIDTH, HEIGHT: the pictures' size.  CVARS: more console commands, separated by commas.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Fx.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Test}" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1280}" -ResY="${HEIGHT:-720}" -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	${2:+-WowFx="$2"} ${AT:+-WowFxAt="$AT"} ${HOUR:+-WowHour=$HOUR} $EXTRA \
	-ExecCmds="r.VSync 0,t.MaxFPS 0,${CVARS:+$CVARS,}Automation RunTests WorldOfWarriors.Fx; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error|FX )|LogMaterial.*(rror|ailed)|Fatal|Assertion" "$LOG" | cut -c1-300
grep -q "Test Completed. Result={Success}" "$LOG"
