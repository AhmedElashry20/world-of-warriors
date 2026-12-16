# Game audit (2026-10-22)

Audit of the repository against three briefs from the owner: `WOW_AAA_UPGRADE.md` (10 phases),
the "Master Directive" (AAA military shooter transformation, audit documents first) and the
North Africa / Egypt blueprint (Cairo alleys, Atlas and Sahara, Maghreb coast). Companion
documents: GRAPHICS_AUDIT, GAMEPLAY_AUDIT, ASSET_INVENTORY, PERFORMANCE_AUDIT,
IMPLEMENTATION_PLAN, CHANGELOG_GRAPHICS, TEST_REPORT (all in `docs/`).

## What the project is

| Item | Finding |
|---|---|
| Engine | Godot 4.7.2 stable, GDScript (about 13,600 lines in 60 scripts) |
| Renderer | `gl_compatibility` on desktop and mobile (`project.godot`). Forward+ and Mobile (Vulkan via MoltenVK) do not start on this Mac's AMD Radeon R9 M370X (re-tested 2026-10-20) |
| Role | Systems test bed. The final client is planned in Unreal Engine 5 (PROJECT_NOTES.md section 0, docs/DECISIONS.md) once a Windows RTX PC exists |
| Target | Mobile first (owner: Android and iPhone; WOW_AAA brief: mid-range Android first), then PC |
| Truly 3D | Yes: first-person shooter with server-authoritative online play |
| Main scene | `scenes/range/range.tscn` (`range.gd`): maps `range` (`range_map.gd`) and `town` (`scenes/maps/town_map.gd`) |
| Network | ENet, server-authoritative movement and shooting, client prediction, lag compensation (`range.gd`, `core/net/*`) |
| Tests | `tests/run_tests.gd` (67 unit tests), `tests/run_net_tests.gd` (27 checks), `tests/run_bot_tests.gd` (6 checks) |

## Requirements matrix (all three briefs)

