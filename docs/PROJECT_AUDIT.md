# Project audit — World of Warriors (Godot)

Date: 2026-12-14. Scope: the cloud working copy, branch `feature/challenges-chapter4`, HEAD `6084f260`
(2026-12-14 01:11 UTC), plus seven files with uncommitted work in progress from another session
(`autoload/settings.gd`, `scenes/range/{net_player,plane_model,range,range_hud}.gd`,
`tests/run_op_tests.gd`, `tools/drop_shot.gd`, new `scenes/range/plane_hold.gd`: the plane's hold and
ramp). Method: reading files with grep/sed only. **Godot was not run and nothing was built for this
audit**, so every statement about behaviour below is from code or from earlier docs/logs, and is
marked NOT VERIFIED unless a source with evidence is cited.

Companion drafts: ARCHITECTURE.md, GRAPHICS_PIPELINE.md, PLATFORM_COMPATIBILITY.md,
PERFORMANCE_REPORT.md, GAMEPLAY_SYSTEMS.md, KNOWN_ISSUES.md (same folder).

## 1. Engine and configuration

| Item | Finding | Source |
|---|---|---|
| Engine | Godot 4.7 (`config/features=PackedStringArray("4.7", "GL Compatibility")`); docs and test logs say 4.7.2 stable | `project.godot`; `docs/PROGRESS.md` |
| Language | GDScript only (no C#). ~556 `.gd` files; ~80,000 lines outside `tools/` and `tests/` | `find`/`wc` |
| Main scene | `res://scenes/boot/splash.tscn` | `project.godot` |
| Renderer | `rendering_method="forward_plus"` (desktop), `rendering_method.mobile="gl_compatibility"` (Android and iOS) | `project.godot` `[rendering]` |
| Other rendering settings | anisotropic filtering level 3, soft shadow filter quality 3, `import_etc2_astc=true`, `occlusion_culling/use_occlusion_culling=true`, canvas default filter linear | `project.godot` |
| Shader globals | `contact_map`, `contact_rect`, `daylight`, `rain`, `wet`, `sun_toward` | `project.godot` `[shader_globals]` |
| Autoloads | `GameState` (`autoload/game_state.gd`), `Settings` (`autoload/settings.gd`) only | `project.godot` |
| Input map | **Not in `project.godot`.** Registered at start by `InputSetup.ensure()` (`core/input_setup.gd`, called from `GameState._ready`) | code |
| Physics layers | **No named layers in `project.godot`.** Layers are bit constants in code (see §2.11) | code |
| Physics engine | Not set in `project.godot`, so the engine default is used; which 3D engine that is on 4.7.2 is NOT VERIFIED | `project.godot` |
| Physics tick | Not set: engine default 60 Hz (`perf_off "tick30"` drops it to 30 for device measurements only) | `scenes/range/range.gd` `_ready` |
| Window | 1280x720 base, `canvas_items` stretch, `expand` aspect, landscape (`orientation=4`) | `project.godot` |
| Fonts / locale | IBM Plex Sans Arabic default font (DejaVu fallback), translations `strings.en/ar.translation`, fallback `en` | `project.godot`, `CREDITS.md` |
| Export presets | Two in this copy: **Android Phone** (arm64-v8a, APK, no Gradle) and **Linux Server** (pack for dedicated servers). `export_presets.cfg` is in `.gitignore`; the iOS, "Android" (emulator) and "Android Play" (AAB) presets described in `docs/BUILD_STORES.md` exist only on the owner's Mac. No Windows or macOS preset anywhere | `export_presets.cfg`, `.gitignore` line 11 |

Stale statements found and corrected here: the root project-memory file (section 0) and
`docs/GAME_AUDIT.md` say the renderer is `gl_compatibility` only. Since 2026-12-12 the desktop is on
Forward+ (`docs/PROGRESS.md`, "Forward+ on for the desktop"); phones stay on Compatibility.

## 2. Systems inventory

Quality grades are the auditor's reading of the code and the existing evidence (A strong, B solid
with gaps, C working but basic, D weak or placeholder). They are not measurements.

