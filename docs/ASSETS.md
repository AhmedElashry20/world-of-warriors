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

The online range (`scenes/range/`) is greybox only: code-built boxes with a generated 1 m grid
texture and a procedural sky. Temporary CC0 assets (owner-approved 2026-10-20) will be listed below
with source URL, author and licence when added.

Rule: every added asset records its source and licence in this file.
