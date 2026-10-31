#!/bin/sh
# Try the Living World in the Godot test bed on this machine, with nothing to set up by hand
# (docs/LIVING_WORLD.md, "Trying it in Godot"):
#   1. a PostgreSQL cluster of its own in ~/.wow-living (made once; PostgreSQL 16 needed: on a Mac
#      `brew install postgresql@16`), the backend's migrations applied;
#   2. the backend on 127.0.0.1:8090 with the stand-in model (WOW_LIVING_DEV=1: free, fixed lines,
#      real missions), unless WOW_LLM_API_KEY is set (then the real model, billed);
#   3. the game, connected (the tokens are made new each run and never saved).
# Usage:  sh tools/living_try.sh            play (walk to Saeed in the village, E, "عندك شغل؟")
#         sh tools/living_try.sh --check    no window: the end-to-end check (tests/living_e2e.gd)
# GODOT: the Godot binary (default: the Mac's /Applications/Godot.app).
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
HOME_DIR="${WOW_LIVING_HOME:-$HOME/.wow-living}"
PORT_DB=55490
PORT_API=8090
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

find_pg() {
	for d in "$PG_BINDIR" /opt/homebrew/opt/postgresql@16/bin /usr/local/opt/postgresql@16/bin /usr/lib/postgresql/16/bin; do
		if [ -n "$d" ] && [ -x "$d/initdb" ]; then echo "$d"; return; fi
	done
	command -v initdb >/dev/null 2>&1 && dirname "$(command -v initdb)"
}
PG=$(find_pg)
if [ -z "$PG" ]; then
	echo "PostgreSQL 16 is needed: brew install postgresql@16" >&2
	exit 1
fi
# (Homebrew's postgresql@16 is not on the PATH; the migrations call psql.)
export PATH="$PG:$PATH"
# (PostgreSQL will not run as root: there, as the postgres user.)
as_owner() { if [ "$(id -u)" = 0 ]; then runuser -u postgres -- "$@"; else "$@"; fi; }

mkdir -p "$HOME_DIR"
if [ ! -d "$HOME_DIR/data" ]; then
	[ "$(id -u)" = 0 ] && chown postgres "$HOME_DIR"
	as_owner "$PG/initdb" -D "$HOME_DIR/data" -A trust -U wowowner -E UTF8 --no-locale >/dev/null
fi
if ! as_owner "$PG/pg_ctl" -D "$HOME_DIR/data" status >/dev/null 2>&1; then
	as_owner "$PG/pg_ctl" -D "$HOME_DIR/data" -w -l "$HOME_DIR/postgres.log" -o "-k $HOME_DIR -p $PORT_DB -c listen_addresses=''" start >/dev/null
fi
OWNER_URL="postgresql://wowowner@/postgres?host=$HOME_DIR&port=$PORT_DB"
psql "$OWNER_URL" -X -q -At -c "SELECT 1 FROM pg_database WHERE datname = 'wow'" | grep -q 1 \
	|| psql "$OWNER_URL" -X -q -c "CREATE DATABASE wow"
python3 backend/db/migrate.py "postgresql://wowowner@/wow?host=$HOME_DIR&port=$PORT_DB" >/dev/null

WOW_SERVICE_TOKEN=$(python3 -c "import secrets; print(secrets.token_hex(24))")
WOW_ADMIN_TOKEN=$(python3 -c "import secrets; print(secrets.token_hex(24))")
export WOW_SERVICE_TOKEN WOW_ADMIN_TOKEN
export WOW_DATABASE_URL="postgresql://wow_app@/wow?host=$HOME_DIR&port=$PORT_DB"
[ -n "$WOW_LLM_API_KEY" ] || export WOW_LIVING_DEV=1
python3 -m uvicorn backend.app.main:app --host 127.0.0.1 --port $PORT_API --log-level warning &
API=$!
trap 'kill $API 2>/dev/null' EXIT INT TERM
for i in $(seq 1 50); do
	python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:$PORT_API/v1/health', timeout=1)" 2>/dev/null && break
	sleep 0.2
done
export WOW_BACKEND_URL="http://127.0.0.1:$PORT_API/v1"
if [ "$1" = "--check" ]; then
	"$GODOT" --headless --path "$ROOT" --script res://tests/living_e2e.gd 2>/dev/null | grep '^E2E'
else
	echo "The backend is up ($([ -n "$WOW_LLM_API_KEY" ] && echo 'the real model' || echo 'the stand-in model')). Starting the game..."
	"$GODOT" --path "$ROOT"
fi