### 2.1 Character (movement, body, camera)
- **Exists:** server-simulated movement from input frames with client prediction
  (`core/net/fps_movement.gd`, `scenes/range/net_player.gd` 2,246 lines): walk, run, sprint, tactical
  sprint, crouch, prone and crawl, slide, lean, vault/mantle, jump, swim, knocked-down crawl,
  stamina ("breath") with fight rates in `data/balance.tres`. First and third person
  (`Settings.third_person`), third-person camera kept out of houses (`NetPlayer.tpp_reach`,
  `HOUSE_MARGIN`). Parachute/plane/free fall (`plane_model.gd`, `chute_model.gd`, uncommitted `plane_hold.gd`).
- **Quality:** B. Covered by `tests/run_movement_tests.gd` (95 checks per the last logged run, 2026-12-12).
- **Gaps:** player bodies use collision mask 1 only (world), so players do not physically block each
  other (NOT VERIFIED in play). The older single-player world (`scenes/player/player.gd`) is a
  separate controller (duplication).

### 2.2 Weapons
- **Exists:** data-driven `WeaponData` resources (`core/net/weapon_data.gd`; `data/weapons/{rifle,pistol,dmr,shotgun}.tres`)
  plus the owner's 100-row catalog (`data/weapons/catalog.json`, `core/weapons/weapon_catalog.gd`).
  Deterministic `WeaponSim`/`Loadout` shared by server and client prediction: fire modes, recoil as
  aim offset, spread/bloom, ADS, reload (tactical/empty, per-round), equip time, two primaries + pistol,
  grenades (frag, smoke, flash), healing items, attachments (`core/net/attachments.gd`,
  `scenes/range/attachment_model.gd`), simulated bullets with drop when `bullet_speed > 0`.
- **Quality:** B for the simulation, D for content breadth: the 100 catalog rows are drawn with **10
  models** (`WeaponCatalog.MODELS`: AK47, MP5, M14, M700, 1911, Mac10, Tec9, carbine, Shotgun, LMG)
  and 4 behaviour templates; LMG rows use the rifle template; launcher, melee and throwable rows "wait
  for their models and their own rules" (comment in `weapon_catalog.gd`). The catalog numbers repeat in
  5-row cycles (e.g. `ar_01`, `ar_06`, `ar_11` all 27 dmg / 741 rpm).
- **Placeholder assets:** the Classic Weapons Pack (Stein Games, CC0) is a low-detail stylised pack
  (`assets/weapons/classic/`); only the M4 carbine (bobeer, CC-BY) has detailed maps.

### 2.3 Damage
- **Exists:** server-only hit tests against analytic hitboxes (`core/net/hitscan.gd`: head sphere,
  body capsule, prone/slide/lean shapes, legs and arms) with lag compensation through
  `core/net/pose_history.gd`, rewind clamped to `MAX_REWIND_TICKS = 30` (`range.gd` `_server_shot`).
  `Range._damage`: falloff (`WeaponData.damage_at`), head ×2 / legs ×0.75 by default, vest/helmet
  levels with wear, knock-down and bleed-out (`BLEED_HP`, `BLEED_RATE`), wounds that change aim/kick,
  bot-vs-player parity factor, story difficulty factor, blast damage with roof cover.
- **Quality:** B+. No penetration through walls (none found in code).

### 2.4 Animation
- **Exists:** `scenes/range/soldier_model.gd` (2,733 lines): AnimationTree on a Rocketbox skeleton,
  clips from Rocketbox mocap, 100STYLE "Swat" gait cycles and Quaternius UAL; two-bone IK for the
  rifle; aim pitch; hit reactions; jump/land; knocked pose; `RigCopy` copies 52 bones to the NIMR
  soldier mesh with distance throttling; `Ragdoll`; first-person arms (`viewmodel.gd`, 2,924 lines)
  with procedural reload/recoil/bob (`core/net/reload_anim.gd`, `recoil_feel.gd`, `weapon_bob.gd`).
