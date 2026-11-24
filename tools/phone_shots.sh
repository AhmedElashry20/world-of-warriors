#!/bin/sh
# Pictures of the game from the owner's phone (he asked for pictures from the phone, not from a window on
# the Mac). Builds the "Android Shots" preset (its own package, org.worldofwarriors.shots: the game he
# plays and its settings are not touched; the tools kept), starts it with the given arguments, waits for
# the tool to finish and pulls its pictures. The package stays on the phone as "WoW Shots" (KEEP=0
# takes it off: his launcher objected to a package coming and going at every run).
#   sh tools/phone_shots.sh <out dir> <seconds to wait> -- --wow-host --wow-map=tripoli --wow-city-shots=user://shots
# The phone must be connected with USB debugging on, awake, and not in use: the script stops when another
# app is in front (docs/ANDROID.md).
set -e
ADB=${ADB:-$HOME/Library/Android/sdk/platform-tools/adb}
GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
PKG=org.worldofwarriors.shots
OUT=$1; WAIT=$2; shift 2; [ "$1" = "--" ] && shift
ARGS="$*"
HERE=$(cd "$(dirname "$0")/.." && pwd)
cd "$HERE"
"$ADB" get-state >/dev/null 2>&1 || { echo "PHONE: not connected (USB debugging on, cable in, 'allow' tapped)"; exit 2; }
FOCUS=$("$ADB" shell dumpsys window | grep -m1 mCurrentFocus || true)
case "$FOCUS" in
  *launcher*|*Launcher*|*hios*|*$PKG*|*NotificationShade*|*null*) ;;
  *) echo "PHONE: in use ($FOCUS): not started"; exit 3 ;;
esac
# The start arguments go into the preset (the engine gives them to the game on the phone).
python3 - "$ARGS" <<'PY'
import re, sys
p = "export_presets.cfg"; s = open(p).read()
i = s.index('name="Android Shots"')
head, tail = s[:i], s[i:]
tail = re.sub(r'command_line/extra_args=".*"', 'command_line/extra_args="-- %s"' % sys.argv[1], tail, count=1)
open(p, "w").write(head + tail)
PY
"$GODOT" --headless --path . --export-debug "Android Shots" builds/android/world_of_warriors_shots.apk 2>&1 | grep -E "ERROR|\[ DONE \].*export" || true
"$ADB" install -r builds/android/world_of_warriors_shots.apk | tail -1
"$ADB" shell am force-stop $PKG
"$ADB" shell run-as $PKG rm -rf files/shots 2>/dev/null || true
"$ADB" logcat -c 2>/dev/null || true
# (Started by its activity's name: started through the launcher's own list, his launcher put up an
# "application error" of its own when the package was taken off again.)
"$ADB" shell am start -n $PKG/com.godot.game.GodotApp >/dev/null 2>&1 || "$ADB" shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
echo "PHONE: started with: $ARGS; waiting $WAIT s"
T=0
while [ $T -lt "$WAIT" ]; do
  sleep 5; T=$((T + 5))
  # (Finished when the game has closed itself, as the tools do.)
  "$ADB" shell pidof $PKG >/dev/null 2>&1 || break
done
mkdir -p "$OUT"
N=0
for f in $("$ADB" shell run-as $PKG ls files/shots 2>/dev/null | tr -d '\r'); do
  "$ADB" exec-out run-as $PKG cat "files/shots/$f" > "$OUT/$f"; N=$((N + 1))
done
# What the tool printed (its measurements), from the phone's log.
"$ADB" logcat -d -s godot:V 2>/dev/null | grep -E "LOOK|REVIEW|CITY|COST|HITCH|MOVE|auto quality|ERROR|SHADER|shader" | sed -e 's/^.*godot *: //' > "$OUT/log_$(date +%H%M%S).txt" || true
"$ADB" shell am force-stop $PKG
# (Left on the phone, as "WoW Shots": taken off after every run, his launcher put up an
# "application error" of its own each time a package came or went. KEEP=0 takes it off.)
if [ "${KEEP:-1}" = "0" ]; then "$ADB" uninstall $PKG >/dev/null 2>&1 || true; fi
echo "PHONE: $N pictures in $OUT (after $T s)"
