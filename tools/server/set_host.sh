#!/bin/sh
# Writes the game servers' address into data/online/servers.json ("host"), which the game's Play button
# connects to, and checks the file still reads as JSON with its servers:
#   sh tools/server/set_host.sh 203.0.113.7      (or a name: play.example.com)
# Only the "host" line changes, so the one-server-per-line layout run_servers.sh reads stays as it is.
# Then a new build of the game (docs/BUILD_STORES.md).
set -e
HOST="$1"
case "$HOST" in
  ""|*[!A-Za-z0-9.:-]*) echo "usage: sh tools/server/set_host.sh <ip-or-name> (letters, digits, . : - only)" >&2; exit 2 ;;
esac
cd "$(dirname "$0")/../.."
F=data/online/servers.json
sed -e "s/^\(  \"host\": \)\"[^\"]*\"/\1\"$HOST\"/" "$F" > "$F.new"
python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["host"]==sys.argv[2], "host not set"; print(d["host"], "-", len(d["servers"]), "servers")' "$F.new" "$HOST"
mv "$F.new" "$F"
