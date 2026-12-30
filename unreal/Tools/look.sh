#!/bin/sh
# Pictures of a map from chosen places at a chosen hour, with the frame rate at each
# (Source/WorldOfWarriors/Tests/WowLookTests.cpp). Build the editor target first.
# Usage: sh Tools/look.sh [map, default Riyadh] [Life mode's hour, default "": a match's own light] [views "name,x,y,z,tx,ty,tz;..."]
#   WEATHER=clear|dusty|storm|rain: that weather, held.
#   TRIES: every view again for each of several settings (the test's file tells how).  WIDTH, HEIGHT: the picture's size.  CVARS: more console commands, separated by commas.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Look.log"
MAP=${1:-Riyadh}
VIEWS=${3:-"turki_w,71,1.7,-138,-34,3,-108;turki_e,-79,1.7,-100,20,3,-124;masmak,40,1.7,-60,86,5,-51;thumeiri,74,1.7,24,20,3,42;fort,30,1.7,-20,86,6,-51;air,120,70,60,-20,0,-70"}
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1920}" -ResY="${HEIGHT:-1080}" -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	-WowHour="${2:--1}" ${WEATHER:+-WowWeather=$WEATHER} -WowViews="$VIEWS" ${TRIES:+-WowTries="$TRIES"} -ExecCmds="r.VSync 0,t.MaxFPS 0,${CVARS:+$CVARS,}Automation RunTests WorldOfWarriors.Look; Quit" > /dev/null 2>&1
grep -E "VIEW|SEES|LogAutomationController.*(Test Completed|Error)" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG"
