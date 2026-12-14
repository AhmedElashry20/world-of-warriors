# Integration report - GitHub resource library

Date: 2026-12-14. Status: **recommendations only; nothing integrated.** Every item below needs the owner's approval
before work starts, then a branch, one component at a time, the full test suites (`tests/run_*.gd`) and before/after
screenshots and measurements, as the project's governance rules require.

## Bottom line

The game is already ahead of every multiplayer template it was compared with: server-authoritative ENet with
prediction, reconciliation and lag compensation, a tuned bot brain, rich touch controls with gyro, four graphics
tiers, Arabic RTL. None of the three templates (TheDahoom, devloglogan, ssnofall) has anything to take - all three
let clients decide damage or movement. The real value in the library is in **engine-level patterns and tools that
fill gaps we actually have**: a navigation mesh for bots, hierarchical LOD for far districts, open-country terrain
for a battle royale map, a few CC0 effects assets, and Android store services.

## Ranked recommendations

| Rank | Component | Source (repo, path) | Class | Gap it fills in our game | Where it would go in our tree | Agent area served |
|---|---|---|---|---|---|---|
| 1 | Chunked navigation-mesh baking with `NavigationServer3D` | godot-demo-projects `3d/navigation_mesh_chunks/` (MIT) | **B** | No navmesh anywhere (no `NavigationServer3D`/`NavigationRegion3D` in our code); bots use straight lines and street routes, which fail in alleys, courtyards and future interiors | New `core/world/nav_chunks.gd` (bake per district chunk from the static colliders that `scenes/maps/city_map.gd` already builds, async bake); `scenes/range/range.gd` passes a navmesh-backed `route(from, to)` callable into `bot_brain.gd` `think()` (its interface already takes one) | lead (netcode/server bots) + districts/terrain (colliders and chunk grid) |
| 2 | Hierarchical LOD with `visibility_parent` | godot-demo-projects `3d/visibility_ranges/` (MIT) | **B** | PERFORMANCE_AUDIT lists the district flat ground (170 meshes, about 104 draw calls in the street view) and facades (about 111) as the biggest remaining costs; we use `visibility_range` but never `visibility_parent` | `scenes/maps/city_map.gd` and `scenes/maps/mesh_batch.gd`: one merged far mesh per cell as the parent of that cell's near pieces; fade mode hysteresis or disabled on phones | lead (graphics/performance) + districts/terrain |
| 3 | Terrain3D (fallback: HTerrain) | TokisanGames/Terrain3D (MIT); Zylann/godot_heightmap_plugin (MIT) | **B** | Open country between OSM cities for a PUBG-size map (dunes, wadis, hills, roads) with its own foliage instancer and LOD; our code-built heightmap (`scenes/maps/map_kit.gd`) is sized for one district | `addons/terrain_3d/` built from source for Linux server, Android arm64/arm32, iOS, desktop; heights fed from our data generator through its API; `core/terrain.gd` surface lookups read its control map; city districts stay as they are | districts/terrain (+ lead for native build pipeline) |
| 4 | Kenney Particle Pack (asset) | kenney.nl original (found in devloglogan tutorial `addons/kenney_particle_pack/`, CC0) | **A** | Better muzzle flash, tracer, dust, smoke and scorch sprites for `range_fx.gd` / `viewmodel.gd` | `assets/textures/fx/kenney_particles/`; credit row through `tools/assets/make_credits.py` into CREDITS.md | weapons/sound |
| 5 | Google Play Games Services plugin | Iakobs/godot-play-game-services (MIT) | **B** | No platform sign-in, achievements, leaderboards or cloud save on Android | Android plugin rebuilt from the Kotlin source for Godot 4.7.2 into `addons/GodotPlayGameServices/` (do not use the committed AARs); a thin autoload wrapper; achievements from `core/challenges.gd`; sign-in button in the main menu | UI + lead |
| 6 | Single shaders: `shockwave_3d`, `outline3D` / `pixel_perfect_outline3D`, `dissolve` | GDQuest/godot-shaders `godot/Shaders/` (shader code MIT; art CC-BY-NC-SA - never copy textures or models) | **B** | Grenade/explosion shockwave distortion (desktop tier), teammate or loot outlines, body/loot fade-out | `scenes/range/*.gdshader` next to `smoke_cloud.gd`, `grenade_model.gd`, `loot_ring.gd`, with the MIT notice in the file header | weapons/sound (blast), UI (outlines) |
| 7 | CC0 impact sounds (`impact_big.wav`, `impact_small.wav`) | godot-demo-projects `3d/ragdoll_physics/sounds/` (CC0, FFeller) | **A** after a listening test | Body fall / prop impact one-shots | `assets/audio/` with the licence file; mix in `data/audio/mix.json` | weapons/sound |

### Reference only (class C: read, then write our own version)

