#!/bin/bash
# Sets up the game's servers on a fresh Linux machine in one go (made for Oracle Cloud's free
# machines: Ampere ARM or AMD, Ubuntu or Oracle Linux), on the machine itself:
#
#   curl -fsSL https://raw.githubusercontent.com/AhmedElashry20/world-of-warriors/main/tools/server/oracle_setup.sh -o setup.sh
#   sudo bash setup.sh <server .pck: a path on this machine, or an https link to it>
#
# It installs the Godot 4.7.2 runtime for this machine's CPU (from Godot's own GitHub releases),
# puts the game's server pack, run_servers.sh and servers.json in /opt/world-of-warriors, opens the
# servers' UDP ports in this machine's own firewall (iptables on Ubuntu, firewalld on Oracle Linux),
# and starts them as the systemd service world-of-warriors. Run it again to update: it stops the
# servers, puts the new pack in place and starts them again.
#
# Oracle's own firewall (the subnet's Security List) is opened in the web console, not here:
# ingress, source 0.0.0.0/0, UDP, destination ports 7801-7851.
#
# A machine under 4 GB of memory (the free AMD micro, 1 GB) runs only the first two servers.
set -euo pipefail

GODOT_VERSION="4.7.2"
REPO_RAW="https://raw.githubusercontent.com/AhmedElashry20/world-of-warriors/main"
DIR=/opt/world-of-warriors
PCK_SRC="${1:-}"

if [ "$(id -u)" -ne 0 ]; then
  echo "run it with sudo: sudo bash $0 <pck>" >&2
  exit 1
fi
if [ -z "$PCK_SRC" ]; then
  echo "usage: sudo bash $0 <server .pck path or https link>" >&2
  exit 2
fi

case "$(uname -m)" in
  aarch64|arm64) ARCH=arm64 ;;
  x86_64|amd64) ARCH=x86_64 ;;
  *) echo "this CPU ($(uname -m)) has no Godot build" >&2; exit 1 ;;
esac
echo "== CPU: $ARCH"

echo "== tools"
if command -v apt-get >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq curl unzip iptables-persistent >/dev/null || apt-get install -y -qq curl unzip >/dev/null
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y -q curl unzip >/dev/null
elif command -v yum >/dev/null 2>&1; then
  yum install -y -q curl unzip >/dev/null
fi

id wow >/dev/null 2>&1 || useradd --system --home "$DIR" --shell /usr/sbin/nologin wow
systemctl stop world-of-warriors 2>/dev/null || true
mkdir -p "$DIR" "$DIR/logs"
cd "$DIR"

echo "== Godot $GODOT_VERSION runtime"
BIN="Godot_v${GODOT_VERSION}-stable_linux.${ARCH}"
if [ ! -x "$DIR/godot" ] || ! "$DIR/godot" --version 2>/dev/null | grep -q "^${GODOT_VERSION}"; then
  curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/${BIN}.zip"
  unzip -o -q /tmp/godot.zip -d /tmp/godot_unzip
  mv -f "/tmp/godot_unzip/${BIN}" "$DIR/godot"
  chmod +x "$DIR/godot"
  rm -rf /tmp/godot.zip /tmp/godot_unzip
fi
"$DIR/godot" --version

echo "== server pack"
case "$PCK_SRC" in
  https://*) curl -fsSL -o "$DIR/world_of_warriors_server.pck.new" "$PCK_SRC" ;;
  *) cp "$PCK_SRC" "$DIR/world_of_warriors_server.pck.new" ;;
esac
mv -f "$DIR/world_of_warriors_server.pck.new" "$DIR/world_of_warriors_server.pck"
ls -la "$DIR/world_of_warriors_server.pck"

echo "== scripts and server list"
curl -fsSL -o "$DIR/run_servers.sh" "$REPO_RAW/tools/server/run_servers.sh"
curl -fsSL -o "$DIR/servers.json" "$REPO_RAW/data/online/servers.json"
MEM_MB=$(awk '/MemTotal/ {print int($2 / 1024)}' /proc/meminfo)
if [ "$MEM_MB" -lt 3800 ]; then
  echo "   $MEM_MB MB of memory: the first two servers only"
  # (Only the "map" lines run_servers.sh reads matter; the file need not stay valid JSON here.)
  awk 'BEGIN {n = 0} /"map"/ {n++; if (n > 2) next} {print}' "$DIR/servers.json" > "$DIR/servers.small"
  mv -f "$DIR/servers.small" "$DIR/servers.json"
fi
PORTS=$(grep '"port"' "$DIR/servers.json" | sed -e 's/.*"port": *\([0-9]*\).*/\1/' | tr '\n' ' ')
echo "   ports: $PORTS"

echo "== this machine's firewall"
for p in $PORTS; do
  if command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
    firewall-cmd --quiet --permanent --add-port="$p/udp"
  elif command -v iptables >/dev/null 2>&1; then
    # (Oracle's Ubuntu images end the INPUT chain with a REJECT: the rule goes before it.)
    iptables -C INPUT -p udp --dport "$p" -j ACCEPT 2>/dev/null || iptables -I INPUT 1 -p udp --dport "$p" -j ACCEPT
  fi
done
if command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
  firewall-cmd --quiet --reload
elif command -v netfilter-persistent >/dev/null 2>&1; then
  netfilter-persistent save >/dev/null 2>&1 || true
fi

echo "== service"
cat > /etc/systemd/system/world-of-warriors.service <<EOF
[Unit]
Description=World of Warriors game servers
After=network-online.target

[Service]
Type=simple
User=wow
WorkingDirectory=$DIR
Environment=WOW_BIN=$DIR/godot
Environment=WOW_PACK=$DIR/world_of_warriors_server.pck
ExecStart=/bin/sh $DIR/run_servers.sh $DIR/servers.json
Restart=always
RestartSec=5
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF
chown -R wow "$DIR"
systemctl daemon-reload
systemctl enable --quiet world-of-warriors
systemctl start world-of-warriors
echo "   waiting for the servers to load (up to 2 minutes)..."
for i in $(seq 1 24); do
  sleep 5
  N=$(grep -h "listening on port" "$DIR"/logs/*.log 2>/dev/null | wc -l)
  [ "$N" -gt 0 ] && break
done
grep -h "listening on port" "$DIR"/logs/*.log 2>/dev/null || echo "no server listening yet: see $DIR/logs"
echo
echo "Done. Open UDP $PORTS in the subnet's Security List (Oracle console) if not done yet."
