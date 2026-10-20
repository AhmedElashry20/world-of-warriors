# Assets

Everything visible in the world today is **placeholder geometry built in code**. No 3D models,
textures, animations or sounds have been bought or downloaded yet.

| Placeholder | Replace with | Code contract |
|---|---|---|
| Primitive humanoid (`scenes/player/character_model.gd`) | Rigged realistic character + animation set (walk/run/sprint/crouch/jump/sit/strike) | `apply_appearance(dict)`, `animate(phase, move, crouch, sit, strike)`, head meshes on visual layer 2 |
| Box houses, prism tents, cone mountains, sphere dunes | Scanned/PBR models and a real terrain heightmap | `scenes/world/test_world.gd` builders |
| Noise sand texture | PBR material sets (albedo, normal, roughness) per surface | materials in `test_world.gd` |
| Procedural sky | HDRI skies for day/dusk/night | `_build_environment()` |

Licensed in the repo: IBM Plex Sans Arabic (SIL OFL 1.1, `assets/fonts/OFL-IBMPlexSansArabic.txt`).

## Temporary CC0 assets (owner-approved 2026-10-20)

Downloaded 2026-10-20 from Poly Haven. Licence: **CC0 1.0** (public domain, no attribution
required; credited anyway). Stored with Git LFS. Used by the online range (`scenes/range/range.gd`).

| File(s) | Asset | Author | Source |
|---|---|---|---|
| `assets/hdri/goegap_2k.hdr` | Goegap HDRI, 2K (sky and ambient light; sun measured at 46.8° elevation) | Greg Zaal | https://polyhaven.com/a/goegap |
| `assets/textures/gravelly_sand/gravelly_sand_{diff,nor_gl,rough}_2k.jpg` | Gravelly Sand, 2K PBR (ground, 2.5 m tile) | Dario Barresi | https://polyhaven.com/a/gravelly_sand |
| `assets/textures/concrete_wall_008/concrete_wall_008_{diff,nor_gl,rough}_2k.jpg` | Concrete Wall 008, 2K PBR (walls and cover, 3 m tile) | Dario Barresi (processing), Charlotte Baglioni (photography) | https://polyhaven.com/a/concrete_wall_008 |

Import: textures VRAM-compressed (S3TC) with mipmaps, normal maps flagged as normal maps; the HDRI is
imported lossless without mipmaps. Licence page: https://polyhaven.com/license

## Our own generated assets (2026-10-20)

| File(s) | What | Source |
|---|---|---|
| `assets/audio/weapons/*.wav` | Rifle shot (4 variants), dry fire, magazine out/in, bolt, hit markers (body, head), kill confirm, impacts (sand, concrete, flesh) | Synthesised by `tools/audio/make_weapon_sounds.py` (numpy). No third-party audio. Placeholder until licensed recordings are bought. |
| First-person rifle, hands, practice targets, tracers, muzzle flash, bullet holes | Built in code (`scenes/range/viewmodel.gd`, `range_fx.gd`, `range.gd`) | Placeholder geometry; replace with a rigged first-person rifle and arms. |

Rule: every added asset records its source and licence in this file.
