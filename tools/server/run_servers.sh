#!/bin/sh
# Starts one game server process for each server of servers.json (one per line, as written:
# {"map": "riyadh", "match": "op", "port": 7801}) and starts it again if it stops. Plain sh, no
# other tool needed. Run from the folder holding the exported server:
#   sh run_servers.sh [path/to/servers.json]
# Each writes its log to logs/<map>_<match>.log.
cd "$(dirname "$0")" || exit 1
LIST="${1:-servers.json}"
# WOW_BIN: the program (the exported server, or a plain Godot runtime with WOW_PACK, the server's
# .pck: oracle_setup.sh runs it that way, so no export template is needed for ARM machines).
BIN="${WOW_BIN:-./world_of_warriors_server.x86_64}"
PACK_ARGS=""
[ -n "${WOW_PACK:-}" ] && PACK_ARGS="--main-pack $WOW_PACK"
mkdir -p logs
# (Read from a file, not a pipe: a loop at the end of a pipe runs in a subshell, and the `wait` below
# found nothing to wait for; the script ended at once and its servers with it.)
grep '"map"' "$LIST" | sed -e 's/.*"map": *"\([^"]*\)".*"match": *"\([^"]*\)".*"port": *\([0-9]*\).*/\1 \2 \3/' > logs/servers.txt
while read -r MAP MATCH PORT; do
  (
    while true; do
      echo "$(date -u +%FT%TZ) start $MAP $MATCH :$PORT" >> "logs/${MAP}_${MATCH}.log"
      "$BIN" $PACK_ARGS --headless -- --wow-server --wow-map="$MAP" --wow-match="$MATCH" --wow-port="$PORT" >> "logs/${MAP}_${MATCH}.log" 2>&1
      echo "$(date -u +%FT%TZ) stopped ($?), again in 5 s" >> "logs/${MAP}_${MATCH}.log"
      sleep 5
    done
  ) &
done < logs/servers.txt
wait
