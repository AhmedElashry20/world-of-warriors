# Architecture (updated full version, 2026-12-14)

Replaces `docs/ARCHITECTURE.md` (October), which describes only the life-mode test world. Written from
the code of HEAD `6084f260` plus the uncommitted plane-hold work; not from a running game.

## 1. Folders

| Folder | What lives there | Scene-free? |
|---|---|---|
| `autoload/` | `GameState` (CLI, scene changes, saves, music, challenges, life-mode session), `Settings` (all player options, `settings.cfg`) | — |
| `core/` | Rules as plain classes: character/progression/vitals/needs (`character_data.gd`, `progression.gd`, `vitals.gd`, `needs.gd`), balance (`balance_config.gd` + `data/balance.tres`), input (`input_setup.gd`), saves (`save_service.gd`, `save_migrations.gd`), localisation (`loc.gd`), audio buses (`audio_setup.gd`, `audio_mix.gd`), AI senses, terrain/wind | Yes (headless-testable) |
| `core/net/` | Shared simulation: `net_input.gd`, `fps_movement.gd`, `weapon_data.gd`, `weapon_sim.gd`, `loadout.gd`, `attachments.gd`, `hitscan.gd`, `pose_history.gd`, `compact.gd`, `grenade_sim.gd`, `net_conditions.gd` (fake bad line), `voice_codec.gd`, `official_servers.gd`, sims for caravan/falcon/haboob | Yes |
| `core/match/` | Mode rules: `tdm_match.gd`, `match_rules.gd` (+ `data/modes/tdm.tres`), `shrinking_zone.gd`, `squads.gd`, `domination.gd`, `hardpoint.gd`, `bounty.gd`, `case_run.gd`, `spawn_deal.gd` | Yes |
| `core/weapons/` | `weapon_catalog.gd` (100-row catalog → `WeaponData`), `aim_assist.gd` | Yes |
| `core/story/`, `core/living/`, `core/world/` | Story missions/checkpoints/difficulty; Living World backend link; region data | Mostly |
| `env/` | `quality.gd` (graphics tiers), `time_of_day.gd`, `main_env.tres`, `hazy_sky.gdshader`, `ao_overlay.gd` + `ssao.gdshader`, `interior_light.gd`, `grade.gd` | Needs rendering |
| `scenes/boot/` | splash → intro → loading (threaded load) | Yes (scenes) |
| `scenes/main_menu/` | `main_menu.gd` (lobby, mode/city picker, squad, wardrobe), `lobby_stage.gd` (3D backdrop) | |
| `scenes/range/` | **The match**: `range.gd` (session), `net_player.gd`, `bot_brain.gd`, models, HUD, FX, touch | |
| `scenes/maps/` | `city_map.gd` (16 districts from `data/maps/*.json`), `town_map.gd`, `najdi_house.gd`, `map_kit.gd`, `mesh_batch.gd`, `styles/*`, map shaders | |
| `scenes/player/`, `scenes/world/` | Life-mode test world (single-player controller, campfire, water) | |
| `ui/` | Theme, settings panel, loadout, touch layout editor, pause, tutorial, region map | |
| `data/` | Balance, items, weapons, modes, maps (JSON), audio mix, challenges, story, voice, servers | |
| `tests/` | `run_tests.gd` (unit, 126 files in `tests/unit/`) + 19 integration runners | |
| `tools/` | Probes, screenshot/showcase scripts, asset pipelines (Blender, audio, maps), server scripts | |
| `backend/` | Python service for lasting records (Living World); game clients never call it (`backend/README.md`) | |
| `unreal/`, `unity/` | Rule ports and their CI (kept in step by hand) | |

## 2. Autoloads and start-up

```
project.godot autoloads
  GameState  autoload/game_state.gd
    _ready: parse --wow-* CLI (release builds: RELEASED_CLI allow-list only),
            load data/balance.tres, ItemCatalog, SaveService(user://saves),
            InputSetup.ensure()  -> registers every input action in code
            ThemeDB.fallback_font, music players, challenge file
    go_to(scene) / go_loading(scene, lines) -> scenes/boot/loading.tscn (ResourceLoader.load_threaded_request)
  Settings   autoload/settings.gd
    load_settings(user settings.cfg) -> graphics tier, render scale, auto_graphics, max_fps, touch layout, audio volumes,
            outfit, lobby choices; apply() -> audio buses volumes, Engine.max_fps
    debug_switches(): perf_off / debug team size only in debug builds
```

