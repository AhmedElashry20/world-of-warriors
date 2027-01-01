#!/bin/sh
# Plays a whole round of the combat operation by simulated keys, with pictures of every part of it
# (Source/WorldOfWarriors/Tests/WowOpTests.cpp), at a fixed 30 frames a second so the strips are even.
# Build the editor target first; Tools/import_plane.py must have made /Game/Op.
# Usage: sh Tools/op_test.sh [map, default Test] [only the pictures of these steps, e.g. leap,canopy] [fast: stop after the landing]
#   WOW_MORE: more of the game's options, as -WowStore=Test (what Tools/store_test.sh Match left him wearing).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/OpTest.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Test}?game=op${WOW_URL}" \
	-game ${WOW_DRAW:--RenderOffscreen} -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	-UseFixedTimeStep -fps=30 ${2:+-WowOp="$2"} ${3:+-WowOpFast} $WOW_MORE -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Op; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error)|OP |operation:" "$LOG" | cut -c1-260
grep -q "Test Completed. Result={Success}" "$LOG"
