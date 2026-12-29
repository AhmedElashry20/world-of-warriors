#!/bin/sh
# Listens to a map: which sounds play at a list of places and hours, the quiet after a shot, shots from each kind
# of place, a whole fight (Source/WorldOfWarriors/Tests/WowListenTests.cpp). Nothing comes out of the
# loudspeakers and nothing is drawn; what would be heard is written to Saved/Listen as wav files, which
# Tools/listen.py measures and pictures. Build the editor target first.
# Usage: sh Tools/listen.sh [map, default Riyadh] [stops "name,kind of place,hour,wind,rain,dust;...", default the test's] [seconds at each, default 20]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
MAP=${1:-Riyadh}
LOG="$ROOT/Saved/Logs/Listen_$MAP.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP" \
	-game -nullrhi -NonRealtimeAudio -unattended -nosplash -culture=ar -abslog="$LOG" ${2:+-WowStops="$2"} -WowListen="${3:-20}" \
	-ExecCmds="t.MaxFPS 0,Automation RunTests WorldOfWarriors.Listen; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error|LISTEN|HUSH|SHOTS|COST)|Wow ambience: no recording" "$LOG" | sed -E 's/^\[[^]]*\]\[ *[0-9]+\]LogAutomationController: //' | awk '!s[$0]++'
grep -q "Test Completed. Result={Success}" "$LOG"
