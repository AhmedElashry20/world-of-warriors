#!/bin/sh
# A server and its clients on this machine, each its own process, playing the set list of
# Source/WorldOfWarriors/Tests/WowNetTrial.cpp by simulated keys; then the table of what each held
# (Tools/net_table.py). Build the editor target first. Every process started here is stopped here.
# Usage: sh Tools/net_test.sh [clients, default 2] [plan: full, crowd, cheat] [ping ms, 0] [jitter ms, 0] [loss %, 0]
#   MAP: another map than Test.  PORT: the server's (7777).
#   Each client has a wardrobe of its own, Saved/Store/Trial_<name>.json (ALI, OMAR ..), so the player's is not touched.
#   ONLINE_ARGS: more options for every client.  SECONDS_MOST: how long before it is given up (300).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
BIN="$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor"
N=${1:-2}; PLAN=${2:-full}; PING=${3:-0}; JITTER=${4:-0}; LOSS=${5:-0}; PORT=${PORT:-7777}
NAME=${NAME:-${PLAN}_${N}_${PING}_${JITTER}_${LOSS}}
OUT="$ROOT/Saved/NetTrial/$NAME"
rm -rf "$OUT"; mkdir -p "$OUT"
# (Half of the way's delay at each end, on what it sends: the ping is the way there and back.)
LINE=""
[ "$PING" != 0 ] && LINE="-PktLag=$((PING / 2)) -PktLagVariance=$((JITTER / 2))"
[ "$LOSS" != 0 ] && LINE="$LINE -PktLoss=$LOSS"
COMMON="-unattended -nosplash -nosound -nullrhi -NSAppSleepDisabled YES -WowTrialOut=$OUT -WowTrialPlan=$PLAN -WowTrialPlayers=$N $LINE"
PIDS=""
stop() { for P in $PIDS; do kill "$P" 2>/dev/null; done; sleep 2; for P in $PIDS; do kill -9 "$P" 2>/dev/null; done; }
trap 'stop; exit 1' INT TERM
"$BIN" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${MAP:-Test}?game=tdm" -server -port="$PORT" -WowTrial=server $COMMON -abslog="$OUT/server.log" >/dev/null 2>&1 &
SERVER=$!; PIDS="$PIDS $SERVER"
caffeinate -i -w "$SERVER" &
T=0
until grep -q "Engine is initialized\|Bringing World" "$OUT/server.log" 2>/dev/null && grep -q "listening on port" "$OUT/server.log"; do
	sleep 1; T=$((T + 1)); [ $T -gt 180 ] && { echo "the server never came up"; stop; exit 1; }
done
for I in $(seq 1 "$N"); do
	W=$(echo "ALI OMAR SAAD ZAID NOOR HANI" | cut -d' ' -f"$I")
	"$BIN" "$ROOT/WorldOfWarriors.uproject" "127.0.0.1:$PORT?wow_name=$W" -game -WowTrial="$W" -WowStore="Trial_$W" $COMMON $ONLINE_ARGS -ExecCmds="t.MaxFPS 60" -abslog="$OUT/$W.log" >/dev/null 2>&1 &
	PIDS="$PIDS $!"
	sleep 1
done
T=0
while kill -0 "$SERVER" 2>/dev/null; do
	[ "$T" = 45 ] && [ -n "$PEAK" ] && ps -o rss=,%cpu=,pri=,nice=,state= -p "$(echo $PIDS | tr ' ' ',')"
	sleep 1; T=$((T + 1)); [ $T -gt "${SECONDS_MOST:-300}" ] && { echo "given up after ${T}s"; break; }
done
stop
python3 "$ROOT/Tools/net_table.py" "$OUT"
