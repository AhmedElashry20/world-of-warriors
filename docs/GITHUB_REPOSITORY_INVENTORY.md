# GitHub repository inventory

World of Warriors (Godot 4.7.2, `gl_compatibility` on phones, Forward+ on desktop) - external resource library.
Inspection date: 2026-12-14. Nothing from these repositories has been integrated into the game.

## How the inspection was done

- Every repository below was cloned (`git clone --depth 1`) into its own empty scratch folder on the cloud
  machine (outside the game tree) and read as files. No script, build, editor plugin or Godot project from any of them was
  run or opened in Godot. The TPS demo was read without a checkout (`git show` of single files) because of its size.
- `godot-demo-projects` was cloned sparsely: only `3d/`, `networking/`, `mobile/`, `gui/` (the folders the brief asks
  about). `2d/`, `audio/`, `misc/`, `xr/`, `viewport/`, `plugins/` and `compute/` were not inspected.
- Licences were read from the LICENSE files themselves, and per-asset licence files where a repo has them.
- Security scan on every clone: native binaries (`.so .dll .dylib .aar .jar .exe .framework`), shell/batch/Python
  scripts, `plugin.cfg` editor plugins, `.gdextension` files, and GDScript calls to `HTTPRequest`, `HTTPClient`,
  `OS.execute`, `OS.create_process`, `OS.shell_open`, `UPNP`, TCP/WebSocket peers.
- The game was compared against the cloud worktree (`project.godot`, `docs/ARCHITECTURE.md`, `docs/GAME_AUDIT.md`,
  `docs/PERFORMANCE_AUDIT.md`, `env/quality.gd`, `autoload/settings.gd`, `core/`, `scenes/range/`, `scenes/maps/`).
  Facts about the game used for the verdicts: server-authoritative ENet with prediction, reconciliation and lag
  compensation (`core/net/*`, `scenes/range/net_player.gd`, `range.gd`), a 1,068-line bot brain with sight, hearing,
  cover and street routes but no navigation mesh (no `NavigationServer3D`/`NavigationRegion3D` anywhere), an arcade
  server-driven `Vehicle` (`scenes/range/vehicle.gd`), OSM-built districts (`scenes/maps/city_map.gd`) with per-chunk
  `ArrayOccluder3D` occluders and `visibility_range` on 26 files but no `visibility_parent` HLOD, a code-built
  heightmap terrain with anti-tiling shader (`scenes/maps/map_kit.gd`, `scenes/range/terrain.gdshader`), a 1,082-line
  touch control layer with gyro aiming and a layout editor, a loading-screen view warm-up (`range.gd` `_warm_view`),
  Arabic RTL UI, and four graphics tiers (`env/quality.gd`).

Classes: **A** ready to integrate, **B** requires adaptation, **C** requires rewriting (use as reference only),
**D** not recommended.

## Summary table

