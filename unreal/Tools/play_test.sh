#!/bin/sh
# Plays a map in its own window for a minute and a half and checks the spawns, walking, running,
# aiming, hitting, dying, coming back, the bots' match and the weapon table; prints the
# frame rate (Source/WorldOfWarriors/Tests/WowPlayTests.cpp). Build the editor target first.
# Usage: sh Tools/play_test.sh [culture, default ar] [map, default Test] [options, as "?time=night?game=dom"]      UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/PlayTest.log"
# (Drawn off screen: macOS stops drawing a window behind others or with the screen locked.)
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${2:-Test}$3" \
	-game -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture="${1:-ar}" -unattended -nosplash -nosound -abslog="$LOG" \
	-ExecCmds="r.VSync 0,t.MaxFPS 0,Automation RunTests WorldOfWarriors.Play; Quit"
grep -E "LogAutomationController.*(Test Completed|Error)|LogAutomationCommandLine|FRAMES|BOTS" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG" && ! grep -q "Test Completed. Result={Fail" "$LOG"
