#!/bin/sh
# The store in the main menu: bought, worn and kept, and its pictures (Source/WorldOfWarriors/Tests/WowStoreTests.cpp):
# Saved/Screenshots/MacEditor/Store_<side>.png. Build the editor target and run Tools/import_wardrobe.py first.
# Usage: [WIDTH=1280 HEIGHT=720] sh Tools/store_test.sh [Page (default), Cards or Match] [culture, default ar] [map, default Riyadh] [more options, as "-WowCards=gun"]
#   Cards: every look photographed for the store's cards, into Saved/Cards.
#   Match: a match (ffa) in Cairo's whole outfit, its weapon and parachute: seen from the eyes and from outside.
# UE_ROOT: the engine's folder, if elsewhere.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
WHAT=${1:-Page}
LOG="$ROOT/Saved/Logs/StoreTest.log"
# (The test's own file of what a player has: never the player's.)
for F in Test.json Test.json.old Test.json.new; do [ -f "$ROOT/Saved/Store/$F" ] && mv -f "$ROOT/Saved/Store/$F" "$ROOT/Saved/Store/before_$F"; done
GAME=menu
if [ "$WHAT" = Match ]; then
	GAME="ffa${WOW_URL:-?time=noon}"
	mkdir -p "$ROOT/Saved/Store"
	cat > "$ROOT/Saved/Store/Test.json" <<'END'
{"stars": 0, "owned": ["top:k_cairo", "pants:k_cairo", "head:k_cairo", "face:shemagh_red", "gun:gk_cairo", "chute:ck_cairo"], "worn": {"top": "k_cairo", "pants": "k_cairo", "head": "k_cairo", "face": "shemagh_red", "gun": "gk_cairo", "chute": "ck_cairo"}}
END
fi
caffeinate -i "$UE/Engine/Binaries/Mac/UnrealEditor.app/Contents/MacOS/UnrealEditor" "$ROOT/WorldOfWarriors.uproject" "/Game/Maps/${3:-Riyadh}?game=$GAME" \
	-game -RenderOffscreen -windowed -ResX="${WIDTH:-1920}" -ResY="${HEIGHT:-1080}" -culture="${2:-ar}" -unattended -nosplash -nosound -abslog="$LOG" \
	-WowStore=Test $4 -ExecCmds="r.VSync 0,Automation RunTests WorldOfWarriors.Store.$WHAT; Quit"
grep -E "LogAutomationController.*(Test Completed|Error)|cards photographed" "$LOG"
grep -q "Test Completed. Result={Success}" "$LOG" && ! grep -q "Test Completed. Result={Fail" "$LOG"
