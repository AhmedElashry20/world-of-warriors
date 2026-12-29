#!/bin/sh
# Plays the open map with fingers on the glass and with a gamepad, by the window's own events, and checks
# what the soldier does (Source/WorldOfWarriors/Tests/WowHandsTests.cpp). Build the editor target first.
# Pictures: Saved/Screenshots/MacEditor/Hands_*.png.
# Usage: sh Tools/hands_test.sh [Glass|Pad|all] [culture, default ar] [map, default Test]
#   WIDTH, HEIGHT: the glass (default 1560x720, a long phone); NOTCH=left,top,right,bottom: shares of its
#   height kept clear; MM: its height in millimetres (a tablet's 160: smaller buttons); ES31=1: the phones' renderer.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/HandsTest.log"
WHAT=${1:-all}; [ "$WHAT" = all ] && WHAT= || WHAT=.$WHAT
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${3:-Test}" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1560}" -ResY="${HEIGHT:-720}" -culture="${2:-ar}" -unattended -nosplash -nosound -abslog="$LOG" \
	${NOTCH:+-WowNotch=$NOTCH} ${MM:+-WowGlassMm=$MM} ${ES31:+-featureleveles31} \
	-ExecCmds="r.VSync 0,t.MaxFPS 0,Automation RunTests WorldOfWarriors.Hands$WHAT; Quit"
grep -E "LogAutomationController.*(Test Completed|Error)|LogAutomationCommandLine" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG" && ! grep -q "Test Completed. Result={Fail" "$LOG"
