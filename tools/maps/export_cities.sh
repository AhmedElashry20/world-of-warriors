#!/bin/sh
# Writes each district, styled as the Godot test bed draws it, to unreal/Import/Cities/<name>.glb
# (tools/maps/export_city_gltf.gd, then gltf_compact.py). Then, in the Unreal Editor:
#   unreal/Tools/import_district.py --full <name>
# Usage: sh tools/maps/export_cities.sh [name ...]        (no name: all of data/maps/)
# GODOT: the Godot 4 binary (default: the Mac's /Applications/Godot.app). Needs a window (not
# --headless: the headless renderer keeps no mesh data); on Linux wrap it in xvfb-run.
set -e
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT=unreal/Import/Cities
mkdir -p "$OUT"
NAMES="$*"
[ -n "$NAMES" ] || NAMES=$(ls data/maps/*.json | grep -v '_skyline\.json$' | sed 's#.*/##; s#\.json$##')
for n in $NAMES; do
	echo "== $n"
	"$GODOT" --path . --rendering-driver opengl3 --resolution 640x360 --script res://tools/maps/export_city_gltf.gd -- "$n" "$OUT/$n.raw.glb" 2>&1 | grep '^export' || true
	[ -f "$OUT/$n.raw.glb" ] || { echo "export failed: $n"; exit 1; }
	python3 tools/maps/gltf_compact.py "$OUT/$n.raw.glb" "$OUT/$n.glb"
	rm -f "$OUT/$n.raw.glb"
done
