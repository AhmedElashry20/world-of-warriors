# External asset register

Models, textures, sounds and fonts found in the inspected repositories (see GITHUB_REPOSITORY_INVENTORY.md for the
commits). Licence is as written in the repository's own licence files; where the repository does not state one, the
asset is marked unclear. Nothing here has been copied into the game.

Rules applied (owner's hard limits): commercial use required; CC0, CC-BY or MIT-style only; no GTA/Rockstar
material; no Mixamo-derived assets; unclear licence = **not usable until the owner approves**.
Usable = licence allows it. Fit = whether it is worth using in World of Warriors (realistic Arab-region military
shooter, phones first).

| # | Asset | Repository / path | Creator | Licence (source of the statement) | Usable? | Fit and note |
|---|---|---|---|---|---|---|
| 1 | Kenney Particle Pack 1.1 (muzzle, smoke, spark, trace, scorch, flame, dirt, star textures, plus rotated variants) | devloglogan/MultiplayerFPSTutorial `addons/kenney_particle_pack/` | Kenney | CC0 1.0 (`LICENSE.txt` in the folder) | **Yes** | Good fit for muzzle flash, tracer, dust and smoke sprites (weapons/sound VFX). Download the original from kenney.nl rather than copying from the tutorial repo, and credit Kenney in CREDITS.md as with the Impact Sounds already there |
| 2 | Kenney Prototype Textures 1.0 (coloured grid textures) | devloglogan/MultiplayerFPSTutorial `addons/kenney_prototype_textures/`; also a subset in TheDahoom template `textures/` | Kenney | CC0 1.0 (`LICENSE.txt`) | Yes | Blockout/test only, not for shipping visuals |
| 3 | Low-poly arena map and pistol (`map.glb`, `pistol.glb` and `.blend` sources) | TheDahoom/FPS-Multiplayer-Template `imports/` | Dahoom AlShaya | MIT (README states the 3D assets are the author's and under the same MIT licence) | Yes (keep MIT notice) | Poor fit: prototype low-poly style. Open `.blend` files only with Blender's auto-run of scripts off |
| 4 | Pistol and environment models (`Pistol.glb`, `Environment.glb`, `.blend`) | devloglogan/MultiplayerFPSTutorial `models/` | Logan Lang | MIT (repo LICENSE) | Yes | Poor fit (tutorial blockout) |
| 5 | Menu music `661248__magmadiverrr__video-game-menu-music.ogg` | TheDahoom template `audio/` | magmadiverrr (Freesound 661248) | **Not stated in the repo** (Freesound sounds can be CC0, CC-BY or CC-BY-NC) | **No - unclear** | Would need the Freesound page checked and the owner's approval |
| 6 | Gunshot `645317__darkshroom__m9_noisegate-1780.ogg` | TheDahoom template `audio/` | DarkShroom (Freesound 645317) | **Not stated in the repo** | **No - unclear** | We already have CC0 firearm recordings |
| 7 | Grass textures 01-04 with normal maps | majikayogames/SimpleTerrain `addons/SimpleTerrain/assets/textures/CC0 Tileable Grass Textures Set By Cethiel/` | Cethiel | CC0 (folder name and repo CC0 licence) | Yes | Green lawn grass; little use in desert districts. Prefer Poly Haven, already used |
| 8 | Grass blade mesh `grass.mesh` | SimpleTerrain `addons/SimpleTerrain/assets/models/` | majikayogames | CC0 (repo licence) | Yes | We already have a grass shader (`scenes/range/grass.gdshader`) |
| 9 | "desert droid" model `FPSController/models/desert droid.glb` | SimpleTerrain | not credited | CC0 by the repo licence only; origin not stated | Treat as unclear | No fit (robot) |
| 10 | Grass quad meshes `grass_quad*.obj` | Zylann/godot_heightmap_plugin `addons/zylann.hterrain/models/` | Marc Gilleron | MIT (repo licence) | Yes | Only relevant if HTerrain is adopted |
| 11 | Scatter demo assets (bush, pine tree, rocks, mushroom, fence, brick, grass, Godot mascot "gobot", `source.blend`, textures) | HungryProton/scatter `addons/proton_scatter/demos/assets/` | HungryProton (assumed) | MIT by the repo licence; no per-asset credits; gobot is the Godot mascot | Treat as unclear | No fit (forest/stylised) |
| 12 | LimboAI demo art (PNG, SVG) | limbonaut/limboai `demo/assets/` | Aleksandra Snitsaruk | CC-BY 4.0 (`demo/LICENSE_ASSETS.md`) | Yes with credit | No fit (2D) |
| 13 | Kenney Platformer Kit 2.2 models | foxssake/netfox `examples/forest-brawl/models/kenney-platformer-kit/` | Kenney | CC0 (`License.txt` in the folder) | Yes | No fit (cartoon platformer) |
| 14 | Virtual joystick textures (`joystick_tip*.png`, `joystick_base_outline.png`) | MarcoFazioRandom/Virtual-Joystick-Godot | Marco Fazio | MIT (repo licence) | Yes | We already draw our own touch controls |
| 15 | GDQuest shader demo art (textures, 3D models) | GDQuest/godot-shaders | GDQuest | **CC-BY-NC-SA 4.0** (repo `LICENSE`, part 2) | **No - non-commercial** | Do not copy any texture or model from this repo; shader code is MIT and separate |
| 16 | TPS demo art and music (robot player, enemies, level, music) | godotengine/tps-demo | Juan Linietsky, Fernando Miguel Calabró; music Christian Fernando Perucchi | CC-BY 3.0 (`LICENSE.md`); some materials derived from GameTextures.com Substance materials | Licence allows, but **not recommended** | Sci-fi style, third-party material provenance, large LFS files. Not inspected file by file (not checked out) |
| 17 | Truck Town trucks (tow truck, trailer truck meshes), engine, honk and impact WAVs, smoke particle | godot-demo-projects `3d/truck_town/vehicles/` | Godot contributors (no per-file credit) | MIT by the repo licence (no separate licence file) | Usable, provenance of the WAVs not stated | Low fit; our vehicles are CC-BY Sketchfab cars already credited. Ask the owner before using the sounds |
| 18 | Truck Town low-poly tree | godot-demo-projects `3d/truck_town/town/tree/` | Ricardo Sanchez (Sketchfab) | CC-BY 4.0 (`license.txt`) | Yes with credit | Low-poly, little fit |
| 19 | Truck Town low-poly lamp | godot-demo-projects `3d/truck_town/town/lamp/` | RitiWox (Sketchfab) | CC-BY 4.0 (`license.txt`) | Yes with credit | Low fit |
| 20 | Mannequiny character | godot-demo-projects `3d/ragdoll_physics/characters/mannequiny.glb` | GDQuest and contributors | CC-BY 4.0 (`mannequiny.LICENSE.md`) | Yes with credit | No need: Rocketbox soldiers are in place |
| 21 | Impact sounds `impact_big.wav`, `impact_small.wav` | godot-demo-projects `3d/ragdoll_physics/sounds/` | FFeller (Freesound 532873 and sibling) | CC0 (`*.LICENSE.md`) | Yes | Possible body-fall / prop impact sounds (weapons/sound) after listening |
| 22 | Sci-fi decals `scifi_*` | godot-demo-projects `3d/decals/textures/` | Yughues (OpenGameArt) | CC0 (`scifi.LICENSE.md`) | Yes | No fit (sci-fi) |
| 23 | Paint splatter `paint.png`, `paint_normal.png` | godot-demo-projects `3d/decals/textures/` | johndn (OpenGameArt) | CC-BY 3.0 (`paint.LICENSE.md`) | Yes with credit | Possible graffiti/paint decals on walls; low priority |
| 24 | Puddle albedo/ORM, plasma, blob decals | godot-demo-projects `3d/decals/textures/` | Godot contributors | MIT by the repo licence (no separate file) | Usable | Puddles could serve wet streets after rain (Forward+ desktop tier) |
| 25 | Checker textures | various godot-demo-projects folders | Kenney | CC0 (`checker.LICENSE.md`) | Yes | Test only |
| 26 | Noto fonts, Linux Libertine, Droid Sans | godot-demo-projects `gui/bidi_and_font_features/`, `gui/ui_mirroring/`, `gui/translation/fonts/` | Google / Libertine project | SIL OFL 1.1 / Apache 2.0 (licence files) | Yes (OFL: may not sell the font alone; keep licence) | We already ship IBM Plex Sans Arabic; Noto Naskh/Kufi could be an alternative for headings |
| 27 | Shader Warmup benchmark materials and scenes | Koisuji02/GodotShaderWarmup `bench/` | Koisuji02 | MIT | Yes | No fit (synthetic test content) |

## Summary

- Worth taking (after the owner's go-ahead): **Kenney Particle Pack** (CC0) for VFX sprites, **FFeller impact
  sounds** (CC0) after a listening test. Optional: paint/puddle decals.
- Blocked: the two Freesound clips in TheDahoom template (licence not stated), all GDQuest shader-demo art (NC),
  any asset without a stated creator (droid, scatter demo set) until the owner approves.
- No GTA/Rockstar or Mixamo material was found in any inspected repository (searched file names, text files and
  credits). The only hit is a link in the awesome-godot list to OpenLiberty, a GTA III reimplementation; it was
  excluded by the owner's rule and not cloned.

## 2026-12-14 owner's second list

| Source | Licence | Status |
|---|---|---|
| ambientCG PBR textures (ambientcg.com) | CC0 1.0 (site licence page; API lists each set) | PARTLY INSPECTED 2026-12-14 07:00: search API works (167 paving sets, plaster, asphalt, ground). The zip files are served from acg-download.struffelproductions.com, which the cloud's network refuses, so nothing downloaded or measured yet. Needs the owner to allow that host. Downloaded and compared (tools/fetch_textures.py ambientcg 1k ...) once the owner allowed the host: PavingStones130/131/136/141/150, Plaster001-007, PaintedPlaster012/017, Asphalt031, Road012A, Ground054/109/111. 1K JPG zip about 9 MB each. |
| mint.gg "Middle Eastern Bazaar Street" glb (19,342 triangles) | CC0 1.0 (stated on the model page, checked 2026-12-14) | REJECTED for now (class C): page facts read 2026-12-14: one mesh, one material, 3 textures, 1.82 x 1.63 x 1.91 m as delivered, made by Mint's AI modeler on 2026-12-06. The preview shows soft painted shop interiors; it is one 3-arch shopfront at 19k triangles, while our souq shops are modular and far cheaper. GLB itself comes from cdn.mint.gg (refused), so not measured in engine. Same library has 29 Middle Eastern architecture pieces, all about 19k triangles, AI-made; mosques excluded by our rules. |
