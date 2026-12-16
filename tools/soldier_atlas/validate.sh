#!/usr/bin/env bash
set -euo pipefail

atlas_out="${1:?provide a fresh absolute output directory outside this checkout}"
atlas_root="$(cd "$(dirname "$0")/../.." && pwd)"
godot_bin="${GODOT:-godot}"

case "$atlas_out" in
  /*) ;;
  *) echo "Output path must be absolute" >&2; exit 2 ;;
esac
test ! -e "$atlas_out" || { echo "Use a fresh output directory" >&2; exit 2; }

cd "$atlas_root"
blender -b -t 2 --factory-startup --python-exit-code 1 \
  -P tools/soldier_atlas/body_atlas.py -- "$atlas_out"
python3 tools/soldier_atlas/pack_maps.py "$atlas_out"
cp tools/soldier_atlas/atlas_probe.gd tools/soldier_atlas/team.gdshader "$atlas_out/probe/"

cat >"$atlas_out/probe/project.godot" <<'PROJECT'
config_version=5
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
textures/vram_compression/import_etc2_astc=true
textures/vram_compression/import_s3tc_bptc=true
PROJECT

"$godot_bin" --headless --path "$atlas_out/probe" --import \
  --audio-driver Dummy >"$atlas_out/import.log" 2>&1 || {
    tail -50 "$atlas_out/import.log"
    exit 1
  }

xvfb-run -a "$godot_bin" --path "$atlas_out/probe" \
  --rendering-method gl_compatibility --resolution 1024x1024 \
  --audio-driver Dummy --disable-vsync -s atlas_probe.gd -- "$atlas_out"

python3 tools/soldier_atlas/check_capture.py "$atlas_out"

cp "$atlas_out"/probe/packed_*.png "$atlas_out"/
cp "$atlas_out"/probe/packed_*.png.import "$atlas_out"/
cp "$atlas_out"/probe/team_mask.png "$atlas_out"/
cp "$atlas_out"/probe/team_mask.png.import "$atlas_out"/
cp tools/soldier_atlas/team.gdshader "$atlas_out"/
