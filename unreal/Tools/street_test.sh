#!/bin/sh
# The street's things under the player's own fire (Source/WorldOfWarriors/Tests/WowStreetTests.cpp): a parked car
# goes up with the tenth shot, a grenade spills a stall, what it spilt holds nobody up, and a shop's goods tumble. Build the editor target first.
# Usage: sh Tools/street_test.sh [map, default Riyadh]      UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/StreetTest.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Riyadh}?game=tdm?bots=0" \
	-game -nullrhi -culture=ar -unattended -nosplash -nosound -abslog="$LOG" -ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Street; Quit" >/dev/null 2>&1
grep -E "LogAutomationController.*(CAR|FIRE|SPILT|WALKED|GOODS|Test Completed|Error)|STREET|Fatal|Ensure" "$LOG" | sed -E 's/^.*(LogAutomationController|LogTemp): //' | cut -c1-240
grep -q "Test Completed. Result={Success}" "$LOG"