Status: Done, Partial, Missing, Blocked (by this machine's GPU or a missing account/tool).

| Area | Requirement | Status | Where / note |
|---|---|---|---|
| Lighting | HDRI sky, AgX, sky ambient and reflections | Done | `range.gd` `_build_lighting` (Poly Haven goegap 2K) |
| Lighting | SDFGI, SSAO, SSIL, SSR, volumetric fog, TAA, FSR | Blocked | Not in the Compatibility renderer; Forward+ does not start on this GPU |
| Lighting | Height fog, aerial perspective, glow, grade | Done | `range.gd` |
| Lighting | Presets Low/Medium/High/Ultra, render scale, view distance | Partial | `autoload/settings.gd` has Low/Medium/High; no Ultra, render scale only on Low |
| Lighting | Time of day (morning, noon, sunset) | Missing | needs CC0 HDRIs |
| Weather | Heat haze | Done | `scenes/range/heat_haze.gd` (High) |
| Weather | Dust, wind | Done | `scenes/range/air_fx.gd`, `core/wind.gd` |
| Weather | Sandstorm / haboob | Missing | |
| Materials | PBR (albedo, normal, roughness), triplanar | Done | `scenes/maps/map_kit.gd` `pbr()` (Poly Haven CC0) |
| Materials | Sand accumulation, bullet decals per surface | Partial | holes and puffs per surface (`range_fx.gd`); no accumulation shader |
| Terrain | Terrain3D splatting | Missing | heightmap terrain with anti-tiling shader instead (`terrain.gdshader`) |
| Movement | Walk, run, sprint, crouch, jump, acceleration | Done | `core/net/fps_movement.gd` |
| Movement | Slide, tactical sprint, lean/peek, prone, vault/mantle | Done | `core/net/fps_movement.gd`, `scenes/range/net_player.gd`, `tests/run_movement_tests.gd` |
| Camera | Bob, landing dip, sprint FOV, strafe tilt, flinch | Done | `net_player.gd` `_camera_feel` |
| Camera | Third-person toggle | Missing | |
| Weapons | Data-driven rifle (WeaponData .tres), recoil, spread, ADS, reload | Done | `core/net/weapon_*.gd`, `data/weapons/rifle.tres` |
| Weapons | Other classes (pistol, SMG, shotgun, LMG, DMR, sniper), switching | Missing | one rifle only |
| Weapons | Projectile drop for snipers, grenades (frag, smoke) | Missing | |
| Feedback | Muzzle flash, tracers, impacts, hit markers, vignette, hit direction | Done | `range_fx.gd`, `range_hud.gd`, `viewmodel.gd` |
| Characters | Rocketbox soldiers and civilians, traditional dress, ragdoll deaths | Done | `soldier_model.gd`, `garment.gd`, `ragdoll.gd` |
| Characters | Third-person fire/reload clips, aim offsets beyond pitch | Partial | IK holds the rifle and follows pitch; no fire/reload clips |
| AI | Bots: sight, hearing, cover, search | Done | `bot_brain.gd` |
| AI | Navigation mesh, retreat by morale, squads | Missing | straight lines and town street routes |
| World | Najdi walled town with market and townspeople | Done | `town_map.gd`, `townsfolk.gd` |
| World | Enterable buildings, interiors, multi-floor CQC | Missing | houses are closed blocks |
| World | Cairo popular quarter, Atlas/Sahara, Maghreb coast, port, Gulf city | Missing | |
| Audio | Positional 3D sound, footsteps by surface, near-miss cracks | Done | `range_fx.gd`, `range.gd` `_footsteps` |
| Audio | Real recorded weapon sounds | Done | The Free Firearm Sound Library and Kenney (CC0), stage 4 branch |
| Audio | Buses, reverb zones, occlusion, ambience | Done (2026-12-04, not listened to) | `core/audio_setup.gd`, `core/audio_mix.gd`, `data/audio/mix.json`; birds, insects, sea still missing |
| Modes | Team deathmatch | Done | `core/match/tdm_match.gd`, `--wow-match=tdm` (stage 7 branch) |
| Modes | Battle royale (zone, loot, inventory), vehicles | Missing | |
| UI | Arabic RTL, Arabic font, localisation CSV | Done | `localization/`, `assets/fonts/` |
| UI | Kill feed, scoreboard, results, teammate markers | Done | `scenes/range/match_hud.gd` |
| UI | Compass, minimap | Missing | |
| Mobile | Touch controls | Done | `scenes/range/touch_controls.gd` |
| Mobile | Android/iOS build | Partial | export templates installed; preset and ETC2/ASTC import pending |
| Network | Dedicated headless server, prediction, anti-cheat basics | Done | `--wow-server`, input clamping, fire-rate tests |

## Findings with evidence (format of WOW_MASTER_DIRECTIVE_GODOT4_IMPROVED.md)

Priority P0–P5 as in that directive; severity Critical/High/Medium/Low; cause marked confirmed
(C) or suspected (S). Status as of the stage named.

| # | Path | Symptom | P / severity | Evidence | Cause | Fix | Verification | Status |
|---|---|---|---|---|---|---|---|---|
| F1 | `scenes/maps/najdi_house.gd` | Houses are closed blocks; no indoor fighting | P3 / High | town screenshots `docs/screens/2026-10-22_*` | C: box kit without openings | enterable building kit (stage 5) | walk inside in `tools/town_showcase.gd` views | open |
| F2 | `data/weapons/` | One weapon, no switching | P2 / High | single `rifle.tres` | C | sidearm + switching (stage 4) | `tests/unit/test_weapon.gd` additions | open |
| F3 | `assets/audio/weapons/` | Synthesised gunshots | P2 / High | `docs/ASSETS.md` row for the folder | C | CC0 recordings | `tests/unit/test_audio.gd`; sound counters in the match showcase (rifle_close 107, rifle_far 106) | fixed in stage 4 branch (listening by a person still to do) |
| F4 | `scenes/range/viewmodel.gd` | Rifle pokes through walls when standing at one | P1 / Medium | PROGRESS.md known defect since 2026-10-20 | C: viewmodel drawn at fixed pose | pull back and lower near walls | `wall_close` view in `tools/town_showcase.gd` | fixed in stage 4 branch |
| F5 | `scenes/range/soldier_model.gd` | Crouching soldiers raised their arms | P1 / Medium | `docs/screens/2026-10-22_movement/stances_front_before_crouch_fix.png` | C: rifle pivot at standing height | pivot lowers with crouch | `tools/stance_preview.gd` | fixed (stage 3) |
| F6 | `scenes/maps/building.gdshader` | Walls lit as if facing away | P1 / High | first stage-2 render | C: normal z missing from 2-channel maps | rebuild z | before/after views | fixed (stage 2) |
| F7 | `project.godot` renderer | No GI/SSAO/SSR/volumetric fog | P1 / Medium | Forward+/Mobile fail on this GPU (DECISIONS 2026-10-20) | C | document; test Mobile renderer on a phone (stage 10) | phone build | blocked here |
| F8 | exit of `tools/town_showcase.gd` | "Texture leaked 87,380 bytes" on quit | P4 / Low | town showcase logs, stage 1 | Found (2026-10-23, `tools/leak_probe.gd`): not the grass; the sky's two 128 px radiance maps. The environment was a `duplicate(true)` of the cached `main_env.tres`; the cached copy outlived the renderer at exit | load a fresh, uncached copy (`CACHE_MODE_IGNORE_DEEP`) in `TimeOfDay.environment` | full town match and range showcase quit with no leak lines | fixed |
| F9 | machine | Frame-rate runs unreliable | — | swap 13–14 GB used, load 16–52 | C: training script, VM | measure when quiet | PERFORMANCE_AUDIT | blocked by machine state |

## Weakest areas, in order of impact on what the player sees and feels

1. **Buildings are closed boxes**: no interiors, so no indoor or multi-floor fighting, which is
   the core of the Cairo-alley and port maps the briefs ask for. (Severity: high)
2. **One weapon, basic movement**: no weapon switching, no other classes, no slide, lean, prone
   or vault. (High)
3. **Synthesised sounds**: weak gunfire; real CC0 recordings are now on disk. (High, quick fix)
4. **Only two maps, both Najdi/desert**: no Egyptian or North African areas yet. (High)
5. **No match structure**: no score, kill feed, rounds or zone; fights have no goal. (Medium;
   team deathmatch added 2026-10-22, zone modes still missing)
6. **Lighting ceiling**: the GPU limits the renderer to Compatibility (no GI, SSAO,
   reflections, volumetric fog). Time of day and weather can still add a lot. (Medium,
   partly blocked)
