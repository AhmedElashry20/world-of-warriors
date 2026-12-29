#!/bin/sh
# Pictures and numbers of a map as a chosen machine draws it (Config/DefaultDeviceProfiles.ini), taken on
# this Mac: the mobile renderer and its shaders for the phones and the tablet, the desktop's for the rest.
# A real phone's GPU, memory and heat are not what is measured here: its triangles, draw calls and
# textures are. (Source/WorldOfWarriors/Tests/WowLookTests.cpp takes the pictures, WowDeviceTests.cpp
# the numbers.)
# Usage: sh Tools/phone_look.sh [map, default Cairo] [machine, default Phone_High] ["name,x,y,z,tx,ty,tz;..."]
#   Machines: Phone_Low Phone_High Tablet Deck Pc_Low Pc_Middle Pc_High Pc_Epic (or none: as the Mac is).
#   HOUR: Life mode's hour.  WIDTH, HEIGHT: the screen's size.  CVARS: more console commands, by commas.
#   ES31=1 with a desktop machine: the mobile renderer all the same.  TESTS: other tests than the look.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
MAP=${1:-Cairo}
WHO=${2:-Phone_High}
LOG="$ROOT/Saved/Logs/Phone_${MAP}_$WHO.log"
VIEWS=$3
if [ -z "$VIEWS" ]; then VIEWS=$(python3 "$ROOT/Tools/city_views.py" "$MAP"); fi
MOBILE=
case $WHO in Phone_* | Tablet) MOBILE=-featureleveles31 ;; esac
[ -n "$ES31" ] && MOBILE=-featureleveles31
PROFILE=
[ "$WHO" = none ] || PROFILE=-DeviceProfile=$WHO
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP" \
	-game $MOBILE $PROFILE -RenderOffscreen -windowed -ResX="${WIDTH:-1600}" -ResY="${HEIGHT:-720}" -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	-WowHour="${HOUR:--1}" -WowViews="$VIEWS" -WowMark="${WHO}_$MAP" -ExecCmds="r.VSync 0,t.MaxFPS 0,${CVARS:+$CVARS,}Automation RunTests ${TESTS:-WorldOfWarriors.Look}; Quit" > /dev/null 2>&1
grep -E "VIEW|MEASURE|LogAutomationController.*(Test Completed|Error)|Failed to compile Material" "$LOG" | cut -c1-400
grep -q "Test Completed. Result={Success}" "$LOG"
