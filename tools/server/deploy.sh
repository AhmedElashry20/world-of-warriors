#!/bin/sh
# Puts the game's servers on a Linux machine and starts them as a service:
#   sh tools/server/deploy.sh user@host [--dry-run]
# From the repository on the Mac, after exporting the "Linux Server" preset (docs/SERVER.md). It copies
# the program, its .pck, run_servers.sh, the systemd unit and data/online/servers.json to
# /opt/world-of-warriors, makes a user "wow" to run them, opens the servers' UDP ports when ufw is
# there, and (re)starts the service. The account given needs sudo. With --dry-run it prints what it
# would run and changes nothing.
set -e
TARGET="$1"
DRY="$2"
if [ -z "$TARGET" ]; then
  echo "usage: sh tools/server/deploy.sh user@host [--dry-run]" >&2
  exit 2
fi
cd "$(dirname "$0")/../.."
BIN=builds/server/world_of_warriors_server.x86_64
PCK=builds/server/world_of_warriors_server.pck
for f in "$BIN" "$PCK" tools/server/run_servers.sh tools/server/world-of-warriors.service data/online/servers.json; do
  [ -f "$f" ] || { echo "missing $f (export the Linux Server preset first)" >&2; exit 1; }
done
PORTS=$(grep '"port"' data/online/servers.json | sed -e 's/.*"port": *\([0-9]*\).*/\1/' | tr '\n' ' ')
run() {
  if [ "$DRY" = "--dry-run" ]; then
    echo "+ $*"
  else
    "$@"
  fi
}
# Copied to a folder of the account's first, then put in place with the servers stopped: on Linux a
# running program cannot be written over ("Text file busy"), so a second deploy onto running servers
# would fail at the copy.
run ssh "$TARGET" "mkdir -p /tmp/wow-deploy"
run scp "$BIN" "$PCK" tools/server/run_servers.sh data/online/servers.json tools/server/world-of-warriors.service "$TARGET:/tmp/wow-deploy/"
run ssh "$TARGET" "set -e; cd /tmp/wow-deploy; \
  id wow >/dev/null 2>&1 || sudo useradd --system --home /opt/world-of-warriors --shell /usr/sbin/nologin wow; \
  sudo systemctl stop world-of-warriors 2>/dev/null || true; \
  sudo mkdir -p /opt/world-of-warriors; \
  sudo cp world_of_warriors_server.x86_64 world_of_warriors_server.pck run_servers.sh servers.json /opt/world-of-warriors/; \
  sudo chmod +x /opt/world-of-warriors/world_of_warriors_server.x86_64; \
  sudo chown -R wow /opt/world-of-warriors; \
  sudo cp world-of-warriors.service /etc/systemd/system/world-of-warriors.service; \
  if command -v ufw >/dev/null 2>&1; then for p in $PORTS; do sudo ufw allow \$p/udp; done; fi; \
  sudo systemctl daemon-reload; sudo systemctl enable world-of-warriors; sudo systemctl start world-of-warriors; \
  sleep 20; sudo systemctl --no-pager status world-of-warriors | head -5; \
  grep -h listening /opt/world-of-warriors/logs/*.log || echo 'no servers listening yet: see /opt/world-of-warriors/logs'"
echo "Ports: $PORTS(UDP). Then: the host's address into data/online/servers.json (\"host\") and a new build of the game."