| Component | Source | Why it is useful | Agent area |
|---|---|---|---|
| Stair step-up / step-down and ladder handling | majikayogames/SimpleTerrain `FPSController/FPSController.gd` (CC0) | Our stairs work through sloped colliders (`net_player.gd` comment on floor normals); multi-floor interiors and ladders will need a step check, but it must live in the shared prediction code (`core/net/fps_movement.gd`), not in a client-only controller | lead (netcode movement) + soldiers/animation |
| Vertex-shader chunk terrain LOD | SimpleTerrain `addons/SimpleTerrain/` (CC0) | Small, readable technique if we keep our own terrain instead of Terrain3D | districts/terrain |
| Poisson / relax scattering | HungryProton/scatter `src/modifiers/` (MIT) | Placement maths for scrub, rocks and debris inside our code-driven build (the tool itself is editor-time and its relax step needs compute shaders, not available under Compatibility) | districts/terrain |
| Gyro drift correction with gravity | godot-demo-projects `mobile/sensors/` (MIT) | Could steady our existing gyro aiming over long holds | UI (touch) |
| `VehicleBody3D` suspension, follow camera | godot-demo-projects `3d/truck_town/` (MIT) | Ideas for car feel and chase camera; keep our server-driven `Vehicle` (deterministic, authoritative) | lead + soldiers/animation (driving pose) |
| Behaviour trees | bitbrain/beehave (MIT, GDScript) | Only if squad AI (roles, regroup, revive) outgrows `bot_brain.gd` | lead |
| MSDF fonts, accessibility nodes | godot-demo-projects `gui/msdf_font/`, `gui/accessibility/` (MIT) | Sharper HUD text across phone resolutions; accessibility for the stores | UI |
| Decals and particles showcase | godot-demo-projects `3d/decals/`, `3d/particles/` | Tuning reference; several features are Forward+ only (desktop tier) | weapons/sound + lead (graphics) |

### Not recommended (class D) - and why, relative to what we have

- TheDahoom/FPS-Multiplayer-Template, devloglogan/MultiplayerFPSTutorial, ssnofall/godot-multiplayer-template:
  client-authoritative toys; ssnofall is 2D and uses port 135.
- terrain-forge (JavierIslas): AGPL-3.0 or a paid licence, and it is a 2D strategy-map generator.
- foxssake/netfox: duplicates our tested netcode; switching is a rewrite of the riskiest part of the game.
- limbonaut/limboai: native dependency, duplicates the bot brain.
- Koisuji02/GodotShaderWarmup: committed Windows DLLs and build leftovers, no mobile builds; we already warm the view
  at load (`range.gd` `_warm_view`).
- MarcoFazioRandom/Virtual-Joystick-Godot: our `touch_controls.gd` is far more complete.
- ramokz/phantom-camera: generic camera framework with an editor self-updater that downloads code; our cameras are
  tied to the network tick.
- godotengine/tps-demo: sci-fi art with mixed provenance, no client prediction.
- godot-demo-projects `3d/graphics_settings` (we have `env/quality.gd`; the demo targets 4.8),
  `3d/physics_interpolation` (would fight our own tick interpolation), networking demos, basic character demos.

## Risks per recommendation

1. **Navmesh chunks**: bake time on the 2-core cloud server and on a phone hosting an offline match with bots
   (bake per chunk asynchronously, cache baked navmeshes per city on disk); memory per city; the dedicated server's
   physics step is already the largest server cost (PERFORMANCE_AUDIT: 7.9-9.8 ms at 100 players), so path queries
   must be rate-limited; doors and future interiors need navigation links; bot behaviour changes need the bot test
   suites (`run_bot_tests.gd`, `run_bot_ttk_tests.gd`) and new route tests.
2. **HLOD**: visible popping if ranges are wrong; merged meshes add video memory (the joined carbine already showed
   LOD index growth); the audit warns that overlapping flat pieces must keep their draw order; transparency fade
   costs fill rate on phones, so use hysteresis or no fade under Compatibility; measure with `tools/draw_cost.gd` and
   `tools/look_shot.gd` before and after.
3. **Terrain3D**: a native library per platform (we build and sign it ourselves; no downloaded binaries); texture
   arrays not fully supported on some Android GPUs (documented by the project) - needs a real low/mid Android test;
   the headless Linux server needs the same heights and collision for authority; APK size; a second terrain system
   beside the district ground means two shaders to keep visually consistent at city edges. HTerrain avoids native
   builds but costs more CPU in GDScript.
4. **Kenney particles**: style must match the realistic look; overdraw on phones - keep counts and sizes inside the
   Low tier budget.
5. **Play Games Services**: a product and privacy decision (Google account data; privacy policy and store
   declarations); must be rebuilt for 4.7.2; Play Console OAuth setup; Android only (iOS would need Game Center
   separately).
6. **GDQuest shaders**: screen-reading shaders (shockwave) misbehaved before under Compatibility (the heat-haze white
   patch noted in `env/quality.gd`), so desktop tier only unless tested on phones; never copy the NC art.
7. **Impact sounds**: listening test by a person before use; levels in the mix.

## What none of the repositories fills

Enterable multi-floor buildings, third-person fire/reload animations (no Mixamo allowed), Arab-region building and
prop art, and a battle royale map layout. These stay on our own roadmap; the library offers no licence-clean,
compatible implementation of them.

## Next step

Owner approval of ranks 1-2 (no new dependencies, MIT patterns, lowest risk) as the first integration batch; rank 3
needs a separate decision because it adds a native dependency.
