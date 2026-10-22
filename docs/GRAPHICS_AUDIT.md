# Graphics audit (2026-10-22)

Hardware: MacBook Pro, Intel i7-4870HQ, AMD Radeon R9 M370X 2 GB, macOS 15.6.1. Renderer:
Compatibility (OpenGL 4.1 via the AMD driver). Screenshots of the current state:
`docs/screens/2026-10-22_*`.

## What the scene uses today

| System | Implementation | File |
|---|---|---|
| Sky | Poly Haven `goegap` 2K HDRI panorama, sun placed on the HDRI's sun | `scenes/range/range.gd` `_build_lighting` |
| Tonemap | AgX, exposure 0.95, contrast 1.3 | same |
| Fog | Exponential fog with sun scatter, aerial perspective, height fog layer | same |
| Grade | Contrast 1.08, teal/amber colour-correction curve | same `_grade_curve` |
| Sun | DirectionalLight3D, 2 PSSM splits, blur 1.3, normal bias 1.4; 60 m (Medium) / 100 m (High) | same, `_apply_graphics` |
| Glow | High tier only | same |
| AA | MSAA 2x on High | same |
| Materials | Poly Haven CC0 PBR sets (albedo, normal, roughness), world triplanar | `scenes/maps/map_kit.gd` `pbr()` |
| Terrain | Heightmap with anti-tiling shader | `scenes/range/terrain.gdshader` |
| Grass | Generated MultiMesh dry grass | `scenes/range/grass.gdshader`, `map_kit.gd` |
| Characters | Rocketbox (MIT) with their PBR textures; dressed people in one surface | `soldier_model.gd`, `dressed.gdshader` |
| Effects | Muzzle flash sprite, fake muzzle light (overlay + ground pool), tracers, impact puffs and holes per surface, dust motes, sand streams, heat haze (High) | `range_fx.gd`, `viewmodel.gd`, `air_fx.gd`, `heat_haze.gd` |

## Problems and causes

| # | Problem | Severity | Cause | Fix |
|---|---|---|---|---|
| G1 | No global illumination, SSAO, reflections or volumetric fog | High | Compatibility renderer; Forward+/Mobile crash on this GPU | Keep faked depth (height fog, grade, contact darkening in textures); real GI in Unreal later. Re-test Mobile renderer on a real phone (Vulkan works on Android) |
| G2 | Only noon lighting | Medium | One HDRI | Morning and sunset HDRIs (Poly Haven CC0) with matching sun angle and colour |
| G3 | Houses read as solid blocks up close | High | Box kit without interiors, openings or depth on windows | Enterable building kit with real door and window openings, floors and stairs |
| G4 | Repetition of plaster and ground | Medium | 3 plasters, one ground set | ambientCG/Poly Haven variants, dirt and wear decals at wall bases |
| G5 | No weather variety | Medium | Missing | Sandstorm/haboob: denser coloured fog, particles, wind gusts, reduced visibility |
| G6 | No sand piling on surfaces | Low | Missing | Shader blend by world normal and height on terrain and roofs |
| G7 | Interiors dark / sand blown out risk | Low today | No interiors yet | Exposure presets and ambient boost inside buildings when interiors exist |
| G8 | No Ultra preset, render scale only on Low | Medium | Settings has 3 tiers | Low/Medium/High/Ultra with render scale, shadow distance, view distance, haze, glow, MSAA |

Not possible here, documented rather than faked: SDFGI, SSIL, SSR, TAA, FSR2, volumetric fog.
