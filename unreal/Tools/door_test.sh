#!/bin/sh
# A house's door under the player's own hand (Source/WorldOfWarriors/Tests/WowDoorTests.cpp): it stops him shut, Use
# opens it, he walks in and shuts it behind him; the street's people and the machine's soldiers open it on their way.
# Build the editor target first.
# Usage: sh Tools/door_test.sh [map, default Beirut]
#        sh Tools/door_test.sh look <map> [hour]     pictures of one (Saved/Screenshots/*/Door_*)      UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/DoorTest.log"
if [ "$1" = look ]; then
	caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${2:-Beirut}?game=tdm?bots=0" \
		-game -RenderOffscreen -windowed -ResX=1600 -ResY=900 -culture=ar -unattended -nosplash -nosound -abslog="$LOG" -WowHour="${3:-10}" ${DOOR:+-WowDoor=$DOOR} \
		-ExecCmds="r.VSync 0,${CVARS:+$CVARS,}Automation RunTests WorldOfWarriors.DoorLook; Quit" >/dev/null 2>&1
	grep -E "LogAutomationController.*(Test Completed|Error)|Fatal|Ensure" "$LOG" | sed -E 's/^.*LogAutomationController: //' | cut -c1-240
	grep -q "Test Completed. Result={Success}" "$LOG"
	exit $?
fi
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Beirut}?game=tdm?bots=0" \
	-game -nullrhi -culture=ar -unattended -nosplash -nosound -abslog="$LOG" -ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Doors; Quit" >/dev/null 2>&1
grep -E "LogAutomationController.*(DOOR|Test Completed|Error)|Fatal|Ensure" "$LOG" | sed -E 's/^.*(LogAutomationController|LogTemp): //' | cut -c1-240
grep -q "Test Completed. Result={Success}" "$LOG"
