#!/bin/sh
# The soldier's own moves on a client of a dedicated server, with a net's delay and losses between the
# two: they come out as alone, and the server hardly ever has to put them right
# (Source/WorldOfWarriors/Tests/WowMoveTests.cpp). Build the editor target first.
# Usage: sh Tools/net_moves.sh [map, default Test] [delay each way, ms, default 40] [losses, percent, default 1]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
BIN="$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor"
rm -f "$ROOT/Saved/Logs/NetServer.log"
LAG="-PktLag=${2:-40} -PktLoss=${3:-1}"
"$BIN" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${1:-Test}" -server -ExecCmds="p.NetShowCorrections 1" -port=7790 -unattended -nosplash -nosound $LAG \
	-abslog="$ROOT/Saved/Logs/NetServer.log" > /dev/null 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT INT TERM
for _ in $(seq 120); do
	grep -q "GameNetDriver.*listening\|IpNetDriver listening" "$ROOT/Saved/Logs/NetServer.log" 2>/dev/null && break
	sleep 1
done
"$BIN" "$ROOT/WorldOfWarriors.uproject" 127.0.0.1:7790 -game -nullrhi -unattended -nosplash -nosound $LAG -abslog="$ROOT/Saved/Logs/NetClient.log" \
	-ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Play.Moves; Quit" > /dev/null 2>&1
grep -E "LogAutomationController.*(Test Completed|Error|NET | took )" "$ROOT/Saved/Logs/NetClient.log" | sed -E 's/^\[[^]]*\]\[ *[0-9]+\]LogAutomationController: //'
grep -q "Test Completed. Result={Success}" "$ROOT/Saved/Logs/NetClient.log"
