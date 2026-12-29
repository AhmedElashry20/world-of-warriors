#!/bin/sh
# Pictures of what the player's own hands do, moment by moment (Source/WorldOfWarriors/Tests/WowHandsTests.cpp).
# Build the editor target first. The pictures: Saved/Screenshots/MacEditor/Hands_<weapon>_<scene>_<number>.png
# Usage: sh Tools/hands.sh [map, default Test] [scenes, by how their names begin: "rifle_reload,shotgun"; "*_aim": of every weapon]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Hands.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Test}" \
	-game -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	${2:+-WowHands="$2"} -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Hands; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error)|LogWow: (Warning|Error)" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG"
