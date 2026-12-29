#!/bin/sh
# Writes every weapon model in its moving parts and the player's own arms from the Godot game, for
# Tools/import_weapons.py: unreal/Import/Weapons/.   GODOT: the Godot 4 binary, GODOT_PROJECT: an
# imported copy, if elsewhere.
set -e
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
"$GODOT" --path "${GODOT_PROJECT:-$ROOT}" --rendering-driver opengl3 --resolution 320x200 \
	--script "$ROOT/unreal/Tools/godot/export_weapons.gd" -- "$ROOT/unreal/Import/Weapons" 2>&1 | grep -E "^export|SCRIPT ERROR|Parse Error|at: |ERROR" | head -${LINES_SHOWN:-90}
