#!/bin/sh
# Plays whole matches of a mode with bots alone, nothing drawn, as fast as the machine can, and prints
# what came of them (Source/WorldOfWarriors/Tests/WowModeTests.cpp). Build the editor target first.
# Usage: sh Tools/mode_test.sh [map, default Cairo] [options, default "?game=tdm"] [seconds at most, default 1500] [rounds, default 1]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
MAP=${1:-Cairo}
OPT="${2:-?game=tdm}?demo=1"   # (nobody plays: bots fill both sides)
LOG="$ROOT/Saved/Logs/Mode_${MAP}_$(echo "$OPT" | sed 's/.*game=\([a-z]*\).*/\1/').log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP$OPT" \
	-server -nullrhi -benchmark -FPS=30 -culture=en -unattended -nosplash -nosound -abslog="$LOG" \
	-WowModeFor="${3:-1500}" -WowRounds="${4:-1}" -ExecCmds="Automation RunTests WorldOfWarriors.Modes.Match; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error)|START|RESULT|RETURN|BOTS|MODE " "$LOG" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-700 | awk '!s[$0]++'
grep -q "Test Completed. Result={Success}" "$LOG"
