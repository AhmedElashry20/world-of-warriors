#!/bin/sh
# Pictures of wounds being dressed, by the player's own eyes and by another's, and of what lies about to
# be taken, and what that costs (Source/WorldOfWarriors/Tests/WowKitTests.cpp). Build the editor target first.
# Usage: sh Tools/kit_look.sh [map, default Riyadh] [only the pictures whose names hold one of these: Fp_kit+Loot_city]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Kit.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Riyadh}" \
	-game -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	${2:+-WowKit="$2"} -ExecCmds="r.VSync 0,t.MaxFPS 0,Automation RunTests WorldOfWarriors.Kit; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error|KIT)" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG"
