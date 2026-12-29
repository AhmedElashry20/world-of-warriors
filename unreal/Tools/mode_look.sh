#!/bin/sh
# Pictures of what the modes put into a city (Source/WorldOfWarriors/Tests/WowModeLookTests.cpp): the squad
# standing ready and its briefing, the places fought for, the storm that closes in, a supply drop.
# Build the editor target first; Tools/import_modes.py must have been run on the level.
# Usage: sh Tools/mode_look.sh [map, default Cairo] [what, default "posts,storm,drop"; also start] [hour, default "": the map's own light] [culture, default ar]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
MAP=${1:-Cairo}
LOG="$ROOT/Saved/Logs/ModeLook_$MAP.log"
# (Bots alone for the pictures of the ground; with a player in it for the briefing.)
case "$2" in *start*) OPT="?game=dom?warmup=240";; *) OPT="?game=tdm?warmup=600?demo=1";; esac
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP$OPT" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1600}" -ResY="${HEIGHT:-900}" -culture="${4:-ar}" -unattended -nosplash -nosound -abslog="$LOG" \
	-WowHour="${3:--1}" -WowModeLook="${2:-posts,storm,drop}" -ExecCmds="r.VSync 0,t.MaxFPS 0,Automation RunTests WorldOfWarriors.ModeLook; Quit" > /dev/null 2>&1
grep -E "SHOT|LogAutomationController.*(Test Completed|Error)|OutOfMemory|Failed to compile" "$LOG" | cut -c1-240
grep -q "Test Completed. Result={Success}" "$LOG"
