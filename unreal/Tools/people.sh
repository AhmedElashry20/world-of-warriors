#!/bin/sh
# The people of the cities (Source/WorldOfWarriors/Tests/WowPeopleTests.cpp). Build the editor target first.
# Usage: sh Tools/people.sh lineup "cairo,dubai,..."     those of each city side by side
#        sh Tools/people.sh street Cairo [hour] [views]  a city's own level: pictures, what they cost, a shot
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/People.log"
if [ "$1" = lineup ]; then
	MAP=Test; TEST=Lineup; SAY=-WowPeople="$2"
else
	MAP=${2:-Cairo}; TEST=Street; SAY="-WowHour=${3:--1} -WowPeopleViews=${4:-4}"
fi
# (SAY is several words.)
# shellcheck disable=SC2086
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1920}" -ResY="${HEIGHT:-1080}" -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	$SAY ${WEATHER:+-WowWeather=$WEATHER} -ExecCmds="r.VSync 0,t.MaxFPS 0,${CVARS:+$CVARS,}Automation RunTests WorldOfWarriors.People.$TEST; Quit" > /dev/null 2>&1
grep -E "VIEW|SHOT:|LogWowCrowd|LogAutomationController.*(Test Completed|Error)|Failed to compile" "$LOG" | cut -c1-300
grep -q "Test Completed. Result={Success}" "$LOG"
