#!/bin/sh
# Watches the bots play a match among themselves, without drawing and as fast as the machine can
# (Source/WorldOfWarriors/Tests/WowBotTests.cpp): kills a minute, their time, who stood about.
# Build the editor target first.
# Usage: sh Tools/bots_test.sh [map, default Riyadh] [options, e.g. "?game=dom?time=night"] [seconds, default 300] [least kills a minute]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Bots.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Riyadh}${2}" \
	-game -nullrhi -unattended -nosplash -nosound -abslog="$LOG" -WowWatch="${3:-300}" -WowLeast="${4:-0}" \
	-ExecCmds="t.MaxFPS 0,Automation RunTests WorldOfWarriors.Bots; Quit" > /dev/null 2>&1
echo "== ${1:-Riyadh}${2}"
grep -E "LogAutomationController.*(Test Completed|Error|MATCH|TIME|SHOTS|STOOD|WALKED|FLAGS)" "$LOG" | sed -E 's/^\[[^]]*\]\[ *[0-9]+\]LogAutomationController: //'
grep -q "Test Completed. Result={Success}" "$LOG"
