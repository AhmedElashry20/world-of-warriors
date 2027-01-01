#!/bin/sh
# How the wounded are raised, played by simulated keys and pictured (Source/WorldOfWarriors/Tests/WowReviveTests.cpp).
# Build the editor target first. Usage: sh Tools/revive.sh [map, default RiyadhKafd] [hour: dawn noon sunset night, default noon]  (WEATHER=clear|rain|...)
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Revive.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-RiyadhKafd}?game=op?time=${2:-noon}" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1600}" -ResY="${HEIGHT:-900}" -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	-UseFixedTimeStep -fps=30 ${WEATHER:+-WowWeather=$WEATHER} -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Revive; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error)" "$LOG" | cut -c1-260
grep -q "Test Completed. Result={Success}" "$LOG"
