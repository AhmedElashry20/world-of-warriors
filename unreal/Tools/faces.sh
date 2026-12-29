#!/bin/sh
# Close pictures of the soldiers' faces and of what a face does (Source/WorldOfWarriors/Tests/WowFaceTests.cpp).
# Build the editor target and run Tools/import_faces.py first.
# Usage: sh Tools/faces.sh [map, default Riyadh; "Riyadh?time=night" by night] [only the pictures whose names hold this, e.g. Salem_]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Faces.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Riyadh}" \
	-game -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	${2:+-WowFaces="$2"} -ExecCmds="r.VSync 0,t.MaxFPS 60,Automation RunTests WorldOfWarriors.Faces; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error|FACE)" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG"