- **Quality:** C+/B-. Much is procedural; third-person fire/reload clips were "Partial" in
  `docs/GAME_AUDIT.md`; foot sliding on strafes/diagonals was fixed 2026-12-12 (`PROGRESS.md`).
- **Gaps:** no motion matching; the owner rated movement "not natural" earlier (`docs/LAUNCH.md`, Nov 8).

### 2.5 Terrain and cities
- **Exists:** 16 city districts built at run time from JSON (`data/maps/*.json`, OpenStreetMap and
  Microsoft footprints, ODbL) by `scenes/maps/city_map.gd` (8,856 lines) plus regional styles
  (`scenes/maps/styles/`: hijazi, gulf, gulf_modern, damascene, baghdadi, maghrebi, cairene,
  riyadh_*); the Najdi walled town (`town_map.gd`, `najdi_house.gd`); the range greybox
  (`range_map.gd`). Heightmap terrain with anti-tiling shader (`scenes/range/terrain.gdshader`), MultiMesh
  grass, enterable houses with doors, 100 m chunk meshes, visibility ranges, `OccluderInstance3D`
  (`city_map.gd` ~line 547).
- **Quality:** B- for scale and variety; C for close-up detail (procedural boxes dressed by shaders;
  owner: houses visible from inside, graphics 2/10 on Dec 14).
- **Gaps:** no Terrain3D-style splat terrain; no baked lighting; one LOD level per chunk, so the chunk
  the player stands in is always drawn in full (`reports/gulf_modern-part12.md`).

### 2.6 Lighting
- **Exists:** `env/time_of_day.gd` (6 presets: morning, noon, sunset, night, rain, night_rain; Poly Haven
  CC0 HDRIs), `env/hazy_sky.gdshader`, `env/main_env.tres` (AgX tonemap, fog, grade), a second
  directional "bounce" light standing in for GI, `env/ao_overlay.gd` + `env/ssao.gdshader` (AO on the
  Compatibility renderer), `env/interior_light.gd` (inside-sky share, souq reflection probe on
  Forward+), Forward+ engine effects per tier (`env/quality.gd` `apply_rich`).
- **Quality:** C on phones (Compatibility: no engine GI/SSAO/SSR/volumetrics), B- on desktop
  Forward+ but **only ever seen on software Vulkan (lavapipe), never on a real GPU** (`PROGRESS.md`
  2026-12-12).

### 2.7 Audio
- **Exists:** buses built at start (`core/audio_setup.gd`: Master limiter, SFX room reverb, Ambience,
  UI, Music, Voice, Weapons compressor, Muffled occlusion, Mic, Radio), mix data
  `data/audio/mix.json`, recorded CC0 gunshots (12 kinds near/far + suppressed), surface footsteps,
  sky audio, vehicles, ambience, voice chat (G.711 mu-law, 8 kHz, server-routed:
  `core/net/voice_codec.gd`, `scenes/range/voice.gd`, `voice_mic.gd`).
- **Quality:** B- by inventory; listening checks by a person are repeatedly noted as not done
  (`docs/TEST_REPORT.md`, `GAME_AUDIT.md` "not listened to").

### 2.8 UI / HUD
- **Exists:** `scenes/range/range_hud.gd` (1,388), `match_hud.gd` (1,309), `hud_minimap.gd` (aerial
  render of the district), `hud_compass.gd`, `hud_backpack.gd` (3-column inventory), `hud_weapon_bar.gd`,
  `hud_nearby.gd`, `hud_perf.gd` (FPS box), `killcam.gd`, `spectate_cam.gd`; menus in `ui/`
  (settings in tabs, loadout, touch layout editor, pause, tutorial) and `scenes/main_menu/`
  (`main_menu.gd`, `lobby_stage.gd` 3D backdrop). Arabic RTL and glyph tests (`tests/unit/test_text_glyphs.gd`).
