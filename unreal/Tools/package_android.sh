#!/bin/sh
# Makes the game's APK for Android phones (arm64, Vulkan), its data inside it: one file to install.
# Usage: sh Tools/package_android.sh [Development (default) | Shipping] [output folder, default Saved/PackageAndroid]
#   MAPS="Riyadh Test": the cities in it (the default). Riyadh is the menu's own street: keep it.
#   STEP=build | cook | pack | all (default): only compile, only cook and pack what is compiled, or only pack what is cooked.
#   INSTALL=<device's id, as `adb devices` names it>: put it on that device when it is made.
#   JAVA_HOME (17), ANDROID_HOME, NDKROOT (r27c to r29): where they are, if not in their usual places.
# Signed with the debug key: to try it on one's own phone. A store wants the owner's key.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
UE=${UE_ROOT:-/Users/Shared/Epic Games/UE_5.9}
CONFIG=${1:-Development}
OUT=${2:-"$ROOT/Saved/PackageAndroid"}
STEP=${STEP:-all}
MAPS=$(echo ${MAPS:-Riyadh Test})
LOGS="$ROOT/Saved/Logs"
mkdir -p "$LOGS" "$OUT"
case "$CONFIG" in Development|Shipping) ;; *) echo "Development or Shipping, not $CONFIG"; exit 2;; esac
export ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
[ -n "$NDKROOT" ] || NDKROOT=$(ls -d "$ANDROID_HOME"/ndk/2[7-9].* 2>/dev/null | tail -1)
[ -n "$JAVA_HOME" ] || JAVA_HOME=$(/usr/libexec/java_home -v 17 2>/dev/null)
export JAVA_HOME NDKROOT NDK_ROOT="$NDKROOT"
[ -x "$JAVA_HOME/bin/javac" ] || { echo "No Java 17: set JAVA_HOME"; exit 1; }
[ -d "$NDKROOT" ] || { echo "No NDK in $ANDROID_HOME/ndk: set NDKROOT"; exit 1; }

if [ "$STEP" != cook ] && [ "$STEP" != pack ]; then
	echo "Compiling WorldOfWarriors Android $CONFIG"
	# (The engine's accelerator cannot follow the NDK's compiler on a Mac: every file ends with "did not get exit message".)
	"$UE/Engine/Build/BatchFiles/Mac/Build.sh" WorldOfWarriors Android "$CONFIG" "$ROOT/WorldOfWarriors.uproject" -architectures=arm64 -NoUBA -waitmutex > "$LOGS/PackageBuild-Android-$CONFIG.log" 2>&1 || {
		grep -E "error:|Error:|ld.lld" "$LOGS/PackageBuild-Android-$CONFIG.log" | head -40; echo "Did not compile: $LOGS/PackageBuild-Android-$CONFIG.log"; exit 1; }
	[ "$STEP" = build ] && exit 0
fi

COOK="-cook -CookPartialgc"
[ "$STEP" = pack ] && COOK=-skipcook
BUILD="$(date +%Y.%m.%d)-$(git -C "$ROOT" rev-parse --short=9 HEAD)"
"$UE/Engine/Binaries/Mac/UnrealEditor-Cmd" "$ROOT/WorldOfWarriors.uproject" -run=pythonscript -script="$ROOT/Tools/make_packs.py $BUILD all" \
	-unattended -nullrhi -nosplash -abslog="$LOGS/Packs.log" > /dev/null 2>&1
grep -q "\[packs\] build $BUILD.*Done" "$LOGS/Packs.log" || { echo "The cities' lists were not made: $LOGS/Packs.log"; exit 1; }
set -- "-map=$(for M in $MAPS; do printf '%s/Game/Maps/%s' "$PLUS" "$M"; PLUS=+; done)"
echo "Cooking and packing $BUILD ($*)"
START=$(date +%s)
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1     # (see Tools/package_mac.sh)
"$UE/Engine/Build/BatchFiles/RunUAT.sh" BuildCookRun -project="$ROOT/WorldOfWarriors.uproject" -platform=Android -cookflavor=ASTC -clientconfig="$CONFIG" \
	-target=WorldOfWarriors -specifiedarchitecture=arm64 -installed -nop4 -unattended -utf8output -nocompile -nocompileeditor -skipbuildeditor \
	$COOK -stage -pak -iostore -compressed -package -archive -archivedirectory="$OUT" "$@" \
	> "$LOGS/Package-Android-$CONFIG.log" 2>&1
DONE=$?
echo "$(( $(date +%s) - START )) s"
grep -E "BUILD (SUCCESSFUL|FAILED)|Error: |ERROR: |Fatal error" "$LOGS/Package-Android-$CONFIG.log" | awk '!s[$0]++' | cut -c1-300 | head -40
[ $DONE -eq 0 ] || { echo "Not packed: $LOGS/Package-Android-$CONFIG.log"; exit 1; }
APK=$(find "$OUT" -maxdepth 3 -name "*.apk" | head -1)
echo "The game: $APK ($(du -sh "$APK" | cut -f1))"
if [ -n "$INSTALL" ]; then
	"$ANDROID_HOME/platform-tools/adb" -s "$INSTALL" install -r -g "$APK"
fi
