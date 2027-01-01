#!/bin/sh
# A city fetched from inside the packed game (Source/WorldOfWarriors/Online/WowPacksTrial.cpp), from a file
# server on this machine. First: FIRST="Riyadh Test" sh Tools/package_mac.sh Development <folder>
# Usage: sh Tools/packs_test.sh <that folder> [city, default the first left out] [options of packs_server.py, as "--slow 40 --drop 5"]
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=$(cd "$1" && pwd) || exit 2
APP=$(find "$OUT" -maxdepth 3 -name "WorldOfWarriors.app" | head -1)
[ -d "$APP" ] && [ -d "$OUT/Packs" ] || { echo "No game with packs in $OUT"; exit 2; }
LOG="$ROOT/Saved/Logs/Packs.log"
python3 "$ROOT/Tools/packs_server.py" "$OUT/Packs" 8099 $3 > "$ROOT/Saved/Logs/PacksServer.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT
sleep 1
WOW_PACKS_URL=http://127.0.0.1:8099 caffeinate -i "$APP/Contents/MacOS/WorldOfWarriors" "/Game/Maps/Riyadh?game=menu" -RenderOffscreen -windowed -ResX="${WIDTH:-1920}" -ResY="${HEIGHT:-1080}" \
	-culture="${LANGUAGE_OF:-ar}" -unattended -nosplash -nosound -stdout -FullStdOutLogOutput ${2:+-WowPack=$2} -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Packs; Quit" > "$LOG" 2>&1
# (Signed as Unreal signs it, the game writes only in its own container: its pictures are brought from there.)
ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Contents/Info.plist")
for D in "$HOME/Library/Containers/$ID/Data/Library/Application Support/Epic" "$HOME/Library/Application Support/Epic"; do
	[ -d "$D" ] && find "$D" -name "Packs_*.png" -newer "$ROOT/Saved/Logs/PacksServer.log" -exec cp {} "$ROOT/Saved/Screenshots/" \; 2>/dev/null
done
grep -E "LogWow.*Packs:|Packs: .* came in" "$LOG" | sed 's/^\[[^]]*\]\[[^]]*\]//' | cut -c1-200
grep -E "LogAutomationController.*(Test Completed|Error)" "$LOG" | cut -c1-260
grep -q "Test Completed. Result={Success}" "$LOG"
