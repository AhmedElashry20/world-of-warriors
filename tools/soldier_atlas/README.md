# Soldier atlas hand-off

This tool produces a rigged GLB whose eight body materials are one surface, together with maps for a
single shared Godot material.

- `packed_color.png` is 4096 × 2048.
- `packed_normal.png` is 4096 × 2048.
- `packed_orm.png` is 2048 × 1024. Its channels are AO, roughness and metallic.
- `packed_camo.png` is 4096 × 1024. It retains the existing team 0 and team 1 shirt and trouser prints.
- `team_mask.png` is 4 × 2. Red selects the camouflage overlay and green selects the per-instance
  kit tint.
- `team.gdshader` shares one ShaderMaterial. `team_style` and `team_color` are instance uniforms.

All atlas textures use Godot's VRAM Compressed import mode and mipmaps, apart from the eight-pixel
nearest-filtered mask. The source FBX and textures are not edited. The generated GLB and maps are
workflow artifacts for review and Git LFS hand-off. They are not game assets until the lead developer
integrates them with kit removal, the wardrobe and the body LOD resource.

Run from a checkout with the original Git LFS content, Blender 4.x, Pillow, NumPy and Godot 4.7.2.

```bash
GODOT=godot bash tools/soldier_atlas/validate.sh /tmp/nimr-atlas
```

The probe uses `gl_compatibility`. It rejects blank detail shots, a surface or triangle mismatch,
uncompressed atlas maps, excessive close-up pixel error, invisible team colours, and separate team
materials. Performance values from a software renderer must not be reported as handset results.

## Licence

Soldier Full Tactical Gear by [DanlyVostok](https://sketchfab.com/1799danly), modified, licensed
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
