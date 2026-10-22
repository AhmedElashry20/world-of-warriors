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
| Role | Systems test bed. The final client is planned in Unreal Engine 5 (CLAUDE.md section 0, docs/DECISIONS.md) once a Windows RTX PC exists |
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
| Movement | Slide, tactical sprint, lean/peek, prone, vault/mantle, mounting | Missing | |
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
| Audio | Real recorded weapon sounds | Partial | CC0 libraries downloaded 2026-10-22, not yet integrated; current sounds are synthesised |
| Audio | Buses, reverb zones, occlusion, ambience | Missing | |
| Modes | Team deathmatch, battle royale (zone, loot, inventory), vehicles | Missing | |
| UI | Arabic RTL, Arabic font, localisation CSV | Done | `localization/`, `assets/fonts/` |
| UI | Compass, minimap, kill feed, scoreboard, results | Missing | |
| Mobile | Touch controls | Done | `scenes/range/touch_controls.gd` |
| Mobile | Android/iOS build | Partial | export templates installed; preset and ETC2/ASTC import pending |
| Network | Dedicated headless server, prediction, anti-cheat basics | Done | `--wow-server`, input clamping, fire-rate tests |

## Weakest areas, in order of impact on what the player sees and feels

1. **Buildings are closed boxes**: no interiors, so no indoor or multi-floor fighting, which is
   the core of the Cairo-alley and port maps the briefs ask for. (Severity: high)
2. **One weapon, basic movement**: no weapon switching, no other classes, no slide, lean, prone
   or vault. (High)
3. **Synthesised sounds**: weak gunfire; real CC0 recordings are now on disk. (High, quick fix)
4. **Only two maps, both Najdi/desert**: no Egyptian or North African areas yet. (High)
5. **No match structure**: no score, kill feed, rounds or zone; fights have no goal. (Medium)
6. **Lighting ceiling**: the GPU limits the renderer to Compatibility (no GI, SSAO,
   reflections, volumetric fog). Time of day and weather can still add a lot. (Medium,
   partly blocked)
