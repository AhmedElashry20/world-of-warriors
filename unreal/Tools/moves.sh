#!/bin/sh
# Plays the soldier's own moves on a stage over a map (Source/WorldOfWarriors/Tests/WowMoveTests.cpp),
# checks them, and pictures each: eight moments of it, joined into Saved/Moves/<name>.jpg.
# Build the editor target first.
# Usage: sh Tools/moves.sh [only these, e.g. slide,vault] [map, default Test] [eyes: by the soldier's own eyes]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Moves.log"
rm -f "$ROOT"/Saved/Screenshots/*/Move_*.png
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${2:-Test}" \
	-game -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	-WowStrips ${1:+-WowMoves="$1"} ${3:+-WowEyes} -ExecCmds="r.VSync 0,t.MaxFPS 60,Automation RunTests WorldOfWarriors.Play.Moves; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error| took )" "$LOG"
swift "$ROOT/Tools/strip.swift" "$ROOT/Saved/Screenshots/MacEditor" "$ROOT/Saved/Moves" Move_
grep -q "Test Completed. Result={Success}" "$LOG"
