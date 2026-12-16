# Onboarding: joining World of Warriors as a developer

Read this first, then `AI_COLLAB.md` at the repo root (who works on what, and the shared log).
This repo is **public**: never commit passwords, keys, tokens or personal data.

## 1. What the game is
- Online military shooter, Godot **4.7.2**, GDScript. Battle-royale "combat operation" (plane drop,
  closing circle, loot, backpack, squads like the big mobile shooters) plus team modes (tdm, dom, cp, ...).
- Real Arab cities built at load time from OpenStreetMap data (Riyadh, Jeddah, Cairo, Damascus, Dubai,
  Abu Dhabi, Amman, Deira, Baghdad, Tripoli, Algiers, Beirut, Khartoum, plus districts). Aim: "when you
  land in any city it feels like you are really there". GTA-6-like realism as the bar, on phones.
- Target device: Android phones (owner tests on a mid-range Tecno). Mobile renderer is
  `gl_compatibility` (`project.godot`: `rendering_method.mobile`); desktop/cloud runs Forward+.
- Up to 100 players per match with bots filling; host-authoritative netcode (ENet).

## 2. Layout and architecture
| Where | What |
|---|---|
| `autoload/game_state.gd`, `autoload/settings.gd` | The only autoloads. Command line (`GameState.cli`, all `--wow-*` flags), music, settings, graphics tier (`Settings.graphics`, 0 = low). |
| `env/quality.gd` | Per-tier numbers (draw distances, shadows, LOD bias). Auto quality: `scenes/range/auto_quality.gd`. |
| `scenes/range/range.gd` | The match: host/server tick, players, bots, circle, loot, snapshots, client prediction (`cost[...]` timers). |
| `scenes/range/net_player.gd` | A player (local and remote): movement, pose, kit, interpolation. |
| `scenes/range/bot_brain.gd`, `ai_senses*` | Bot AI. Rule: bots match the player's strength. |
| `scenes/range/soldier_model.gd`, `nimr_model.gd`, `outfits*` | The soldier: skinned body (NimrBody + NimrDetail), kit, team camo, wardrobe. |
| `scenes/maps/city_map.gd` | City generation from OSM: streets, buildings, props (MultiMesh per cell via `_instances`), far city (skyline proxies), doors, loot spots. |
| `scenes/maps/styles/*.gd` | One style per district family (najdi Riyadh, hijazi, cairene, damascene, gulf, gulf_modern, baghdadi, maghrebi). |
| `scenes/maps/map_kit.gd` | Shared materials/meshes (ground shader, palms atlas, caches). |
| `scenes/main_menu/`, `ui/` | Lobby, settings, wardrobe, HUD. Arabic UI font IBM Plex Sans Arabic. |
| `core/` | Engine-neutral rules, headless-tested. |
| `tests/` | `run_tests.gd` (unit, ~17 min), plus `run_op_tests.gd`, `run_net_tests.gd`, `run_city_tests.gd`, ... |
| `tools/` | Probes and shot tools (draw cost, cost probe, hitch log, spot shots, asset scripts). |
| `docs/` | History and audits. Owner rules: `world-of-warriors-docs` (AAA brief, governance, GitHub reuse protocol). |
Some older notes at the root and in `docs/` describe an earlier stage (Unreal plans, gl_compatibility only): use this guide for the current state.

## 3. Run and test (Linux, `godot` 4.7.2 on PATH; headless needs `xvfb-run` for rendering)
- Unit tests (must end `866 tests, 0 failed assertions` today; the count only goes up):
  `xvfb-run -a -s "-screen 0 1280x720x24" godot --headless --path . -s res://tests/run_tests.gd`
- Combat-operation checks: `godot --headless --path . --script res://tests/run_op_tests.gd` (expect `71 checks, 0 failed`).
- Play a hosted match: `godot --path . -- --wow-host --wow-bots=20 --wow-map=cairo --wow-gfx=0`
  (`--wow-match=tdm --wow-team-size=10` for a team match with no plane, `--wow-time=night`).
- Never edit sources while the unit run is going (it loads them as it goes).

## 4. Measuring (every perf change ships with before/after numbers and pictures)
- Draw census at a street: `--wow-host --wow-bots=0 --wow-map=X --wow-gfx=0 --wow-draw-cost=street --wow-draw-split=1 [--wow-draw-at=x,z,yaw] [--wow-touch=1 --wow-draw-hud=1]`.
  Columns: kind | nodes | draw calls | objects | k prims | shadow draws | shadow k prims | casting | path. Forward+ counts opaque draws twice (depth prepass); the phone does not.