| # | Repository | Commit inspected | Licence | Godot | Verdict |
|---|---|---|---|---|---|
| 1 | TheDahoom/FPS-Multiplayer-Template | dd96274 (2026-04-28) | MIT (code and own models); Kenney CC0 textures; 2 Freesound clips with no licence stated | 4.3, Forward+ | **D** |
| 2 | devloglogan/MultiplayerFPSTutorial | ef3e702 (2023-09-19) | MIT; Kenney CC0 packs | 4.0, Forward+ | **D** (Kenney particle textures: A, see asset register) |
| 3 | ssnofall/godot-multiplayer-template | f350f64 (2025-11-30) | MIT | 4.4, Compatibility | **D** |
| 4 | SimpleTerrain = majikayogames/SimpleTerrain | 79b997f (2025-12-27) | CC0 1.0 | 4.5, Forward+ | **C** |
| 5 | terrain-forge = JavierIslas/terrain-forge | 13c25a1 (2026-10-07) | AGPL-3.0 or paid commercial licence | 4.7 | **D** |
| 6 | godotengine/godot-demo-projects (3d, networking, mobile, gui) | 64e8cd6 (2026-12-11) | MIT (code); some assets CC0 / CC-BY 3.0 / CC-BY 4.0 / OFL per file | 4.7 (a few demos already 4.8) | mixed: navmesh chunks **B**, HLOD and occlusion **B**, rest C/D |
| 7 | godotengine/awesome-godot | 3e8526d (2026-11-09) | CC-BY 4.0 (the list text) | n/a (a link list) | n/a: used to pick items 8-19 |
| 8 | TokisanGames/Terrain3D | 59ab115 (2026-12-13) | MIT | 4.6+ (GDExtension, C++) | **B** |
| 9 | Zylann/godot_heightmap_plugin (HTerrain) | 49887ff (2026-11-13) | MIT | 4.6 project, GDScript | **B** (second choice to Terrain3D) |
| 10 | HungryProton/scatter (ProtonScatter) | 7198cc0 (2026-09-27) | MIT | 4.7, Forward+ | **C** |
| 11 | limbonaut/limboai | 65dc1ac (2026-12-11) | MIT; demo art CC-BY 4.0 | 4.6 project (C++ module / GDExtension) | **D** |
| 12 | bitbrain/beehave | fe58915 (2026-09-20) | MIT | 4.7, GDScript | **C** |
| 13 | foxssake/netfox | 339830e (2026-12-11) | MIT | 4.1+ | **D** |
| 14 | Koisuji02/GodotShaderWarmup | 749516a (2026-03-02) | MIT | 4.3 (GDExtension) | **D** |
| 15 | MarcoFazioRandom/Virtual-Joystick-Godot | b90891e (2025-01-19) | MIT | 4.2, Compatibility | **D** |
| 16 | ramokz/phantom-camera | 83f3b1a (2026-12-06) | MIT | Godot 4 (plugin v0.12.1.1) | **D** |
| 17 | Iakobs/godot-play-game-services | 0563b54 (2026-11-21) | MIT | 4.3+ (built against 4.5.1), Android only | **B** |
| 18 | GDQuest/godot-shaders | 158a490 (2026-11-19) | MIT (code, shaders); CC-BY-NC-SA 4.0 (art) | 4.7 | code **B**, art **D** |
| 19 | godotengine/tps-demo | a82f154 (2026-08-31) | MIT (code); CC-BY 3.0 (art, partly derived from GameTextures.com materials) | 4.7 | **D** |

Not inspected: nothing that was named. The other `godot-demo-projects` folders listed above were outside the brief
and were not opened. Listed but not cloned from awesome-godot (Godot 3 only or not on GitHub, so out of scope):
Calinou/godot-lod (Godot 3; Godot 4 has mesh LOD and visibility ranges built in), Grass Plugin (Godot 2/unknown),
Waterways (Godot 3), Realistic Water Shader (Godot 3), Sunder and VitaVehicle (Codeberg / itch.io, not GitHub).
Excluded by the owner's rule: OpenLiberty (a GTA III reimplementation).

## Choosing the repositories named only by short name

