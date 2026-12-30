#!/bin/sh
# Pictures of the soldier with each kind of weapon, in the player's own view and as others see it
# (Source/WorldOfWarriors/Tests/WowPoseTests.cpp). Build the editor target first.
# Usage: sh Tools/poses.sh [map, default Riyadh] [only the pictures whose names hold one of these, e.g. Fp_rifle,Strip_walk]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
LOG="$ROOT/Saved/Logs/Poses.log"
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Riyadh}" \
	-game -UseFixedTimeStep -FPS=60 -RenderOffscreen -windowed -ResX="${WIDTH:-1280}" -ResY="${HEIGHT:-720}" -culture=ar -unattended -nosplash -nosound -abslog="$LOG" \
	${2:+-WowPoses="$2"} ${WEATHER:+-WowWeather=$WEATHER} -ExecCmds="r.VSync 0,t.MaxFPS 60,Automation RunTests WorldOfWarriors.Pose; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error|POSE)" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG"
