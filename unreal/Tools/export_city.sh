#!/bin/sh
# Writes a district from the Godot game's own builder for Tools/import_city.py: unreal/Import/Cities/<name>/.
# Usage: sh unreal/Tools/export_city.sh riyadh          GODOT: the Godot 4 binary, if elsewhere.
# (Godot opens a small window: headless it keeps no mesh data. It must have imported the project once.)
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
for n in "${@:-riyadh}"; do
	"$GODOT" --path "${GODOT_PROJECT:-$ROOT}" --rendering-driver opengl3 --resolution 640x360 \
		--script "$ROOT/unreal/Tools/godot/export_city_raw.gd" -- "$n" "$ROOT/unreal/Import/Cities/$n" "${HALF:-340}" 2>&1 | grep -E "^export|SCRIPT ERROR"
done
# The desert round Al-Dirah (its shapes are made, not exported).
python3 "$ROOT/unreal/Tools/make_desert.py"