- Spot shots per city: `--wow-spot-shots=DIR,TAG` prints `SPOT name draw_calls= primitives=` and saves pictures; compare pictures (pixels differing by more than 12) before keeping a change.
- CPU split: `--wow-match=tdm --wow-team-size=10 --wow-gfx=0 --wow-cost-probe=1` (scripts ms/frame, server tick per part, animation).
- Hitches: `--wow-hitch=40` (frames over 40 ms with counts). On the phone: tap the FPS box in a match to run `PerfScan` (shadows, far city, soldiers, half resolution, HUD each turned off).
- Tier 0 (low) is the phone tier. Godot's visibility range is measured to the node's origin (a MultiMesh cell's middle).
- Phone history: v21 10 FPS / 730 draw calls (cloud ~380). Cause: physics catch-up (8 steps a frame): capped at 2 on low, 30 Hz tick on low, auto quality also cuts CPU (v23). v24: plane stays inside until the jump, map close + jump button fixes.
- Since v24 (cloud, low tier): palms leaves one atlas surface, Riyadh roof coats in 1 km chunks, street lamps one surface, parked cars with generated LODs, kit parts left off no longer drawn (soldier 15 -> 11 draws), near parked cars cast shadow from one light shape. Riyadh Batha 230 -> 216 draws, Cairo Azhar 169 -> 146. Cairo, 20 bots: scripts ~4 ms a frame, server tick 2.8 ms a step.

## 5. Open priorities (in order)
1. Phone test of v24 (owner's PerfScan screenshot from the slowest city) decides the next perf step.
2. Soldier body: 8 surfaces / 8 shadow draws per near soldier (`NimrBody`). A texture atlas (to ~2 surfaces) must keep team camo, tints, kit on/off and wardrobe (`nimr_model.gd`, `Outfits`). Note: `cast_shadow` is set in ~69 places under `scenes/range`.
3. Ground/stutter reports from the phone; polish of the lobby and HUD. (Per-city outfits + wardrobe and the lobby soldier idle are done.)
4. Waiting on the owner: Batha median barriers, moving the Hamra play area, lane blockers (Abu Dhabi/Olaya). Server hookup (Oracle) is parked.

## 6. The owner's rules (plain)
- No weapon names anywhere in the game. Arabic text in IBM Plex Sans Arabic; thin icons.
- Mosques and churches are closed to players in every city.
- Bots match the player's strength ("I'm weak, it's weak; I'm strong, it's strong").
- Original art only: CC0, or CC-BY with commercial use and a line in `CREDITS.md`. No GTA/Rockstar material, no copied PUBG/COD art, logos or names, no Mixamo, no real brands. No GPL code in the game. AI-made models only with clear commercial rights. OSM/ODbL credits stay.
- Graphics and performance first. Report measured numbers and pictures with each part; mark anything not validated as NOT VERIFIED.
- Push every change to both `main` and `cloud/stages-2026-12-04`, normal merge or fast-forward only, never force. Fetch and rebase first (two developers).
- Owner approval first for: deleting or replacing assets, breaking gameplay, major architecture changes, engine upgrades, save migrations, replacing networking, anything paid or with cloud cost, data-loss risk, a GitHub Release (the repo is public), store or payment accounts.
- Keep only the latest APK for the owner: delete older ones once the new one opens on his phone.
- Commit messages carry no tool signatures or AI attribution lines.

## 7. Android APK
1. `export_presets.cfg` is gitignored: make it locally per `docs/ANDROID.md` (preset "Android Phone", arm64).
2. `godot --headless --path . --export-debug "Android Phone" builds/android/world_of_warriors_phone.apk`
3. `python3 tools/android/repack_apk.py builds/android/world_of_warriors_phone.apk r.apk` (Godot stores `.ctex/.scn` uncompressed: ~640 MB, over the ~500 MB upload limit).
4. `zipalign -P 16 -f 4 r.apk al.apk`, then `apksigner sign` with the debug keystore, `apksigner verify`.
5. Check free disk first; keep the APK under ~500 MB.

## 8. Known pitfalls
- Git LFS holds the textures and models (`git lfs pull` after cloning, or Godot imports pointer files).
- Shaders are warmed at match start ("warmed N looks"); a new material variant made mid-match stutters on the phone: build materials once and cache them.
- A SurfaceTool-built ArrayMesh has no LODs: go through `ImporterMesh` + `generate_lods(25, 60, [])`.
- `StandardMaterial3D` emission textures need `EMISSION_OP_MULTIPLY`, or the whole mesh glows.
- Each surface of a mesh is a draw call, and another in each shadow split: merge by atlas, not by more nodes.
- Many sites are blocked from the build machine (overpass-api.de, geofabrik, kenney.nl): OSM extracts live outside the repo.