- **Quality:** C+. Heavy PUBG-style iteration Dec 12-14 (git log); owner still calls the lobby
  "primitive" (Dec 13-14). All UI is built in code (no `.tscn` layouts), which makes visual iteration slow.

### 2.9 Input
- **Exists:** keyboard/mouse and gamepad bindings as data (`core/input_setup.gd`, physical keycodes);
  match input sampled in `Range._sample_input` (gamepad right stick look via `look_*` actions);
  touch: `scenes/range/touch_controls.gd` (1,082 lines: floating stick, right-side look, fire on both
  sides, gyro, sizes/opacity, presets, layout editor `ui/touch_layout_editor.gd`); aim assist
  (`core/weapons/aim_assist.gd`, client side).
- **Gaps:** no key/button remapping UI; several keys double-bound by context (E: lean_right/interact;
  H: heal/help; Tab: inventory/scoreboard; Q: lean_left/drink; pad Y: weapon_switch/camera_toggle; pad
  X: use/interact; pad LB: grenade/drink): conflicts NOT VERIFIED in play; menus have almost no gamepad
  focus navigation (3 `grab_focus` calls in `ui/` and the main menu).

### 2.10 Multiplayer
- **Exists:** ENet (range-coder compression) server-authoritative session in
  `scenes/range/range.gd` (8,607 lines, PROTOCOL 34, up to `MAX_PLAYERS = 100`): input frames
  (`core/net/net_input.gd`, validated and clamped in `from_array`), 60 Hz tick, snapshots every 2 ticks
  with far players rotated (`far_every`, `FAR_TURN_MOST`), compact encoding (`core/net/compact.gd`,
  `brief_state.gd`), client prediction + reconciliation (`_reconcile`), 100 ms interpolation
  (`INTERP_DELAY`), lag-compensated hits, per-peer call budget (`_call_allowed`, 20/s), hello timeout,
  per-address pending limit, server-routed voice. Modes: ffa, tdm, op, dom, kc, hp, cp, story, case.
  Dedicated server via the Linux Server pack and `tools/server/*.sh` (`docs/SERVER.md`).
- **Quality:** B+ in design and test coverage (net, bad-line, match, op, squad, mode runners).
- **Limits:** `data/online/servers.json` has `"host": ""`, so today every match is a listen server on the
  device with bots (up to `OP_DEVICE_BODIES = 60` bodies in a battle on a phone).

### 2.11 Physics layers (from code)
| Bit (layer) | Use | Where |
|---|---|---|
| 1 | world: buildings, ground, props, vehicles (`collision_layer = 1`) | maps, `vehicle.gd:93` |
| 2 | player bodies (`1 << (LAYER_PLAYERS - 1)`), mask 1 | `net_player.gd:20, 503-504` |
| 5 | ragdoll bones (`Ragdoll.LAYER = 1 << 4`), mask 1 | `ragdoll.gd:10, 68` |
| render 2 | own head hidden in first person (life mode) | `character_model.gd:12` |
| render 20 | first-person viewmodel (`1 << 19`) | `viewmodel.gd:201` |

Hits on players do not use physics layers (analytic `Hitscan`), only world rays (`_world_ray`).

### 2.12 Loading and memory
- Loading screen with `ResourceLoader.load_threaded_request` (`scenes/boot/loading.gd`); the map is built
  on the main thread under the loading screen (`Range._build_world`) with some work on
  `WorkerThreadPool` (14 uses in scenes/core); shaders warmed under the loading screen
  (`_warm_view`, `_warm_materials`). Phones load half-size textures (`core/mobile_res.gd`; the Android
  preset excludes `*_2k.*`).
- Known numbers: see PERFORMANCE_REPORT.md (phone 2.2 GB PSS in a 100-player match, loading 24-36 s).

