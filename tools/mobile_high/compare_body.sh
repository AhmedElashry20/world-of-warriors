#!/usr/bin/env bash
set -eu
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
OUT="${1:?provide a fresh absolute output directory outside this checkout}"
GODOT="${GODOT:-godot}"
test ! -e "$OUT" || { echo "Use a fresh output directory"; exit 1; }
blender -b -t 2 --factory-startup --python-exit-code 1 -P tools/mobile_high/body_atlas.py -- "$OUT"
mkdir "$OUT/probe"
printf 'config_version=5\n' > "$OUT/probe/project.godot"
cp tools/mobile_high/atlas_probe.gd "$OUT/probe/"
"$GODOT" --path "$OUT/probe" --rendering-method gl_compatibility --resolution 1024x1024 -s atlas_probe.gd -- "$OUT"
test -s "$OUT/before.png" && test -s "$OUT/body.png" && test -s "$OUT/draws.json"
cat "$OUT/draws.json"
