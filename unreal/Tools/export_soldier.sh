#!/bin/sh
# Writes the soldier, his moves and his weapons from the Godot game for Tools/import_soldier.py:
# unreal/Import/Soldier/.   GODOT: the Godot 4 binary, GODOT_PROJECT: an imported copy, if elsewhere.
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
"$GODOT" --path "${GODOT_PROJECT:-$ROOT}" --rendering-driver opengl3 --resolution 640x360 --fixed-fps 30 \
	--script "$ROOT/unreal/Tools/godot/export_soldier.gd" -- "$ROOT/unreal/Import/Soldier" 2>&1 | grep -E "^export|SCRIPT ERROR|Parse Error|at: |ERROR" | head -${LINES_SHOWN:-40}
