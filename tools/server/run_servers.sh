#!/bin/sh
# Starts one game server process for each entry of servers.json (map, match, port) and starts it
# again if it stops. Run from the folder holding the exported server:
#   sh run_servers.sh [path/to/servers.json]
# Each writes its log to logs/<map>_<match>.log. Needs python3 (to read the JSON).
cd "$(dirname "$0")" || exit 1
LIST="${1:-servers.json}"
BIN="./world_of_warriors_server.x86_64"
mkdir -p logs
python3 -c 'import json,sys
for s in json.load(open(sys.argv[1]))["servers"]:
    print(s["map"], s["match"], s["port"])' "$LIST" | while read -r MAP MATCH PORT; do
  (
    while true; do
      echo "$(date -u +%FT%TZ) start $MAP $MATCH :$PORT" >> "logs/${MAP}_${MATCH}.log"
      "$BIN" --headless -- --wow-server --wow-map="$MAP" --wow-match="$MATCH" --wow-port="$PORT" >> "logs/${MAP}_${MATCH}.log" 2>&1
      echo "$(date -u +%FT%TZ) stopped ($?), again in 5 s" >> "logs/${MAP}_${MATCH}.log"
      sleep 5
    done
  ) &
done
wait