- **SimpleTerrain**: `gh search` for "SimpleTerrain godot" returns `majikayogames/SimpleTerrain` (CC0, "A simple
  terrain system created for Godot 4") as the only repository with that exact name. Picked. Near names not picked:
  `prajwal-mx/SimpleXTerrain` (.NET, licence NOASSERTION), `alex-karev/godot-simple-procedural-terrain`.
- **terrain-forge**: searches "terrain-forge", "terrain forge godot" and "terrainforge godot" return only one
  Godot repository with that exact name: `JavierIslas/terrain-forge` ("Deterministic procedural map generation for
  Godot 4.6"). Picked. Others with similar names are not Godot (Roblox, Arduino, AutoCAD, Minecraft, a standalone
  desktop tool) or are unrelated (`pigon2233/pixel-terrain-forge`, 2D pixel autotiles, no licence;
  `Oleh-Bashtovyi/TerraForge`, .NET voxels). If the owner meant a different repository, give the link and it will
  be inspected.

## 1. TheDahoom/FPS-Multiplayer-Template

- URL: https://github.com/TheDahoom/FPS-Multiplayer-Template - commit `dd9627490d5bb6f16f84b4ffd09bfc6f036140b1`.
- Licence: MIT (2024 Dahoom AlShaya). README states the 3D models are the author's own under MIT; textures are
  Kenney CC0; music and gunshot are from Freesound (`magmadiverrr` 661248, `DarkShroom` 645317) with no licence
  stated in the repo.
- Godot 4.3, Forward+. 51 files, 4.2 MB, 273 lines of GDScript.
- What the code does: listen-server ENet on port 9999 with UPnP port mapping; each peer is the authority over its own
  `CharacterBody3D` (`set_multiplayer_authority(name)`); hitscan by `RayCast3D` on the shooter's machine, then
  `recieve_damage.rpc_id(...)` with `@rpc("any_peer")` - any client can kill anyone. 2 hits to die, random respawn
  points, controller support, blur-shader pause menu, options (fullscreen, sensitivities, FPS/ping counter).
- Quality: tutorial-level; health and respawn are client-decided; no prediction, interpolation or validation.
  `upnp_setup()` returns early on the server, so the UPnP code never runs on the host (bug).
- Security: no binaries; `.blend` source files (Blender data files; do not open them with "auto-run scripts" on);
  UPnP opens a router port. No other network calls.
- Platform fit: desktop only (Forward+, mouse capture); no touch.
- Verdict **D**: our server-authoritative netcode, weapons, menus and settings are far ahead; the trusted-client
  damage RPC is exactly the cheat path our design avoids.

## 2. devloglogan/MultiplayerFPSTutorial

- URL: https://github.com/devloglogan/MultiplayerFPSTutorial - commit `ef3e702e6e97163bf4e24698cfa26049b2f5ad30`.
- Licence: MIT (2023 Logan Lang). Ships Kenney Particle Pack 1.1 and Kenney Prototype Textures 1.0, each with its
  own CC0 licence file.
- Godot 4.0, Forward+. Code: `Player.gd` + `world.gd` (about 150 lines): the same peer-authoritative pattern as #1
  (#1 says it was built from this tutorial), `assert()`-based UPnP.
- Security: no binaries, no scripts; `.blend` sources; UPnP.
- Verdict **D** for the code (same reasons as #1). The Kenney Particle Pack (muzzle, smoke, spark, trace, scorch,
  flame textures, CC0) is a usable asset: see EXTERNAL_ASSET_REGISTER.md.

## 3. ssnofall/godot-multiplayer-template

- URL: https://github.com/ssnofall/godot-multiplayer-template - commit `f350f64458d755f670a3e5ed9a2e0bf9d1e360b8`.
- Licence: MIT (2025 Snofall). Godot 4.4, Compatibility.
- What it is: a **2D** demo, 64 lines of GDScript: host/join by IP on port **135** (a privileged port on Linux and
  Android and the Windows RPC port, so hosting fails or clashes there), each client moves its own `CharacterBody2D`
  replicated by `MultiplayerSynchronizer`.
- Verdict **D**: 2D, client-authoritative, nothing we lack.

## 4. SimpleTerrain (majikayogames/SimpleTerrain)

- URL: https://github.com/majikayogames/SimpleTerrain - commit `79b997fa5c9e44c079b3e1c38f5dddb6a201ad30`.
- Licence: CC0 1.0 for the whole repo. Grass textures inside are "CC0 Tileable Grass Textures Set By Cethiel".
  `FPSController/models/desert droid.glb` has no separate credit (covered by the repo's CC0 only).
- Godot 4.5, Forward+. 3,900 lines of GDScript and shaders.
- What the code does: a `@tool` `SimpleTerrain` node: a grid of chunk `MeshInstance3D`s sharing subdivided
  `QuadMesh` LOD levels, height displaced in the vertex shader from a heightmap texture, LOD picked per chunk by
  camera distance every frame (`_update_lods` in `_process`), 4-texture splatmap with optional triplanar, holes via
  splat alpha (shader uses `depth_draw_always`), a generated `HeightMapShape3D` collider, editor brushes for
  sculpting/painting, and foliage painted into **one** `MultiMeshInstance3D` (no chunking or culling of foliage).
  Extras: an FPS controller (CC0) with stair step-up/step-down, ladders, swimming, noclip, Source-style air
  strafing; a CSG water box with underwater fog overlay.
- Quality: readable, single author; foliage path will not scale to a battle royale map; per-frame LOD loop in
  GDScript.
- Security: editor plugin (`plugin.cfg`) that runs in the editor; one helper Python script
  (`utils/tres_to_exr.py`, offline converter, needs `OpenEXR`); no network calls, no binaries.
- Platform fit: vertex-texture-fetch shader works under GLES3/Compatibility in principle; untested on phones.
- Verdict **C**: our terrain is built from data in code and already has heightmap collision and an anti-tiling
  shader; the vertex-shader chunk LOD and the stair step-up check are worth reading, not importing.

## 5. terrain-forge (JavierIslas/terrain-forge)

- URL: https://github.com/JavierIslas/terrain-forge - commit `13c25a1761fe66b712dadf36ea68ec389beb68bf`.
- Licence: **AGPL-3.0** by default; a paid "commercial licence" removes AGPL obligations (`LICENSE_COMMERCIAL.md`).
  Vendored test fixtures: `hex_strategy_map` subset (MIT), gdUnit4 (MIT).
- Godot 4.7, GDScript (2,300 lines in `addons/terrain_forge/`).
- What it is: a **2D grid map generator** for strategy games (hex or square cells): noise elevation and moisture,
  biome classification, rivers, locations, MST roads, connectivity repair, grid A*/Dijkstra. It is not a 3D terrain
  renderer or heightmap tool.
- Security: editor plugins (terrain_forge and gdUnit4); gdUnit4 contains an update checker and a local TCP test
  server (editor only); `pack.sh` packaging script; CI workflows.
- Verdict **D**: AGPL would force releasing our game and server source (it explicitly covers server-side use); the
  paid route needs the owner's approval and money; and the feature (tile maps) does not match our OSM 3D cities.

## 6. godotengine/godot-demo-projects (3d, networking, mobile, gui)

- URL: https://github.com/godotengine/godot-demo-projects - commit `64e8cd6dd1495acf1dfa1461d632b9b18abeab0e`.
- Licence: MIT (Godot Engine contributors) for code. Per-asset licence files where they differ: Kenney checker
  (CC0), Yughues sci-fi decals (CC0), johndn paint splatter (CC-BY 3.0), FFeller impact sounds (CC0), GDQuest
  Mannequiny (CC-BY 4.0), truck_town tree and lamp (Sketchfab, CC-BY 4.0), Noto / Linux Libertine / Droid Sans fonts
  (OFL / Apache). Files without their own licence file are under the repo's MIT.
- Godot: most demos target 4.7; `3d/graphics_settings` already targets **4.8** (copy patterns, not files).
- Security: no binaries; networking demos open ENet/WebSocket/WebRTC sockets by design (only when run).

| Demo | What it shows (from the code) | Fit for us | Class |
|---|---|---|---|
| `3d/navigation_mesh_chunks` | Parses static colliders once, bakes one `NavigationMesh` per world chunk with `border_size` and grown bake bounds so edges merge, snaps vertices, registers regions with `NavigationServer3D`; Compatibility renderer | We have **no navigation mesh**; bots walk straight lines and street routes. This is the exact pattern for baking navmesh per OSM district chunk (headless on the server too) | **B** |
| `3d/visibility_ranges` | Hierarchical LOD with `visibility_parent`: tree -> low tree -> 16-tree cluster -> low cluster, fade or hysteresis | We use `visibility_range` widely but no `visibility_parent`. Perf audit names district flat ground (170 meshes) and facades as top draw-call costs; per-cell merged far meshes with HLOD parents fit | **B** |
| `3d/occlusion_culling_mesh_lod` | Baked `OccluderInstance3D` + automatic mesh LOD on 1,024 rooms | We already build `ArrayOccluder3D` per chunk and generate LODs in code; useful only as a test scene for measuring | C |
| `3d/graphics_settings` | Settings menu: render scale, FSR, MSAA/TAA, shadows, GI, SSAO etc. | `env/quality.gd` + `settings.gd` already do this; demo targets 4.8 | D |
| `3d/physics_interpolation` | Engine fixed-timestep interpolation with FP/TP cameras | Our netcode does its own tick interpolation (`net_player.gd`); turning on engine interpolation would interfere | D |
| `3d/truck_town` | `VehicleBody3D` trucks with wheels, engine/impact sounds, follow camera | Our `Vehicle` is server-driven arcade on `AnimatableBody3D` on purpose (authoritative, cheap); `VehicleBody3D` is not deterministic for prediction. Suspension/camera ideas only | C |
| `3d/kinematic_character`, `3d/platformer`, `3d/rigidbody_character` | Basic character controllers | Ours (`fps_movement.gd`, `net_player.gd`) is far richer | D |
| `3d/ragdoll_physics` | `PhysicalBoneSimulator3D` ragdoll on Mannequiny | We have `ragdoll.gd` on Rocketbox | D |
| `3d/decals`, `3d/particles`, `3d/trails` | Decal and particle feature showcase | Some features (GPU particle collision, trails) are Forward+ only; reference for VFX tuning | C |
| `3d/volumetric_fog`, `3d/global_illumination`, `3d/sky_shaders`, `3d/tonemap_color_correction`, `3d/antialiasing` | Forward+ lighting features | Desktop tier reference (`Quality.rich()`); not for phones | C |
| `networking/multiplayer_bomber`, `multiplayer_pong` | Lobby + peer RPC games (`@rpc("any_peer")`) | Our ENet layer is server-authoritative and tested; nothing to take | D |
| `networking/websocket_*`, `webrtc_*` | WebSocket chat/multiplayer, WebRTC signalling | Only relevant if a web client or relay is ever planned | D |
| `mobile/sensors` | Gyroscope integration with gravity drift correction, magnetometer north | We already have gyro aiming (`touch_gyro` settings); the drift correction maths is a reference | C |
| `mobile/multitouch_view`, `multitouch_cubes` | Touch debugging | Handy as a test aid only | C |
| `mobile/android_iap` | Google Play Billing plugin usage | Only if in-app purchases are approved | C |
| `gui/bidi_and_font_features`, `gui/ui_mirroring` | BiDi, OpenType features, RTL mirroring | We already ship Arabic RTL (`Loc.is_rtl`, `LAYOUT_DIRECTION_APPLICATION_LOCALE`); reference for edge cases | C |
| `gui/multiple_resolutions`, `gui/accessibility`, `gui/msdf_font` | Stretch modes, screen reader/accessibility nodes, MSDF text | MSDF could sharpen HUD text at many phone resolutions; accessibility is a store plus | C |

## 7. godotengine/awesome-godot

- URL: https://github.com/godotengine/awesome-godot - commit `3e8526d9e676ba1cda7066142f631f9850d43578`.
- Licence: CC-BY 4.0 (the list). It is a README of links; nothing to integrate. Used to select items 8-19 for the
  gaps: terrain (Terrain3D, HTerrain), foliage/scatter (ProtonScatter), AI (LimboAI, Beehave), networking (netfox),
  performance (Shader Warmup), mobile input (Virtual Joystick), camera (Phantom Camera), Android services (Play Games
  Services), shaders (GDQuest), and the official TPS demo (characters, graphics).

## 8. TokisanGames/Terrain3D

- URL: https://github.com/TokisanGames/Terrain3D - commit `59ab115e145c98872286fcc1acda2d5060c971b0`.
- Licence: MIT (Cory Petkovsek, Roope Palmroos and contributors).
- Godot 4.6+ (`compatibility_minimum = 4.6`). GDExtension in C++ (about 11,500 lines in `src/`), GDScript editor UI.
- What it does: clipmap terrain with GPU geometry LOD, regions, 32-texture painting with texture arrays, holes,
  navigation baking, collision, a MultiMesh **instancer** for grass/rocks/trees with LODs and shadows, heightmap
  import/export, occlusion culling notes.
- Platforms (from `doc/docs/platforms.md`): Compatibility/OpenGL ES 3 renderer "fully supported since Terrain3D 1.0
  and Godot 4.4"; Android "reported to work, still a bit experimental" (keep `max_regions` 64-256, PNG/TGA textures,
  ETC2/ASTC import - which we already enable; some devices lack full texture array support); iOS reported working
  with unsigned release binaries (build and sign our own).
- Security: **no binaries in the repo** (good): the `.gdextension` points to `addons/terrain_3d/bin/` which we would
  fill by building from source (SCons, godot-cpp submodule) rather than downloading release binaries. Editor plugin
  runs on load. Build scripts (`SConstruct`, 4 helper scripts) - review before running.
- Perf: designed for large worlds; native code; its own instancer avoids one-node-per-plant costs.
- Verdict **B**: the strongest option for battle royale open country between our OSM cities (dunes, wadis, hills),
  but it needs our own Android arm64/arm32 and iOS builds, a phone test of texture arrays under Compatibility, and a
  bridge from our data-driven terrain generation (import heightmap from code via its API).

## 9. Zylann/godot_heightmap_plugin (HTerrain)

- URL: https://github.com/Zylann/godot_heightmap_plugin - commit `49887ff956f02263d9013006fa1994d34643a199`.
- Licence: MIT (Marc Gilleron). Includes simple grass quad meshes.
- Godot 4.6 project; pure GDScript (about 16,500 lines), quadtree LOD chunks, many terrain shaders (simple4, lite,
  multisplat16, array, low_poly), chunked detail (grass) layers, collider, image export.
- Security: editor plugin; `OS.shell_open` only for documentation links and opening an export folder (editor);
  no binaries.
- Fit: works wherever GLES3 works (author's docs), no native build needed; heavier CPU cost of LOD updates in
  GDScript; development is slower than Terrain3D.
- Verdict **B** (fallback to Terrain3D if native builds for phones prove a problem).

## 10. HungryProton/scatter (ProtonScatter)

- URL: https://github.com/HungryProton/scatter - commit `7198cc00078ebde61307578137c3f35223c6e438`.
- Licence: MIT. Demo assets (`demos/assets`, including Godot's mascot "gobot" and a `source.blend`) have no separate
  licence file.
- Godot 4.7, Forward+, GDScript (about 9,400 lines). Editor tool: shapes + modifier stack (poisson, grid, along
  edge, project on geometry, relax, cluster, remove outside...) producing MultiMesh or instances; optional runtime
  updates (`enable_updates_in_game`); the `relax` modifier uses a **compute shader** (`RenderingDevice`), which does
  not exist under the Compatibility renderer.
- Verdict **C**: our props are placed from OSM data in code at build time; an editor-time scatter tool does not fit
  that pipeline. The poisson/relax placement code is a reference for scattering desert scrub and rocks.

## 11. limbonaut/limboai

- URL: https://github.com/limbonaut/limboai - commit `65dc1ac65c48bc7f283e3891a579eccbd1b4c209`.
- Licence: MIT; demo art CC-BY 4.0 (Aleksandra Snitsaruk); logo licence separate.
- C++ engine module or GDExtension (behaviour trees, hierarchical state machines, blackboard, visual debugger).
  No binaries in the repo; GDExtension needs per-platform builds (Android/iOS libraries listed).
- Verdict **D**: `bot_brain.gd` (sight, hearing, cover, search, routes, jam recovery) is tuned and tested
  (`tests/run_bot_tests.gd`) and runs headless on the server; a native AI framework would be a rewrite plus a native
  dependency for little gain now.

## 12. bitbrain/beehave

- URL: https://github.com/bitbrain/beehave - commit `fe589153fa780a3f88989578ceb5f539afffb7c2`.
- Licence: MIT. Godot 4.7, pure GDScript (about 4,200 lines). Behaviour trees as nodes, blackboard, `tick_rate`,
  performance monitors, editor debugger. Ships gdUnit4 (MIT) for its tests, whose editor part has an update checker
  and a local TCP server.
- Verdict **C**: no native code, but node-tree BTs per bot do not match our pure `think(dt) -> NetInput` bot design.
  Worth revisiting only if squad-level AI (roles, regroup, revive) outgrows `bot_brain.gd`.

## 13. foxssake/netfox

- URL: https://github.com/foxssake/netfox - commit `339830e360bb7bda1c5ff4641471f2b91bc690b0`.
- Licence: MIT. Godot 4.1+. Addons: netfox (tick loop, rollback, interpolation, input prediction), netfox.extras,
  netfox.noray (NAT punch-through and relay through a separate noray server over TCP/UDP), nohub, trimsock, vest
  (test runner that can spawn processes). Examples use Kenney Platformer Kit (CC0).
- Verdict **D**: we already have prediction, reconciliation, interpolation and lag compensation with its own network
  tests; switching frameworks would be a rewrite of the most tested part of the game. noray adds a third-party relay
  dependency.

## 14. Koisuji02/GodotShaderWarmup

- URL: https://github.com/Koisuji02/GodotShaderWarmup - commit `749516af9333b3d8a580da54cad76892cd541dc0`.
- Licence: MIT. Godot 4.3. A university-style project: editor plugin writes a JSON list of materials; a C++
  GDExtension touches each material on a small mesh over several frames at start-up; benchmark scenes and a PDF report.
- Security: **prebuilt Windows DLLs committed** (`gdext/bin/*.dll`) together with build leftovers (`.obj`, `.pdb`,
  `.ilk`, `.sconsign.dblite`); no Android/iOS builds; the `.gdextension` names a Linux library that is not in the repo.
- Verdict **D**: we already warm the view behind the loading screen (`range.gd` `_warm_view`); the idea (warm a
  material list) can be done in GDScript without a native library.

## 15. MarcoFazioRandom/Virtual-Joystick-Godot

- URL: https://github.com/MarcoFazioRandom/Virtual-Joystick-Godot - commit `b90891ee990881757105883677adbb619f4c319c`.
- Licence: MIT. Godot 4.2, 176-line joystick control (fixed/dynamic/following modes) with three PNG textures.
- Verdict **D**: `touch_controls.gd` (1,082 lines: floating stick with sprint lock, right-side look, fire on both
  sides, gyro, map pinch-zoom) and `ui/touch_layout_editor.gd` already exceed it.

## 16. ramokz/phantom-camera

- URL: https://github.com/ramokz/phantom-camera - commit `83f3b1a780460bb484e0732dfede9a1f9f6f1e9f`.
- Licence: MIT. Godot 4, GDScript (about 10,900 lines) plus C# wrapper. Cinemachine-style priority cameras,
  follow/look-at modes, tweens.
- Security: the editor panel contains a **self-updater** that queries the GitHub releases API and downloads and
  replaces addon code (`scripts/panel/updater/*`), i.e. unreviewed code can land in the repo from the editor.
- Verdict **D**: our cameras (first/third person, killcam, spectate, sky drop) are tied to prediction and the
  network tick; a generic camera framework adds risk without solving a gap.

## 17. Iakobs/godot-play-game-services

- URL: https://github.com/Iakobs/godot-play-game-services - commit `0563b5499c12cbd391ba0af94dde0031f534998b`.
- Licence: MIT. Android plugin (Kotlin, Gradle) for Google Play Games Services v2 21.0.0: sign-in, achievements,
  leaderboards, events, friends, cloud saves (snapshots). Built against Godot 4.5.1, API level 35.
- Security: committed prebuilt `GodotPlayGameServices-debug.aar` and `-release.aar` and `gradle-wrapper.jar`; build
  from the Kotlin source with our own Gradle instead of using the committed AARs. Pulls Google Play services and Gson
  from Maven. Requires OAuth credentials in Play Console.
- Verdict **B**: the game has no Play Games sign-in, achievements or leaderboards yet; useful for the Android store
  launch, but it is a product decision (accounts, privacy notes) and must be rebuilt for 4.7.2.

## 18. GDQuest/godot-shaders

- URL: https://github.com/GDQuest/godot-shaders - commit `158a4905165afc27cd8f91e4b296aa7ba41c1df0`.
- Licence: **two licences**: code, scenes and shaders MIT; art assets (textures, models) **CC-BY-NC-SA 4.0**
  (non-commercial - not allowed for us).
- Godot 4.7. About 50 shaders, mostly stylised: `shockwave_3d`, `outline3D` / `pixel_perfect_outline3D`,
  `dissolve`, `force_field`, `fresnel_crystal`, `flag_3d`, `gaussian_blur_optimized`, noise generators, 2D effects.
- Security: no binaries; `OS.shell_open` of the GDQuest site from the demo logo only.
- Verdict: shader code **B** (copy single shaders with the MIT notice; check each under Compatibility), art **D**.

## 19. godotengine/tps-demo

- URL: https://github.com/godotengine/tps-demo - commit `a82f15448e9b015440d3bbdf5e10801b260c4e9f` (read without
  checkout; large files are in Git LFS).
- Licence: code MIT; art and music CC-BY 3.0; some materials derived from GameTextures.com Substance materials
  (third-party provenance).
- Godot 4.7, Forward+ visuals. Third-person robot shooter: server-run `apply_input` with a `PlayerInputSynchronizer`,
  root-motion `AnimationTree`, camera noise shake, robot enemies.
- Verdict **D**: sci-fi robot art does not fit, art provenance is mixed, and the netcode has no client prediction
  (ours does). The camera noise shake is a small reference only.

## Second list from the owner (2026-12-14 06:47)

Cloned with `git clone --depth 1` into scratch folders outside the game tree, read as files; nothing run.
Two non-GitHub sources were not reachable from the cloud machine (proxy refused the host): ambientcg.com and
mint.gg. They need the owner to allow those hosts before they can be inspected.

| # | Repository | Commit | Licence | Godot | What it is | Verdict |
|---|---|---|---|---|---|---|
| 20 | egore/openstreetmap-racer | 8130d4c | **none** (no LICENSE file; README states none for the code) | 4.7 | OSM .osm → buildings, roofs, facades, streets, poles; 36k lines GDScript; DEM terrain baker (Copernicus GLO-30) | **C**: no licence = all rights reserved, so ideas only. Worth reading: facade builder, roof details, DEM relief (our districts are flat; Amman and Beirut are not) |
| 21 | Frataj/3D-OSM-GODOT | 6b2765c | LICENSE.txt is Godot's own MIT text, not the authors' | 4.1 | School project, vector-tile loader with prebuilt native libraries (.so/.dll/.dylib) | **D**: unclear licence, native binaries, abandoned; our importer already does more |
| 22 | vvoovv/blosm | d61f45d | GPL (per README); the repo holds only a README, the add-on is sold on gumroad | Blender | OSM to Blender | **D** for the game (GPL code never enters the game); as an offline tool it is not reachable from here |
| 23 | ildargiv/city3d-skill | 725376a | MIT (code); OSM data ODbL | none (Python + three.js) | OSM + DEM → glb/blend | **C**: same job as our `tools/maps/` pipeline; its DEM step is the one idea we lack |
| 24 | ysimonx/3dmr-landmarks | 3ac5530 | CC0 | none (Python) | Scripts for 56 landmark models on 3dmr.eu (Burj Khalifa, Great Pyramid among them) | **C**: scripts need Overpass data (dead from here) and an outside CAD tool; none of our districts contains these landmarks |
| 25 | a6xdev/PedAI-System-Godot | 81ba42f | MIT; café models from Sketchfab (licence per model not in repo) | 4.6, Forward+ | Pedestrian state machine (wander, smart-object actions), debug_draw_3d native plugin (23 binaries) | **C** for a later phase (see proposal below); binaries not taken |
| 26 | Ruben-2828/RL-Godot-Pedestrian-Simulation | 7be154a | MIT | 4.2, **C#** | Reinforcement-learning crowd research (Python training) | **D**: C# and RL training; our game is GDScript only |
| 27 | MatteoGravinese/Traffic_Simulator | 168ba34 | **none** | none (Go + Leaflet) | Web traffic simulator on OSM roads | **D**: not Godot, no licence |
| 28 | RodZill4/godot-openstreetmap | a3a9ca5 | MIT (2017) | 4.2 port, "unstable" by its own README | Old OSM 3D demo, being restored | **D**: older and less complete than our importer |

### Pedestrians and traffic: proposal (not started)

A battle royale city is evacuated, and every walking civilian costs a skinned mesh and a brain on the phone.
Proposal for a later phase: no civilians in matches; at most a few distant, unarmed figures and parked cars in the
lobby view or the boarding scene, built on our own waypoint graph (CityMap.waypoints) with PedAI's state ideas
(wander, sit at a café chair) rewritten in our code. Cost to be measured before any yes.
