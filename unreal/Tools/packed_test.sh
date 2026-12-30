#!/bin/sh
# The packed game as a player has it: started by itself, without the engine or the project. Measures how
# long it takes to its first map, plays a match in it with pictures, has one copy hold a match without
# drawing for another copy to join, and says where its logs and crashes are.
# Usage: sh Tools/packed_test.sh [the .app, default Saved/Package/WorldOfWarriors.app] [map, default Test]
# Needs a Development build (Tools/package_mac.sh): the tests are not in the one players get. For a
# Shipping one only the start is measured.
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

# 2. The menu's pages and a match, with pictures.
mark; rm -f "$(log play)" "$(log host)" "$(log guest)" "$(log server)" "$(log menu)"
caffeinate -i "$BIN" "/Game/Maps/Riyadh?game=menu" -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound \
	-log=menu.log -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Menu; Quit" >/dev/null 2>&1 &
P=$!; PIDS="$PIDS $P"; T=0
while kill -0 "$P" 2>/dev/null; do sleep 1; T=$((T + 1)); [ $T -gt 240 ] && { echo "given up on the menu"; kill -9 "$P"; }; done
grep -E "LogAutomationController.*(Test Completed|Error)|LogAutomationCommandLine" "$(log menu)" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-240
caffeinate -i "$BIN" "/Game/Maps/$MAP" -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture=ar -unattended -nosplash -nosound \
	-log=play.log -ExecCmds="r.VSync 0,t.MaxFPS 0,Automation RunTests WorldOfWarriors.Play; Quit" >/dev/null 2>&1 &
P=$!; PIDS="$PIDS $P"; T=0
while kill -0 "$P" 2>/dev/null; do sleep 1; T=$((T + 1)); [ $T -gt 420 ] && { echo "given up on the match"; kill -9 "$P"; }; done
grep -E "LogAutomationController.*(Test Completed|Error)|LogAutomationCommandLine|FRAMES|BOTS" "$(log play)" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-240
find "$OURS" -name '*.png' -newer "$OUT/before" -exec cp {} "$OUT/" \; 2>/dev/null
echo "pictures: $(ls "$OUT" | grep -c png) in $OUT"

# 3. One copy holds a match without drawing, another joins it and plays.
"$BIN" "/Game/Maps/$MAP?listen?game=tdm" -nullrhi -nosound -unattended -nosplash -port=7795 -log=host.log >/dev/null 2>&1 &
HOST=$!; PIDS="$PIDS $HOST"
T=0; until grep -q "listening on port\|Bringing up level for play took" "$(log host)" 2>/dev/null; do sleep 1; T=$((T + 1)); [ $T -gt 120 ] && break; done; sleep 3
"$BIN" 127.0.0.1:7795 -nullrhi -nosound -unattended -nosplash -log=guest.log \
	-ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Load.Player" >/dev/null 2>&1 &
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
