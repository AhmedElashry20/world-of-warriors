#!/bin/sh
# Makes the game a Mac program of its own, started without Unreal: compiles it, cooks every map with
# its sounds, data, fonts and words, and puts it all in one folder. Then says what the game asks for
# by name and did not get (Tools/check_cooked.py).
# Usage: sh Tools/package_mac.sh [Development (default) | Shipping] [output folder, default Saved/Package]
#   MAPS="Test Riyadh": only these maps (quicker, to try something).
#   FIRST="Riyadh Test": only these cities are in the game; every other one is made a pack of its own beside it
#     (<output>/Packs/<build>/Mac), for the owner's file server, and is fetched from inside the game. Riyadh
#     is the menu's own street: keep it. Without FIRST every city is in the game.
#   STEP=build | cook | all (default): only compile, or only cook and pack what is compiled.
#   UE_ROOT: the engine's folder, if elsewhere.
# Development keeps the tests, the console and the log; Shipping is what players get.
# No Apple identity is used: the program is signed for this Mac only. Giving it to other people needs
# the owner's Developer ID (docs: unreal/Docs/ONLINE_OWNER.ar.md).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
CONFIG=${1:-Development}
OUT=${2:-"$ROOT/Saved/Package"}
STEP=${STEP:-all}
LOGS="$ROOT/Saved/Logs"
mkdir -p "$LOGS" "$OUT"
case "$CONFIG" in Development|Shipping) ;; *) echo "Development or Shipping, not $CONFIG"; exit 2;; esac

if [ "$STEP" != cook ]; then
	echo "Compiling WorldOfWarriors Mac $CONFIG"
	"$UE/Engine/Build/BatchFiles/Mac/Build.sh" WorldOfWarriors Mac "$CONFIG" "$ROOT/WorldOfWarriors.uproject" -waitmutex > "$LOGS/PackageBuild-$CONFIG.log" 2>&1 || {
		grep -E "error:|Error:|Undefined symbols|ld: " "$LOGS/PackageBuild-$CONFIG.log" | head -40; echo "Did not compile: $LOGS/PackageBuild-$CONFIG.log"; exit 1; }
	[ "$STEP" = build ] && exit 0
fi

# (UAT's own -allmaps does not reach the cook: only the start map came out. Every map is named.)
[ -n "$MAPS" ] || MAPS=$(cd "$ROOT/Content/Maps" && ls *.umap | sed 's/\.umap$//' | tr '\n' ' ')
MAPS=$(echo $MAPS)
# (By their whole names: other things are called after the cities too, and the cook leaves out a name two have.)
set -- "-map=$(for M in $MAPS; do printf '%s/Game/Maps/%s' "$PLUS" "$M"; PLUS=+; done)"
BUILD="$(date +%Y.%m.%d)-$(git -C "$ROOT" rev-parse --short=9 HEAD)"
FIRST=$(echo ${FIRST:-all})
echo "Build $BUILD; in the first download: $FIRST"
"$UE/Engine/Binaries/Mac/UnrealEditor-Cmd" "$ROOT/WorldOfWarriors.uproject" -run=pythonscript -script="$ROOT/Tools/make_packs.py $BUILD $(echo "$FIRST" | tr ' ' '+')" \
	-unattended -nullrhi -nosplash -abslog="$LOGS/Packs.log" > /dev/null 2>&1
grep -o "\[packs\].*" "$LOGS/Packs.log"
grep -q "\[packs\] build $BUILD.*Done" "$LOGS/Packs.log" || { echo "The cities' lists were not made: $LOGS/Packs.log"; exit 1; }
echo "Cooking and packing ($*)"
START=$(date +%s)
# (A Mac set to the Hijri calendar: Unreal's packer writes a file's date from before 1900, which that
# calendar does not have, and stops. It is told to use no country's calendar.)
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
"$UE/Engine/Build/BatchFiles/RunUAT.sh" BuildCookRun -project="$ROOT/WorldOfWarriors.uproject" -platform=Mac -clientconfig="$CONFIG" \
	-target=WorldOfWarriors -installed -nop4 -unattended -utf8output -nocompile -nocompileeditor -skipbuildeditor \
	-cook -CookPartialgc -stage -pak -iostore -compressed -package -archive -archivedirectory="$OUT" "$@" \
	> "$LOGS/Package-$CONFIG.log" 2>&1
DONE=$?
echo "$(( $(date +%s) - START )) s"
grep -E "BUILD (SUCCESSFUL|FAILED)|Error: |ERROR: |Fatal error" "$LOGS/Package-$CONFIG.log" | awk '!s[$0]++' | cut -c1-300 | head -40
grep "Multiple packages found for path" "$LOGS/Package-$CONFIG.log" | sed 's/.*for path/LEFT OUT, two have this name:/' | cut -c1-120
for M in $MAPS; do grep -q "not find package.*$M\b" "$LOGS/Package-$CONFIG.log" && echo "NOT FOUND: $M"; done
[ $DONE -eq 0 ] || { echo "Not packed: $LOGS/Package-$CONFIG.log"; exit 1; }
APP=$(find "$OUT" -maxdepth 3 -name "*.app" | head -1)
if [ "$FIRST" != all ]; then
	"$UE/Engine/Binaries/ThirdParty/Python3/3.13/Mac/bin/python3" "$ROOT/Tools/split_packs.py" "$ROOT" "$APP" "$OUT/Packs" || exit 1
	# (Files were taken out of it: signed again, for this Mac only, as the packing signs it.)
	codesign --force --deep --sign - --preserve-metadata=entitlements "$APP" 2>&1 | tail -2
fi
echo "The game: $APP ($(du -sh "$APP" | cut -f1))"
"$UE/Engine/Binaries/ThirdParty/Python3/3.13/Mac/bin/python3" "$ROOT/Tools/check_cooked.py" "$ROOT" "$LOGS/Package-$CONFIG.log"
