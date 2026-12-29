#!/bin/sh
# A player's way through the whole online part on this Mac, nothing pretended: the backend with a
# PostgreSQL of its own (backend/ops/local.py), two dedicated servers, and a client that opens its
# device's account, finds a match, plays it, earns, is let go as its server drains, and finds the other
# server, where its soldier has what it earned (Source/WorldOfWarriors/Tests/WowOnlineTests.cpp).
# Build the editor target first. Every process started here is stopped here.
# Usage: sh Tools/online_test.sh [culture, default ar]
#   PYTHON: one with backend/requirements.txt.   PG_BINDIR: PostgreSQL 16's programs.   UE_ROOT: the engine.
#   MINUTES: a match's length (1).   GAME_BIN: a packed game's program for the client (default: the editor's).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
BIN="$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor"
PYTHON=${PYTHON:-python3}
OUT="$ROOT/Saved/OnlineTest"
SERVICE=18080; FRONT=18081; PORT1=7787; PORT2=7788
rm -rf "$OUT"; mkdir -p "$OUT"
PIDS=""
stop() {
	for P in $PIDS; do kill "$P" 2>/dev/null; done
	T=0; for P in $PIDS; do while kill -0 "$P" 2>/dev/null && [ $T -lt 20 ]; do sleep 1; T=$((T + 1)); done; kill -9 "$P" 2>/dev/null; done
	[ -n "$BACK" ] && { kill "$BACK" 2>/dev/null; wait "$BACK" 2>/dev/null; }
	rm -f "$HOME/Library/Application Support/Epic/WorldOfWarriors/device-$DEVICE.txt"
}
trap 'stop; exit 1' INT TERM
DEVICE="journey-$$"
# One city, the small map.
printf '{"regions": {"local": {"host": "127.0.0.1", "port": 7700}}, "cities": {"test": "Test"}, "modes": {"tdm": {"game": "tdm", "size": 8}}}' > "$OUT/match.json"
(cd "$ROOT/.." && WOW_MATCH_CONFIG="$OUT/match.json" exec "$PYTHON" -m backend.ops.local "$OUT/backend" --service $SERVICE --front $FRONT) > "$OUT/backend.log" 2>&1 &
BACK=$!
T=0; until grep -q "^ready" "$OUT/backend.log"; do sleep 0.5; T=$((T + 1)); [ $T -gt 120 ] && { cat "$OUT/backend.log"; stop; exit 1; }; done
. "$OUT/backend/local.env"
echo "the backend is up"
server() {  # port
	env WOW_PUBLIC_ADDRESS=127.0.0.1 WOW_REGION=local "$BIN" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/Test?game=tdm?minutes=${MINUTES:-1}" -server -port="$1" \
		-WowSize=8 -WowInstance="journey-$1" -WowServerDir="$OUT" -unattended -nosplash -nosound -nullrhi -NSAppSleepDisabled YES -abslog="$OUT/server-$1.log" >/dev/null 2>&1 &
	PIDS="$PIDS $!"
}
server $PORT1; server $PORT2
admin() { curl -s -H "Authorization: Bearer $WOW_ADMIN_TOKEN" -H 'content-type: application/json' "$@"; }
T=0; until admin "$WOW_BACKEND_URL/admin/match" | grep -q '"servers": *2'; do sleep 1; T=$((T + 1)); [ $T -gt 240 ] && { echo "the servers never said a word"; tail -3 "$OUT"/server-*.log; stop; exit 1; }; done
echo "both servers are up after $T s"
CLIENT_PROJECT="$ROOT/WorldOfWarriors.uproject"; CLIENT="$BIN"
[ -n "$GAME_BIN" ] && { CLIENT="$GAME_BIN"; CLIENT_PROJECT=""; }
env -u WOW_SERVICE_TOKEN -u WOW_ADMIN_TOKEN -u WOW_BACKEND_URL -u WOW_LOCAL_DATABASE WOW_FRONT_URL="$WOW_FRONT_URL" \
	"$CLIENT" ${CLIENT_PROJECT:+"$CLIENT_PROJECT"} /Game/Maps/Test -game -WowDevice="$DEVICE" -RenderOffscreen -windowed -ResX=1280 -ResY=720 -culture="${1:-ar}" \
	-unattended -nosplash -nosound -NSAppSleepDisabled YES -abslog="$OUT/client.log" -ExecCmds="t.MaxFPS 60,Automation RunTests WorldOfWarriors.Online; Quit" >/dev/null 2>&1 &
PLAYER=$!; PIDS="$PIDS $PLAYER"
caffeinate -i -w "$PLAYER" &
T=0; FIRST=""
while kill -0 "$PLAYER" 2>/dev/null; do
	if [ -z "$FIRST" ]; then
		FIRST=$(sed -n 's/.*ONLINE_TEST first server \([A-Za-z0-9_.:-]*\).*/\1/p' "$OUT/client.log" 2>/dev/null | head -1)
		[ -n "$FIRST" ] && { echo "the client is on $FIRST: told to drain"; admin -X POST -d "{\"name\": \"$FIRST\", \"on\": true}" "$WOW_BACKEND_URL/admin/match/drain"; echo; }
	fi
	sleep 1; T=$((T + 1)); [ $T -gt 540 ] && { echo "given up after $T s"; break; }
done
echo "in the database afterwards:"
"${PG_BINDIR:+$PG_BINDIR/}psql" "$WOW_LOCAL_DATABASE" -X -At -c "SELECT c.name, 'level '||c.level, 'experience '||c.xp, 'money '||a.balance FROM characters c JOIN accounts a ON a.id = 'char:'||c.id"
stop
grep -h "LogWow: \(Server\|Backend\|Warning\|Error\)" "$OUT"/server-*.log | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-240 | head -30
grep -E "LogAutomationController.*(Test Completed|Error|ACCOUNT|JOINED|PLAYED|EARNED|LEFT|REFUSED|KEPT|MOVED|NAMED|COPIED|ERASED)|LogAutomationCommandLine.*(Error|Test)" "$OUT/client.log" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-240
grep -q "Test Completed. Result={Success}" "$OUT/client.log" && ! grep -q "Test Completed. Result={Fail" "$OUT/client.log"
