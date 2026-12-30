#!/bin/sh
# The packed game as a player has it: started by itself, without the engine or the project. Measures how
# long it takes to its first map, plays a match in it with pictures, has one copy hold a match without
# drawing for another copy to join, and says where its logs and crashes are.
# Usage: sh Tools/packed_test.sh [the .app, default Saved/Package/WorldOfWarriors.app] [map, default Test]
# Needs a Development build (Tools/package_mac.sh). For a Shipping one only the start is measured.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP=${1:-"$ROOT/Saved/Package/WorldOfWarriors.app"}; MAP=${2:-Test}
OUT="$ROOT/Saved/PackedTest"; rm -rf "$OUT"; mkdir -p "$OUT"
BIN=$(find "$APP/Contents/MacOS" -type f -perm -u+x | head -1)
[ -x "$BIN" ] || { echo "No program in $APP"; exit 1; }
NAME=$(basename "$BIN")
# Where the game may write on a Mac: signed as Unreal signs it, only in its own container (it cannot
# write to a folder named to it here).
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Contents/Info.plist")
DATA="$HOME"; codesign -d --entitlements - "$APP" 2>/dev/null | grep -q app-sandbox && DATA="$HOME/Library/Containers/$ID/Data"
LOGS="$DATA/Library/Logs/$(basename "$APP" .app)"; OURS="$DATA/Library/Application Support/Epic"
mark() { touch "$OUT/before"; }
# The log of the run going on, by the name it was given.
log() { echo "$LOGS/$1.log"; }
PIDS=""
stop() { for P in $PIDS; do kill "$P" 2>/dev/null; done; sleep 3; for P in $PIDS; do kill -9 "$P" 2>/dev/null; done; PIDS=""; }
trap 'stop; exit 1' INT TERM
echo "the game: $APP, $(du -sm "$APP" | cut -f1) MB; its program: $(du -m "$BIN" | cut -f1) MB"

# 1. The start, as from a double click: from the call to the menu in the city, by the game's log.
now() { python3 -c 'import time; print(time.time())'; }
started() {
	rm -f "$(log "$1")"; B=$(now)
	"$BIN" -RenderOffscreen -windowed -ResX=1280 -ResY=720 -nosound -log="$1.log" >/dev/null 2>&1 & P=$!; PIDS="$PIDS $P"
	T=0; while [ $T -lt 600 ]; do
		IN=$(grep -c "Load map complete" "$(log "$1")" 2>/dev/null); [ "${IN:-0}" -ge 2 ] && break
		sleep 0.2; T=$((T + 1))
	done
	python3 -c "print('the menu\'s city loaded after %.1f s' % ($(now) - $B))"
	sleep 8; grep -E "LoadMap: |Took .* to LoadMap|Error: |Fatal" "$(log "$1")" | sed 's/^\[[^]]*\]\[[^]]*\]/    /' | cut -c1-200
	kill "$P" 2>/dev/null; wait "$P" 2>/dev/null; cp "$(log "$1")" "$OUT/"
}
for N in 1 2; do echo "start $N:"; started "start$N"; done
case "$NAME" in *Shipping*) exit 0;; esac

# 2. The menu and a match by themselves, with pictures: what they draw, two a second of their own time.
# (The tests are not in a program packed with an engine from the Launcher.)
mark
film() {   # its name, the map and options (none: as from a double click), seconds
	rm -f "$(log "$1")"; find "$OURS" -name 'MovieFrame*' -delete 2>/dev/null
	caffeinate -i "$BIN" $2 -RenderOffscreen -windowed -ResX=1280 -ResY=720 -unattended -nosplash -nosound -log="$1.log" -benchmark -fps=2 -seconds="$3" -dumpmovie >/dev/null 2>&1 &
	P=$!; PIDS="$PIDS $P"; T=0
	while kill -0 "$P" 2>/dev/null; do sleep 1; T=$((T + 1)); [ $T -gt 150 ] && { echo "given up on $1"; kill -9 "$P"; }; done
	N=0; for F in $(find "$OURS" -name 'MovieFrame*' 2>/dev/null | sed 's/ /\\ /g' | sort | awk 'NR % 12 == 0' | tr ' ' '|'); do N=$((N + 1)); eval cp "$(echo "$F" | tr '|' ' ')" "$OUT/$1_$N.png"; done
	echo "$1: $N pictures; $(grep -c "Error: \|Fatal" "$(log "$1")") errors in its log"
}
film menu "" 40
film match "/Game/Maps/$MAP?game=tdm" 60
echo "pictures: in $OUT"

# 3. One copy holds a match without drawing, another joins it and plays.
"$BIN" "/Game/Maps/$MAP?listen?game=tdm" -nullrhi -nosound -unattended -nosplash -port=7795 -log=host.log >/dev/null 2>&1 &
HOST=$!; PIDS="$PIDS $HOST"
T=0; until grep -q "listening on port\|Bringing up level for play took" "$(log host)" 2>/dev/null; do sleep 1; T=$((T + 1)); [ $T -gt 120 ] && break; done; sleep 3
"$BIN" 127.0.0.1:7795 -nullrhi -nosound -unattended -nosplash -log=guest.log \
	-ExecCmds="t.MaxFPS 60" >/dev/null 2>&1 &
PIDS="$PIDS $!"
sleep 45
echo "a match held without drawing: $(grep -c "Join succeeded" "$(log host)") joined; $(ps -o %cpu=,rss= -p "$HOST" | awk '{printf "%.0f%% of a core, %.0f MB", $1, $2 / 1024}')"
grep -h "listening on port\|GameNetDriver.*IpNetDriver\|Join succeeded\|NetMode\|Welcomed by server" "$(log host)" "$(log guest)" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-200 | head -8
stop

# 4. The same program told to be a server.
"$BIN" "/Game/Maps/$MAP?game=tdm" -server -nullrhi -nosound -unattended -nosplash -port=7796 -log=server.log >/dev/null 2>&1 &
P=$!; PIDS="$PIDS $P"; sleep 30
echo "told to be a server: $(grep -c "listening on port" "$(log server)") ports listened on, $(lsof -nP -a -p "$P" -iUDP 2>/dev/null | grep -c 7796) held"
stop
