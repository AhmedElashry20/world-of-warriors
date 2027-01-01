#!/bin/sh
# The trains on a city's raised lines keep their times (Source/WorldOfWarriors/Tests/WowTrainTests.cpp). Build the editor target first.
# Usage: sh Tools/trains_test.sh [map, default RiyadhKafd]      UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/TrainsTest.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-RiyadhKafd}?game=tdm?bots=0" \
	-game -nullrhi -culture=ar -unattended -nosplash -nosound -abslog="$LOG" -ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Trains; Quit" >/dev/null 2>&1
grep -E "LogAutomationController.*(TRAINS|Test Completed|Error)|Fatal|Ensure" "$LOG" | sed -E 's/^.*(LogAutomationController|LogTemp): //' | cut -c1-240
grep -q "Test Completed. Result={Success}" "$LOG"
