#!/bin/sh
# The game's files as the APK carries them, packed and started from the pack alone (no project folder), so a file the
# export leaves out shows here and not on a phone.  GODOT=<engine> tools/build/check_pack.sh [city] [mode]
# Needs the project imported once. Uses tools/build/android_apk.cfg when there is no export_presets.cfg.
set -e
cd "$(dirname "$0")/../.."
G="${GODOT:-godot}"; OUT="${OUT:-/tmp/wow_pack}"; mkdir -p "$OUT/run"
MINE=0; [ -f export_presets.cfg ] || { cp tools/build/android_apk.cfg export_presets.cfg; MINE=1; }
"$G" --headless --path . --export-pack "Android APK" "$OUT/game.pck" > "$OUT/export.log" 2>&1 || true
[ "$MINE" = 1 ] && rm -f export_presets.cfg
ls -la "$OUT/game.pck"
cd "$OUT/run"
timeout "${SECS:-60}" "$G" --headless --main-pack "$OUT/game.pck" -- --wow-host --wow-port=8855 --wow-bots=4 \
  --wow-map="${1:-riyadh}" --wow-match="${2:-tdm}" --wow-gfx=0 > "$OUT/run.log" 2>&1 || true
echo "errors in the run from the pack:"; grep -c "ERROR" "$OUT/run.log" || true
