#!/bin/sh
# Pictures of every page of the main menu over its scene, driven by the arrow keys and a gamepad's
# buttons (Source/WorldOfWarriors/Tests/WowMenuTests.cpp): Saved/Screenshots/MacEditor/Menu_<page>.png.
# Build the editor target first.
# Usage: [WIDTH=1280 HEIGHT=720] sh Tools/menu_test.sh [culture, default ar] [pages, as "play,settings"; default all] [map, default Riyadh] [options, as "?time=sunset"]
#   FIT=1: the graphics levels are fitted to this machine first, as at a first start.
# UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/MenuTest.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${3:-Riyadh}?game=menu$4" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1920}" -ResY="${HEIGHT:-1080}" -culture="${1:-ar}" -unattended -nosplash -nosound -abslog="$LOG" \
	${2:+-WowPages=$2} ${FIT:+-WowFit} -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Menu; Quit"
grep -E "LogAutomationController.*(Test Completed|Error)|LogAutomationCommandLine" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG" && ! grep -q "Test Completed. Result={Fail" "$LOG"