Boot flow: `splash.tscn` → `intro.tscn` → `main_menu.tscn` → (Start) `GameState.go_loading(RANGE)` →
`scenes/range/range.tscn`. `GameState.net_launch` carries mode (host/client/server), map, match, squad.

Class-name globals (no autoload) used everywhere: `Quality`, `TimeOfDay`, `Loc`, `MobileRes`,
`AoOverlay`, `InteriorLight`, `WeaponCatalog`, `FrameCost`, `RangeFx` and others.

## 3. Scene tree of a match (built in code)

`range.tscn` contains one node (`Range`, `Node3D`, `range.gd`). Everything else is added at run time
(`Range._ready`, `_build_world`, `_build_lighting`, `_spawn`):

```
Range (range.gd)                         session: server / host / client
├─ Map            TownMap | CityMap | RangeMap      built from data/maps/<city>.json (server builds collision only)
├─ Townsfolk      ambient people (server-simulated, sent as _rpc_npcs)
├─ WarDressing    sandbags, wrecks, smoke (client)
├─ DirectionalLight3D (sun) + "Bounce" DirectionalLight3D + WorldEnvironment   (client; TimeOfDay preset)
├─ Rain (RainFx)  when the preset rains
├─ Voice, VoiceMic                         voice chat
├─ RangeFx        shots, impacts, footsteps, explosions (pooled)
├─ Ambience, SkyAudio, AirFx, HeatHaze (off on every tier), HaboobView, CaravanView, NightSky
├─ Players (Node3D)
│   └─ NetPlayer x N  (CharacterBody3D, net_player.gd)  -> SoldierModel (+ NIMR mesh via RigCopy), gear, carried guns
│                      local player additionally drives Camera3D + Viewmodel (render layer 20)
├─ FilmLayer
├─ RangeHud (range_hud.gd)                  HUD root
│   ├─ MatchHud, HudMinimap, HudCompass, HudWeaponBar, HudBackpack, HudNearby, HudPerf, HudPing, HudWatch ...
│   └─ TouchControls (phones / --wow-touch)
├─ AutoQuality    lowers the tier when slow (auto_quality.gd)
├─ ZoneView, FlagView, HardpointView, LootRing, case/flag views
├─ SpectateCam, Killcam
└─ pickups, vehicles (Vehicle), grenades, rockets, airdrop, plane (PlaneModel/plane hold), falcons  (added as play goes)
```

Bots are `NetPlayer` bodies with negative ids driven by a `BotBrain` (server only).

## 4. Network data flow

Transport: `ENetMultiplayerPeer`, range-coder compression, port per map/mode (7801-7851,
`data/online/servers.json`), `MAX_PLAYERS = 100`, `PROTOCOL = 34` checked in `_rpc_hello`.

### Client → server
| Message | Channel | Content | Server checks |
|---|---|---|---|
| `_rpc_hello(version)` | reliable | protocol | version match; pending connections per address (`waiting_per_address = 4`); hello within `hello_wait = 120 s` |
| `_rpc_input(frames)` | unreliable_ordered | up to `MAX_FRAMES_PER_PACKET = 8` redundant `NetInput` arrays `[seq, move.x, move.y, yaw, pitch, buttons, view_tick]` | `NetInput.from_array`: types, finite, move ≤ 1, yaw wrapped, pitch ±1.45, buttons masked; seq ordering; queue ≤ `MAX_QUEUE = 30` |
| `_rpc_pick`, `_rpc_drop`, `_rpc_choose`, `_rpc_squad`, `_rpc_outfit`, `_rpc_story_begin`, `_rpc_voice_up`, `_rpc_voice_mute` | reliable / unreliable_ordered | requests | `_call_allowed` (20 calls/s budget, kick after 400 refusals), type checks, alive/knocked/reach checks on the server |

### Server tick (60 Hz, `Range._physics_process` → `_server_tick`)
1. For each peer: pop queued inputs → `_run_server_input` → `NetPlayer.simulate` (movement, `Loadout.step`)
   → shots → `_server_shot`: rewind others to `clamp(view_tick, tick-30, tick)` via `PoseHistory`,
   `Hitscan.hit_pose`, world ray, `_apply_bullet` → `_damage`.
