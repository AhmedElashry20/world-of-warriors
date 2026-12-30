#!/bin/sh
# Plays the story's missions from the briefing to the car, one after the other, each in its own city, by
# simulated keys (Source/WorldOfWarriors/Tests/WowStoryTests.cpp), and prints how long every step took,
# how often the player fell, and where there was no way. Build the editor target first.
# Usage: sh Tools/story_test.sh [missions, as "m1 m5", default all]      UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
STORY="$ROOT/Content/Data/Story"; LOGS="$ROOT/Saved/Logs"; BAD=0
WANT=${1:-$(sed 's/_.*//' "$STORY/order.txt")}
for M in $WANT; do
	FILE=$(ls "$STORY/${M}"_*.story | head -1); ID=$(basename "$FILE" .story)
	# (By the data's name, "riyadh_olaya"; the level is RiyadhOlaya.)
	MAP=$(sed -n 's/^map=//p' "$FILE" | awk -F_ '{ for (I = 1; I <= NF; ++I) printf "%s", toupper(substr($I, 1, 1)) substr($I, 2) }')
	TIME=$(sed -n 's/^time=//p' "$FILE")
	caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP?game=story?mission=$ID?time=$TIME" \
		-game -RenderOffscreen -windowed -ResX=960 -ResY=540 -culture=ar -unattended -nosplash -nosound -abslog="$LOGS/Story-$M.log" \
		-ExecCmds="r.VSync 0,t.MaxFPS 0,Automation RunTests WorldOfWarriors.Story.Mission; Quit" >/dev/null 2>&1
	echo "== $ID ($MAP)"
	grep -aE "LogAutomationController: (Error: |Warning: )?(STEP|EYES|WON|LOST|NO WAY|STUCK|Out of time|Three times)|Test Completed" "$LOGS/Story-$M.log" | sed -E 's/^.*LogAutomationController: //' | cut -c1-200
	grep -q "Test Completed. Result={Success}" "$LOGS/Story-$M.log" || BAD=$((BAD + 1))
done
echo "$BAD not won"
exit $BAD
