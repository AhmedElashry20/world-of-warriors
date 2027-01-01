#!/bin/sh
# Makes the dedicated server: a program with no picture and no sound, for the machines players connect
# to. Compiles it, cooks the maps for it, and puts it in a folder the machine's keeper reads
# (backend/ops/supervisor.py): <output>/<version>/ with a server.json that says how to start it.
# Usage: UE_ROOT=<an engine built from source> sh Tools/build_server.sh [Development (default) | Shipping] [output folder, default Saved/Server/builds]
#   MAPS="Riyadh Cairo": only these.   SHOW=1: say what would be done, and stop.
# It makes a server for the system it runs on: on Linux the one for rented machines, on a Mac one to
# try here. (Epic makes the Linux compiler for Windows and Linux only, so a Mac cannot make the Linux
# one by itself: do it on a Linux machine or in a container.) Rocky Linux 8 or Ubuntu 22.04, x64.
# The engine: Tools/get_engine_source.sh, which the owner runs once.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${1:-Development}
OUT=${2:-"$ROOT/Saved/Server/builds"}
case "$CONFIG" in Development|Shipping) ;; *) echo "Development or Shipping, not $CONFIG"; exit 2;; esac
case "$(uname -s)" in Darwin) SYSTEM=Mac;; Linux) SYSTEM=Linux;; *) echo "Run it on Linux or on a Mac"; exit 2;; esac
UE=${UE_ROOT:-$HOME/UnrealEngine-5.9}
[ -e "$UE/Engine/Build/Build.version" ] || { echo "No engine in $UE. UE_ROOT names it; Tools/get_engine_source.sh gets it."; exit 1; }
if [ -e "$UE/Engine/Build/InstalledBuild.txt" ]; then
	echo "The engine in $UE is the Launcher's: it cannot make a server ('Server targets are not currently supported from this engine distribution')."
	echo "One built from source can: Tools/get_engine_source.sh gets it."
	exit 1
fi
[ "$SYSTEM" = Linux ] && [ "$(id -u)" = 0 ] && { echo "Not as root: the engine refuses to cook as root."; exit 1; }
# The version a player's game is matched by (WowServerLink::Version reads the same line).
VERSION=$(sed -n 's/^ProjectVersion=\([A-Za-z0-9_.-]*\).*/\1/p' "$ROOT/Config/DefaultGame.ini" | head -1)
[ -n "$VERSION" ] || { echo "No ProjectVersion in Config/DefaultGame.ini"; exit 1; }
[ -n "$MAPS" ] || MAPS=$(cd "$ROOT/Content/Maps" && ls *.umap | sed 's/\.umap$//' | tr '\n' ' ')
MAPS=$(echo $MAPS)
STAGE="$ROOT/Saved/Server/stage"; LOG="$ROOT/Saved/Logs/Server-$CONFIG.log"
mkdir -p "$ROOT/Saved/Logs" "$OUT"
set -- BuildCookRun -project="$ROOT/WorldOfWarriors.uproject" -nop4 -unattended -utf8output \
	-target=WorldOfWarriorsServer -server -noclient -platform="$SYSTEM" -serverplatform="$SYSTEM" -serverconfig="$CONFIG" \
	-build -cook "-map=$(for M in $MAPS; do printf '%s/Game/Maps/%s' "$PLUS" "$M"; PLUS=+; done)" -CookPartialgc -stage -pak -iostore -compressed -archive -archivedirectory="$STAGE"
echo "The server, version $VERSION, for $SYSTEM $CONFIG, maps: $MAPS"
[ -n "$SHOW" ] && { echo "$UE/Engine/Build/BatchFiles/RunUAT.sh $*"; exit 0; }
# (A server has every city: no packs.)
"$UE/Engine/Binaries/Mac/UnrealEditor-Cmd" "$ROOT/WorldOfWarriors.uproject" -run=pythonscript -script="$ROOT/Tools/make_packs.py server all" \
	-unattended -nullrhi -nosplash -abslog="$ROOT/Saved/Logs/Packs.log" > /dev/null 2>&1
grep -q "\[packs\] build server.*Done" "$ROOT/Saved/Logs/Packs.log" || { echo "The cities' lists were not made: $ROOT/Saved/Logs/Packs.log"; exit 1; }
rm -rf "$STAGE"
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1   # (Tools/package_mac.sh says why)
"$UE/Engine/Build/BatchFiles/RunUAT.sh" "$@" > "$LOG" 2>&1
DONE=$?
grep -E "BUILD (SUCCESSFUL|FAILED)|error:|Error: |ERROR: |Fatal error" "$LOG" | awk '!s[$0]++' | cut -c1-300 | head -40
[ $DONE -eq 0 ] || { echo "Not made: $LOG"; exit 1; }
# The start script on Linux, the program itself on a Mac.
cd "$STAGE" || exit 1
START=$(find . -maxdepth 2 -name "WorldOfWarriorsServer*.sh" | head -1)
[ -n "$START" ] || START=$(find . -type f -path "*Binaries/$SYSTEM*" -name "WorldOfWarriorsServer*" -perm -u+x | grep -v '\.dSYM\|\.debug\|\.sym' | head -1)
[ -n "$START" ] || { echo "Nothing to start was found in $STAGE"; exit 1; }
# A new version stands beside the old one; the same version made again replaces it.
rm -rf "${OUT:?}/$VERSION"; mv "$STAGE" "$OUT/$VERSION"
printf '{"version": "%s", "command": ["%s", "{url}", "-server", "-nosound"]}\n' "$VERSION" "$START" > "$OUT/$VERSION/server.json"
echo "Ready: $OUT/$VERSION ($(du -sh "$OUT/$VERSION" | cut -f1)). Start a machine with it:"
echo "  python3 -m backend.ops.supervisor --builds \"$OUT\" --slots <n>"
