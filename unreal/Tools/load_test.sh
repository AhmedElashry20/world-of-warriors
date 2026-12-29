#!/bin/sh
# How much one server process carries: a dedicated server (the editor's program as -server) with a
# match of a given size, some real clients that play in it and bots in the other places, for a few
# minutes; then what the server measured of itself (tick, bytes, memory) and what the machine says it
# used. Everything on this Mac; every process started here is stopped here.
# Usage: sh Tools/load_test.sh [soldiers, 16] [clients, 2] [map, Test] [servers at once, 1] [mode, tdm]
#   MINUTES: how long it is watched after everybody is in (2).   UE_ROOT: the engine.
# A match's first clients come to its first server; with more servers each has `clients` of its own.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
BIN="$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor"
SIZE=${1:-16}; CLIENTS=${2:-2}; MAP=${3:-Test}; SERVERS=${4:-1}; MODE=${5:-tdm}
NAME="${MAP}_${MODE}_${SIZE}_${CLIENTS}_${SERVERS}"
OUT="$ROOT/Saved/LoadTest/$NAME"; rm -rf "$OUT"; mkdir -p "$OUT"
PORT=7841
PIDS=""; SERVER_PIDS=""
stop() { for P in $PIDS; do kill "$P" 2>/dev/null; done; sleep 4; for P in $PIDS; do kill -9 "$P" 2>/dev/null; done; }
trap 'stop; exit 1' INT TERM
I=0
while [ $I -lt "$SERVERS" ]; do
	env -u WOW_BACKEND_URL "$BIN" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/$MAP?game=$MODE?team=$((SIZE / 2))?minutes=60?MaxPlayers=$((SIZE + 4))" -server \
		-port=$((PORT + I)) -WowServerDir="$OUT" -WowInstance="s$I" -unattended -nosplash -nosound -nullrhi -NSAppSleepDisabled YES -abslog="$OUT/server$I.log" >/dev/null 2>&1 &
	SERVER_PIDS="$SERVER_PIDS $!"; PIDS="$PIDS $!"; I=$((I + 1))
done
I=0
while [ $I -lt "$SERVERS" ]; do
	T=0; until [ -s "$OUT/s$I.json" ]; do sleep 1; T=$((T + 1)); [ $T -gt 300 ] && { echo "server $I never came up"; tail -3 "$OUT/server$I.log"; stop; exit 1; }; done
	J=0
	while [ $J -lt "$CLIENTS" ]; do
		"$BIN" "$ROOT/WorldOfWarriors.uproject" "127.0.0.1:$((PORT + I))" -game -nullrhi -nosound -unattended -nosplash -NSAppSleepDisabled YES -WowDevice="load$I$J" \
			-abslog="$OUT/client$I-$J.log" -ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Load.Player" >/dev/null 2>&1 &
		PIDS="$PIDS $!"; J=$((J + 1)); sleep 1
	done
	I=$((I + 1))
done
# Everybody in (the players the servers count), then watched.
T=0
until [ "$(cat "$OUT"/s*.json | tr ',' '\n' | sed -n 's/"players"://p' | paste -sd+ - | bc)" = $((SERVERS * CLIENTS)) ]; do
	sleep 1; T=$((T + 1)); [ $T -gt 240 ] && { echo "not everybody came in"; cat "$OUT"/s*.json; break; }
done
echo "everybody is in; watched for ${MINUTES:-2} min"
WATCH=$(( ${MINUTES:-2} * 60 / 5 )); N=0
while [ $N -lt $WATCH ]; do
	sleep 5; N=$((N + 1))
	for P in $SERVER_PIDS; do ps -o %cpu=,rss= -p "$P"; done >> "$OUT/ps.txt"
	for F in "$OUT"/s*.json; do cat "$F"; echo; done >> "$OUT/metrics.jsonl"
done
stop
python3 -I - "$OUT" "$NAME" <<'PY'
import json, statistics as st, sys
out, name = sys.argv[1:]
rows = {(r["server"], r["at"]): r for r in (json.loads(l) for l in open(f"{out}/metrics.jsonl") if l.strip())}
rows = list(rows.values())
ps = [tuple(map(float, l.split())) for l in open(f"{out}/ps.txt") if l.strip()]
m = lambda k, f=st.mean: f([r[k] for r in rows])
ticks = sum(r["ticks"] for r in rows)
servers = len({r["server"] for r in rows})
seconds = 5.0 * len(rows) / servers
print(f"LOAD {name}: {servers} server(s), each {m('players'):.1f} players and {m('bots'):.1f} bots, {len(rows)} readings")
print(f"  ticks a second {ticks / servers / seconds:.1f}; a tick {m('tick_avg_ms'):.2f} ms on average, 95% under {m('tick_p95_ms'):.2f}, 99% under {m('tick_p99_ms'):.2f},"
      f" the longest {m('tick_worst_ms', max):.1f}; late {100.0 * m('ticks_late', sum) / ticks:.2f}%")
print(f"  a process: {st.mean(c for c, _ in ps):.0f}% of a core (most {max(c for c, _ in ps):.0f}%), {st.mean(r for _, r in ps) / 1024:.0f} MB resident; it counts {m('memory_mb'):.0f} MB")
print(f"  in {m('in_bytes_s') / 1024:.1f} KB/s, out {m('out_bytes_s') / 1024:.1f} KB/s; a player: in {m('in_bytes_s') / max(1, m('players')) / 1024:.1f}, out {m('out_bytes_s') / max(1, m('players')) / 1024:.1f}")
PY