### 2.13 Exports
See PLATFORM_COMPATIBILITY.md. Android APK/AAB built before (owner's Mac); iOS Xcode project compiled
unsigned once (`docs/LAUNCH.md`); no Windows build path.

## 3. Placeholder or weak assets found
- Weapons: 10 low-detail CC0 models for 100 weapons (§2.2); LMG, launchers, melee, throwables without
  dedicated models/rules.
- Soldier: NIMR is a "LowPolyGameReady" Sketchfab model (`docs/ASSETS.md` line 161), retinted per team.
- Civilians: Microsoft Rocketbox avatars (2020-era, mid-poly).
- Buildings: procedural boxes and shader-drawn facades; `docs/GAME_AUDIT.md` F1 and the owner's
  Dec 14 rating.
- Synthesised sounds remain for explosions, grenade bounce, pin pull, pump, shell in (`docs/ASSETS.md` line 82).

## 4. Technical debt
- `scenes/range/range.gd` is an 8,607-line god object (session, rules for 9 modes, loot, vehicles,
  grenades, rockets, mortar, caravan, falcon, haboob, story, voice, challenges, client effects).
- All scenes and UI are built in code; `range.tscn` is a single node with the script.
- Duplicate controllers (`scenes/player/player.gd` life mode vs `net_player.gd`).
- Parallel ports kept in the repo (`unreal/`, `unity/`) that must track rule changes.
- Repository weight in this copy: `docs/` 642 MB (screens in git), `assets/` 866 MB.
- Docs drift: the Oct audits, `TEST_REPORT.md`, `ARCHITECTURE.md`, `MODES.md` (op still described
  with 5 zone phases and a parachute start) no longer match code.
- Test suite health in the cloud checkout: three unit tests fail on missing audio imports
  (`reports/gulf_modern-part12.md`); intermittent failures noted in the net/bot runners
  (`PROGRESS.md` 2026-11-07/08).

## 5. Security weaknesses (client trust)
1. **Client-declared touch flag:** `NetInput.TOUCH` comes from the client and the server applies
   `TOUCH_KICK = 0.65` and `TOUCH_SPREAD = 0.8` (`net_player.gd` ~584, ~2063). A modified PC client can
   claim touch for 35% less kick and 20% less spread.
2. **Lag-compensation rewind is client-chosen** within 30 ticks (500 ms at 60 Hz): a client can always
   ask for the maximum rewind (bounded, standard trade-off).
3. **No turn-rate check:** yaw/pitch are clamped and wrapped but not rate-limited; aimbots are not
   detectable server-side. Aim assist is client-side (`Range._aim_assist`).
4. **No authentication or encryption:** ENet without DTLS; identity is the ENet peer id; no accounts.
5. **Progression on the device:** XP/levels/challenges are saved locally (`core/save_service.gd`
   SHA-256 checksum = integrity, not tamper-proofing); the challenge file is editable (known gap,
   `PROGRESS.md` 2026-12-11). Match XP is sent by the server with a transaction id (`_rpc_match_xp`).
6. Good practice found: `NetInput.from_array` rejects malformed frames and clamps fields; packet and
   queue limits; per-peer call budget with kick; release builds keep only a short CLI allow-list
   (`GameState.RELEASED_CLI`); voice routing decided by the server.

## 6. Architectural limits
- One process per map/mode on the server (`docs/SERVER.md`); one core per process; 100 players
  ~20 ms of a 16.7 ms tick on the 2015 Mac.
- Phones host the simulation in offline/bot matches, adding the server tick to the frame
  (6.8 ms/frame measured on the owner's phone, `PROGRESS.md` 2026-11-16).
- Map build at match start (procedural) instead of baked scenes: no baked lighting/occlusion, longer
  phone loading.
- Compatibility renderer on phones caps lighting quality; the Mobile (Vulkan) renderer gave no gain on
  the owner's phone in 2026-10-29 (`docs/HANDOFF_GRAPHICS.md` line 38).
