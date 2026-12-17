#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
mkdir -p "$work/shots" "$work/env" "$work/scenes/maps"
touch "$work/project.godot"
cp env/city_high.gd "$work/env/"
cp scenes/maps/wet_glow*.gdshader "$work/scenes/maps/"
cp tools/high_probe/probe.gd "$work/"
cat <<'GD' > "$work/street.gd"
extends Node3D
var _wet_glow: ShaderMaterial
var wet_glows := 0
var _lamp_feet: Array[Transform3D] = []
var server_only := false

# Fixture fits in one batch. Production uses spatial chunks.
func _instances(mesh: Mesh, transforms: Array[Transform3D], _far: float, _shadow: bool) -> void:
	var batch := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	batch.multimesh = mm
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
GD
sed -n '/^func set_wet(/,/^## Night: lamp heads/p' scenes/maps/city_map.gd >> "$work/street.gd"
echo "Fixture at $work"
timeout 90 "${GODOT:-godot}" --path "$work" --rendering-method gl_compatibility --resolution 960x540 -s res://probe.gd "$@" 2>&1 | tee "$work/shots/results.txt"
grep -q '^PASS ' "$work/shots/results.txt"
if grep -E 'ERROR:|SCRIPT ERROR' "$work/shots/results.txt"; then exit 1; fi
if [[ -n "${GITHUB_ENV:-}" ]]; then echo "SHOTS=$work/shots" >> "$GITHUB_ENV"; fi
