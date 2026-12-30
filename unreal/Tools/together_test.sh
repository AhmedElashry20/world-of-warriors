#!/bin/sh
# Two copies of the game on this Mac, through the menu's own pages: one opens a room, the other finds it,
# goes in, sees who plays, leaves, comes back to its seat, and is told when the host goes
# (Source/WorldOfWarriors/Tests/WowTogetherTests.cpp). Pictures: Saved/Screenshots/MacEditor/Together_*.png.
# Build the editor target first. Usage: sh Tools/together_test.sh [culture, default ar]
# UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
OUT="$ROOT/Saved/Together"; rm -rf "$OUT"; mkdir -p "$OUT/say"
run() { # <role> <name>
	caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/Test?game=menu" \
		-game -RenderOffscreen -windowed -ResX=1920 -ResY=1080 -culture="${CULTURE:-ar}" -unattended -nosplash -nosound -abslog="$OUT/$1.log" \
		-WowRole="$1" -WowName="$2" -WowDevice="trial$1" -WowTogetherOut="$OUT/say" \
		-ExecCmds="r.VSync 0,t.MaxFPS 60,Automation RunTests WorldOfWarriors.Together; Quit" >/dev/null 2>&1
}
CULTURE=${1:-ar}
run host "Salem" & HOST=$!
run guest "Nasser" & GUEST=$!
wait $HOST; wait $GUEST
BAD=0
for R in host guest; do
	grep -E "TOGETHER $R|LogAutomationController.*(Test Completed|Error)|In the room after" "$OUT/$R.log" | sed "s/^.*Display: //" | cut -c1-200
	grep -q "Test Completed. Result={Success}" "$OUT/$R.log" || BAD=1
done
exit $BAD
