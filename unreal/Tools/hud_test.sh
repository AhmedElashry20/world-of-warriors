#!/bin/sh
# Pictures of the HUD in a match, state by state (Source/WorldOfWarriors/Tests/WowHudTests.cpp):
# Saved/Screenshots/MacEditor/Hud_<state>.png. Build the editor target first.
# Usage: [WIDTH=1280 HEIGHT=720] sh Tools/hud_test.sh [culture, default ar] [states, as "hip,aim"; default all] [map, default Riyadh] [options, as "?game=dom"]
# UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/HudTest.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${3:-Riyadh}?bots=easy?limit=12$4" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1920}" -ResY="${HEIGHT:-1080}" -culture="${1:-ar}" -unattended -nosplash -nosound -abslog="$LOG" \
	${2:+-WowHud=$2} -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Hud; Quit"
grep -E "LogAutomationController.*(Test Completed|Error)|LogAutomationCommandLine" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG" && ! grep -q "Test Completed. Result={Fail" "$LOG"
