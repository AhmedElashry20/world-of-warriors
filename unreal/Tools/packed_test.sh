#!/bin/sh
# The packed game as a player has it: started by itself, without the engine or the project. Measures how
# long it takes to its first map, plays a match in it with pictures, has one copy hold a match without
# drawing for another copy to join, and says where its logs and crashes are.
# Usage: sh Tools/packed_test.sh [the .app, default Saved/Package/Mac/WorldOfWarriors.app] [map, default Test]
# Needs a Development build (Tools/package_mac.sh): the tests are not in the one players get. For a
# Shipping one only the start is measured.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP=${1:-"$ROOT/Saved/Package/Mac/WorldOfWarriors.app"}; MAP=${2:-Test}
OUT="$ROOT/Saved/PackedTest"; rm -rf "$OUT"; mkdir -p "$OUT"
BIN=$(find "$APP/Contents/MacOS" -type f -perm -u+x | head -1)
[ -x "$BIN" ] || { echo "No program in $APP"; exit 1; }
NAME=$(basename "$BIN")
# Where the game may write on a Mac.
LOGS="$HOME/Library/Logs"; OURS="$HOME/Library/Application Support/Epic"
PIDS=""
stop() { for P in $PIDS; do kill "$P" 2>/dev/null; done; sleep 3; for P in $PIDS; do kill -9 "$P" 2>/dev/null; done; PIDS=""; }
trap 'stop; exit 1' INT TERM
echo "the game: $APP, $(du -sm "$APP" | cut -f1) MB; its program: $(du -m "$BIN" | cut -f1) MB"

# 1. The start: from the call to the first map, by the game's own small file about each run.
touch "$OUT/before"
now() { python3 -c 'import time; print(time.time())'; }
started() {  # what it was started with
	B=$(now)
	"$BIN" "$@" >/dev/null 2>&1 & P=$!; PIDS="$PIDS $P"
	T=0; DIARY=""
	while [ $T -lt 600 ]; do
		DIARY=$(find "$LOGS" "$OURS" -name 'diary-*.txt' -newer "$OUT/before" 2>/dev/null | tail -1)
		[ -n "$DIARY" ] && grep -q "loaded in" "$DIARY" && break
		sleep 0.2; T=$((T + 1))
	done
	python3 -c "print('first map after %.1f s' % ($(now) - $B))"
	sleep 3; echo "  its file: $DIARY"; sed 's/^/    /' "$DIARY"
	kill "$P" 2>/dev/null; wait "$P" 2>/dev/null
	mv "$DIARY" "$OUT/diary-$1.txt" 2>/dev/null; touch "$OUT/before"
}
for N in 1 2; do echo "start $N:"; started "-start$N" -RenderOffscreen -windowed -ResX=1280 -ResY=720 -nosound -NSAppSleepDisabled YES; done
case "$NAME" in *Shipping*) exit 0;; esac

# 2. A match, with pictures.
caffeinate -i "$BIN" "/Game/Maps/$MAP" -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound -NSAppSleepDisabled YES \
	-abslog="$OUT/play.log" -ExecCmds="r.VSync 0,t.MaxFPS 0,Automation RunTests WorldOfWarriors.Play; Quit" >/dev/null 2>&1 &
P=$!; PIDS="$PIDS $P"; T=0
while kill -0 "$P" 2>/dev/null; do sleep 1; T=$((T + 1)); [ $T -gt 420 ] && { echo "given up on the match"; kill -9 "$P"; }; done
grep -E "LogAutomationController.*(Test Completed|Error)|LogAutomationCommandLine|FRAMES|BOTS" "$OUT/play.log" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-240
find "$OURS" "$LOGS" -name 'WowPlay*.png' -newer "$OUT/before" -exec cp {} "$OUT/" \; 2>/dev/null
echo "pictures: $(ls "$OUT" | grep -c png) in $OUT"

# 3. One copy holds a match without drawing, another joins it and plays.
"$BIN" "/Game/Maps/$MAP?listen?game=tdm" -nullrhi -nosound -unattended -nosplash -port=7795 -NSAppSleepDisabled YES -abslog="$OUT/host.log" >/dev/null 2>&1 &
HOST=$!; PIDS="$PIDS $HOST"
T=0; until grep -q "listening on port\|Bringing up level for play took" "$OUT/host.log" 2>/dev/null; do sleep 1; T=$((T + 1)); [ $T -gt 120 ] && break; done; sleep 3
"$BIN" 127.0.0.1:7795 -nullrhi -nosound -unattended -nosplash -NSAppSleepDisabled YES -abslog="$OUT/guest.log" \
	-ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Load.Player" >/dev/null 2>&1 &
PIDS="$PIDS $!"
sleep 45
echo "a match held without drawing: $(grep -c "Join succeeded" "$OUT/host.log") joined; $(ps -o %cpu=,rss= -p "$HOST" | awk '{printf "%.0f%% of a core, %.0f MB", $1, $2 / 1024}')"
grep -h "listening on port\|GameNetDriver.*IpNetDriver\|Join succeeded\|NetMode\|Welcomed by server" "$OUT/host.log" "$OUT/guest.log" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-200 | head -8
stop

# 4. The same program told to be a server.
"$BIN" "/Game/Maps/$MAP?game=tdm" -server -nullrhi -nosound -unattended -nosplash -port=7796 -NSAppSleepDisabled YES -abslog="$OUT/server.log" >/dev/null 2>&1 &
P=$!; PIDS="$PIDS $P"; sleep 30
echo "told to be a server: $(grep -c "listening on port" "$OUT/server.log") ports listened on, $(lsof -nP -a -p "$P" -iUDP 2>/dev/null | grep -c 7796) held"
stop
