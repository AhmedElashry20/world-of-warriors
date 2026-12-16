#!/usr/bin/env bash
set -euo pipefail
out=$1
p="$out/bench"
d=tools/mobile_high
blender -b -t 2 --factory-startup --python-exit-code 1 -P "$d/body_atlas.py" -- "$out" --lod
python3 "$d/pack_maps.py" "$out"
cp "$d/validate.gd" "$d/team.gdshader" "$p/"
sed '/FrameCost.add/d' scenes/range/rig_copy.gd > "$p/rig_copy.gd"
for name in idle run; do cp "assets/characters/animations/m_${name}_neutral_01.fbx" "$p/$name.fbx"; done
cat >"$p/project.godot" <<'PROJECT'
config_version=5
[rendering]
renderer/rendering_method="mobile"
textures/vram_compression/import_etc2_astc=true
textures/vram_compression/import_s3tc_bptc=true
PROJECT
"$GODOT" --headless --path "$p" --import >"$out/import.log" 2>&1 || { tail -30 "$out/import.log";exit 1; }
cp "$p/packed_color.png.import" "$out/import.txt"
timeout 180 "$GODOT" --path "$p" --resolution 768x768 --audio-driver Dummy --rendering-method gl_compatibility --disable-vsync -s validate.gd -- "$out"
python3 "$d/check_capture.py" "$out"