2. Bots: `_run_bots` (think every 2-12 ticks, move every 1-6 by distance to players).
3. Mode logic: `_tick_zone`, `_tick_airdrop`, `_tick_knocked`, `_tick_dom`, `_tick_hardpoint`,
   `_tick_tags`, `_tick_case`, `_tick_bounty`, `_tick_red_zone`, vehicles, grenades, rockets, bullets in
   flight (`_step_bullets`), caravan/falcon/haboob, district memory.
4. Every `SNAPSHOT_EVERY = 2` ticks (30 Hz): `_send_snapshots` → per client `_rpc_snapshot(tick, own_bytes,
   others, targets, match_bytes)` (Compact/BriefState encoding; far players a sixth at a time; roster every
   30th snapshot via `_rpc_roster`).
5. Events as RPCs: `_rpc_shot_fx`, `_rpc_hit`, `_rpc_kill`, `_rpc_pickup_add/remove`, `_rpc_door`,
   `_rpc_grenade`, `_rpc_explode`, `_rpc_airdrop`, `_rpc_vehicles`, `_rpc_match_xp(xp, kills, txn)` …

### Client tick (`_client_tick`)
`_reconcile(last own state)` → `_sample_input()` (keyboard/mouse/pad/touch, aim assist) → own
`NetPlayer.simulate` (prediction) → keep `_pending` frames and predicted snapshots → send the last
`REDUNDANT_INPUTS` frames. Remote bodies: `_interpolate_remotes` draws them `INTERP_DELAY = 0.1 s`
in the past between snapshots. Far bodies: not animated past `ANIMATE_FAR = 90 m`; drawn as
`FarCrowd` figures past ~70 m (`docs/LAUNCH.md`).

### Authority summary
Server decides: movement, hits/damage, loot and pickups, inventory, doors, vehicles seats, zone,
scores, XP awards (with transaction id), voice routing. Client decides: its camera, aim assist, its
own effects and prediction, and **the `TOUCH` flag** (see PROJECT_AUDIT §5). Progression and
challenge state are stored on the client.

## 5. Where each system lives

| System | Main files |
|---|---|
| Session/netcode | `scenes/range/range.gd`, `core/net/*` |
| Player body, prediction | `scenes/range/net_player.gd`, `core/net/fps_movement.gd` |
| Weapons | `core/net/{weapon_data,weapon_sim,loadout,attachments}.gd`, `core/weapons/weapon_catalog.gd`, `data/weapons/*` |
| Damage / hit tests | `range.gd` `_server_shot`, `_apply_bullet`, `_damage`; `core/net/hitscan.gd`, `pose_history.gd` |
| Bots | `scenes/range/bot_brain.gd`, `core/ai_senses.gd`, `range.gd` `_run_bots` |
| Third-person models/animation | `soldier_model.gd`, `rig_copy.gd`, `nimr_model.gd`, `ragdoll.gd`, `gear_model.gd`, `garment.gd`, `outfits.gd` |
| First person | `viewmodel.gd`, `attachment_model.gd`, `classic_gun.gd`, `core/net/{reload_anim,recoil_feel,weapon_bob}.gd` |
| Maps | `scenes/maps/city_map.gd`, `styles/*`, `town_map.gd`, `map_kit.gd`, `data/maps/*.json` |
| Lighting/graphics | `env/*`, `range.gd` `_build_lighting`, `_apply_graphics`, `auto_quality.gd` |
| Effects | `range_fx.gd`, `air_fx.gd`, `rain_fx.gd`, `smoke_cloud.gd`, `haboob_view.gd` |
| Audio | `core/audio_setup.gd`, `core/audio_mix.gd`, `data/audio/mix.json`, `ambience.gd`, `sky_audio.gd`, `voice*.gd` |
| HUD | `range_hud.gd`, `match_hud.gd`, `hud_*.gd`, `killcam.gd`, `spectate_cam.gd` |
| Touch | `touch_controls.gd`, `ui/touch_layout_editor.gd` |
| Menus | `scenes/main_menu/*`, `ui/*` |
| Modes | `core/match/*`, `range.gd` `_apply_mode_rules`, `_tick_*` |
| Story | `core/story/*`, `story_director.gd`, `story_hud.gd`, `data/story/*` |
| Dedicated server ops | `tools/server/*`, `docs/SERVER.md` |

## 6. Dependency direction
`core/*` depends on nothing scene-side (rules tested headless). `scenes/range/*` depends on `core/*`,
`env/*`, `autoload/*`. `range.gd` depends on almost everything in `scenes/range/` and `scenes/maps/`
(central hub). `ui/*` depends on `Settings`/`GameState`. Tools and tests reach into everything.
