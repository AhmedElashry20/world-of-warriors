# Progress log

Newest entry last.

## 2026-10-18 — Needs loop, project docs, rules aligned with CLAUDE.md section 4

**Completed**
- Hunger, thirst, food, water flask, oasis water, well, date palms, daily rations, campfire cooking
  (cook and burn), tent sleep, supplies panel (I / Tab), drink key (Q).
- Project memory and docs: `CLAUDE.md`, `docs/DECISIONS.md`, `docs/MILESTONES.md`,
  `reference/world-of-warriors-prototype.html` (the owner's browser prototype).
- Needs, terrain, wind and injury numbers aligned with the spec: water rates by time of day, x1.8
  sprint, per-second health drain below 5, healing 0.8/s capped at the 30% injury threshold, six
  surfaces, slope caps, wind 3–17 m/s with −32% / +6%.
- Character rules aligned with the spec: attributes 5 + 6 points (max 9 at creation, 20 overall),
  level-up points spent on the character sheet, skills Melee / Marksmanship / Tactics / Fitness,
  proficiency 0.35 / 0.40 / 0.25, XP round(100 × L^1.5), health 80 + 4·End, stamina 70 + 6·Sta,
  carry 20 + 1.5·Str (overloaded −35% speed, no sprint), aging as a body factor and tactical wisdom.
- Save schema v3 with migration from v2 (attribute rescale, skill mapping, levels → points).
- Autoplay measures run distances in physics steps and no longer hangs when macOS stops drawing a
  hidden window.

**Files changed**: `core/*` (balance_config, character_data, attribute_rules, progression, vitals,
needs, terrain, wind, item_catalog, name_rules, save_migrations), `scenes/player/player.gd`,
`scenes/world/test_world.gd`, `ui/hud.gd`, `ui/character_sheet.gd`,
`scenes/character_creation/character_creation.gd`, `localization/strings.csv`, `tests/unit/*`,
`tools/autoplay.gd`, docs.

**Test results** (Godot 4.7.2, this Mac)
- Unit tests: `39 tests, 0 failed assertions`.
- Autoplay, English: 28 ok, `AUTOPLAY PASS`. Arabic: 28 ok, `AUTOPLAY PASS`.
- In the last autoplay runs macOS was not drawing the window (it was hidden), so screenshots from the
  third-person view onward were skipped, and Godot crashed with signal 11 inside a macOS window
  notification *after* `AUTOPLAY PASS` (exit 134). The checks themselves passed. The character sheet
  with the new "+" buttons has not been visually checked yet.

**Known defects and blockers**
- Unreal Engine 5 needs a Windows PC with an RTX-class GPU; this Mac can only run the Godot test bed.
- Art is placeholder (primitive shapes); dust is faint; the night looks grey-blue.
- No swimming, sea or river yet; no medkit (injured characters stay capped at 30% health).
- XP comes from training only until missions exist.

**Manual steps for the owner**
- Send reference images directly in chat (places, people, clothing), not Pinterest links.
- To see the game: open the project in Godot 4.7 and press Play, or run
  `/Applications/Godot.app/Contents/MacOS/Godot --path ~/world-of-warriors`.

**Next prioritized task**
- Visually check the character sheet and the creation screen at the new 5–20 scale.
- Rivers, sea and swimming (depth > 1.2 m: 42% speed, stamina drain, drowning); sea water undrinkable.
- Medkit and the canned-food / water-bottle trader.

## 2026-10-20 — Phase 1, step 1: network base (online range)

**Completed**
- Online range scene (`scenes/range/`): 150 × 150 m greybox with cover, ramp and platform; host,
  join or dedicated headless server; main-menu entry "Online Range" with Host / Join by IP.
- Server-authoritative movement: input-only clients, validated and rate-limited input frames,
  60 Hz server simulation, 30 Hz snapshots, client prediction with reconciliation inside the
  physics tick, 100 ms interpolation for other players, protocol version check, clean leave.
- Range HUD: status, players, ping, FPS, crosshair, pause panel (the game keeps running).
- Graphics tiers for the range; default graphics changed to Medium after measuring.
- Frame-rate probe (`tools/range_probe.gd`) for real host + client windows.
- Earlier in the session: renderer re-test (Forward+ still crashes), `.gitignore` for Godot 4,
  `CLAUDE.md` online-first rule; removed the empty git repo in the home folder.

**Files**: `core/net/net_input.gd`, `core/net/fps_movement.gd`, `scenes/range/*`,
`tools/range_probe.gd`, `tests/run_net_tests.gd`, `tests/unit/test_net.gd`,
`autoload/game_state.gd`, `autoload/settings.gd`, `scenes/main_menu/main_menu.gd`,
`localization/strings.csv`, docs.

**Test results** (Godot 4.7.2, this Mac)
- Unit tests: `45 tests, 0 failed assertions`.
- Network test: `11 checks, 0 failed`, `NET TEST PASS` (10 of 10 repeated runs). Server moved A
  9.28 m (run) and B 14.52 m (sprint) in 2 s; prediction correction 0.000 m; each client sees the
  other at the server position; 160 forged frames moved A 3.06 m in 1 s (limit 9.50); malformed
  packets ignored; a leaving client disappears everywhere.
- Two real windows (host 1280×720 vsync off + client): Low ~300 fps, Medium 181–207 fps (worst
  8–10 ms, 0 frames over 18 ms), High 123–167 fps.
- Autoplay (Arabic, old world, now on Medium): 28 ok, `AUTOPLAY PASS`.

**Known defects and blockers**
- Greybox art only; players are capsules. The owner wants much higher visual quality.
- Players pass through each other; crouch does not shrink the collider yet.
- On the host, remote players move in steps of input arrival (no smoothing on the server view).

**Next prioritized task**
- Owner review of step 1, then step 2/3: weapon data, server hitscan with lag compensation.

## 2026-10-20 — Step 1.5: first real art in the range

**Completed**: Poly Haven CC0 HDRI sky (Goegap) with the sun light aimed from its measured sun
position (checked by aiming the camera at it: the sun disc sits under the crosshair); 2K PBR
ground (gravelly sand) and concrete for walls and cover; Git LFS set up. Dedicated servers skip all
meshes and textures.

**Test results**: unit `45 tests, 0 failed assertions`; network `11 checks, 0 failed`,
`NET TEST PASS`; probe (host + client windows): Low ~205, Medium ~117 (worst 10.6 ms, 0 slow
frames), High ~96 fps.

**Next**: step 2, one automatic rifle with strong feel (recoil, sound, camera shake, hit marker, ADS).

## 2026-10-20 — Phase 1, step 2: automatic rifle (one weapon)

**Completed**
- Rifle data, deterministic weapon simulation (fire rate, magazine, reload, ADS, spread, recoil),
  server hit resolution with lag compensation, damage, headshots, death and respawn (3 s).
- Feel: recoil climb and recovery, camera punch, viewmodel kick/sway/bob/sprint/reload poses,
  ADS with zoom and slower mouse, red-dot sight, muzzle flash, tracers, impact puffs per surface,
  bullet holes, synthesised gun sounds, hit marker (white body, gold head, red kill) with sounds,
  dynamic crosshair that shows the real spread, ammo, health, damage flash, kill and down notices.
- Three practice targets (12, 32 and 51 m) that fall and stand back up after 3 s.
- Mixamo licence review recorded (not used). Shader warm-up at spawn; ENet timeout raised.

**Test results** (Godot 4.7.2, this Mac)
- Unit: `57 tests, 0 failed assertions` (12 new rifle/hitbox/history tests).
- Network: `27 checks, 0 failed` x3 runs: 4/4 confirmed target hits; lag compensation 3/3 hits on
  a strafing player seen 0.53 m behind the server; 3 x 25 HP on server and victim's client;
  headshot kill; respawn with full HP and ammo; a 160-frame fire flood fired 7 rounds in 1 s.
- Frame rate, host alone, Medium, sustained fire: hip 161 fps (worst 24.5 ms), aimed 153 fps (worst
  18.7 ms). With a second client window on the same GPU, occasional stalls up to ~110 ms remain.
- Autoplay (old world): 28 ok, `AUTOPLAY PASS`.

**Known defects**
- Rifle, hands and players are placeholder shapes; sounds are synthesised.
- The click that captures the mouse can also fire a shot.
- Viewmodel can clip into walls when standing against them.

**Next**: owner tries the rifle in two windows and approves or adjusts the feel; then step 3+.

## 2026-10-21 — Visual pass (owner priority), parts 3, 4 and 2 done; part 1 waits for a token

**Completed**
- Range: deterministic desert heightmap with dunes, Poly Haven CC0 rocks, barriers, barrels, ammo
  boxes, a stone fort backdrop, quiver trees, shrubs, stones; generated dry grass; anti-tiling
  terrain shader; LOD threshold per tier; model textures VRAM-compressed with mipmaps.
- Lighting: AgX tonemapping, aerial-perspective fog with sun scatter and a ground dust layer,
  teal/amber grade, softer shadows with a closer first split.
- Soldiers: Microsoft Rocketbox Military_Male_01 (MIT) with idle/walk/run/sprint/crouch mocap
  blended by speed and two-bone IK holding the rifle; flag patch removed from the texture.
- Tools: `tools/range_showcase.gd` (fixed views + Medium frame rate), `tools/soldier_preview.gd`,
  `tools/assets/fetch_polyhaven.py`. Before/after screenshots in `docs/screens/2026-10-21_visual/`.
- Before/after page for the owner: https://claude.ai/artifact/1JUmS7wwTkt6xoFy4nzF1S

**Test results**: unit `57 tests, 0 failed assertions`; network `27 checks, 0 failed` (after each
part). Frame rate on Medium (host window alone): 110–118 fps average with 30–80 ms stalls earlier in
the day; 32–39 fps in the last runs while a training script, a Colima VM and ZenDashboard were using
the CPU (CPU speed limit 62%). Video memory 276 MB -> 100 MB of textures after the import fix.

**Known defects**
- Weapon and FPS arms are still the code-built placeholder (Sketchfab token needed).
- Third-person rifle is a placeholder bar; no fire/recoil animation on the soldiers yet.
- A second window takes ~12 s to connect on a cold start (shader compilation); this is the reason
  for the queued loading-screen warm-up.
- The showcase close-up sometimes catches the other soldier before its yaw arrives.

**Manual steps for the owner**
- Send a Sketchfab API token (sketchfab.com/settings/password) to unlock the rifle and FPS arms.
- For a clean 60 fps check, stop the training script, Colima and ZenDashboard first.

**Next**: rifle + FPS arms from Sketchfab (CC-BY, credited), the same rifle on the soldiers;
then the queued fixes (fire-rate guard, capture-click shot, loading-screen warm-up + muzzle light,
real CC0 sounds) once the owner approves.

## 2026-10-21 — The town and its people

**Completed**: walled Najdi-style town map (`--wow-map=town`, menu "Host the town"): procedural
houses, wall with gates and towers, watchtower, market of 16 stalls with Poly Haven goods, well,
benches, desert outside. Server-simulated townspeople (14) with steering and activities (shop,
sit, talk in turns, look around, wait), Rocketbox civilians with per-person clips, speed-matched
walking, random phase; near people animate every frame (fix for the owner's "not smooth" report).
Server tells clients the map on connect (protocol 3).

**Test results**: unit `61 tests, 0 failed assertions` (town determinism, spawns, routes, a
3-minute townsfolk simulation: max acceleration within limits, everyone shops/sits/talks, rare
overlaps); network `27 checks, 0 failed`; a second window joined the town (connecting -> loading ->
connected). Frame rate on Medium with the training script and Unreal's ZenDashboard running (CPU
limit 62%): square 42–49 fps, street 84–90 fps; without townspeople the square ran 62 fps.

**Known defects**: civilians wear Rocketbox casual clothes (placeholder); townspeople cannot be
shot and do not block players; no house interiors; the sitting pose on benches is not yet checked
up close; frame rate in the square is below 60 under the current background load.

**Next**: reference images from the owner (places, people, clothing) to set the town's look and
traditional dress; Sketchfab token for the rifle and FPS arms; queued fixes.

## 2026-10-21 — Reference images and traditional dress

**Completed**: Wikimedia Commons references (95 images in `refs/`, sources in `refs/SOURCES.md`;
a second pass of file searches for Najdi mud-brick, Jeddah roshan, agal and bisht). Townspeople
now wear Gulf dress built in code (`scenes/range/garment.gd`): thobe with white ghutra or red
shemagh and agal, abaya with tarha; 9 Rocketbox avatars (4 new: 2 women, 2 men). Texture imports
fixed to VRAM compression with mipmaps. `tools/dress_preview.gd` renders the dressed avatars;
`tools/town_showcase.gd` keeps its window on top and also prints the render time per frame.

**Files**: scenes/range/garment.gd (new), soldier_model.gd (`dress`), townsfolk.gd (avatars,
`look()`), tests/unit/test_dress.gd (new), tools/dress_preview.gd (new),
tools/assets/fix_texture_imports.py (new), tools/refs/*, tools/town_showcase.gd, docs.
Screenshots: docs/screens/2026-10-21_dress/.

**Test results**: unit `64 tests, 0 failed assertions` (new: dress mesh bound to real bones,
robe to the feet, head cloth over the crown, same clothes everywhere); network `27 checks, 0
failed`. Town square on Medium (training script still running): 41–42 fps dressed vs 44 fps with
the casual clothes (A/B in the same session); street 73–87 fps.

**Known defects**: the robe skirt is skinned, not simulated: a trailing leg can show at the hem
at full stride; jacket lapels of some avatars still shape the thobe's chest; the ghutra's face
opening is square-cut; no bisht yet. The square stays below 60 fps on Medium under the current
background load (CPU render time ~18 ms with ~330 draw calls), a problem that predates the dress.

**Next**: bisht for elders; reduce draw calls in the square (merge market props) toward 60 fps;
the queued weapon fixes (fire-rate guard, capture-click shot, warm-up + muzzle light, CC0 sounds).

## 2026-10-22 — Bisht

**Completed**: about one man in four in the town wears a bisht over the thobe (black, dark brown,
camel or cream, chosen from the person's index so every client sees the same): an open cloak from
the shoulders to just above the thobe's hem, gold braid down both front edges and at the cuffs,
the head cloth lying over it. Built like the rest of the dress (`Garment`): the upper part is the
clothed body above the hips pushed further out with the front cut open (edge corners moved onto a
straight line), the lower part a skirt outside the robe's, fuller towards the hem, open at the
front. One extra surface per bisht wearer. Generated parts now keep only the vertices their
triangles use (the robe and bisht shells no longer carry the whole body's vertices).

**Files**: scenes/range/garment.gd, townsfolk.gd (`BISHTS`, `look()`), tests/unit/test_dress.gd,
tools/dress_preview.gd (bishts, back close-up), docs. Screenshots: docs/screens/2026-10-22_bisht/
(`dress_front_v1_cone.png` is the first try, whose skirt widened ring by ring).

**Test results**: unit `65 tests, 0 failed assertions` (new: bisht surface with gold braid from the
shoulders to above the hem; a few townsmen wear one); network `27 checks, 0 failed`. Town on
Medium (training script running): square 41.1 fps (CPU render 18.4 ms, 370 draw calls), street
64 fps; the square was 41–42 fps before the bisht.

**Known defects**: the lapels near the neck are still a little jagged (body triangles); the braid's
edge is soft (vertex colours); the bisht is skinned like the robe, so it does not swing on its own.
Earlier dress defects stand (trailing leg at full stride, jacket lapels under the thobe).

**Next**: reduce draw calls in the square (merge market props) toward 60 fps; Najdi house details
from the refs (triangular vents, tapered round towers); the queued weapon fixes.

## 2026-10-22 — Town square frame rate

**Completed**: profiling mode for the town (`--wow-town-profile`: hides people, props, building
chunks, shadows in turn; `--wow-town-hold` keeps the square on screen for an outside profiler).
Each dressed townsperson is one skinned surface drawn by `scenes/range/dressed.gdshader` (the
GPU driver submits work once per skinned surface). Buildings: 256k -> 190k triangles, 770k -> 379k
vertices (indexed, hidden faces skipped, no windows on shared walls), shadows cast by one
shadow-only surface per chunk. Market goods drawn as MultiMeshes. `tools/town_mesh_stats.gd`
prints the buildings' triangle budget.

**Files**: scenes/range/garment.gd, scenes/range/dressed.gdshader (new), scenes/maps/mesh_batch.gd,
najdi_house.gd, town_map.gd, tests/unit/test_dress.gd, tools/town_showcase.gd,
tools/town_mesh_stats.gd (new). Screenshots: docs/screens/2026-10-22_perf/.

**Test results**: unit `65 tests, 0 failed assertions`; network `27 checks, 0 failed`. Square on
Medium, same view, before -> after: draw calls 370 -> 154, render time 18.4 -> 11–12.8 ms per
frame, 41 -> 52 fps (street 64 -> 88 fps). The machine was under heavy load the whole time (training
script at 270% CPU, a virtual machine, ZenDashboard; load average 15–20 on 8 threads), so frame
rates swing by about 7 fps between identical runs: the profile reached 60 fps once in the square.

**Known defects**: the square is still below a steady 60 fps on Medium under this load; the
remaining cost is mostly the people's skinning (about 3–4 ms) and shadows (about 3 ms).

**Next**: measure again with the training script paused (owner's choice); Najdi house details from
the refs; the queued weapon fixes.

## 2026-10-22 — Round towers; bots that fight back (owner: "the game is still primitive, make it like Free Fire / Call of Duty / PUBG")

**Completed**
- Round tapered towers like Masmak at the wall corners, gates and the square (crenellated
  parapet, band, stone footing, loopholes); loopholes along the town wall.
- Bots (`scenes/range/bot_brain.gd`): server-run opponents with negative ids, fed one input frame
  per tick, so they move, aim, shoot, reload, die and respawn under the player rules and reach
  clients like players. Sight cone + clear line, hearing shots (45 m), reaction time, aim error
  that settles, bursts, recoil control, strafing, crouching at range, search of the last known
  position, a 2.5 s grace for freshly respawned players. Bots do not shoot each other.
  Range: 5 bots by default near the fort; town: none unless `--wow-bots=N`.
- HUD: red vignette shader at the screen edges on hits and a heartbeat below 40 HP, and an arc
  showing where the last hit came from. No blood puff in front of our own camera any more (it
  showed as red squares).
- `tools/fight_showcase.gd` (`--wow-fight-shots=<dir>`): a scripted fight with screenshots.

**Files**: scenes/range/bot_brain.gd (new), range.gd, range_hud.gd, net_player.gd, scenes/maps/*,
autoload/game_state.gd, tests/run_bot_tests.gd (new), tools/fight_showcase.gd (new).
Screenshots: docs/screens/2026-10-22_towers/, docs/screens/2026-10-22_bots/.

**Test results**: unit `65 tests, 0 failed assertions`; network `27 checks, 0 failed`; bots
`6 checks, 0 failed` (`godot --headless --path . --script res://tests/run_bot_tests.gd`: the bot
appears on the client, finds the player, hurts them, dies to the player's fire, respawns).
Scripted fight (a player standing in the open against 5 bots): 5 kills to 4 deaths in 24 s.

**Known defects**: bots vanish when killed (no death animation or ragdoll yet); they do not take
cover deliberately; sounds are still the synthesised placeholders; townspeople ignore gunfire.

**Next**: ragdoll deaths; real recorded weapon sounds (licensed); bots using cover; glow and
camera shake.

## 2026-10-22 — Ragdolls, cover, camera feel, townspeople flee gunfire

**Completed**
- Ragdoll deaths (`scenes/range/ragdoll.gd`): 11 physical bones on the Biped skeleton with cone
  joints; a killed soldier falls with its speed plus a push along the last bullet seen hitting it,
  drops its rifle as a separate body, and stands up again on respawn (clients only).
- Bots take cover: a spot where a crouched head is hidden from the player and a standing eye is
  not; they hide (and reload) and peek (and shoot) in turn, and look again when the player moves.
- Camera feel (local): step bob, landing dip, lean into strafes, 7% wider view sprinting, flinch
  when hit.
- Townspeople within 45 m of a shot run (3.4 m/s, run clip) to the street spot furthest from it
  by a way that does not lead back past it, then stand looking round for 12–20 s.

**Test results**: unit `66 tests, 0 failed assertions` (new: townsfolk run from gunfire: they
run faster than 2.5 m/s and most are further from the shot after 4 s); network `27 checks, 0
failed`; bots `6 checks, 0 failed`. Ragdoll checked with `tools/ragdoll_preview.gd` (screenshots in
docs/screens/2026-10-22_ragdoll/); a town fight with 3 bots empties the square.

**Known defects**: concrete barriers (0.8 m) are too low to hide a crouched bot, so cover is
mostly the boulders and walls; women run with the male run clip; sounds are still placeholders.

**Next**: licensed recorded weapon sounds (Freesound key from the owner); near-miss bullet
cracks; dust in the air and heat haze; muzzle light.

## 2026-10-22 — Air, muzzle light, weapon fixes

**Completed**
- `scenes/range/air_fx.gd`: dust motes round the camera and sand streams along the ground, on
  the deterministic Wind field (sand thickens in gusts).
- Muzzle flash lights the first-person hands and rifle (additive overlay while the flash lasts)
  and throws a short pool of light on the ground under every muzzle; both drawn once at spawn.
- The click that captures the mouse (or closes the pause panel) no longer fires a shot.
- Tests: tapping at any rhythm cannot beat 750 rpm; the test runner reports a test file that does
  not compile instead of hanging; the bot test fights on open ground and its kill check no
  longer depends on the bot's tactics (it failed 1 run in 3 after bots learned to take cover,
  and was committed once while failing; now 6 of 6 pass).

**Test results**: unit `67 tests, 0 failed assertions`; network `27 checks, 0 failed`; bots
`6 checks, 0 failed` (6 runs). Range on Medium with 5 bots and the dust: 75.8 fps average.

**Known defects**: no heat haze yet (reading the screen costs a full-screen copy on this GPU);
sounds are still the synthesised placeholders.

**Next**: licensed weapon sounds once the owner sends a Freesound key; heat haze on High only.

## 2026-10-22 — Heat haze, footsteps, near-miss cracks

**Completed**: heat haze over the far desert floor on High (`scenes/range/heat_haze.gd`, about
0.9 ms a frame: 89 -> 82 fps in one A/B run); footsteps for every player and bot (sand or stone
from the ground, by stride and stance, own voices); a crack and whiz when a shot passes within
2.5 m of our head. Sounds are still our synthesised placeholders (new recipes in
`tools/audio/make_weapon_sounds.py`).

**Test results**: unit `67 tests, 0 failed assertions`; network `27 checks, 0 failed`; bots
`6 checks, 0 failed`. Scripted fight: 199 steps, 28 near-miss cracks, 82 shots heard.

**Mobile (checked on this Mac)**: Java 17, Android Studio with SDK/NDK and Xcode are installed;
missing are the Godot 4.7.2 export templates, an export preset, and touch controls (input is
keyboard, mouse and gamepad only).

## 2026-10-22 — Recorded sounds (stage 4, part 1) and team deathmatch (stage 7)

**Completed**
- Gunshots are recordings from The Free Firearm Sound Library (CC0): a close take for our own
  and near shots, a far take beyond 45 m, one shot per clip (`tools/audio/import_firearm_sounds.py`).
  Footsteps are Kenney Impact Sounds (CC0). The synthesised shots and steps are removed. Sounds
  also load when a folder lists only `.import` files, as in an exported game.
- The first-person rifle pulls back and lowers when a wall is within reach (no more poking
  through walls).
- Team deathmatch, server-authoritative (`core/match/tdm_match.gd`, numbers in
  `data/modes/tdm.tres`): two teams of four, empty places filled with bots (who give their
  place to a joining player and take the place of one who leaves), 5 s warm-up, first to 30
  kills or 8 minutes, 10 s results then a new match. No friendly fire. Bots fight the other team
  (bots included) and hold still outside play. Team spawn areas at the two ends of the town; a
  respawn picks a free point furthest from the enemy.
- Match display (`scenes/range/match_hud.gd`): both scores and the clock, warm-up countdown, kill
  feed, scoreboard (Tab, and on the results screen: Victory / Defeat / Draw), a blue marker and
  name over each teammate. Bots are always named "BOT n". Arabic and English strings.
- Main menu: "Team match in the town (4 v 4)". Command line: `--wow-match=tdm`.
- Fixed on the way: a whole team spawned on one point (the camera ended up inside a teammate's
  head, `docs/screens/2026-10-22_tdm/warmup_before_spawn_fix.jpg`); the controls hint ran off
  the screen; the kill-feed arrow pointed the wrong way in Arabic.

**Files**: new `core/match/match_rules.gd`, `core/match/tdm_match.gd`, `data/modes/tdm.tres`,
`scenes/range/match_hud.gd`, `tests/unit/test_tdm.gd`, `tests/unit/test_audio.gd`,
`tests/run_match_tests.gd`, `tools/match_showcase.gd`; changed `scenes/range/range.gd`
(protocol 6), `range_hud.gd`, `range_fx.gd`, `viewmodel.gd`, `main_menu.gd`,
`core/input_setup.gd`, `autoload/game_state.gd`, `localization/strings.csv`.

**Test results**: unit `76 tests, 0 failed assertions`; network `NET TEST PASS`; bots
`BOT TEST PASS`; movement `MOVEMENT TEST PASS`; match `18 checks, 0 failed` (two clients and a
server over ENet: 4 v 4, spawn points clear on both maps, no friendly fire, score and kill feed
reach the clients, score limit ends the match, restart, a bot fills a leaver's place).
Windowed match in the town played by bots (`--wow-match-shots`): kills and headshots on both
teams, 3-3 draw when the time was cut; screenshots in `docs/screens/2026-10-22_tdm/`.

**Known defects**: both teams wear the same uniform (only the teammate marker tells them
apart); frame rate in the windowed match was 19-46 fps with the Mac heavily loaded (load
average 90-270, swap 8 of 9 GB), not a valid measurement; the exit texture leak (F8) remains;
no listening test of the new sounds by a person yet.

**Owner can check**: main menu, Online Range, "Team match in the town (4 v 4)"; Tab shows the
scoreboard.

**Next**: team uniforms (a colour on the soldier per team); finish stage 4 (sidearm and weapon
switching); then stage 5 (the souq with buildings you can enter).

## 2026-10-23 — Team uniforms (stage 7)

Completed:
- Each team wears its own camo: team 0 desert, team 1 woodland. `tools/team_camo.py` recolours
  the soldier's grey digital camo (body, helmet, equipment) through a gradient map on brightness,
  so the print, folds and weave stay; skin, tan and red parts keep their colour. Import settings
  copied from the originals (VRAM compressed, mipmaps).
- `SoldierModel.team` / `set_team()` swap the albedo of the uniform materials; `NetPlayer.set_team()`;
  every frame the range gives each player the team from the match roster (cheap: no-op when unchanged).
- `tools/soldier_preview.gd` takes a 4th argument `teams` (e.g. `-1,0,1`) for a line-up.
- Fixed a format bug in `tests/unit/test_dress.gd:91` (array passed to `%` raised an engine error).

Files: tools/team_camo.py (new), assets/characters/military_male_01/*_albedo_team{0,1}.jpg (+ .import),
scenes/range/{soldier_model,net_player,range}.gd, tests/unit/test_tdm.gd, tests/run_match_tests.gd,
tools/soldier_preview.gd, tests/unit/test_dress.gd, docs/ASSETS.md.

Results:
- Unit: `77 tests, 0 failed assertions` (new `test_team_uniforms`: a texture per team, team 0 warm, team 1 green).
- Match: `19 checks, 0 failed`, `MATCH TEST PASS` (new: client A dresses all 8 soldiers in their team's uniform).
- Windowed town match: teammates seen in desert camo (`docs/screens/2026-10-23_uniforms/match_teammate_desert.jpg`);
  line-up of all three looks in `lineup_front.jpg` / `lineup_back.jpg`.

Known defects:
- No enemy came into view in the windowed match, so the woodland camo is seen only in the line-up.
- Team 1 boots turn olive too (their tan is grey enough to be recoloured). Acceptable for now.
- (fixed below) Aiming down sights at a wall swung the sight into the bottom-left of the view.
- Exit texture leak (F8) still there.

### Same day — No aiming into a wall

- Aiming down sights within reach of a wall drew the sight huge in the bottom-left quarter of the
  view (`docs/screens/2026-10-23_uniforms/wall_ads_before.jpg`, also seen in a match:
  `match_wall_ads_before.jpg`). The viewmodel now fades the aim out as the wall gets closer, so the
  rifle takes the pulled-back hip pose (`wall_ads_after.jpg`); the crosshair and the zoom follow
  what is drawn (`Viewmodel.aim_shown`), so the player still has an aim point. Presentation only:
  the server's ADS spread is unchanged. Aiming in the open is unchanged (compared side by side).
- `tools/range_showcase.gd` adds `wall_hip` / `wall_ads` views half a metre from a wide wall (none
  is near enough on the range map; use `--wow-map=town`). The wall_close view is now seen by eye.
- Tests: unit 77/0 failed, NET 27/0, MATCH 19/0, BOT 6/0, MOVEMENT 14/0, all PASS.

## 2026-10-23 — Pistol and weapon switching (stage 4, part 2), branch stage-4-pistol

Completed:
- `Loadout` (core/net/loadout.gd): every player carries the rifle (slot 0) and a pistol (slot 1).
  The input carries the wanted slot as a level bit (`NetInput.SECONDARY`), so a lost or replayed
  frame cannot switch twice. Switching takes the new weapon's `equip_time` (rifle 0.6 s, pistol
  0.35 s): no shot, aim or reload until it is up; a reload in progress is abandoned, each weapon
  keeps its own ammo; a trigger held through the draw does not fire a semi-automatic.
- `WeaponData.automatic` and `equip_time`; `data/weapons/pistol.tres` (semi-automatic, 15 rounds,
  21 damage, falloff 15-40 m). Snapshot carries the loadout; protocol 7. Remote shots play the
  shooter's weapon sound (the slot travels with the shot effect).
- Controls: 1 rifle, 2 pistol, mouse wheel or pad Y swaps; a swap button on the touch layout;
  hint updated (EN/AR). The HUD shows the name of the weapon in the hands.
- First person: per-weapon kits in the viewmodel (pose, hands, magazine, flash); two-handed pistol
  grip; the weapon comes up from below while it is drawn. Third person: the soldier holds the
  pistol out in both hands and drops it when killed.
- Pistol model: `scenes/range/pistol_model.gd`, our own placeholder built from boxes (steel slide,
  serrations, three-dot sights, stippled polymer grip, magazine). A licensed model needs a download,
  which needs the owner's approval.
- Fixed a flaky bot test: when the bot killed the player first, the player respawned behind cover
  and could not fire back in time (failed 1 run of 3, then 3 of 3 passed after the fix).

Results:
- Unit `79 tests, 0 failed` (new: pistol semi-automatic; switching rules and the loadout's trip to clients).
- NET `33 checks, 0 failed` (new: switch reaches the server, B sees A's pistol, a held trigger fires
  once for 21 HP, A's prediction agrees on the pistol's ammo, back to the rifle).
- MATCH 19/0, BOT 6/0 (x3), MOVEMENT 14/0: PASS.
- Screens: `docs/screens/2026-10-23_pistol/` (weapon_hip = rifle before, pistol_draw, pistol_hip,
  pistol_ads, hands_on_pistol_side, soldier_pistol_side).

Known defects / next:
- Bots always use the rifle. The pistol has no own reload animation (the rifle's magazine drop is reused).
- Next: a licensed pistol model (needs a download approval), then shotgun / sniper / grenades.

## 2026-10-23 — Frag grenades (stage 4, part 3), branch stage-4-pistol

Completed:
- `GrenadeSim` (core/net/grenade_sim.gd): a ball under gravity that bounces off the static world
  (restitution, surface friction), rolls to a stop and explodes when its 3.5 s fuse runs out.
  Damage 150 within 1.2 m falling to 0 at 7 m, only with a clear line from the blast.
- Loadout: 2 grenades per life. Hold G (pad LB, touch button) to pull the pin and cook it; let go
  to throw. Held for the whole fuse it goes off in the hand. While cooking and 0.45 s after the
  throw the weapon cannot fire or aim (it drops out of the way in first person).
- Server-authoritative: the server spawns the grenade, steps it, decides the blast and the damage
  (same team rules as bullets, your own grenade hurts you, kills score and reach the kill feed).
  Clients get the throw (`_rpc_grenade`) and draw their own copy, then the blast (`_rpc_explode`)
  at the server's point. Protocol 7 (unchanged number, same branch).
- Effects: flash, fireball, a dust cloud that rises and thins, dust rolling out on the ground, grit,
  a scorch mark fading over 30 s, the ground lit, view shake by distance, the red hurt edge when
  close. Sounds synthesised by `tools/audio/make_explosion_sounds.py` (our own): explosion close and
  far, two bounce knocks, pin pull. HUD: grenades left next to the reserve ammo.
- Bug found in the pictures and fixed: a particle system drawn for the first time on this renderer
  shows as a black disc for a frame (`docs/screens/2026-10-23_grenade/black_disc_before.jpg`). Blast
  particles are now built once, reused, and drawn tiny at spawn (`grenade_blast_f2.jpg` after).
- `tools/explosion_preview.gd`: a blast alone on flat sand, frame by frame.

Results:
- Unit `81 tests, 0 failed` (new: cooking/throwing rules; flight, bounce, rest and blast falloff).
- NET `37 checks, 0 failed` (new: a real throw from A reaches both clients, goes off on the server and
  B, the blast hurts B and A gets the hit marker, B's client shows the same health).
- MATCH `20 checks, 0 failed` (new: a grenade spares the teammate and hurts the enemy).
- BOT 6/0, MOVEMENT 14/0.

Known defects / next:
- Nobody has listened to the synthesised explosion yet (owner).
- The thrower sees the grenade leave after one round trip (no client-side prediction of the throw).
- (done below) grenade warning; (done below) bots throw grenades; no third-person throw animation.

### Same day — Grenade warning

- A live grenade within its blast reach (8.5 m) shows a grenade icon on it or, when it is behind
  or off screen, on a ring round the crosshair with an arrow its way; redder and pulsing faster the
  closer it is (`range_hud.gd`). Screens: `docs/screens/2026-10-23_grenade/grenade_warning.jpg` and
  `grenade_warning_behind.jpg` (the showcase drops one at the player's feet and turns round).
- Tests: unit 81/0, NET 37/0, MATCH 20/0, BOT 6/0, MOVEMENT 14/0, all PASS.

### Same day — Bots use grenades

- A bot fighting a player who has stayed out of sight for 1 s, 8-32 m away, lobs a grenade at
  where it last saw them (at most every 9-16 s, two per life). `GrenadeSim.aim_to_land` solves the
  throw angle (low arc, or the high arc to lob over cover when the low one's flight is blocked:
  checked along `GrenadeSim.flight_points`); the cook is set so it goes off soon after landing; a
  little aim error grows with distance. The throw goes through the same input (hold, release).
- Bots run from any live grenade within 7.5 m (the server hands them the grenades' positions).
- Throw speed raised 16 -> 18 m/s (about 33 m at most, a trained thrower): in a bot match the fights
  were mostly 30-35 m apart and no grenade was ever thrown (counted the reasons with temporary
  counters, since removed). After: 2 grenades in about 30 s of a 4v4 bot match.
- Fixed the bot test's own weakness: the player held the trigger down and the climbing recoil sent
  every shot after the third over the bot; it now fires in short bursts.
- Tests: unit 82/0 (new: the solver lands the grenade within 1 m at 8, 15 and 24 m; the high arc
  clears 6 m and comes down on target), BOT 9/0 three runs in a row (new: a player behind a wall
  gets a grenade, it goes off 0.6-1.3 m from them; a bot runs from a grenade beside it, 8 m in
  1.6 s), NET 37/0, MATCH 20/0, MOVEMENT 14/0.
- Not in pictures: the match screenshots are taken on a timer and none caught a bot grenade.

## 2026-10-23 — Primary weapon choice and the marksman rifle (stage 4, part 4)

Completed:
- Weapon catalog in the range (`WEAPONS`: rifle, pistol, marksman rifle). `Loadout` keeps one
  WeaponSim per catalog entry; the primary is chosen (`choose_primary`), taken at the next respawn,
  or at once within 6 s of a spawn (picking a kit at the start point). Only the two carried weapons
  and the primary's index travel in snapshots. Shot effects carry the catalog index.
- Choosing: B (pad d-pad up) cycles the primary; the pause panel has a button per primary (touch);
  the HUD says "Next life: ..." or names the weapon when it changed at once. Client -> server RPC
  `_rpc_choose`, validated. One bot in four carries the marksman rifle.
- Marksman rifle (`data/weapons/dmr.tres`): semi-automatic, 10 rounds, 52 damage (two body shots
  to 80 m), head x2.4 (one head shot to 150 m), poor from the hip, 0.3 zoom. Plays the rifle
  recording lower (`WeaponData.sound`, `sound_pitch`). Same rifle model with a scope built from
  cylinders (tube, objective bell, eyepiece, turrets, rings, lenses: `Viewmodel.build_scope`), in
  first and third person, the red dot hidden.
- Scope view (`range_hud.gd`): aiming fills the screen with the scope's circle (black outside, a
  soft rim, fine cross with heavy posts and range dots); the rifle model hides.

Results:
- Unit `84 tests, 0 failed` (new: marksman rifle numbers and sound; choosing the primary, the
  pistol refused, change at respawn, the trip to clients).
- NET `40 checks, 0 failed` (new: A's choice reaches the server; after a respawn A holds it on the
  server, A and B; chosen again just after a respawn, it changes at once).
- MATCH 20/0, BOT 9/0, MOVEMENT 14/0.
- Screens: `docs/screens/2026-10-23_dmr/` (weapon_hip = rifle, dmr_hip, dmr_scope, scope_side).

Known defects / next:
- The controls hint is drawn over the scope view. The scope does not sway with breathing yet.
- Shotgun next (pellets), then stage 5.

## 2026-10-23 — Pump shotgun (stage 4, part 5)

Completed:
- `WeaponData.pellets`, `pellet_spread`, `reload_per_round`. WeaponSim fires `pellets` seeded aims
  per shot (the same on server and client); a shell tube loads a round per `reload_time` and the
  trigger stops the loading. Results carry "fired" and "pellets" per tick.
- Shotgun (`data/weapons/shotgun.tres`, catalog entry 3): 8 pellets x 14 damage within 3.2
  degrees, falloff 6-22 m, 6 shells, a pump between shots (75 rpm), shells loaded one at a time.
- Server: the pellets of one shot give one hit marker, and only the first carries the sound and
  flash to the other players (`_server_shot(..., loud, notify)` returns the hit).
- Model `scenes/range/shotgun_model.gd` (our own, boxes and cylinders): receiver, barrel over the
  shell tube, grooved pump that slides back and forward after each shot (the left hand with it),
  grip, stock (not drawn when aiming: it is against the cheek), brass bead on a post, a red shell
  in the hand while loading. In first and third person. Pump and shell-in sounds synthesised
  (`tools/audio/make_explosion_sounds.py`); the shot is the rifle recording played at 0.68.
- Looked at and fixed in the pictures: the first stock was a plank and the metal so dark that the
  gun read as a black block (`first_try_hip.jpg`); the pump sat beyond the left hand's reach; the
  stock filled the view when aiming; the bead sat below the line of sight.

Results:
- Unit `85 tests, 0 failed` (new: eight pellets per press, spread, no refire without a new press,
  damage close and far, a shell per half second, the trigger stops the loading).
- NET `41 checks, 0 failed` (new: a blast at B from 5 m gives one hit marker and takes B to 0).
- MATCH 20/0, BOT 9/0, MOVEMENT 14/0.
- Screens: `docs/screens/2026-10-23_shotgun/`.

Known defects / next:
- The pistol and shotgun are our own box models: a licensed model of each needs a download, which
  needs the owner's approval. When aiming the shotgun, the right glove covers part of the lower view.
- Stage 4's list is done (pistol, switching, grenades, marksman rifle, shotgun). Next: stage 5, the
  souq with enterable buildings.

## 2026-10-23 — Stage 5 begins: houses you can walk into (branch stage-5-souq)

Completed:
- `NajdiHouse` open houses (one floor): 0.4 m walls round one room, a 1.15 x 2.25 m doorway with
  the plank door standing open inside, a packed-earth floor, a ceiling of palm-trunk beams across
  the short span with a frond mat over them, and the flat roof still walkable (stairs and parapet
  as before). Footing and cornice run round the outside only. Collision and drawing share the
  pieces (`_shell_pieces`).
- Half of the one-floor houses are open, chosen from their place (not the random stream), so the
  rest of the town and every spawn point are unchanged: 29 open houses. `TownMap.open_houses` lists them.
- Light inside: this renderer traces no bounce light, so a room lit only through its door was
  black (`docs/screens/2026-10-23_houses/inside_unlit_before.jpg`). Inside faces are marked by vertex
  alpha 0: `building.gdshader` lightens the plaster a little (lime-washed) and adds a bounce share of
  its own colour; floor, beams and door use copies of their materials with the same bounce
  (`NajdiHouse.lit_inside`). First try glowed (`inside_glow_mistake.jpg`): Godot's default emission
  operator adds the texture at full strength; it now multiplies.
- `tools/town_showcase.gd`: house_door, house_inside, house_inside_out views (`--wow-town-houses`
  for only these).

Results:
- Unit `86 tests, 0 failed` (new `test_houses_can_be_entered`: for every open house a body fits
  from the street through the doorway into the room at three heights, the walls and lintel are
  solid, the roof is a floor to stand on).
- NET 41/0, MATCH 20/0 (spawn points still clear), BOT 9/0, MOVEMENT 14/0.

Next: windows as real openings with light falling in, furniture (rugs, cushions, coffee things),
two-storey houses with an inside stair, and the covered souq street.

### Same day — Windows and a majlis in the open houses

- Open houses' windows are real openings (0.75 x 0.9 m, sill at 1.2 m) with a wooden frame outside
  and a lattice in the middle of the wall: light comes in and bullets and sight pass. The walls
  are cut round the doorway and the windows by one routine (`NajdiHouse._cut`), shared by
  collision and drawing; window reveals and lintels show their faces.
- A majlis along the back wall: red floor cushions and back rests with woven sadu bands (white,
  black, white), dark bolsters at the ends, and a rug with a border, a gold band and a medallion.
  Cloth uses `cloth.gdshader` (vertex colour, a fine weave, the room's bounce light). The seating
  has a collision block.
- Test: every window of every open house is open in the middle and solid under the sill.
- Tests: unit 86/0, NET 41/0, MATCH 20/0, BOT 9/0, MOVEMENT 14/0.
- Screens: `docs/screens/2026-10-23_houses/*_windows_majlis.jpg` (before: the same views without).

### Same day — The covered souq

- The east street from the square's edge (x 20-44 m) is a covered souq (`TownMap._souq`): wooden
  posts every 4 m along both sides, beams, a roof of palm-frond mats 1.25 m wide with 0.25 m gaps
  (bars of sun on the ground in the shade), lanterns hanging from the beams every 6 m, and goods
  along the house fronts clear of every door: sacks, low tables of pots and jugs, rolled rugs and
  rugs hung on the walls. Posts, displays and the roof collide (the roof stops bullets and
  grenades and can be walked on from the house roofs). Its own random stream: the rest of the
  town, its spawn points and the open houses are unchanged. `TownMap.doors` records every door.
- First look misread: the mats were there but dark from below; the "beams" in the picture were
  the mats (checked by drawing them green for one run).
- Test `test_covered_souq`: roofed along its length, the way down the middle clear at three
  heights and three lines, posts along the sides.
- Tests: unit 87/0, NET 41/0, MATCH 20/0, BOT 9/0, MOVEMENT 14/0.
- Screens: `docs/screens/2026-10-23_souq/` (*_before = the same views without the souq).

### Same day — Two-floor houses with a stair inside

- Two-floor houses can be open too (45 open houses now, 29 of them one floor as before): a slab
  between the floors with an opening over a stair inside along the left wall (one smooth ramp to
  walk on, blocks under it, solid plaster steps drawn), a rail on posts round the opening's open
  sides, packed earth upstairs, a beam ceiling on each floor (the lower one's beams stop at the
  opening). Windows on both floors; walls are cut round stacked windows by columns (`_cut`). A
  two-floor house is opened only where its door leaves the way in clear of the stair (a narrow
  house at the town's edge had its door in line with it; the test caught it).
- Tests: town test checks the upper floor solid away from the opening and the room above it free,
  windows on each floor, at least 6 two-floor open houses. Movement test (real physics): a player
  walks in through the doorway, up the stair to the upper floor (y 3.30) and about up there, and
  the rail stops one walking at the opening.
- Results: unit 87/0, NET 41/0, MATCH 20/0, BOT 9/0, MOVEMENT 18/0.
- Screens: `docs/screens/2026-10-23_houses/two_floor_stair.jpg`, `two_floor_upstairs.jpg`.
- Not used: weapon videos from a Facebook page the owner linked (no clear licence, and footage is
  not a game asset); usable only as a look reference.

## 2026-10-23 — Stage 6: audio buses and ambience (branch stage-6-audio)

Completed:
- `AudioSetup` (core/audio_setup.gd), made at startup by Settings: buses SFX (room reverb, dry
  outdoors), Ambience (low-pass), UI (out of the room), and a hard limiter on Master.
  `set_enclosure(0..1)` opens the reverb and closes the ambience low-pass.
- Settings: separate volumes for weapons/effects and for ambience (sliders in the settings panel,
  saved; EN/AR strings). Range sounds go to SFX; hit markers and kill confirms to UI.
- Ambience (`scenes/range/ambience.gd`): wind everywhere (quieter inside), a crowd at the covered
  souq and at the market square (3D sources), and the listener's spot classed four times a second:
  open, covered (a roof, open sides) or inside (a roof and walls round: 7 of 8 directions, rays at
  two heights so windows and doorways are not taken for gaps). Seen in the town: by a house door
  open, every spot inside an open house (by the door, middle, by the stair, upstairs) inside,
  under the souq roof covered, at its entrance open. First try said "covered" in big rooms and by
  the door (rays too short, and they escaped through windows and doorways): fixed and tested.
- Sounds synthesised (our own, `tools/audio/make_ambience.py`): a 24 s wind loop (gusts, brighter
  when strong, a whistle on the strongest, a rumble under) and a 20 s market crowd (12 voices in
  syllables through moving vowel formants, pauses, distance and a little room). Both loop without a
  seam (checked: the step across the loop point is smaller than the 99.9th percentile step).

Results:
- Unit `89 tests, 0 failed` (new: buses and effects, enclosure on/off, ensure() idempotent; the
  ambience loops loop over their whole length).
- MOVEMENT `23 checks, 0 failed` (new: inside a house, just inside the door, upstairs: inside; under
  a roof on posts: covered; open field: open). NET 41/0, MATCH 20/0, BOT 9/0.
- No pictures for this step (it is sound); nobody has listened yet: the owner should.

Known: the crowd is synthesised and may sound artificial; a recorded CC0 souq ambience would be
better (needs a download approval).

## 2026-10-23 — Stage 8: compass and minimap (branch stage-8-hud)

Completed:
- Compass strip across the top (`hud_compass.gd`): the heading in the middle, ticks every 5
  degrees, numbers every 15 (Arabic-Indic digits in Arabic), the eight winds named (EN/AR), fading
  to the ends, the heading under a marker. The match score and kill feed moved down under it.
- Minimap (`hud_minimap.gd`), 190 px for 55 m round the player, turned so the view points up. Its
  image is made from the world by rays straight down over the whole map (0.6 m a pixel, 12 rows a
  frame: no hitch), shaded ground / low things / roofs by height with dark outlines where the
  height jumps. Marks: the player's arrow, teammates blue, enemies red for 2.5 s after their
  gunfire is heard (`range.shot_seen`), live grenades. Works on any map (made from collision).
- Found in the pictures: in Arabic the kill feed (end side, mirrored) sat over the minimap
  (`feed_over_minimap_before.jpg`); the minimap now takes the start side under the status line,
  across from the feed.

Results:
- Unit `91 tests, 0 failed` (new test_hud: headings N/E/S/W; minimap north up, east right, scale; roofs lighter).
- NET 41/0, MATCH 20/0, BOT 9/0, MOVEMENT 23/0.
- Screens: `docs/screens/2026-10-23_hud/` (before: `docs/screens/2026-10-22_tdm/` without them).

## 2026-10-23 — Stage 10: Android build runs (branch stage-10-android)

Completed:
- Export preset `Android` (arm64-v8a + x86_64, debug-signed, landscape, internet permissions),
  mobile texture import (ETC2/ASTC: all textures reimported), an app icon (`icon.png`, our own:
  a Najdi watchtower at sunset). How to build and install: `docs/ANDROID.md`.
- Godot's editor settings had no Java path for Android export: set to the JDK 17 here (backup of
  the old file kept in the session scratchpad).
- Built `builds/android/world_of_warriors.apk` (404 MB, not in git). `aapt2`: package
  org.worldofwarriors.testbed 0.1.0, target SDK 36, permissions INTERNET / ACCESS_NETWORK_STATE /
  ACCESS_WIFI_STATE, native code arm64-v8a and x86_64; `apksigner`: signed (Android Debug).
- Run in the Android emulator (API 36.1, x86_64, SwiftShader): the main menu came up in landscape
  (OpenGL ES 3.1 through ANGLE), the online range menu, and a 4v4 town team match: HUD, compass,
  minimap, touch controls, teammate markers, the warm-up countdown.
  Screens: `docs/screens/2026-10-23_android/`.
- Bug found on the emulator and fixed: a large dark smoke patch over the view at the start of a
  match (`town_smoke_bug_before.jpg`). The warm-up draws the blast particles tiny, then gave them
  their full size back after three frames; living particles take the new size at once, and on a
  slow device three frames are seconds, so the warm-up smoke (4 s) grew in front of the camera.
  The size now comes back by time, after the longest particle has died (`town_after.jpg`).

Results:
- Unit 91/0, NET 41/0, MATCH 20/0, BOT 9/0, MOVEMENT 23/0.
- The emulator draws in software: 1 frame a second there says nothing about a real phone.

Known / next:
- 404 MB is large for phones: 2K textures and three 2K HDR skies (8 MB each) go in; a mobile
  texture size limit and dropping unused skies would cut it a lot.
- First 3D frame on the emulator took about 3 minutes (shader compilation in software); on a real
  GPU it is seconds, but a shader warm-up at the menu would hide it.
- Not tried on a real phone yet (owner).

### Same day — A smaller Android build

- APK 404 MB -> 323 MB (phone build, arm64 only) / 352 MB (emulator build, + x86_64). Where the
  space was: 2K textures and skies 70 MB, the x86_64 engine 81 MB (only the emulator needs it),
  character and weapon textures 46 MB, models 25 MB.
- `tools/make_mobile_textures.py`: a 1K copy of every 2K texture and sky (14 files; skies read and
  written as Radiance HDR by our own code, mean brightness kept: 1.4373 -> 1.4327), import settings
  copied from the 2K files (compressed, normal maps as normal maps). `MobileRes.pick` loads the 1K
  copy on phones at every place a 2K file is loaded (terrain, building plaster, PBR walls, skies);
  both Android presets leave the 2K files out (checked: none in the phone APK).
- Run on the emulator with the 1K build: the town loaded with no resource errors in the log (only
  "Failed to load cached shader, recompiling"). No picture: the Mac was at load average 200+ and
  the emulator's own system stopped responding.
- Tests: unit 93/0 (new test_mobile: every 2K file has a 1K copy; MobileRes picks it on mobile only).
- Next for size: character and weapon textures (46 MB) and models.

## 2026-10-23 — Weapons off the ground (branch stage-11-actions, owner's request)

Completed:
- The dead drop their primary weapon with what it had in it (server: `_drop_pickup`); it falls
  from the hands to the ground (in the dying soldier's hands it is hidden, not dropped twice).
  Weapons lie 90 s, at most 20 (the oldest goes first); late joiners are told of those lying.
- F (pad X, a hand button on the touch layout) next to one: the server swaps it for the primary
  carried (`Loadout.take`: into the hands with its ammo, drawn with its equip time), and the old
  primary is left in its place. A respawn hands back the chosen kit (`Loadout.class_primary`).
  The HUD says "F  Pick up: <weapon>" when one is in reach. NetInput.USE (pressed: the server
  acts on the press). Hint updated (EN/AR).
- Tests: unit 94/0 (new: take: into the hands with its ammo, old one handed back, kit back on
  respawn); NET 47/0 (new: B's weapon lies on the ground for everyone; a marksman rifle at A's
  feet: A's client shows it in reach, F takes it with its 7 + 20 rounds, A's client holds it, A's
  rifle is left in its place and B sees the swap, a respawn hands back the kit); MATCH 20/0,
  BOT 9/0, MOVEMENT 23/0.
- Screens: `docs/screens/2026-10-23_actions/pickup_ground.jpg`, `pickup_taken.jpg`.

Next (owner's request): jumping through windows, then more moves.

### Same day — Diving through windows (owner's request)

- Jumping at a window (`NetPlayer._try_window`, tried when the vault does not apply): a wall at
  knee height ahead, an opening at chest height, a sill 0.7-1.4 m up with at least 0.7 m over it,
  and ground to land on beyond: a dive through it in 0.75 s, the body level (prone stance, low
  eye: the camera stays inside the opening), arched over the sill, landing as far past the wall
  as it started before it. Same rules on the server and in prediction; the snapshot carries the
  arc (vault [left, from, to, peak, dive]); the weapon is held out of the way meanwhile.
- Tests (movement, real physics, a two-floor open house): a ground-floor window at the back; a
  jump at it dives through, body level, and lands inside; out again from inside; a jump at a plain
  wall is not a dive. MOVEMENT 28/0, unit 94/0, NET 47/0, MATCH 20/0, BOT 9/0.
- Seen in the town: run and jump at a front window of an open house -> inside
  (`docs/screens/2026-10-23_actions/window_dive.jpg`, `window_landed.jpg`).

### Same day — Climbing higher walls

- The vault reaches up to 2.2 m (`FpsMovement.CLIMB_MAX`): above 1.35 m a jump catches the edge
  with the hands and pulls up onto it in 0.85 s (`CLIMB_TIME`), the weapon held away. A 2.4 m
  wall still cannot be climbed; house roofs (3.3 m) neither. The snapshot carries the length of
  the move (vault [..., total]).
- Test (movement, real physics): a 1.9 m wall is climbed by the hands, slower (0.85 s, ends on
  top at 1.90 m); the 1 m crate is still a quick vault; the 2.4 m wall is not climbed.
- Tests: MOVEMENT 29/0, unit 94/0, NET 47/0, MATCH 20/0, BOT 9/0.
- No picture: the town has nothing between 1.35 and 2.2 m high to climb yet (low walls round the
  houses' yards would give this a use).

### Same day — F8 fixed: the texture leak at exit

- `tools/leak_probe.gd` builds one thing (grass, town, range map, sky, a plain sky with or without
  radiance 128 / a panorama, the environment file alone), draws it, frees it and quits. Grass,
  town and range map alone did not leak; the time-of-day sky did (the same two 87,380-byte
  textures: 128 px radiance maps with mipmaps); a plain sky did not, with radiance 128 and a
  panorama together neither, and switching fog, glow, colour correction, sky lighting or the sun
  off one at a time did not help. The cause: the environment was a `duplicate(true)` of the
  cached `main_env.tres`, and that cached copy lived on past the renderer at exit.
- Fix: `TimeOfDay.environment` loads a fresh, uncached copy (`CACHE_MODE_IGNORE_DEEP`). The probe,
  a full 4v4 town match and the range showcase now quit with no leak lines.
- Tests: unit 94/0, MATCH 20/0, BOT 9/0, MOVEMENT 29/0; NET failed one check once under load
  (load average 200+ earlier; the failing check was not captured) and then passed 47/0 twice in a row.

### Same day — Walled yards behind the houses

- 39 houses have a walled yard behind them (`NajdiHouse.yard`, three in five where there is room,
  chosen from the place): side and back walls 1.9 m high (climbed by the hands: between VAULT_MAX
  and CLIMB_MAX), a 1.2 m gate in the back wall with its door standing open, a stone footing and a
  coping, in the house's own plaster tint (`NajdiHouse.tint_at`). The alley behind keeps 3 m:
  the next row's doors open onto it. `TownMap.yards` lists them.
- Test `test_yards`: every yard has walls 1.9 m high (solid at 1 m, free above), an open gate, a
  clear inside and alley behind; yard walls are climbed, not vaulted.
- Tests: unit 95/0, NET 47/0, MATCH 20/0 (spawn points still clear), BOT 9/0, MOVEMENT 29/0.
- Screens: `docs/screens/2026-10-23_houses/yard_gate.jpg`, `yard_inside.jpg`.

### Same day — The occasional network test failure, found and fixed

- Six runs in a row caught it twice: "A's client shows the weapon on the ground, in reach", both
  times when the shotgun blast had left B alive (16 and 2 HP: the pellets are random). With the
  failure message extended: the client still listed an old weapon (B's rifle from the earlier
  kill) and not the new one. The test waited for "one weapon on the ground" on each client; with
  B alive there was exactly one old one, so the wait ended before the removal and the new drop
  arrived. A test race, not a game fault: it now waits for the marksman rifle itself.
- After the fix: six runs in a row, 47/0 each, one of them with B left alive (16 HP).

### Same day — Doors that open and shut

- Every open house has a real door (`TownMap._add_door`): a plank leaf with an iron ring on a hinge
  in the middle of the wall, with collision on layer 1 (a shut door stops people, bullets and
  sight), open at first. F (USE) by a doorway, when no weapon is in reach, opens or shuts it on
  the server (`_server_use_door`), not shutting it on anyone in the doorway; `_rpc_door` tells
  everyone and late joiners get the doors shut so far. Collision moves at once, the leaf swings
  in 0.35 s. HUD: "F  Open the door" / "F  Shut the door" (EN/AR). The old fixed open leaf is gone.
- The match test now plays in the town (the match map; the range's spawn points are still
  checked): F by a door shuts it on the server and for the other player, F again opens it, and it
  does not shut on someone standing in the doorway. Unit test_doors: every open house has a door;
  open the doorway is clear, shut the leaf fills it, open again clear.
- Tests: unit 96/0, MATCH 23/0, NET 47/0, BOT 9/0, MOVEMENT 29/0.
- Screens: `docs/screens/2026-10-23_actions/door_open.jpg`, `door_shut.jpg`.

### Same day — Other players see the moves (third-person arms)

- `SoldierModel.set_action`: the arms leave the weapon for a move, by IK on the hand targets:
  "cook" (the right hand drawn back behind the head with a grenade), "throw" (over and forward),
  "climb" (both hands up on the ledge, the weapon hanging muzzle down). `NetPlayer` picks the move
  from the loadout (cook, throw recovery) and the vault (a climb longer than a vault), blended in
  and out; remote players now also take the climb/dive state from the snapshot. The dive already
  shows as the body lying level (prone stance).
- Seen in `tools/soldier_preview.gd` (new 6th argument: the move):
  `docs/screens/2026-10-23_actions/third_person_cook_throw_climb.jpg`.
- Tests: unit 96/0, NET 47/0, MATCH 23/0, BOT 9/0, MOVEMENT 29/0.
- Not yet: a grenade drawn in the hand of the third-person model.

### Same day — The grenade in the third-person hand

- While a grenade is cooked, the third-person model now holds it: a `GrenadeModel` on the right
  hand's IK target, in the fist (it shows from 30% into the cook pose and leaves with the throw).
  Before/after: `docs/screens/2026-10-23_actions/third_person_grenade_before_after.jpg` (first
  placement floated under the wrist, then moved into the fist).
- Tests: unit 96/0, MATCH 23/0, BOT 9/0, MOVEMENT 29/0. NET: one run failed 1 of 47 (the check
  was not captured, host load ~27), the next three passed 47/0. A logged series of runs is going
  to catch which check it is.

### Same day — Bots open shut doors; the rare prediction failure

- The rare NET failure caught (1 run in 8): "client prediction agrees with the server while
  moving". Ten more runs with the stats printed: all 47/0, correction 0.000-0.001 m, no input lost
  or dropped. It only shows under load spikes (host load 17-27 here); the suites now print the
  input stats and the correction with every run, so the next failure carries its cause. Not fixed.
- Bots no longer get stuck behind a shut door: a bot pushing without moving (`BotBrain.is_blocked`)
  by a shut door opens it (`_server_set_door`, the same path as a player's F, everyone told).
- Match test: a bot shut inside a house, sent to a shot outside, opens the door to go out. Checked
  both ways: with the bot door code switched off the check fails, with it on it passes.
- Tests: unit 96/0, MATCH 24/0, NET 47/0, BOT 9/0, MOVEMENT 29/0.
- No screenshots this step: a server-side behaviour, proven by the test above.

### Same day — Door sounds

- `tools/audio/make_door_sounds.py` (our own synthesis, no samples): `door_open` (latch lift, then
  an old hinge creaking: a stick-slip pulse train through plank and frame resonances, 1.1 s) and
  `door_shut` (swing, wooden thud on the frame, latch, the iron ring knocking twice, 0.9 s), into
  `assets/audio/world/` (a new sound folder RangeFx loads). Imported compressed like the others.
- Played at the doorway on the SFX bus (reverb) whenever a door opens or shuts, on the host and on
  every client (`_door_sound`). Match test: the other player hears it shut.
- Picture of the sounds (spectrogram):
  `docs/screens/2026-10-23_actions/door_sounds_spectrogram.jpg`. I cannot listen to them: the owner
  should, and say if the creak is too much.
- Tests: unit 96/0, MATCH 25/0, NET 47/0 (correction 0.000 m), BOT 9/0, MOVEMENT 29/0.

### Same day — The controls line no longer covers the scope

- The controls line along the bottom fades out while aiming down sights (gone by the time a scope
  fills the view, `SCOPE_IN`) and comes back when the weapon is lowered. It also has a dark
  outline now: the pale text was hard to read over sunlit sand.
- Screens: `docs/screens/2026-10-23_hud/scope_hint_before_after.jpg` (top left before: the line
  across the scope; top right after; bottom: hip fire, the line still there),
  `hint_outline_before_after.jpg`, `dmr_scope_clean.jpg`.
- The bot-and-door check failed once in the full run (5 s wait, state INVESTIGATE); four reruns
  passed with the bot 0.40-0.46 m from the doorway, blocked, opening it. Likely the simulation
  running behind real time under load: the wait is now 8 s and the message carries the bot's
  distance and blocked state. Not proven.
- Tests: unit 96/0, NET 47/0 (correction 0.000 m), MATCH 25/0 (after the change), BOT 9/0, MOVEMENT 29/0.

### Same day — Shotgun sights you can aim with

- Aiming the shotgun showed a flat black block (the back of the receiver) with no visible bead and
  the right glove big under it. Now: a ventilated rib along the barrel level with the receiver's
  top, a larger pale bead with a little glow on a short post, the eye 5 mm above the receiver so
  the bead sits on its top at the centre of the view, the tang with a knurled sliding safety, and
  edges worn bright along the top and down the back. The right hand sits 1.5 cm lower on the grip.
- Screens: `docs/screens/2026-10-23_shotgun/ads_sights_before_after.jpg` (left before, right
  after; bottom row zoomed on the sights). The back face stays dark: it is on the shadow side.
- The glove is still large in the view when aiming: about right for a shotgun held at the cheek
  with a mild zoom (0.85); not changed further.
- Tests: unit 96/0, NET 47/0 (correction 0.000 m), MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Your own grenade leaves your hand at once

- Before, a client saw the own grenade only when the server's copy arrived (a round trip after
  letting go). Now the client throws its own at once (`_predict_throw`), from the same start the
  server uses (`_throw_start`, shared), keyed below every server id; when the server's grenade
  arrives it is stepped as far as ours has flown and takes over our grenade's body (one grenade on
  screen, no jump). A throw the server never confirms is taken away after 90 ticks.
- NET test: A sees the own throw at once and the server's grenade takes its place, 0.000 m apart
  (same start, same deterministic flight). Checked both ways: with the prediction switched off the
  check fails. No screenshots: the change is in timing, measured by the test.
- Tests: unit 96/0, NET 49/0, BOT 9/0, MOVEMENT 29/0. MATCH 24/25: the bot-and-door check failed
  again, now with the bot at the doorway (0.46 m) and blocked, so not a matter of waiting. Suspect:
  the match not in play (bots are held still outside play, so the move is zero and the door code
  never runs). Being checked with the phase in the message.
- Follow-up: the committed match test had a parse error (a second `playing` variable, from the
  diagnostics); fixed. Six runs with the phase printed: the match was in play every time,
  including one failure (bot at the doorway 0.42 m, blocked, door shut): the "not in play" suspect
  is wrong. Temporary counters on the server (`bot_door_debug`: ticks blocked, blocked while
  moving, the door found) now go into the failure message; eight runs since all passed, each
  opening the door on the first blocked tick. Cause still unknown; the next failure will carry
  the counts.

### Same day — Spent cases fly out

- First person: every shot throws a spent case out of the ejection port, to the right, up and a
  little back, spinning, falling under gravity, gone after 0.9 s: a brass rifle case (bottle neck)
  for the rifle and the marksman rifle, a short brass case for the pistol, and for the shotgun a
  red shell with its brass head, thrown when the pump reaches the back rather than on the shot.
  Cases fly in the world (top-level nodes), so they stay behind when the view turns. A pool of 8,
  built on the first shot. Ports: rifle above the magazine well on the right, pistol on the slide
  ahead of the rear sight, shotgun at its ejection port.
- Screens: `docs/screens/2026-10-23_actions/spent_cases_before_after.jpg` (left before, right
  after: rifle firing, pistol just fired, shotgun mid-pump).
- Not yet: cases landing on the ground (they fall out of view) and their tinkle.
- Tests: unit 96/0, NET 49/0 (correction 0.000 m), MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Spent cases land and ring

- Cases now hit the world (a ray each step, layer 1): they bounce off with most of their speed
  gone, then lie on their side on the ground for 8 s (pool raised to 24). Each hard hit is heard
  where it lands: `case_tinkle_1..3` (brass on stone: a thin tube's high inharmonic partials, two to
  four bounces) or `shell_drop_1..2` for shotgun shells (a dull knock and a short roll), synthesised
  by `tools/audio/make_case_sounds.py` (ours, no samples), louder for faster hits.
- Showcase view `cases_ground` (a burst, then looking down to the right): the cases lie scattered
  on the sand, `docs/screens/2026-10-23_actions/cases_ground.jpg` and `cases_ground_zoom.jpg`.
  The showcase counted 20 landing sounds for those bursts (bounces included). Not listened to:
  the owner should say if they are too many or too loud.
- Tests: unit 96/0, NET 49/0 (correction 0.000 m), MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### 2026-10-24 — Sand kicked up by feet

- `RangeFx.dust`: a pool of 8 low clouds of sand (18 soft particles each, rolling out along the
  ground and settling over 1.5 s), warmed up with the blasts at spawn. Raised for everyone in
  sight: on each running or sprinting stride on sand (not crouched or prone), and on landing from
  a fall faster than 3 m/s (a jump, a drop, a dive; much less on stone), with a thump. The sand is
  thrown on the way the body was going.
- Lighting: first tried lit per vertex: the clouds went dark brown (a flat card facing the viewer
  is dark unless the sun is behind them). Now unshaded but tinted by `dust_light`: the sun's
  strength, halved where a wall or roof stands between the spot and the sun.
- Showcase: `dust_land` (own landing, looking down: the cloud is mostly under you, as it should
  be; counted 6 clouds for the sprint and jump) and `dust_cloud` (a landing cloud and a running
  puff played 3.5 m away, as someone else's would look). Screens:
  `docs/screens/2026-10-23_actions/dust_before_after.jpg` (top: the dark lit first try; bottom: now)
  and `dust_cloud.jpg`.
- Tests: unit 96/0, NET 49/0 (correction 0.000 m), MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Smoke and kicked-up sand go with the wind

- The town already had wind in the air (`AirFx`: motes and sand streams on the deterministic
  `Wind` field, so every client sees the same). Grenade smoke and the new foot dust ignored it and
  rose straight up. Now `AirFx` hands the current wind to `RangeFx.wind`, and the smoke and dust
  layers of a blast (not the fireball or the falling grit) and every foot dust cloud are pushed
  by it (`WIND_PUSH` 0.8 m/s² per m/s of wind, against their damping).
- Measured, not eyeballed: frames diffed against the frame before the blast, the horizontal
  centre of the smoke tracked from 0.5 s to 2 s, same natural wind (4.7 m/s, 2.6 m/s across the
  view to the left): no push +70 px, push 0.45 -19 px, push 0.8 -56 px. Against no push, 0.8
  moves it 126 px left; smoke going at the wind's speed at about 30 m would move about 127 px
  (distance estimated). A run with the wind pinned at 10 m/s (`--wow-crosswind=10`, new showcase
  option) is not counted: the sand streams change the whole frame in a strong wind.
- Screens: `docs/screens/2026-10-24_wind/smoke_drift_push0_045_08.jpg` (columns: no push, 0.45,
  0.8; rows: 0.5 s and 2 s after the blast).
- Tests: unit 96/0, NET 49/0 (correction 0.000 m), MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Frame rate back to where it was before today; the bot-and-door failure found

- A/B in the same session (the commit before today's work, 3d4720a, in a worktree with the same
  import cache, against today's code; town, frame-rate probe, alternating runs). First result:
  today's work cost 15-20%: draw calls 162/213/234 -> 212/308/359 (low/medium/high), about 60/40/30
  -> 50/33/26 fps.
- Cause 1, the doors: 45 doors drawn one by one, a leaf and two rings each. Now every leaf is one
  multimesh and every ring another (`TownMap._draw_doors`; a swinging door moves its instances).
  Draw calls came back to 169/224/245, but the frame rate fell further (about 40/26/22): with
  the multimesh nothing was culled, and Godot's default torus is 4096 triangles (counted), so 90
  rings drew about 370 000 triangles a pass, shadows included. Rings are now 120 triangles and
  cast no shadow.
- Cause 2, idle particle systems: a pooled system with nothing alive still draws. The dust, the
  impact puffs and the blast layers are now hidden when finished and shown when emitted.
- Spent cases made lighter: a rifle case is one cylinder, 6 sides, 16 cases at most, 5 s on the
  ground.
- Result, same session, base vs now: low 58.5 vs 58.5 fps, medium 39.6 vs 39.3, high 28.7 vs
  28.4, firing from the hip 41.9 vs 40.7, aimed 44.0 vs 44.0 (one later run of the new build read
  145 fps on every tier with 135 draw calls: the screen was most likely asleep; not counted).
  The doors were checked open and shut in the showcase after the change, and the blast, smoke,
  firing and dust still show.
- The bot-and-door check failure, caught by the counters: the bot did open the door (blocked,
  moving, door 0 found); the test then checked client A in the same moment, before the word had
  reached it. A race in the test: it now waits for both. Three runs since: 25/0 each. The
  temporary counters are removed.
- Tests: unit 96/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Real Arab city districts: the pipeline and Riyadh Al-Dirah

The owner asked for real Arab cities in the maps, with their real names: Cairo, Riyadh, Damascus,
Dubai and the UAE, and approved downloading the map data (OpenStreetMap, and Microsoft's
building footprints: about 250 MB for the five tiles). A whole city is millions of buildings, so
each map is one real district: Riyadh Al-Dirah (Al-Masmak, Souq Al-Zal), Cairo Al-Muizz Street,
Damascus Old City (Souq Al-Hamidiyah), Dubai Al Fahidi (Al Bastakiya), Abu Dhabi Qasr Al Hosn.

- Sources and licence: OpenStreetMap (Overpass export: streets with Arabic names, named
  buildings, mosques, forts, gates, walls, water) and Microsoft Global ML Building Footprints
  (the buildings OSM lacks), both ODbL 1.0: allowed in a game with attribution (added to
  CREDITS.md and docs/ASSETS.md; the derived map files are under ODbL). No satellite imagery or
  commercial maps (their terms forbid it). No official site plans were found online (searched
  the UNESCO and heritage sources).
- What OSM has: Riyadh 43 buildings / 161 streets (dense fabric missing), Cairo 244 / 658,
  Damascus 468 / 134 (43 with heights), Dubai 340 / 274, Abu Dhabi 206 / 553 (121 with heights).
- `tools/maps/import_city.py`: one district file per city (`data/maps/<city>.json`): local metres,
  buildings with heights (OSM height / levels, else the footprint's estimate, else the style's
  floors, taller for big footprints), kinds (house, mosque, fort, commercial, public), streets at
  their widths with names, walls, gates, water; a footprint whose centre is inside an OSM
  building is dropped as a duplicate.
- `CityMap` (scenes/maps/city_map.gd): builds the district: flat ground, footprints extruded with
  a parapet, regional materials (Najdi plaster; Cairo, Damascus, Gulf and modern sets), windows
  per floor by style (small and high in Najdi, bands of glass in modern Abu Dhabi), none on walls
  against a neighbour, a door on the longest wall; mosques with a dome and a minaret and listed
  in `no_combat` (no fighting in mosques); city walls; streets as strips; water; chunked by 100 m
  for culling; one collision body; invisible walls at the edge; walking points every 12 m
  along streets (none inside buildings); team spawns at opposite ends. Wired into the range
  (`--wow-map=riyadh` etc., in MAPS), bots patrol the street points (straight lines between them
  for now). The minimap covers the map's own extent (it was fixed at 135 m: black in a city).
- `tools/city_showcase.gd` (`--wow-city-shots=<dir>`): the district from the air (its own camera,
  no haze, near plane 2 m) and from the street at each landmark.
- First tries, fixed: a pale square over the district (a terrain material on a flat plane, then
  the desert haze from 600 m up); the streets vanishing from the air (depth precision); a street
  view from inside the grand mosque (the inside test only looked near a footprint's first corner);
  windows invisible (wound the wrong way).
- Riyadh Al-Dirah now: 347 buildings (43 OSM, 304 footprints, 72 duplicates dropped), 161 streets,
  the old wall, Al-Thumairi gate, 910 x 829 m. The old fabric shows in the north-west; some blocks
  stay empty (real squares and car parks, and places the footprints miss).
- Downloads: the 20-minute limit cut the Riyadh tile short (69.5 of 73.8 MB); resumed and checked
  (gzip test). The other four are still downloading.
- Tests: unit 98/0 (new test_city: every city builds the same twice, both teams have spawns, no
  walking point inside a building, Arabic names, credits; mosques in the no-combat list), NET
  49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.
- Screens: `docs/screens/2026-10-24_cities/` (riyadh_city_air_osm_only, riyadh_city_air,
  riyadh_city_top, street views).
- Next: the other four districts when their tiles are in; facade detail per style (Najdi
  crenellations and triangle vents, Gulf wind towers, Cairo mashrabiya, Damascus ablaq stripes);
  bots following the street graph; the map's real name on the loading and scores screens with
  the credits.

### Same day — Riyadh: Najdi detail, and buildings that bullets do not pass

- Najdi detail on the district's houses: triangular crenellations along every parapet and a row
  of small triangular vents under the roof on the walls that face the street.
- A serious fault found through the empty minimap: the buildings' collision (one trimesh) was
  solid from one side only. New frame-based suite `tests/run_city_tests.gd` (real rays and a real
  player in each district's physics world). With one-sided collision: rays from the sky stopped
  on 0 of 40 roofs, and walls stopped rays from both sides on 4 of 40 buildings: bullets went
  through most walls. Now `backface_collision` is on: 40 of 40 and 40 of 40, and a player
  sprinting at a wall stays outside. The minimap now draws the buildings.
- The unit runner calls tests without waiting: a check after an `await` never ran (the first
  version of this check passed with the fault in place). Physics checks live in run_city_tests.
- Showcase: `street_dense_0/1`, the street point with the most buildings within 25 m, looking both
  ways down the street: `docs/screens/2026-10-24_cities/riyadh_najdi_street_dense_0.jpg`, `_1`.
- Tests: unit 98/0, CITY 3/0 (new), NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Bots follow the streets in a city; footprints over roads dropped

- `CityMap.route`: the street network as a graph (a node at each street corner, corners closer
  than a metre merged, links along each street; only the biggest connected network is used: a
  lane cut off at the district's edge would leave a route nowhere to go). Bots in a city use it to
  patrol and investigate instead of walking straight through blocks.
- The first route across Riyadh ran 23 m through buildings: two Microsoft footprints lay over
  streets. The importer now skips streets marked as tunnels, covered or underground, and drops a
  footprint that a street (not a footpath) runs through more than 3 m of, counting only points
  more than 2 m inside (a centre line a metre over an edge is the two sources not lining up). The
  first rule without the 2 m depth dropped 86 footprints; with it, 30. Riyadh: 317 buildings
  (43 OSM, 274 footprints).
- CITY test: a route between the district's first and last street points: 23 corners, 937 m,
  8 m of it clipping building edges (checked: no more than 12 m); before the graph's biggest
  network was used, the route was empty (the end points were on separate pieces).
- Plan of the district with the route: `docs/screens/2026-10-24_cities/riyadh_plan_route.png`
  (OSM buildings dark, footprints light, mosques green, streets grey, route red).
- Tests: unit 98/0, CITY 4/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Four more districts (OpenStreetMap so far) and each city's own look

- Cairo Al-Muizz (238 buildings, 651 streets, the northern wall, Bab Al-Nasr; 964 x 1161 m),
  Damascus Old City (464 buildings, 126 streets, 3 gates, 5 water), Dubai Al Fahidi (325, 272,
  the creek), Abu Dhabi Qasr Al Hosn (202, 523, real tower heights up to 185 m) are built from
  OpenStreetMap alone for now; their footprint tiles are still downloading (the Cairo one hit the
  20-minute limit and will be resumed).
- Styles: Gulf (Dubai) houses get a wind tower (barjeel) on about a third of the middling ones,
  with tall dark slots near the top of each face; Cairo and Damascus get mashrabiyas (closed
  wooden lattice bays standing out from the wall) in place of every other upper-floor window;
  Damascus mosques and public buildings get ablaq bands of dark and pale stone.
- Shading: `generate_normals` smoothed across the walls' edges and rounded the buildings; every
  face now carries its own flat normal (checked on a square building: 10 of 10 faces point out).
- CITY suite over all five districts: 20/0. Abu Dhabi first failed the roof check: its towers
  stand above the 120 m the test's rays started from (real heights); rays now start at 400 m, and
  the minimap's at 400 m too (60 m before).
- Screens: `docs/screens/2026-10-24_cities/` cairo_mashrabiya_street, cairo_air_osm_only,
  dubai_air_osm_only, dubai_street, riyadh_street_flat_shading, riyadh_air_flat_shading.
- Tests: unit 98/0, CITY 20/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — All five districts with their buildings

- All five footprint tiles are in (the 20-minute limit cut Riyadh and Cairo short; both resumed
  and gzip-checked: Cairo 99.7 MB, Damascus 44.4, Dubai 23.5, Abu Dhabi 16.9).
- Districts now: Riyadh Al-Dirah 299 buildings, Cairo Al-Muizz 1533, Damascus Old City 1123,
  Dubai Al Fahidi 355, Abu Dhabi Qasr Al Hosn 245 (OSM where mapped, footprints for the rest).
- Covered souqs and canopies (`building=roof`, e.g. Souq Al-Srujiyya in Damascus) were solid
  blocks closing their streets: now a roof slab over the street, open underneath.
- Lanes: in Cairo and Damascus the machine-learned outlines merge houses across narrow lanes,
  and those lanes are often tagged footways (which the street rule skipped): routes there ran
  18 m and 37 m more than a metre inside buildings (54 of 55 m from footprints, checked). The
  rule now covers every street but steps, counting points more than 1.5 m inside over 2 m. The
  route test counts only points more than 1 m inside (a lane's centre line brushing an edge is
  not a blocked lane): Riyadh 3 m, Cairo 8 m, Damascus 2 m, Dubai 1 m, Abu Dhabi 0 m.
- A Godot 3 name (`get_closest_point_to_segment_2d`) broke city_map.gd and the city suite hung
  for 15 minutes instead of failing; fixed, and the suite now fails at once when the map script
  does not compile.
- Plans of every district (`docs/screens/2026-10-24_cities/<city>_plan.png`: OSM buildings dark,
  footprints light, mosques green, forts brown, canopies pale, water blue) and views:
  cairo_air, damascus_air, damascus_street, damascus_bab_al_jabiyeh, abudhabi_air, abudhabi_street.
- Tests: unit 98/0, CITY 20/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.
- Next: the frame rate in the biggest district (Cairo, 1533 buildings); the district's real
  name and the map credits on screen; landmark detail (Al-Masmak, Qasr Al Hosn, the Umayyad
  Mosque's walls stay closed).

### Same day — The district's real name on screen, and the map credits

- Frame rate in the biggest district, Cairo Al-Muizz (1533 buildings), same session as the town:
  low/medium/high 79.3/50.3/35.2 fps against the town's 55.0/36.7/27.8, firing 48.0/54.8 (no
  townsfolk or grass in the districts yet). Not a problem now.
- On arrival in a district its real name shows for 6 s at the top, in the player's language
  ("الرياض — الديرة", "Damascus — Old City"), hidden while the pause panel is open; the pause
  panel carries the map data's credits (OpenStreetMap contributors and Microsoft's footprints,
  ODbL), as the licence asks where the map is seen. New string `range.map_credits` (EN/AR).
- Showcase: `arrival` and `pause_credits` views. Screens:
  `docs/screens/2026-10-24_cities/riyadh_title_and_credits.jpg`, `damascus_title.jpg` (the first
  try put the name over the pause panel's heading: fixed).
- Tests: unit 98/0, CITY 20/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — The landmarks: forts with towers, and the monuments that were missing

- Big monuments mapped as multipolygon relations were missing from every district (the export
  dropped their members): the Al-Hakim Mosque, the Qalawun Complex, Bayt Al-Suhaymi and Barquq's
  madrasa in Cairo, Dubai's Grand Mosque and Al Fahidi Fort, Qasr Al Hosn and Baynunah Tower in Abu
  Dhabi, the Citadel of Damascus. The relations were fetched again with their members (`out body
  geom`; Riyadh and Damascus answered empty the first time and were retried) and the importer joins
  their outer pieces into rings (the largest is the footprint; an OSM way drawn inside the same
  monument gives way to it). Historic forts mapped without a building tag count as forts; a
  named fort (Qasr Al Hosn) too, by its English name when it has one (the Cultural Foundation
  beside it carries the fort's name in Arabic; it was taken for the fort at first).
- Forts now: Al Masmak (Riyadh), A'zm Palace and the Citadel (Damascus), Al Fahidi Fort (Dubai),
  Qasr Al Hosn (Abu Dhabi). Each gets round towers tapering up at its four outermost corners,
  3 m over its walls, crenellated, and crenellations along its walls (Najdi triangles in Riyadh
  and Dubai, square merlons elsewhere); the towers are solid.
- Showcase: forts are shot first. Screens: `docs/screens/2026-10-24_cities/riyadh_masmak.jpg`,
  `dubai_al_fahidi_fort.jpg` (the round crenellated tower), `damascus_khan_assad_pasha.jpg`.
  Qasr Al Hosn was not shot: no street point lies 14-70 m from its centre (it stands in a park).
- Tests: unit 98/0, CITY 20/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — People in the city streets, dressed as in each city

- Each district now has 14 townspeople (the town's crowd system), walking the district's street
  graph (`Townsfolk.router` = `CityMap.route`; the town keeps its ring) between street points;
  with no stalls or benches in a district they stroll, look round and talk to each other.
- Dress by city (`Townsfolk.wardrobe`): Riyadh, Dubai, Abu Dhabi as in the town (thobes,
  ghutras and shemaghs, bishts, abayas); Cairo about half the men in a galabiya (greys, blues,
  browns, bare-headed: new `head: "none"` in Garment keeps the hair), women in darker robes with a
  tarha or everyday clothes; Damascus mostly everyday clothes (the avatars' own).
- Showcase: `people_0/1`, standing 4-9 m from two of them. Screens:
  `docs/screens/2026-10-24_cities/riyadh_people.jpg` (a thobe and ghutra beside an abaya),
  `cairo_people.jpg`, `damascus_people.jpg`.
- Tests: unit 98/0, CITY 20/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0. NET failed once on "client
  prediction agrees with the server while moving" (the stats were not captured in that run); two
  reruns 49/0 with correction 0.000 m and no input lost. The suites' output kept from now on
  includes the stats lines.

### Same day — Play the cities from the menu; a fighting area that suits a 4 v 4

- Online menu: a section "Arab cities (team match with bots)" with a button per district under
  its real name in the player's language ("الرياض — الديرة", "Cairo — Al-Muizz Street" ...),
  starting a team match there. New `tools/menu_showcase.gd` (`--wow-menu-shots=<dir>`).
  Screens: `docs/screens/2026-10-24_cities/menu_cities_ar.jpg`, `menu_cities_en.jpg`.
- First bot match in Riyadh (match showcase made map-agnostic: it assumed the town): no kill in
  the whole run: the teams spawned at the district's two ends, about 800 m apart. The fight now
  takes a 240 m square (`PLAY_HALF` 120) with invisible walls; the rest of the district stands
  round it. Its middle was first the district's middle: in Riyadh that is the open Masmak and Deira
  squares, in Abu Dhabi the Qasr Al Hosn park: the street graph there fell apart (Riyadh 16 of 39
  nodes connected, Abu Dhabi 9 of 26) and routes were straight lines. Now the square is placed
  where the streets and buildings are densest (candidates every 20 m): Riyadh 74 of 76 nodes
  connected, Abu Dhabi 271 of 306, Cairo 372 of 435. Street segments are clipped at the area's
  edge (a road crossing it without a corner inside stays in the graph).
- Still slow to meet (first kill at about 110 s): in a team match the bots now patrol only the
  points nearer the enemy's spawns (`_push_patrol`): first kill at about 45 s, five kills in
  140 s (Riyadh, match showcase with a shot every 10 s, new `--wow-match-every`).
  Screen: `docs/screens/2026-10-24_cities/riyadh_team_match.jpg`.
- Tests: unit 98/0, CITY 20/0, NET 49/0 (correction 0.000 m), MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — The city maps travel in the Android build

- The district files are plain JSON (`data/maps/*.json`, 1.1 MB together), which an export does
  not necessarily carry. Both Android presets now include `data/maps/*.json`. Checked: an
  exported pack of "Android Phone" (296 MB) contains all five, and a headless run of that pack
  from outside the project reads them (Riyadh 298 buildings / 158 streets, Cairo 1530 / 651,
  Damascus 1120 / 126, Dubai 366 / 272, Abu Dhabi 243 / 523).
- No screenshots: a build setting, proven by reading the pack.

### Same day — Palms and street lamps along the city streets

- `CityMap._street_props`: along every street 9 m wide or more, both sides, 1.2 m past the kerb,
  every 15 m where the spot is clear of buildings: a date palm or a street lamp (the share of palms
  by city: 60% in Riyadh and Dubai, 50% Abu Dhabi, 25% Cairo, 15% Damascus; chosen by place, so the
  same everywhere). Procedural meshes: a 6.8 m palm with a ringed trunk leaning a little and 14
  arching fronds (two-sided), a 6 m lamp with an arm over the street. Trunks and poles are solid.
  Drawn as multimeshes per 100 m chunk, palms to 250 m and lamps to 160 m.
- Riyadh 440 palms and 304 lamps, Dubai 182 and 130. Riyadh frame rate with them (probe, Medium
  under the usual load): 116.6 / 83.8 / 58.7 fps low / medium / high.
- The first fronds were too pale; darker now. Screens: `docs/screens/2026-10-24_cities/
  dubai_palms_lamps.jpg` (rows of palms along Al Fahidi's streets, people in front).
- The showcase shot no landmarks in Riyadh this time: its landmarks lie outside the fighting area
  now, and the street points are only inside it (to be changed: shoot landmarks from the street
  graph of the whole district).
- Tests: unit 98/0, CITY 20/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — The landmark inside the fight

- Placed by density alone, Riyadh's fighting square left Al Masmak outside it. The choice now adds
  half the busiest square's score to any square holding a fort well inside it (within 70% of its
  half-size): Riyadh's square now takes in Al Masmak (street graph 44 of 44 nodes connected; route
  across 7 corners, 192 m, 0 m inside buildings). Abu Dhabi, Cairo, Damascus and Dubai unchanged
  in the checks. Screen: `docs/screens/2026-10-24_cities/riyadh_masmak_in_play.jpg`.
- Tests: unit 98/0, CITY 20/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — The fighting area's edge is a cordon you can see

- Where a street leaves the fighting area, a row of concrete road barriers now closes it (1.1 m,
  sloped like road barriers, a red and white band on both faces), over the street's width plus a
  metre: Riyadh 12 streets, Cairo 28. The invisible wall is still what stops people; the barriers
  say where it is.
- Showcase `edge`: 8 m from a barrier row, looking at it. The first try looked from a point near
  the edge but not on a crossing street (no barrier in view), the next showed the barriers without
  their band (it faced the wrong way); fixed. Screens:
  `docs/screens/2026-10-24_cities/cairo_edge_barriers.jpg`, `riyadh_edge_barriers_first.jpg`.
- Tests: unit 98/0, CITY 20/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Houses you can go into in the city districts

- In the fighting area, every other middling house (30-250 m², at most 8 corners, longest wall
  3 m or more facing open ground; chosen by place) is now open: a 1.2 x 2.3 m doorway in the middle
  of its longest wall, its walls seen from inside (lit as an interior), a solid ceiling at one
  storey (the floors above stay closed) and the roof and parapet over it. Riyadh 5 houses open
  (big buildings and open squares round Al Masmak), Cairo 47, Damascus 22, Dubai 18, Abu Dhabi 1.
- CITY suite: a real player walking at a house's doorway from 3 m out ends up inside it, in every
  district, and the wall beside the doorway stops rays. The walls check now probes a quarter of the
  way along a wall (the middle could be a doorway: it failed 38 of 40 in Cairo for that reason).
- Showcase `house_door` / `house_inside`. Screens:
  `docs/screens/2026-10-24_cities/open_houses_cairo_damascus.jpg` (Cairo: the doorway, and the
  street through it from inside; Damascus: the door view stood inside the house across the lane
  (narrow), the inside view is right).
- Tests: unit 98/0, CITY 30/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — The cities sound like cities

- The crowd murmur was only placed in the town. City districts now get it at four street points
  round the fighting area's middle (`CityMap.crowd_spots`), and a distant traffic loop (new,
  synthesised by `tools/audio/make_ambience.py`: a low roar of tyres and engines swelling as cars
  pass, drifting engine notes, no high end) at a level per city (`traffic_db`: Cairo -6 dB, Riyadh
  and Abu Dhabi -10, Dubai -13, old Damascus -18), 8 dB lower indoors.
- Checked in a running district: Cairo 4 crowd players (3 reporting playing), traffic playing at
  -14 dB (the player stood inside a house: -6 - 8); Damascus 4 (2 playing), traffic -26 dB. Why some
  crowd players report not playing is not known yet. Unit: the traffic loop loads (24 s) and Cairo
  is louder than Damascus.
- Not listened to: the owner should judge the traffic's level.
- Tests: unit 99/0, CITY 30/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — The ambience loops played only their first fifth

- Hunting why some city crowd players reported not playing found a fault from stage 6:
  `Ambience.looped` set the loop end to the data's byte count / 2, right only for uncompressed
  16-bit audio. The ambience is imported compressed (QOA: format 3): the end landed at 155 404 of
  768 000 samples for the wind (4.9 s of 24 s) and 129 504 of 640 000 for the crowd (4 s of 20 s).
  The wind has been repeating its first 5 seconds since stage 6, and a crowd started at a random
  point past 4 s ran to the end of the file and stopped (3 of 4 playing in Cairo, 2 of 4 in
  Damascus). The loop end is now the length times the mix rate.
- After: 4 of 4 crowd players playing in both districts. The stage 6 unit test had encoded the
  wrong rule (`loop_end == data / 2`) and measured the file's length, not the loop's: corrected;
  a new test checks every ambience loop runs to its last sample.
- Tests: unit 100/0, CITY 30/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — The cities at night

- `CityMap.set_night`, switched by the session's time of day: the street lamps' heads glow
  (their own surface, one shared material), a soft warm pool of light lies on the street under
  each lamp (additive discs, one multimesh per chunk, hidden by day), and about a quarter of the
  windows (chosen by place) glow warm (their own material per chunk: dark glass by day).
- Screens: `docs/screens/2026-10-24_cities/dubai_noon_vs_night.jpg` (the same two views at noon and
  at night: lit windows down the lane; lamps, pools and windows across the square).
- Tests: unit 100/0, CITY 30/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Network matches in every city; spawns with room; Cairo builds in seconds

- The match test now takes its map from the command line (`run_match_tests.gd -- riyadh`; the town
  by default) and stages its shooting checks at a clear street spot in a district (`_find_arena`:
  the town's fixed spots fall inside buildings or outside the fighting area in a city: the first
  Riyadh run failed 6 checks for that). Spawn checks use the district's own team spawns.
- Run in every district (server and two clients over ENet, 4 v 4 with bots, uniforms, shots and a
  grenade, scoring, a new match, a bot taking a leaver's place): Riyadh, Damascus, Dubai 20/0.
  Found and fixed:
  - Cairo and Abu Dhabi had team spawn points blocked (a body there overlaps a palm, a lamp post
    or a wall): walking points (and so spawns) now need 0.9 m from palm and lamp trunks and 0.5 m
    from walls (`_room_for_body`). Abu Dhabi 20/0.
  - Cairo: the clients did not join in time: the district took 22 s to build on a client (5.8 s on
    the server) under this load: every inside-a-building test went through all 1530 footprints,
    and choosing the fighting area counted every point for every candidate square. Now a 20 m grid
    of buildings (`_near`) and points counted once into cells: Cairo 1.0 s server / 6.5 s client
    (Damascus 0.4 / 2.1, Riyadh 0.3 / 1.7). Cairo 20/0.
- Tests: unit 100/0, CITY 30/0, NET 49/0, MATCH 25/0 (town) and 20/0 in each of the five
  districts, BOT 9/0, MOVEMENT 29/0.

### Same day — Each building its own shade

- Every city building was the same colour. The building shader already takes a per-building
  tint through the vertex colour; the districts passed white. Now each building gets its own, by
  place (`_building_tint`): a few percent lighter or darker and warmer or cooler in the old cities,
  white through cream to grey in modern Abu Dhabi. Inside faces keep their interior marker (alpha
  0) with the tint; windows, doors, bands keep their own colours; walls, palms, lamps and barriers
  stay untinted.
- Screens: `docs/screens/2026-10-24_cities/tints_before_after.jpg` (left before, right after;
  Damascus above, Abu Dhabi below; the views are not the same spot: the fighting area moved
  between the two runs).
- Tests: unit 100/0, CITY 30/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — A loading screen with the district's name

- A district takes seconds to build (Cairo about 6.5 s on this Mac, likely more on a phone) and
  the game froze with nothing on screen. Now, when hosting or joining a district (not on a
  dedicated server or without a UI), a dark screen with "جاري التحميل: القاهرة — شارع المعز…" (the
  player's language, new string `range.loading_map`) is drawn first (two frames), then the build
  runs and the screen goes.
- Recorded with Godot's movie writer (10 fps, first 40 frames of hosting Cairo): frame 1 the
  loading screen, frame 39 the district with its name.
  `docs/screens/2026-10-24_cities/cairo_loading_then_arrival.jpg`.
- Tests: unit 100/0, CITY 30/0, NET 49/0, MATCH 25/0 (and 20/0 in Riyadh), BOT 9/0, MOVEMENT 29/0.

### Same day — Mosques: a drum under the dome, a balconied minaret

- The dome now stands on a drum (a third of its radius tall) and carries a finial. The minaret:
  a shaft to two thirds of its height, a balcony slab standing 0.6 m out with its edge and a low
  parapet round it, a narrower upper shaft, a pointed cap and a finial (helpers `_ring_wall`,
  `_ring_cap`, `_finial`).
- Showcase `mosque` (the mosque nearest the fight, from 25-70 m). Screens:
  `docs/screens/2026-10-24_cities/abudhabi_mosque.jpg`, `abudhabi_minaret_zoom.jpg`,
  `damascus_umayyad_ablaq.jpg` (the Umayyad Mosque's walls in ablaq bands, close up in shade).
  Cairo's run found no street point 25-70 m from its nearest mosque (no shot).
- Tests: unit 100/0, CITY 30/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Main roads in asphalt

- In the old-city styles every street was paved in cobbles, the big roads too (Al Batha in
  Riyadh, Al Azhar Street in Cairo). Main roads (motorway, trunk, primary, secondary, tertiary and
  their links) are now asphalt in every district; lanes and pedestrian streets stay paved in the old
  cities. Wide asphalt roads (9 m or more) get a dashed white centre line (3 m dashes every 6 m).
- Screens: `docs/screens/2026-10-24_cities/asphalt_main_roads.jpg` (Cairo and Riyadh from the air:
  the asphalt roads through the districts; Riyadh at street level). The centre lines are too fine
  to read from these angles.
- Tests: unit 100/0, CITY 30/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Upstairs in the city houses

- Open houses with two storeys (four corners, 6.4 m or taller, the wall across from the door 5 m
  or longer) now have a stair inside along that wall: 17 drawn steps (treads, risers, the open
  side) over a solid ramp (as the town's houses), up to the floor at 3.4 m. The ground floor's
  ceiling has the stair's opening cut out of it (from where the stair is 1.9 m under it to just past
  its top, for head room); it is also the upper floor, with walls inside up to the roof and the
  roof's underside over it.
- Houses with an upper floor: Riyadh 2 of 5 open, Cairo 32 of 45, Damascus 10 of 22, Dubai 16 of 18,
  Abu Dhabi 1 of 1.
- CITY suite: a real player starting on a stair's first step and walking up ends on the floor
  above in every district (3.40 m, floor 3.4 m). The first version of the check started the
  player a metre before the foot, which is outside the house's side wall (fixed in the test).
- Showcase `stair_room` / `stair_upstairs`. Screens:
  `docs/screens/2026-10-24_cities/stairs_and_upper_floor.jpg` (Dubai above, Cairo below: the stair
  from the room; the upper floor with the opening).
- Tests: unit 100/0, CITY 35/0, NET 49/0, MATCH 25/0 (and 20/0 in Cairo), BOT 9/0, MOVEMENT 29/0.

### Same day — Upstairs windows you can shoot through

- In open houses with an upper floor, the first-floor windows are now real openings (where the
  facade draws its plain windows: same places, sizes and sill; Cairo's and Damascus's mashrabiyas
  stay closed; the door's wall keeps its upstairs windows closed). Each such wall is built in bands:
  below the windows, above them, and the pieces between them; collision follows, so people see,
  shoot and throw out (and in). The facade draws nothing over an open window.
- CITY suite: from inside an upstairs room, a ray through a window's middle goes out and one beside
  it at the same height hits the wall, in every district (up to 20 windows each: Riyadh 9/9,
  Cairo 20/20, Damascus 8/8, Dubai 20/20, Abu Dhabi 11/11). The first version of the check also
  tried the door's wall (closed by design) and failed for it; it now leaves that wall out.
- Showcase `window_out`. Screens: `docs/screens/2026-10-24_cities/upstairs_windows_open.jpg`
  (Cairo: across a narrow lane; Dubai).
- Tests: unit 100/0, CITY 40/0, NET 49/0, MATCH 25/0 (and 20/0 in Dubai), BOT 9/0, MOVEMENT 29/0.

### Same day — Bots go into the houses and hold upstairs windows

- Places inside the open houses for bots (`house_spots`, part of their patrol in a district): the
  middle of the ground floor, and with an upper floor a spot a metre inside an upstairs window. The
  way to each: along the streets to the door's outside, through the doorway, then in front of the
  stair, its first step, its top, and off onto the upper floor.
- Found by a test steering a real player along that way (as a bot does, with its sidestep when
  stuck), and fixed one by one:
  - the stair waypoints were outside the house (0.6 m before a foot that was 0.4 m from the corner)
    and past the far wall at the top;
  - a 0.4 m gap without floor between the stair's top and the upper floor (the opening ran past the
    top): it now ends at the top;
  - routes to doors whose nearest street node is behind buildings: such places are left out (a
    clear straight line of at most 25 m is needed);
  - a body stopped dead against the ramp's bottom edge (level with the ground it acts as a wall
    from the side): the ramp now starts 0.35 m back under the ground;
  - the stair's foot was 0.4 m from the corner, pinning a body against the side wall: now 0.8 m;
  - houses that another footprint cuts well into (more than 3 m² and 8% of their area; neighbours
    overlapping a little along a shared wall are fine) are not opened, and no stair is placed where
    another footprint reaches its run or the space in front of it. (A first version of the overlap
    rule compared a reversed copy of the house with itself and closed almost every house: fixed.)
- Now: places in houses Riyadh 4, Cairo 42, Damascus 10, Dubai 15; open houses 5 / 45 / 22 / 13 / 1,
  with an upper floor 2 / 31 / 10 / 12 / 1. CITY: a player steered along the way reaches the
  upstairs place in every district that has one (0.5-0.6 m off, 3.4 m up).
- No screenshot this step (behaviour, proven by the tests).
- Tests: unit 100/0, CITY 44/0, NET 49/0, MATCH 25/0 (and 20/0 in Cairo and Dubai), BOT 9/0,
  MOVEMENT 29/0.

### Same day — The city data pipeline in tools, and a guide

- `tools/maps/fetch_city.py <city> <folder>`: downloads a district's OpenStreetMap data (streets,
  buildings, landmarks, water), its building relations with their members, and the Microsoft
  footprint tile holding it (looked up by quadkey in the dataset's link list; resumed until the
  gzip is complete), then prints the import line. Downloads go through curl: this Mac's python.org
  Python has no root certificates set up (the first run failed on certificate verification;
  verification was not switched off).
- Checked on Dubai: the fetch (22.5 MB tile) and import give a district file identical to the one
  in the game (366 buildings, 272 streets).
- `docs/CITIES.md`: the five districts, how to play them, what is in them, the data and its
  licence (credits must stay with any release), and how to add or refresh a district.
- No game change, no screenshots; tests unchanged since the last step.

### Same day — The minimap no longer drops the first seconds of a match to 7 fps

- Found with a new hitch log (`--wow-hitch=<seconds>`, `tools/hitch_log.gd`: prints every frame
  over 40 ms with node and draw-call counts). Cairo: every frame of the first 10 s took 112-150 ms
  (about 75 such frames); the town: the first 5 s. Cause: the minimap imaged 12 rows a frame by
  rays straight down (about 11,000 rays a frame in a district, 900 pixels a row).
- Now it images for 3 ms a frame, rows nearest the player first, refreshes its texture every
  250 ms (not every frame), draws the wall outlines row by row (the old whole-image pass at the
  end was one more long frame), and in a district covers only what can be seen from inside the
  fighting area (the area and 60 m round it, `CityMap.minimap_area()`), not the whole district.
- Hitch log after (40 s hosted, frames over 40 ms): Cairo first 10 s 75 -> 17, most of them in the
  first second (start-up); the town first 5 s about 38 -> 13. Hitches left later in a match are
  scattered (up to about 140 ms, as before): next to look into.
- A probe run afterwards gave 144.9 fps on every tier with identical draw calls: that run looks
  capped or the window was hidden, so it is not counted as evidence.
- Tests: unit 100/0, CITY 44/0, MATCH 25/0, NET 49/0 on reruns (one run failed "a shotgun blast at
  5 m: B down to 44": random pellet spread; seen before this change, flaky, to fix).

### Same day — Townspeople drawn between ticks (no more judder); where the frame time goes in a city match

Owner's feedback (2026-10-24): people move without smoothness, graphics weak, the map and houses do
not match the real places, houses cannot be climbed inside, "the game is still primitive".

- Townspeople on the host were placed straight from the latest physics tick, so as frame and tick
  rates drift apart a body stepped twice in some frames and not at all in others. Now they are
  drawn between the last two ticks by `Engine.get_physics_interpolation_fraction()`; their
  animation is stepped every frame within 30 m (was 20 m), every 2nd to 60 m (was 45 m).
- `--wow-hitch` now also reports the frame rate every 10 s and how evenly bodies move per frame
  (per second of frame time): townspeople, Cairo TDM, window in front: "sudden longer steps"
  15.2% -> 2.7%, one-frame stalls 0.1% -> 0.0%.
- Tried the same for players and bots (drawn between ticks in NetPlayer): the measure got worse
  (14.6% -> 27.0%), cause not found yet: reverted, not shipped.
- Measured (Cairo, TDM with 8 bots, 1280x720, window kept in front with --always-on-top; a hidden
  window is not drawn and gave meaningless rates of 145-270 fps in earlier runs):
  - 20-24 fps in the first 20 s, then 36-41 fps. The same on every graphics tier (low 31.7,
    medium 30.3, high 30.9 in the probe): CPU-bound, not GPU-bound.
  - The first 20-35 s: a native sample (macOS `sample`) shows 20-80% of the main thread compiling
    GL shaders (Godot's glCompileShader and the AMD driver's compile on first draw); at 60 s and
    110 s almost none. Next: warm these up behind the loading screen.
  - Steady state: the server tick costs about 246 ms per second (bots 160-170: their movement
    about 90, their thinking about 64), townspeople 70, footsteps 20; Jolt physics instead of
    Godot physics changed bot movement only 90 -> 82 ms/s (not adopted). Without bots the district
    runs at about 96 fps.
- Tests: unit 100/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.
- Next, in order: shader warm-up behind the loading screen; cheaper bots (think less often, far
  bots animated less); more open houses and an open doorway that shows from the street; then the
  look of the districts (landmarks modelled from reference, facade materials).

### Same day — Twice as many houses to go into, and an open house shows it from the street

Owner's question: why can't we go up inside the houses?
- Every middling house in the fighting area can now be entered (every other one used to stay
  shut), with its doorway on the longest wall that suits one (it had to be the longest wall).
  A wall suits a doorway when (`CityMap.door_edge`): at least 3 m long; no footprint in the
  1.2 x 3.1 m strip in front of it (sampled every 0.35 m: a coarser check let a neighbour's corner
  through); the house at least 1.2 m deep behind it and no other footprint just inside; no city
  wall within 1.3 m of the way in; the street in front inside the fighting area (not against its
  invisible edge). Palms and lamps keep 2.4 m clear of the doorways.
- Open houses: Riyadh 5 -> 10, Cairo 45 -> 97, Damascus 22 -> 67, Dubai 13 -> 29, Abu Dhabi 1;
  with a stair to an upper floor: Riyadh 4, Cairo 68, Damascus 36, Dubai 25, Abu Dhabi 1. Places
  for bots in houses: Riyadh 9, Cairo 92, Damascus 30, Dubai 30.
- An open house shows it from the street: its door leaf stands swung back inside and a pale
  frame runs round the doorway (a shut house keeps a dark door drawn on its wall).
  Screenshot: docs/shots/city_open_door.png (Damascus). The showcase's door shot now stands 2.8 m
  out (from 6 m it stood inside the building across the lane: before and after showed only a
  wall).
- New CITY check: every open house's doorway is clear from the street (a ray from 3 m out at
  chest height to 1 m inside): first run 82/97, 50/69, 23/29 blocked by neighbours across narrow
  lanes, a city wall, the fighting area's edge and neighbours reaching inside; now all clear.
- Tests: unit 100/0, CITY 49/0, NET 49/0, MATCH 25/0 (and 20/0 in Cairo and Damascus), BOT 9/0,
  MOVEMENT 29/0.

### Same day — Shader warm-up behind the loading screen: tried, no clear gain, not shipped

- Tried: keep the district's loading screen up after the build while the host's camera looks
  round from its spawn (12 headings) and then at every other player and townsperson from 3.5 m,
  two frames each. Cairo TDM, window in front: first 10 s 20.0 / 23.5 fps before, 26.1 / 22.1
  after (two runs); 10-20 s 23.1 / 29.8 before, 31.4 / 29.3 after. Within run-to-run noise.
- A native sample 12-20 s into play still shows the main thread compiling GL shaders (Godot's own
  glCompileShader about 1.7-2.9 s of every 8 s, plus the driver's compile at first draw), the same
  with the bots not firing and with the townspeople hidden: the variants being compiled are not
  from the effects, the shots or the townspeople, and not from what the spawn view shows. The
  Godot build has no symbols, so the caller cannot be named from the sample; the GL renderer
  reports no pipeline-compile counts (all 0) and keeps no shader cache on this Mac (only the old
  Vulkan cache files exist in user://shader_cache).
- Reverted. Left for later: a symbol build of Godot, or bisecting by hiding the bots' models.
- No game change; tests unchanged since the last step.

### Same day — District minimaps made from the map data on a worker thread: +8-20 fps in a match

- Found by timing every per-frame script in a Cairo TDM match (temporary wrappers, removed):
  server tick 239 ms per second, the minimap 151 ms per second (!), townspeople 28, players 26,
  the rest under 5. The minimap's rays (3 ms a frame) needed about 45 s for a district's 600-pixel
  square, 10-15% of every frame all that time.
- A district now gives the minimap its heights from its own data (`CityMap.minimap_heights`:
  every footprint at its height and the city walls, rasterised), computed with the outlines and
  colours on a `WorkerThreadPool` task; the main thread only turns the bytes into a texture. The
  town and the range keep the rays. (Palms no longer show as dots: they were 6 m collision
  cylinders seen from above.)
- Cairo TDM, 8 bots, window in front, 40 s: 0-10 s 20-26 -> 32.4 fps, 10-20 s 23-31 -> 45.4,
  20-30 s 40 -> 50.3; overall 33-35 -> 43.2. The minimap is whole at once (shots:
  docs/shots/city_minimap_before.png, blank where the rays had not reached yet when the
  showcase moved the player; city_minimap_after.png).
- On the way: a headless benchmark had shown 3-5 ms per `move_and_slide` in Cairo; that was the
  physics space not yet settled two frames after the build (0.1 ms once it has): not a real cost.
- Tests: unit 101/0 (new: minimap heights from data), CITY 49/0, NET 49/0, MATCH 25/0, BOT 9/0,
  MOVEMENT 29/0.

### Same day — Bots far from every player simulated at half rate: server tick -28%

- In a bot match a bot more than 45 m (`FAR_BOT`) from every human player thinks and moves every
  other tick, two ticks' worth at a time; near a player it runs every tick as before. Its lag
  compensation history is still recorded every tick (its pose then changes every other one).
- Measured with a new counter (`server_tick_usec` on the range, printed by `--wow-hitch`):
  Cairo TDM, 8 bots, 40 s: server ticks 156 / 167 ms per second before, 119 / 113 after. The frame
  rate did not change (34-36 fps in both): the frame is limited elsewhere (drawing / the GL
  driver), so this frees CPU (phones, a dedicated server) rather than adding fps here.
- Timing of the bot tick before (temporary wrappers, removed): `move_and_slide` for all players
  about 95 ms per second, bot thinking about 71, weapons 22, lag-comp history 5.
- Frame rates between runs on this Mac vary by +-5 fps (other programs running): compared by the
  server tick time, not by fps.
- Tests: unit 102/0 (new: far bots), CITY 49/0, NET 49/0, MATCH 25/0 (and 20/0 in Cairo and
  Riyadh), BOT 9/0, MOVEMENT 29/0.

### Same day — Automatic graphics: a match that runs slowly lowers the tier by itself

- Found: the graphics tier is what limits a district match on this Mac, not the CPU (the earlier
  probe compared tiers one after another inside one match, low during the shader compiling of the
  first seconds, which hid it). Cairo TDM, each tier from the start, 30 s, alternated:
  low 56.1 / 57.9 fps, medium 43.6 / 38.6, high (one run) 32.8. With the bots' models hidden or
  their animation stopped the rate hardly moved (37 / 39 vs 35-38), and 200 m building chunks
  (198-207 draw calls instead of 288-309) did not change it either. The machine was busy with the
  owner's other programs (load average 12-25) all along: single runs vary by +-5 fps.
- `AutoQuality` (in every match with a UI): after 8 s, any 5 s under 48 fps lowers the tier one
  step (down to low), saves it and shows "the game was running slowly: graphics lowered to ..."
  under the place title for 5 s (new `RangeHud.message`). Setting `auto_graphics` (default on;
  a check box in Settings); choosing a tier by hand turns it off.
- Run: Cairo TDM starting on high: 33.6 fps -> lowered to medium -> 44.3 -> lowered to low ->
  52-54 fps for the rest. (That run saved graphics=0 in this Mac's settings file, which did not
  exist before; removed again so the owner's game starts as before, on medium with auto on.)
- No screenshot: the menu showcase does not open Settings, and the message lasts 5 s in a match.
- Tests: unit 103/0 (new: auto quality: stays at 60 fps, one step at 30 fps, never below low, off
  after a manual choice; the test puts the settings file back as it was), CITY 49/0, NET 49/0,
  MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — What the low tier gives up, measured (no change made)

To see whether the low tier could keep shadows or full resolution, each of medium's settings was
put back on low on its own (Cairo TDM, 30 s, two runs each, window in front; load average 14-20
from other programs):

| Low tier plus | fps (two runs) |
|---|---|
| nothing (low) | 52.4, 53.3; later 48.0, 50.3 |
| sun shadows to 60 m | 51.1, 53.9 |
| full resolution | 52.2, 59.8 |
| shadows and full resolution | 56.2, 51.9 |
| view distance 400 m | 51.8, 43.6 |
| LOD threshold 4 | 57.1, 50.6 |
| medium itself | 42.9, 47.6 |
| medium with 260 m view | 44.5, 52.8 |

No single setting stands out above the run-to-run spread on this loaded machine; together they
cost about 5-10 fps. Nothing changed: AutoQuality already drops to low when a match is slow.
Better done on an idle machine or a phone before changing the tiers.

### Same day — Al Masmak (and the Gulf forts) as walled forts with a courtyard you can enter

- A fort whose outline is four long straight walls between round corner towers (OpenStreetMap
  draws the towers' circles into the outline: Al Masmak in Riyadh, Al Fahidi Fort in Dubai, Qasr Al
  Hosn in Abu Dhabi) is now built as it stands (`CityMap._walled_fort`) instead of one solid block
  10 m high: battered mud curtain walls 1.6 m thick and 9.5 m high round an open courtyard; the
  gate (2.6 x 3.4 m) in the wall facing west with a palm-wood door leaf standing half open; round
  tapering corner towers 4.5 m above the walls; a square watchtower (mirbaa) inside against the
  wall across from the gate; low rooms with openings along one inner wall; triangular
  crenellations, a row of small triangular vents and arrow slits. Mud plaster like the houses
  round it, not cut stone. Collision is built on the server too (the old fort towers were drawn on
  clients only; for these forts that mismatch is gone).
- Showcase: three new shots per walled fort (from above at an angle, in front of the gate, in the
  courtyard), drawn with the world's own haze. Shots: docs/shots/masmak_before.png (the old solid
  block from the street), masmak_air.png, masmak_gate.png, masmak_courtyard.png,
  gulf_forts.png (Dubai and Abu Dhabi).
- New CITY checks per walled fort: a player walking in at the gate ends in the courtyard with open
  sky above (13.6-13.7 m in, in Riyadh, Dubai and Abu Dhabi), and the wall beside the gate stops a
  shot.
- Not yet: the courtyard is still "inside a building" for the bots' street graph and the minimap
  (it shows the fort solid); the real Masmak's gate and its famous door are only suggested.
- Tests: unit 103/0, CITY 55/0, NET 49/0, MATCH 25/0 (and 20/0 in Riyadh), BOT 9/0, MOVEMENT 29/0.

### Same day — Bots hold the fort courtyards; the minimap draws the forts open

- Three places for bots in each walled fort's courtyard (just inside the gate, the middle, in
  front of the rooms), reached from the streets through the gate (house_spots).
- Places whose nearest street point is behind a building are no longer dropped: the nearest
  street point with a clear straight line within 150 m (across an open square) is walked to first.
  Al Masmak's gate opens on the square, 80 m from the nearest clear street point. This also keeps
  more house places: Riyadh 9 -> 16, Cairo 98 -> 141, Damascus 30 -> 46, Dubai 45 -> 51,
  Abu Dhabi 2 (Qasr Al Hosn lies outside Abu Dhabi's fighting area: no courtyard places there).
- The minimap draws a walled fort from its parts (walls, towers, watchtower, rooms) with the
  courtyard and gateway open. Shot: docs/shots/masmak_minimap.png (player in the courtyard).
- New CITY checks (forts in the fighting area): bots have courtyard places (Riyadh 3, Dubai 3); a
  player steered along the route reaches one (0.5 m off); the minimap shows the courtyard at 0 m
  and the wall at 9.5 m (all three forts). The route walker of the city tests is now one helper.
- Tests: unit 103/0, CITY 63/0, NET 49/0, MATCH 25/0 (and 20/0 in Riyadh, Cairo, Dubai), BOT 9/0,
  MOVEMENT 29/0.

### Same day — The Umayyad Mosque (and Al-Azhar) as great courtyard mosques

- A mosque of 6000 m² or more that nearly fills its rectangle (`CityMap._great_mosque`) is now
  drawn as a great courtyard mosque instead of one block with a dome: 12 m outer walls with
  crenellations round an open courtyard; the prayer hall along the wall towards Mecca (by city:
  Damascus 167°, Cairo 136°, Riyadh 245°, the Gulf 255°) under grey gabled lead roofs; a higher
  transept across its middle with a great arch onto the courtyard and an octagonal drum with
  windows and a dome; two-storey arcades on the courtyard's other three sides; the small domed
  treasury on eight columns in the courtyard; three minarets (square in the middle of the far wall,
  a tall square one with a spire at the east end of the qibla wall, a round one at the west end).
  Closed as every mosque (no gate, no fighting). Walls, halls and minaret shafts are solid.
  It applies to the Umayyad Mosque (Damascus) and Al-Azhar (Cairo); Riyadh's large mosques do not
  fill their rectangles enough and keep the simple form.
- `_mosque_top` now shares the new `_dome`; new helpers `_gable`, `_square_minaret`, `_circle`.
- Showcase: two shots per great mosque (from the south-west and from the north, from above).
  Shots: docs/shots/umayyad_north.png, umayyad_air.png. (No matching "before" shot: the old
  street shot of the mosque stood under the covered souq and showed only its roof beams.)
- CITY: new check "a great mosque's courtyard is open and its minaret stands" (courtyard ground
  0.0 m, minaret shaft top 35.2 m, in Cairo and Damascus); the sky-ray roof check now leaves out
  walled forts and great mosques (open courtyards by design; it had picked Al-Azhar's courtyard).
- Tests: unit 103/0, CITY 65/0, NET 49/0, MATCH 25/0 (and 20/0 in Damascus and Cairo), BOT 9/0,
  MOVEMENT 29/0.

### Same day — Light thrown back off the sand onto walls in shade

- The GL renderer has no bounced light, so a wall facing away from the sun got only the sky's
  light from above and looked nearly black (the owner's "graphics weak"). Each time of day now
  has a weak warm directional light with no shadows and no highlights, from low on the side away
  from the sun, travelling up towards the walls in shade (`TimeOfDay.set_bounce`; energy morning
  0.3, noon 0.4, sunset 0.22, none at night).
- Before/after (left/right): docs/shots/bounce_fort_before_after.png (Al Masmak's gate wall in
  shade), bounce_street_before_after.png (a Riyadh lane).
- Cost: one more directional light without shadows; not measured separately (the run-to-run
  spread on this machine is larger than such a light's cost).
- Tests: unit 104/0 (new: bounce light shines up, towards the sun's side, weak, none at night),
  CITY 65/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Window frames and ledges in the districts

- Every window in a district gets a frame round it standing a little out from the glass (dark
  painted wood in the old towns, aluminium in modern Abu Dhabi) and a pale ledge under it that
  catches the light (`_window_frame`; `_opening` now shares `_opening_at`). Windows read as
  windows instead of black rectangles on the plaster. Before/after (left/right):
  docs/shots/window_frames_before_after.png (Riyadh).
- Tried first: darkening walls towards the street in the vertex colours; it changed nothing
  visible (pixels identical), because the building shader already lays dust and grime along the
  foot of every wall: reverted.
- Tests: unit 104/0, CITY 65/0, NET 49/0, MATCH 25/0 (one run of three failed "both clients
  joined and see the team roster" while the machine's load average was 105 from other programs;
  the two runs around it passed), BOT 9/0, MOVEMENT 29/0.

### Same day — A 360 m fighting area in the districts (was 240 m)

Owner: the area is small; keep improving until the game is complete, learning from games like
PUBG.
- `CityMap.PLAY_HALF` 120 -> 180 m: the fighting area is a 360 m square (where the district is
  that big). Open houses: Riyadh 10 -> 32, Cairo 97 -> 174, Damascus 67 -> 111, Dubai 29 -> 38,
  Abu Dhabi 1 -> 2; places for bots in houses and courtyards: Riyadh 51, Cairo 239, Damascus 85,
  Dubai 66, Abu Dhabi 7 (Qasr Al Hosn is now inside Abu Dhabi's area, with its courtyard places).
- The bigger area brought new cases, fixed:
  - Damascus team spawns stood against the Umayyad Mosque's wall: the mosque is built on its
    footprint's rectangle, which reaches past the footprint where it does not fill it. Now the
    footprint in the data is replaced by that rectangle before anything uses it
    (`_square_great_mosques`, `_great_rect`), so spawns, streets, routes and the minimap see the
    walls where they stand (the same cause had blocked one Damascus doorway).
  - Bodies keep 1.6 m from a city wall's line (`_room_for_body`).
  - An upstairs window is left out where a neighbour stands right outside it (checked per
    window, not only at the wall's middle).
  - The CITY route walker gets 90 s (a route that goes round a block in Dubai is ~150 m).
- Known: the Cairo match test fails at "both clients joined" while the machine is under heavy
  load (load average 44-105 from other programs): both clients build the district in the same
  process one after the other (12.8-13.0 s each, the same before and after this change), the
  process stops answering for that long and the server drops one client. On a slow phone a
  single client could hit the same limit (30 s). Next: build a district over several frames so
  the game keeps answering (and the loading screen can show progress). The join wait in the test
  is now 70 s (it did not help on its own).
- Tests: unit 104/0, CITY 67/0, NET 49/0 (one earlier run failed "client prediction agrees" under
  the same load, the rerun passed), MATCH 25/0, matches 20/0 in Riyadh, Damascus, Dubai and Abu
  Dhabi, Cairo as above; BOT 9/0, MOVEMENT 29/0.

### Same day — District facades drawn on worker threads: the client's build stops the game for 4-7 s, not 13 s

- Timed the client's Cairo build by phase: buildings 11.7 s of it (facades 7.2 s: 48,058 windows,
  frames 3.3 s, mashrabiyas 3.7 s; committing the meshes 3.1 s), street graph 2.5 s, the rest
  under 0.3 s. (The window frames of the last step had added about 5 s; turning quads into single
  triangle-fan calls saved nothing measurable.)
- The windows, doors, mashrabiyas, vents and wind-tower slots are now drawn after the build, chunk
  by chunk on `WorkerThreadPool` tasks (they only read the map data and the building index; the
  lit-window tool is passed in instead of a shared member), as mesh arrays; the main thread only
  turns them into meshes. The district's loading screen stays up until they are in
  (`CityMap.facades_pending` / `facades_done`), while the game keeps running and answering the
  server underneath.
- Cairo, headless: build 13.0 s before -> 4.0 s (7.4 s in a second, more loaded run); facades in
  3.9 s more with the main loop running (its longest frame 852 ms, adding the meshes). Street
  shots look the same as before (window frames, ledges, mashrabiyas).
- Tests: unit 104/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0, matches 20/0 in Damascus and
  Riyadh. The town match test and the Cairo match test fail at "both clients joined" with the
  machine at load average 100-148 (other programs): one client is dropped while the two clients
  and the server, all in one test process, take turns building. Not judged under this load; to
  be rerun on a quieter machine (both passed earlier today).

### Same day — Combat operations, step 1: the shrinking circle's rules

Owner: keep improving until the game is complete, learning from PUBG and the like. CLAUDE.md's
second play style, combat operations (PUBG / Arma feel: squads, a shrinking zone, loot,
extraction), starts here.
- `ShrinkingZone` (core/match/shrinking_zone.gd, pure logic, server-decided, sent as a 12-number
  array): the first circle holds the whole fighting area; five phases of wait (the next circle
  shown) and close (40/30, 30/25, 25/20, 20/15, 15/15 s), each next circle 0.6, 0.6, 0.55, 0.5
  and finally 0 of the current radius, its centre anywhere that keeps it inside the current
  circle and the fighting area (a seeded random: every machine gets the same circles); health
  lost per second outside 2, 4, 6, 9, 14.
- Unit tests (new test_zone.gd): the first circle covers the area's corners; every next circle
  lies inside the current one with its centre in the area, to the end at radius 0; half way
  through a close the radius is half way; outside hurts, later phases more; the same seed gives the
  same circles, and a zone sent and rebuilt from its array stays the same as it goes on closing.
- Next: the mode itself on a district (the circle drawn in the world and on the minimap, damage
  outside, weapons lying in the houses, last team standing).
- Tests: unit 108/0, CITY 67/0, NET 49/0, MATCH 25/0 (it had failed at "both clients joined"
  twice at load average 100-148; passed once the load fell to 36), BOT 9/0, MOVEMENT 29/0.

### Same day — Combat operations, step 2: the circle in a real match

- New match mode "op" (`--wow-match=op`; main menu: "Combat operation: <city>" next to each
  district): a team match (teams of four, bots) where, once play starts, the server runs a
  `ShrinkingZone` over the fighting area (seeded by the round), and everyone alive outside it loses
  health each tick (`_tick_zone`; the circle is the "killer", shown as "the circle" in the kill
  feed and scoring for nobody). The circle goes to clients in the match snapshot (now 8 parts).
- Drawn: a tall pale-blue curtain on the safe circle in the world (`ZoneView`), and on the minimap
  the circle now (blue) and the next one while waiting (white).
- Bots patrol only inside the circle being closed to (or head for its centre).
- Respawns, scoring and the end are still the team match's: last team standing, loot in the
  houses and no respawn come next.
- Shots: docs/shots/operation_circle.png (Riyadh, the circle's arc on the minimap and the curtain
  at the top left), docs/shots/menu_operations.png.
- Tools: `--wow-hitch-shots=<dir>` saves a screenshot at each 10 s mark of a hitch run.
- New suite tests/run_op_tests.gd (server and client over ENet, the town): play starts with a
  circle on both; the first circle holds the whole fighting area; the client's circle matches the
  server's (84.9 / 84.9 m); a player outside loses health (100 -> 97 in 1.5 s), one inside does not.
- Tests: unit 109/0 (new: bots patrol inside the circle), CITY 67/0, NET 49/0, MATCH 25/0,
  BOT 9/0, MOVEMENT 29/0, OP 5/0.

### Same day — Less "2D": shadows on the low tier, head and weapon move with the steps, bodies turn smoothly

Owner: "it moves as if it were 2D" — the camera, the soldiers and people, the weapon in hand and
the buildings all (his answers).
- Low tier now has sun shadows to 40 m (was none: AutoQuality drops slow matches to low, and a
  world without shadows reads flat). Cairo/Riyadh TDM on low, 22 s: 48.7 fps before, 49.3 after
  (within the spread). Before/after (left/right, different spawn views):
  docs/shots/low_tier_shadows_before_after.png.
- Camera: the step bob is 3.4 cm at a run (was 2.2), and the head now nods with each step and rolls
  from foot to foot (pitch and roll a third of the bob, in radians per metre).
- Weapon in hand: the walk bob is 2 cm sideways and 1.6 cm down (was 1.2 / 1.0) and the weapon
  rolls with the steps.
- Other players' and bots' bodies turn smoothly to their facing (eased at 14/s) instead of in one
  frame; their aim and hit boxes are unchanged (server state).
- Tests: unit 109/0, CITY 67/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0, OP 5/0.

### Same day — Combat operations, step 3: one life a round, last team standing

- In an operation a player or bot who falls while the round is on stays down (no respawn); when
  one team has nobody left standing the other wins the round (`TdmMatch.end_round`; nobody left on
  either side: a draw), the results show, and the next round brings everyone back with a new
  circle (seeded by the round).
- HUD in an operation: the two big numbers are the players still standing on each side (not
  kills); under them "the circle closes in N s" while it waits, "the circle is closing", and
  "last team standing wins" once it is done. Shot: docs/shots/operation_hud.png (Damascus,
  4 v 4 standing, "closes in 26 s", the next circle in white on the minimap).
- OP suite, new checks: a fallen player stays down past the respawn time while the round goes on;
  with team 1 all down team 0 wins the round; the next round starts with everyone back and a new
  circle.
- Tests: unit 109/0, CITY 67/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0, OP 8/0.
- Next: weapons and armour lying in the houses to pick up (loot), starting with a pistol only.

### Same day — Combat operations, step 4: start with the pistol, find guns in the houses

- When an operation's round starts everyone (players and bots) has the pistol in hand and an
  empty long gun; up to 60 long guns (rifle, marksman rifle, shotgun, seeded by the round) lie in
  the places inside houses and fort courtyards and at some street corners of the fighting area, a
  full magazine and two more each (`_place_loot`); last round's are cleared. They do not vanish
  after 90 s like dropped guns, and do not count towards the 20 dropped guns kept.
- A long gun with nothing left to fire stays put away: asking for it gives the pistol
  (`Loadout.step`, server and prediction alike); picking a gun up brings it to the hands; an empty
  gun is not dropped when another is picked up.
- Bots with only the pistol head for the nearest guns inside the circle and pick one up when they
  pass over it.
- Fixed on the way: a gun's ground model was built before it was in the scene tree (its parts are
  measured in world space), printing "!is_inside_tree()" errors for every dropped or placed gun.
- Shot: docs/shots/operation_pistol_start.png (Riyadh: pistol in hand, a bot with its pistol,
  4 v 4 standing, "the circle closes in 36 s").
- Tests: unit 110/0 (new: an empty long gun stays away, a picked-up one comes to the hands), OP
  11/0 (new: the player starts with the pistol and an empty long gun; 21 guns about the town, 60 in
  Cairo; standing on one, it is picked up loaded), CITY 67/0, NET 49/0, MATCH 25/0, BOT 9/0,
  MOVEMENT 29/0.

### Same day — Combat operations, step 5: armour vests and first-aid kits

- About one loot place in five now holds an armour vest and one in five a first-aid kit (the rest
  long guns). Picking up a vest puts it on (condition 100; a worn one is left if yours is full): it
  takes 35% off every hit from a weapon and loses 12 per hit (CLAUDE.md: "armor vest -35% damage,
  loses condition per hit"; the circle is not stopped by it). A first-aid kit heals 60 at once (left
  lying if you are at full health). Vests come off at respawn.
- The vest's condition is in the player snapshot (protocol 7 -> 8) and shows as a blue-grey bar
  under the health bar while worn; the pickup prompt names it ("pick up: armour vest" /
  "first-aid kit"); vest and kit lie as small box models (olive plates with straps; a white case
  with a red crescent). Unarmed bots still head only for guns.
- No screenshot of a vest or kit on the ground (none in the views the tools take); covered by the
  OP checks below.
- OP suite, new checks: vests and kits lie about the area; with a vest on a 20-point hit takes 13 and
  wears the vest (88 left); a kit heals (87 -> 100).
- Tests: unit 110/0, OP 14/0, NET 49/0, MATCH 25/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Combat operations, step 6: watching a teammate after falling

- After falling in an operation the view follows a teammate still standing, from over their
  shoulder (`SpectateCam`, client side), until the round ends; the fire button moves on to the next
  teammate. The centre line reads "watching <name> (fire: next teammate)", or "out until the next
  round" when nobody on the team is left. The own camera comes back at the next round.
- Tools: `--wow-hitch-die=<s>` makes the host's player fall at that time (to look at what follows).
- Shot: docs/shots/operation_spectate.png (Riyadh: fallen at 12 s, watching bot 3 at 20 s, 4 v 3
  standing).
- Tests: unit 110/0, OP 14/0, NET 49/0, MATCH 25/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Combat operations, step 7: the parachute drop

- An operation's round now starts as PUBG's does: everyone (players and bots) 90 m over the
  fighting area under a parachute, each team spread over the half of the area on its side (seeded
  by the round), coming down at 5.5 m/s and steered across at up to 7 m/s with the movement keys
  (no shooting until landed); the parachute goes when the feet touch the ground or a roof
  (`NetPlayer.chute`, simulated on the server and in the client's prediction alike; in the snapshot,
  protocol 8 -> 9). A canopy with four cords hangs over each body coming down.
- Shots: docs/shots/operation_drop_air.png (Riyadh at 10 s: 90 m up, the others' canopies in the
  distance), operation_drop_landed.png (20 s: landed on a roof, another soldier still under his
  canopy at the top left).
- OP suite, new checks: the round starts under a parachute 90 m up; it brings the player down to
  land (0.0 m).
- Tests: unit 110/0, OP 16/0, NET 49/0, MATCH 25/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0.

### Same day — District build: 4.0 -> 2.8 s blocking on a client (Cairo)

- Timed the street-graph phase: keeping house places reachable took 2.05 of its 2.07 s: for each
  place whose nearest street point is behind a building, every street point within 150 m had its
  line tested. Now the candidates are sorted by distance and the first clear one is taken (the same
  answer: the nearest clear point), 76 ms.
- Also indexed for the "room for a body" check: the city walls' segments (with bounds) and the
  palms and lamps (4 m grid). No measurable gain on its own; kept as it scales with bigger maps.
- Cairo headless: client build 4.0 s -> 2.8 s (server 3.5 -> 2.6 s); facades still follow on worker
  threads. House places unchanged (Cairo 239, Damascus 85, Dubai 66, Abu Dhabi 7).
- No visual change: no screenshots.
- Tests: unit 110/0, CITY 67/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0, OP 16/0.

### Same day — Outside the circle: a blue screen edge and the distance to safety

- Standing outside an operation's circle the screen's edges now go blue (the hurt vignette stays
  red when it is stronger) and the centre line reads "outside the circle — N m to safety" (as
  PUBG warns). The circle's curtain is drawn brighter at the ground, fading out upwards, with slow
  bands rising through it (from inside it had read as a dark wall).
- Tools: `--wow-hitch-out=<s>` keeps the host's player just outside the circle from that time.
- Shot: docs/shots/operation_outside_circle.png (Riyadh: blue edges, "6 m to safety", health going
  down, the banded curtain).
- Tests: unit 110/0, OP 16/0, NET 49/0, MATCH 25/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Android build rebuilt with everything since stage 10

- `godot --headless --export-debug "Android Phone"`: done with no errors in the log; the APK
  (builds/android/world_of_warriors_phone.apk, not in git) is 323.7 MB (322.9 MB on 2026-10-23),
  1,070 files. Checked inside it: the five district files (data/maps/*.json, Cairo 463 KB) and the
  new scripts (shrinking zone, circle curtain, spectator camera, automatic graphics).
- Not run: no phone is attached (`adb devices` lists none), and the emulator was not started with
  the Mac this loaded (it stopped responding at load average 200+ last time). Worth trying on a
  real phone: the districts' facades are drawn on worker threads, and AutoQuality should take a
  phone down to low by itself.
- No code change; tests as in the last entry.

### Same day — Combat operations, step 8: the supply drop

- Once a round, 50 s into play, a supply crate comes down under a red parachute (22 s from 110 m)
  at the street point nearest a seeded spot inside the circle being closed to; red smoke rises
  where it will land, the HUD says "a supply drop is coming down", and a red square marks the
  place on the minimap. Where it lands it leaves a marksman rifle with three spare magazines, a
  vest and a first-aid kit (server: `_tick_airdrop`; clients get the place and fall time in one
  reliable message and draw the crate falling).
- Shot: docs/shots/operation_airdrop_message.png (the announcement fading in Riyadh; the crate
  itself fell outside that view).
- The first version of the OP check stood all players on one spot inside the circle to keep the
  round going: the bots shot each other at point blank, a team was wiped out and the round
  restarted before the drop. The check now brings the drop forward instead.
- OP suite, new checks: the drop is announced and the client knows where (same place); where it
  lands there is a scoped rifle.
- Tests: unit 110/0, OP 18/0, CITY 67/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Combat operations, step 9: knocked down and revived

- In an operation the first fall knocks a player down instead of killing them while a teammate
  still stands (as in PUBG's squads): they crawl at half the prone pace and cannot fire, aim, reload
  or jump; their health becomes a bleeding pool of 100 that drains 4 a second (and takes further
  hits); at 0 they are out for the round. A standing teammate holding USE within 1.6 m revives them
  in 5 s, back with 25 health; a revive let go of slips back at twice the rate rather than
  resetting (a moment's gap or a late packet does not lose it). When nobody on a team is left
  standing, its knocked players are out (so the round still ends on the last team standing).
- Bots: a bot with no enemy in view goes to a knocked teammate within 40 m and, standing beside
  them, revives them.
- HUD: knocked, "knocked down — a teammate can revive you (N%)"; beside a knocked teammate, "hold
  F to revive <name> (N%)". Knocked state and revive progress are in the snapshot (protocol 10).
- Test knob: `bots_passive` (bots stand and hold their fire); the OP suite uses it, since bots
  shooting the players made its health checks flaky (seen: "one inside does not lose it to the
  circle (100 -> 65)").
- Shot: docs/shots/operation_knocked.png (Riyadh: knocked, the health bar now the bleeding pool).
- OP suite, new checks: the first fall knocks down instead of killing; a teammate holding USE
  beside them revives them (back with 25.0); knocked and hit again, the player stays down. Three
  runs in a row passed.
- Tests: unit 110/0, OP 20/0, CITY 67/0, NET 49/0, MATCH 25/0, BOT 9/0, MOVEMENT 29/0.
- Owner (just now): learn from Call of Duty too, not only PUBG: the feel of the shooting next.

### Same day — Call of Duty feel: score popups, streak calls and a UAV at three in a row

Owner: learn from Call of Duty too, not only PUBG.
- A kill now shows a score popup under the crosshair that rises and fades ("+100", or "+150
  headshot"), and calls out multi-kills (two within 4 s: "double kill"; more: "N kills at once")
  and streaks ("N in a row" from three kills without dying).
- Kill streak reward as in Call of Duty: three kills in a row without dying put up a UAV for the
  killer's team for 20 s: every enemy shows on their minimaps (otherwise only enemies who just
  fired). The server counts streaks (a death resets them) and tells every client; the HUD says
  "UAV up: the enemies are on your minimap" or "enemy UAV up".
- Tools: `--wow-hitch-kill=<s>` credits the host's player with three headshot kills from that time
  (to look at the popups and calls).
- Shot: docs/shots/cod_score_streak.png (Riyadh TDM: "+150 headshot", "3 kills at once", three
  headshots in the kill feed, 3-0).
- MATCH suite, new check: three kills in a row put up a UAV for the killer's team, on the server
  and at client A (and not for the other team).
- Tests: unit 110/0, MATCH 26/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0, OP 20/0.

### Same day — Domination (Call of Duty) in the towns and districts

- New match mode "dom" (`--wow-match=dom`; main menu: "Domination: <city>" beside each district's
  team match and operation): three flags A, B, C along the fighting area's long side (near each
  team's end and in the middle). Standing within 6 m of a flag with no enemy there takes it (8 s
  alone, half that with two; an enemy flag is first pulled to nobody's, then taken); a contested
  flag does not move; each flag held earns its team a point every 3 s; first to 150 wins. Kills do
  not score in this mode (`TdmMatch.kills_score`, `score_limit`, `add_points`).
- `Domination` (core/match/domination.gd, pure logic, server-decided, sent in the match snapshot
  as a 9th part); bots head for the flags their team does not hold.
- Drawn: a pole with a banner over a ring at each flag, the banner in the holding team's colour
  (white: nobody), the letter floating above (`FlagView`); under the score a row "A B C" in the
  holders' colours, blinking while one is being taken, and "hold the flags: first to 150 points".
- Shots: docs/shots/domination_hud.png (Riyadh: the goal line and the A B C row),
  docs/shots/menu_modes.png (team match, operation and Domination for each city).
- New unit tests (test_domination: flags along the long side; one player takes a neutral flag in
  8 s, two in 4; a contested flag stays; one flag held 30 s earns 10 points; an enemy flag pulled
  past the middle is nobody's; sent and rebuilt unchanged) and a new suite tests/run_dom_tests.gd
  (server and client over ENet: three flags on both; alone at A the player takes it for its team;
  the client sees it; it earns 2 points in 7 s; a kill does not score).
- Tests: unit 113/0, DOM 5/0, OP 20/0, MATCH 26/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Domination: flags on the compass and minimap; bots actually take them

- The compass band shows each flag's letter at its bearing in the holder's colour (and an
  operation's supply drop as a red mark); the minimap shows each flag as a disc in the holder's
  colour with its letter. Shot: docs/shots/domination_compass_minimap.png (Riyadh: B and C on the
  compass, A on the minimap).
- Found with a headless trace of a Riyadh Domination match (server only, bots on both sides,
  flags and each bot's distance to the nearest flag every 10 s), fixed one by one:
  - flags were placed on the fighting area's centre line, which can fall inside houses: each flag
    now stands on the open street point nearest its place;
  - bots walked to a flag and walked on (a new patrol goal every few seconds): a bot at a flag its
    team does not hold now stays on it until it is taken;
  - bots kept following the ways they had picked in the warm-up, before the flags existed: their
    ways are dropped when the flags (or an operation's circle) appear;
  - bots walked to objectives at a stroll: on patrol in Domination and operations they now run
    (`BotBrain.hurry`).
  Trace before: 0-0 after 40 s, then one flag at 50 s (bots passing by). After: one flag taken at
  20 s, a second at 50 s, 7-16 at 70 s (the middle flag fought over).
- Tests: unit 113/0, DOM 5/0, OP 20/0, MATCH 26/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Call of Duty's death screen

- Killed, the view now turns smoothly to face the killer while down (unless watching a teammate
  in an operation), and the centre line reads "killed by <name> — <weapon>, <N> m — <H> health
  left" (as Call of Duty's death card shows). The victim's side records the killer from the kill
  feed (`killed_by`; the circle and suicides leave it empty).
- Shot: docs/shots/death_card.png (Riyadh, the tool's staged kill: "killed by bot 1 — assault
  rifle, from 191 m — 100 health left", the view turned towards bot 1).
- MATCH suite, new check: killed by an enemy bot, A's death screen knows who. (The first version
  picked an enemy bot that was alive; after the UAV check none was: fixed.)
- Tests: unit 113/0, MATCH 27/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0, OP 20/0, DOM 5/0.

### Same day — Kill Confirmed (Call of Duty); vests and kits now reach clients

- New match mode "kc" (`--wow-match=kc`; main menu: "Kill Confirmed: <city>", a fourth button per
  district): a kill alone does not score; the fallen drop a glowing tag (red to the viewer if it
  is an enemy's, blue if a teammate's). Walking over it picks it up (no button, within 1.4 m): an
  enemy of the fallen confirms the kill and scores a point for the team ("+1 kill confirmed"), a
  teammate denies it ("kill denied"); first to 40 wins. Bots with nobody to fight run over tags
  lying within 30 m.
- Bug found while adding it: clients only accepted pickups that were weapons, so the vests and
  first-aid kits of combat operations (step 5) were on the server and the host but never shown to
  joined players. Clients now take every pickup kind. OP suite, new check: "the client sees them
  too".
- Shots: docs/shots/kill_confirmed_hud.png (Riyadh: "pick up the enemies' tags: first to 40", three
  kills and still 0-0), docs/shots/menu_modes.png (four modes per district).
- New suite tests/run_kc_tests.gd (server and client over ENet): a kill alone does not score; the
  fallen enemy drops a tag; the client sees it; walking over it confirms the kill (a point);
  picking up a teammate's tag denies it (no point to anyone).
- Tests: unit 113/0, KC 6/0, OP 21/0, DOM 5/0, MATCH 27/0, CITY 67/0, NET 49/0, BOT 9/0,
  MOVEMENT 29/0.

### Same day — The modes in one guide; the town in every mode; a menu that scrolls

- docs/MODES.md: every match mode (team deathmatch, combat operation, Domination, Kill Confirmed,
  free for all), how to start each from the menu or the command line, how each is won and what is
  in it, and what all team modes share (score popups, streaks and UAV, death card).
- Main menu: the town now has its operation, Domination and Kill Confirmed buttons beside its team
  match; the online-range panel scrolls (with every mode for every district it had grown taller
  than a 720-pixel screen, pushing the join row off the bottom). Shot: docs/shots/menu_modes.png.
- Autoplay (menu to game and back, Arabic): AUTOPLAY PASS.
- Tests: unit 113/0, MATCH 27/0, NET 49/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0, OP 21/0, DOM 5/0,
  KC 6/0.

### Same day — Second kill streak (Call of Duty): mortar barrage at five kills

- Five kills in a row without dying call a mortar barrage for the team: up to three shells, aimed
  at enemies standing at that moment (within 2.5 m; never inside a mosque), the first 3.5 s after the
  call and then 0.7 s apart. The calling side reads "mortar barrage on the way", the other "enemy
  mortar incoming — get under a roof!", and both see blinking red rings on the minimap where the
  shells will land. A shell that meets a roof bursts on it, so the people under it are safe. The
  blast uses the grenade's rules (now shared in `_blast`): falloff, line of sight, team rules.
  Killed by a shell, the death card names the mortar instead of the caller's gun.
- Tool: `--wow-hitch-mortar=<s>` (the host calls it) and `--wow-hitch-mortar-in=<s>` (an enemy bot
  calls it on the host's side).
- Shots: docs/shots/mortar_called.png (Riyadh, the caller's message), docs/shots/mortar_incoming.png
  and docs/shots/mortar_minimap.png (on the receiving side: the warning, and two rings on the
  minimap, one on the player and one on a teammate).
- New suite tests/run_streak_tests.gd (server and client over ENet): the fifth kill calls 3 shells;
  the client is told where; an enemy kept on a mark is hit when the shell lands (100 -> 0); every
  shell lands and the marks clear on both sides.
- Tests: unit 113/0, STREAK 5/0, MATCH 27/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0, OP 21/0,
  DOM 5/0, KC 6/0.

### Same day — The mortar's roof rule is now tested (and the test proven to catch it)

- STREAK suite, two new checks: the town has a roofed room (found by casting down a grid: the
  first hit at least 2.5 m up with the same height 1.5 m away on every side, so a roof and not the
  top of a wall, and a floor 2.2 m or more below it); an enemy standing on that floor is not hurt
  by a shell brought down on the spot (100 -> 100).
- Proven to catch a regression: with the roof rule taken out of `_tick_shells`, the check fails in
  2 runs of 2 (100 -> 0); with it, it passes in 2 of 2. A first version waited for the shell over a
  few frames and passed once even without the rule (a bot's own step could move it off the spot
  before the blast); the shell is now landed in the same call that places the bot.
- No game code changed in this step (only tests/run_streak_tests.gd), so there are no new
  screenshots; the full suites were run on this code in the previous step.
- Tests: unit 113/0, STREAK 7/0.

### Same day — Mortar shells whistle in and are seen falling

- New sound `assets/audio/weapons/mortar_whistle.wav`, synthesised by
  `tools/audio/make_mortar_sounds.py` (our own work, no samples; listed in docs/ASSETS.md): 1.6 s,
  a tone gliding down with air hiss, growing louder. Measured from the file: peak 1863 Hz at
  0.1 s, 1582 Hz at 0.5 s, 1160 Hz at 1.0 s, 738 Hz at 1.5 s; RMS 0.014 -> 0.027 -> 0.071 -> 0.148.
- Every side plays it 1.6 s before each shell lands (3D, 12 m above the mark) and shows the shell
  (a small dark body) coming down over its last 0.45 s from 90 m (`_shells_falling`).
- No screenshot of the falling shell: it is on screen for under half a second, high above, and the
  staged runs did not catch it; it is covered by the automated check below instead. (No
  matplotlib here for a spectrogram picture; the numbers above stand in.)
- STREAK suite, two new checks: the client hears the shells whistle in; and sees one falling above
  its mark.
- Tests: unit 113/0, STREAK 9/0, MATCH 27/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0, OP 21/0,
  DOM 5/0, KC 6/0.

### Same day — A player's own score on the scoreboard (Call of Duty)

- `TdmMatch.stats` is now [kills, deaths, score]. Score: 100 a kill, +50 for a headshot
  (`on_kill(killer, victim, head)`), 150 to each player of the taking side standing at a
  Domination flag when it is taken, 50 for a Kill Confirmed tag picked up (confirmed or denied);
  `add_score(id, points)` for the modes, only during play. Sent to clients in the roster (now
  [id, team, kills, deaths, score]).
- Scoreboard: a "score" column, rows ordered by score, then kills, then fewest deaths.
- Tool: `--wow-hitch-board=<s>` holds the scoreboard open.
- Shot: docs/shots/scoreboard_score.png (Riyadh, three staged headshot kills: "you" 450 = 3 x 150).
  No earlier shot of the scoreboard to put beside it.
- New checks: unit (a kill, a headshot kill, a teammate kill, a mode's points); KC (the kill and
  the tag make 150; the client's scoreboard has the same); DOM (taking a flag gives the player 150).
- Tests: unit 113/0, KC 8/0, DOM 6/0, CITY 67/0, NET 49/0, BOT 9/0, MOVEMENT 29/0, OP 21/0,
  STREAK 9/0, MATCH 27/0.

### Same day — Results screen: best player and your place

- At the end of a match the scoreboard shows, under "victory/defeat/draw", the match's best player
  by score and, if that is not you, your place ("best player: bot 4 — 600 points · you: 2nd of 8 —
  450 points"). Board order shared in `MatchHud._ahead` (score, then kills, then fewest deaths).
- Tool: `--wow-hitch-end=<s>` ends the match then; for the picture it first gives an enemy bot 600
  points (staged, so both halves of the line show).
- Shot: docs/shots/results_best_player.png (Riyadh: three staged headshot kills for the host, 450;
  the staged 600 for bot 4).
- Unit: board order (score over kills, then kills, then deaths, equal rows) — 114 tests.
- Tests: unit 114/0, MATCH 27/0, KC 8/0, DOM 6/0, STREAK 9/0, OP 21/0, NET 49/0, CITY 67/0, BOT 9/0,
  MOVEMENT 29/0.

### Same day — Fix: joined players had the wrong Kill Confirmed rules

- Bug: a client builds its match from snapshots, which carry the score but not the mode's rules,
  so a joined player in Kill Confirmed read "first to 30" (the team-deathmatch limit) instead of 40.
  (Domination had its own special case in the snapshot code.) Found while reading the code.
- New KC check written first, and it failed on the old code: "the client has the mode's rules too
  (first to 30 ...)". Fix: `_apply_mode_rules()`, used by the server when it makes the match and by
  a client when it first builds it (and when it learns it is Domination); the snapshot's Domination
  special case now calls it. The check then passed: "first to 40".
- Shot: docs/shots/kc_client_rules.png (a client window joined to a headless Kill Confirmed host
  in Riyadh: "pick up the enemies' tags: first to 40").
- Tests: unit 114/0, KC 9/0, DOM 6/0, MATCH 27/0, STREAK 9/0, OP 21/0, NET 49/0, CITY 67/0, BOT 9/0,
  MOVEMENT 29/0.

### 2026-10-25 — Hardpoint (Call of Duty); bots fight their way to an objective; menu rows

- New mode "hp" (`--wow-match=hp`): `core/match/hardpoint.gd` — one zone (radius 7 m) at a time,
  moving every 60 s through four places spread over the fighting area (snapped to open street
  points); one team alone in it earns a point a second, both teams in it contest it (nobody
  earns); first to 150. Each player in a held zone gets 5 points of their own a second
  (`TdmMatch.HOLD_POINTS`). Sent in the snapshot as a tenth part (PROTOCOL 11); clients apply the
  mode's rules through `_apply_mode_rules`.
- Shown in the world (`HardpointView`: ring, low see-through wall, light column, in the holder's
  colour, flashing when contested), on the compass, on the minimap (with the next place faintly)
  and in a line under the score ("zone ours — moves in 0:26").
- Bots: `BotBrain.objective` — a place to get to even while fighting: further than 0.7 x the
  radius from it, combat, investigating and searching all follow the way there (no hiding in
  cover), keeping a way only if it ends at the objective. Found by the new test: without it bots
  stopped to fight 15-30 m short of the zone and never got in. Test knob `bots_hold_fire` (bots
  move but never fire or throw) so the check measures where they go: with firing on, they got
  there in 2 runs of 3 (dying on the way); with it, 3 of 3.
- Main menu: with five modes the district grid ran off the screen; now each district (and the
  town) is a name with one row of five short mode buttons (`_mode_row`).
- Docs: docs/MODES.md (Hardpoint section).
- Shots: docs/shots/hardpoint_hud.png (Riyadh: "hold the zone: first to 150", "zone empty — moves
  in 0:26"), docs/shots/hardpoint_zone.png (the zone in the world), docs/shots/menu_modes.png.
- Tests: unit 117/0 (new test_hardpoint: places, hold/contest/move, round trip); new suite
  tests/run_hp_tests.gd 8/0 (zone on both sides with the limit; a point a second alone; own
  score; client sees it held; contested; moves on both sides; bots reach the new zone); DOM 6/0,
  KC 9/0, MATCH 27/0, STREAK 9/0, OP 21/0, NET 49/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0; autoplay
  PASS.

### Same day — Checked: Domination bots take flags on their own (no change needed)

- After Hardpoint showed bots stopping to fight short of an objective, checked Domination the same
  way. New DOM check: the client's player stands aside, the bots move again holding their fire;
  the enemy bots take a flag on their own within 60 s. It passed on the existing code (flags
  [0, -1, 1]: the player's A, B nobody's, C the enemy's). Also run three times with the bots
  firing (not kept in the suite): passed 3 of 3. So `BotBrain.objective` is left to Hardpoint.
- No game code changed; no screenshots.
- Tests: DOM 7/0.

### Same day — Killcam (Call of Duty)

- `scenes/range/killcam.gd` (`Killcam`, made with the UI): everyone's pose (feet, yaw, pitch, eye
  height, prone, alive, held weapon) is recorded 20 times a second, 5 s kept, and so are the shots
  seen (`note_shot` from `_show_remote_shot`). Killed in a mode with a respawn (not an operation,
  not by a mortar), 0.4 s later the last 2.4 s before the kill play again: the local player's
  camera is held (`NetPlayer.camera_held`) over the killer's shoulder (2 m behind, 0.55 m right,
  0.25 m up, along its recorded aim); two stand-in soldiers play the killer and the local player
  (the victim falls when it died); the killer's shots come again as tracers and flashes; the live
  players are hidden (`NetPlayer.replay_hidden`) and teammate markers are not drawn; the death
  card reads "KILLCAM" above it. When the player is back (or the killer gone) all is given back.
- Stall found and removed: the first killcam froze a frame for about 140 ms (measured 2 of 3
  runs, also at 40 s into a match, so not the start-up stalls). Bisected: not making the stand-ins
  (made once at the start now anyway), not the camera switch (the player's own camera is moved
  now anyway): putting on the team camo loaded its textures then. The two stand-ins are now drawn
  once, tiny, in front of the view after spawning, one in each team's camo; after that 3 runs of 3
  showed no stall (largest frame 68 ms, the machine's load).
- Bug found by the new test: on a client the kill RPC can arrive before the snapshot that has the
  player down, and the killcam stopped at once ("alive"); it now ignores "alive" until it starts.
- Tool: `--wow-hitch-killcam=<s>` (staged: the nearest enemy bot 8 m in front, facing the player,
  three shots, then the kill). Shot: docs/shots/killcam.png (Riyadh, from over bot 5's shoulder
  at the player's stand-in; "KILLCAM" over the death card).
- New suite tests/run_killcam_tests.gd (server and client over ENet; the client is given a
  killcam by hand since tests run without UI): poses recorded; killed by an enemy bot the killcam
  plays showing it; view held, two stand-ins, live players hidden; the view 2.1 m from the
  killer's head; back in play everything is restored.
- Tests: unit 117/0, KILLCAM 6/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0, STREAK 9/0, OP 21/0, NET
  49/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0; autoplay PASS.

### Same day — Killcam: the killer's shots heard again

- The killcam's replayed shots now carry the weapon and whether they were loud: loud ones flash
  and play the weapon's own report from where the killer stood (`RangeFx.gunshot`), suppressed
  ones only show the tracer. `Killcam.replayed_shots` counts them.
- Shot: docs/shots/killcam_shot.png (Riyadh, staged: a muzzle flash and tracer leaving the killer
  stand-in's rifle towards the player's stand-in).
- KILLCAM suite, new check: the killer's three shots play again with their sound (3 replayed,
  the weapon's sound count 3 -> 6).
- Tests: unit 117/0, KILLCAM 7/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0, STREAK 9/0, OP 21/0, NET
  49/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Tried and dropped: looking round under the loading screen

- Idea: the first-play stalls (frames of 90-150 ms in the first 40 s of a Riyadh match) might be
  shaders and meshes drawn for the first time; so, under the loading screen, turn the local camera
  all round (8 ways, 3 frames each) before play.
- Measured, three runs each, first 40 s, Riyadh team match (machine load 12-19): before 24/30/67
  frames over 40 ms with 8/3/14 over 100 ms; with the look round 28/38/44 with 10/5/7 over 100 ms.
  No difference beyond the noise, so it was taken out again (not committed).
- The stalls cluster just after the loading screen (0-2 s), at the end of the warm-up (10.4 s, when
  everyone is put back at their team's end) and later in the fighting; the cause is still not
  known (the engine's own per-frame figures do not point to scripts or physics).
- Follow-up probe (not committed): timing the bots' thinking each server tick showed no tick
  over 15 ms in a 35 s Riyadh run, while frames of 109-144 ms still came at 0.2, 3.5, 5.2 and
  7.0 s; so the bots are not the cause either. Left for a later look with a GPU/engine profiler.

### Same day — Fix: mortar kills no longer extend the caller's streak

- As in Call of Duty, kills made by a streak's own reward do not count towards the next one. Before,
  the barrage's kills went on the caller's streak (the new check read 7 after the shells killed
  two enemies). Now the shells' blasts are dealt with `_streak_blast` set, and `_damage` skips the
  streak count then (the kill still scores and shows in the feed).
- Check written first and failed on the old code ("still 7"); passes now ("still 5").
- Rules only, nothing new on screen: no screenshots.
- Tests: unit 117/0, STREAK 10/0, KILLCAM 7/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0, OP 21/0, NET
  49/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0.

### Same day — Final killcam; stand-ins no longer vanish after a jump

- Call of Duty's final killcam: when play turns to results within 3 s of a kill (not in an
  operation, not the circle), every side plays that kill again (`Killcam.start_final`, watched in
  `_watch_match_end`, the last kill taken from the kill feed), even with its own player alive; the
  centre reads "FINAL KILLCAM" and "<killer> killed <victim>"; the results board waits for it.
  While any killcam plays, the player's own rifle and crosshair are not drawn.
- Bug found from the pictures: a stand-in that jumps far within the stretch played (here the staged
  killer, moved 290 m across the map; in play, a respawn inside those 2.4 s) lost its body and
  showed only its rifle, its skinned body culled by where it had been. The stand-ins now cull by a
  fixed 3 m box (`custom_aabb`); the same jumping case then showed the body.
- Tool: `--wow-hitch-final=<s>` (staged: bots quiet, an enemy bot 8 m from a bot of the host's
  team, its team one kill from winning, then the kill). The first label used an arrow, which read
  the wrong way round in Arabic; it is words now ("bot 4 killed bot 1").
- Shots: docs/shots/final_killcam_before_fix.png (rifle floating, no body) and
  docs/shots/final_killcam.png (after: the killer's stand-in, the victim ahead; "FINAL KILLCAM").
- KILLCAM suite, two new checks: the match-ending kill plays for everyone as the final killcam
  (the client's own player alive); then it ends and the view is given back.
- Tests: unit 117/0, KILLCAM 9/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0, OP 21/0, NET
  49/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0; autoplay PASS.

### Same day — Soldiers and bots move smoothly on the host (the owner's "movement not smooth")

- Cause: on the host, other bodies (bots, and remote players) move only when the server steps them
  (every physics tick, every other tick for bots far from every player), while frames come at
  their own rate; the models stood still on roughly every other frame and then jumped two steps.
- Fix (`NetPlayer._between_steps`): on the server, for every body that is not the local player,
  the model is drawn between its last two steps by the time since the last one (physics ticks plus
  the interpolation fraction), one step behind (1/60 s, 1/30 s for far bots); a jump over 3 m (a
  respawn) is not eased, and a body that stood still and set off again is eased over one step. Only
  the drawing moves: hits are still decided on the server's bodies.
- The measuring tool was wrong too: it read the models in the middle of the frame's `_process`
  calls, so a body already stepped by physics but not yet given its offset looked like a double
  step. It now samples just before drawing (`RenderingServer.frame_pre_draw`).
- Measured (Riyadh team match, 40 s, corrected tool): before, one-frame stalls 38.9% and 45.9% of
  walking frames (two runs); after, 0.0% and 0.0%, sudden longer steps 1.1-1.2% (townspeople, for
  comparison: 0.0% stalls, 0.0% longer steps).
- No screenshots: the change is in motion, which a still picture does not show; the figures above
  are the evidence.
- Tests: unit 117/0, KILLCAM 9/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0, OP 21/0, NET
  49/0, CITY 67/0, BOT 9/0, MOVEMENT 29/0; autoplay PASS.

### Same day — Experience from matches (Call of Duty), kept on the character

- When play turns to results, the server works out each human player's experience,
  `TdmMatch.match_xp`: their own score / 10 plus 50 for a win, 25 for a draw, 15 for a loss; the
  host's own player takes it at once, the others by RPC (`_rpc_match_xp`). The player's side adds it
  to the loaded character with `Progression.add_xp` (the one progression shared by every mode) and
  saves; with no game loaded it is only shown. The results line now reads "+N XP", and with a
  character "level L (xp/next)" and "LEVEL UP!" when it brought a level.
- Arabic fix: the final killcam's line for your own kill read "you killed" with the third-person
  verb; it has its own wording now ("قتلت <victim>").
- Shot: docs/shots/results_xp.png (Riyadh, staged kills: 450 points and a win, "+95 XP"; no game
  loaded, so no level line).
- Tests: unit 118/0 (new: match_xp for a win, a loss, a draw with no score, a negative score);
  KILLCAM 10/0 (new: the match over, the server tells the client its experience: 15 for a loss with
  no score). Adding to a saved character is not run in a test (it would write to the player's real
  save slot); the code path is `Progression.add_xp`, itself unit-tested.
- Tests: STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0, OP 21/0, NET 49/0, CITY 67/0, BOT 9/0,
  MOVEMENT 29/0; autoplay PASS.

### Same day — Up onto the flat roofs

- Two-storey open houses now have a second flight, from the upper floor up to the roof, along the
  door's wall, with an opening cut in the roof (the roof slab and the upper ceiling are clipped
  round it, collision too); the roof is then walked on behind its parapet. Only where it fits beside
  the first stair, and only where one flight can climb it (`ROOF_RISE` 4.4 m: 4.2 m over a 4.4 m run
  was walked up in the suite). Kept in `CityMap.roof_stairs`. Counts: Riyadh 17, Damascus 48,
  Dubai 31; Cairo and Abu Dhabi none (their open houses are taller than one flight).
- First version put a flight in every two-storey house; the new check failed in Cairo (roof at
  14.4 m) and Abu Dhabi (21.2 m): a player could not climb 11-18 m in one 4.4 m run. Hence the limit.
- Tool: `--wow-hitch-roof=<s>` (at the foot of a roof flight, looking up) and
  `--wow-hitch-onroof=<s>` (on that roof). Shots: docs/shots/roof_flight.png (the flight and the
  sky through the opening), docs/shots/on_the_roof.png (on a Riyadh roof behind the crenellated
  parapet, the street and a minaret beyond).
- docs/CITIES.md: roofs, and the fighting area corrected to 360 m (it said 240 m).
- CITY suite, new check per district with a roof flight: a player starting on its first step on
  the upper floor ends on the roof under open sky (7.60 m up, roof at 7.6 m in Riyadh, Damascus,
  Dubai); a note where there is none.
- Tests: unit 118/0, CITY 70/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0,
  OP 21/0, NET 49/0, BOT 9/0, MOVEMENT 29/0; autoplay PASS.

### Same day — Bots (and an operation's loot) on the roofs

- Each house with a flight to its roof gets a place on the roof (`house_spots` entry marked
  "roof": the middle of the roof, or beside the opening), with its way from the street: the
  doorway, the first stair, across the upper floor, up the second flight and off onto the roof.
  Bots patrol to these places as to the others (`bot_patrol`), and an operation's loot is laid on
  them too (`_place_loot` uses the same places).
- Found by the new check: the first way stepped off the top of the flight straight into the
  parapet (short walls), then sideways up a 0.3 m ledge; neither could be walked. The flight to
  the roof now leaves 1.2 m before the far wall (a run of at least 4 m, else no flight), and the
  way steps straight off its top. Flights to a roof now: Riyadh 17, Damascus 45 (was 48), Dubai 31.
- CITY suite, new check per district with roofs: a player steered along the route from the street
  reaches the place on a roof (0.5-0.6 m off, 7.6 m up). The upstairs check now skips roof places.
- No screenshot: nothing new is drawn (the roofs and flights are the previous step's); the change
  is where bots and loot go.
- Tests: unit 118/0, CITY 73/0, BOT 9/0, OP 21/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC
  9/0, MATCH 27/0 (and 22/0 in Riyadh), NET 49/0, MOVEMENT 29/0.

### Same day — Helmets (PUBG); kits and tags lie the right way up

- New loot in combat operations, `KIND_HELMET`: put on with F like a vest; takes 30% off a
  headshot and loses 25 of its 100 each time (four headshots); the vest now covers the body only
  (as in PUBG), so a headshot goes past it. Loot roll: 15% vests, 15% helmets, 15% first-aid kits,
  the rest guns; the supply crate brings a helmet too. Synced in the snapshot's gear slot
  ([armour, helmet], PROTOCOL 12); a second bar under the vest's shows it.
- Bug seen in the first picture: every pickup was laid on its side as weapons are, so the helmet
  lay on its rim (and vests had stood on an edge, kits on their side). Now only weapons are; the
  dog tag, which had been turned back upright against that, now simply stands.
- Tool: `--wow-hitch-helmet=<s>` (stand by the nearest helmet; 3 s later wear a helmet and a vest).
  Shots: docs/shots/helmet_before.png (on its rim) and docs/shots/helmet_after.png (upright, and
  the health, vest and helmet bars) — on a Riyadh roof, where the last step's places put it.
- OP suite, four new checks: the vest does not stop a headshot (20 taken); helmets lie about; with
  a helmet a 20-point headshot takes 14 and wears it to 75; the client sees 75.
- Tests: unit 118/0, OP 25/0, KC 9/0, NET 49/0, MATCH 27/0, KILLCAM 10/0, STREAK 10/0, HP 8/0,
  DOM 7/0, CITY 73/0, BOT 9/0, MOVEMENT 29/0; autoplay PASS.

### Same day — Red zones in combat operations (PUBG)

- `start_red_zone` / `_tick_red_zone`: 75 s into a round's play and every 90 s after, a circle of
  35 m inside the safe one is marked on every side (`red_zone`, a red disc on the minimap, the
  warning "red zone: shelling soon — get under a roof!"); from 8 s later 14 shells fall at random in
  it over 10 s (never in a mosque). They use the mortar's shells (`_shells`, owner ZONE_KILLER):
  whistle, falling shell, burst on a roof that meets them (the people under it are safe), blast for
  everyone in the open. Shell drawing shared: `_show_shells`. Red-zone shells are not ringed one by
  one on the minimap (only the zone is), unlike the mortar's.
- Fixed on the way: a blast owned by ZONE_KILLER (id 0) would have been sent as a hit marker with
  `rpc_id(0)`, i.e. to every peer; such blasts send none now, and skip the team rule (they hurt
  everyone).
- Tool: `--wow-hitch-red=<s>`. Shot: docs/shots/red_zone.png (Riyadh operation: the red disc on
  the minimap, the warning).
- OP suite, two new checks: the red zone is marked on the client, 14 shells on their way; standing
  in the open on a shell's spot hurts (knocked down in the run). The first placement of the checks
  left the player at full health before the first-aid kit check, which then failed; moved after it.
- Tests: unit 118/0, OP 27/0, STREAK 10/0, KILLCAM 10/0, HP 8/0, DOM 7/0, KC 9/0, MATCH 27/0, NET
  49/0, CITY 73/0, BOT 9/0, MOVEMENT 29/0; autoplay PASS.

### 2026-10-25 — First run on a real phone (Tecno Spark 20 Pro): crash fixed, phone controls in life mode, real body

Device (over adb, the owner's phone): TECNO KJ6 (Spark 20 Pro), Android 13, MediaTek mt6789
(Helio G99), Mali-G57 MC2 (OpenGL ES 3.2), 12 GB, screen 2460 x 1080. Debug APK exported with
`--export-debug "Android Phone"` (323.8 MB) and installed with `adb install -r`.

Found on the phone, and done:
- Crash: entering any district killed the game within seconds, twice in two tries (native SIGSEGV
  in the AudioTrack thread, in Godot's mixer, from the phone's log). Cause: the ambience loops
  (wind, crowd, traffic) were QOA-compressed and their loop set at run time with the end at the
  sample count, one past the last sample; the phone's mixer read there. Now the loop is set where
  they are imported (forward, whole file, uncompressed PCM, about 4.4 MB for the three), and
  `Ambience.looped` only loads them. After this the Riyadh match ran 75 s and more with no crash.
  Unit test changed: the loop end must be the last sample's index (767999 of 768000, ...).
- Life mode had no touch controls at all (only the online range had them). `test_world` now adds
  the range's `TouchControls` with life mode's buttons (strike, jump, crouch, use, pause;
  `TouchControls.shown`); the stick and look drag drive the player through its input actions
  (pushed fully forward it runs), `Player.turn_view` turns the view, a strike works without a
  captured mouse (`Player.touch_mode`). Checked on the phone: a swipe on the stick walked and ran
  the player to the tents (stamina going down), the bench prompt showed.
- The phone's Back button quit the game at once. `config/quit_on_go_back=false`; Back now opens
  (or closes) the pause menu in life mode and in a match, and closes a panel or quits in the menu.
- 25 fps everywhere (life mode and Riyadh) with the 3D drawn at 2460 px. `Quality.screen_factor`:
  on phones the 3D is drawn at about 1280 px across (the HUD stays sharp); Riyadh then ran at
  30-36 fps (automatic graphics had already gone to low). Shot: docs/shots/phone_riyadh.png.
- The keyboard help lines are hidden on touch screens (both HUDs).
- The owner: "the player's body is not real". The life-mode player is no longer the block figure:
  `LifeBody` wraps a Rocketbox person (as the townspeople) with motion-capture walk, run and sit,
  with the same calls as CharacterModel; hidden in first person (HEAD_LAYER). Only the young
  avatars are used (by skin tone), chosen from a lineup rendered with the new
  tools/avatar_lineup.gd (docs/shots/avatar_lineup.png). Not shown yet by this body: crouching and
  the punch. Shots: docs/shots/life_body_after.png (autoplay), docs/shots/phone_life_touch.png
  (on the phone, before the body change).
- Parked, not committed: bots fleeing shells and leaving red zones (the new OP check passed in only
  part of the runs; a patch is kept aside).

Still to do on the phone (owner's points): the life-mode world itself is still the old blocky
camp (cones for dunes, triangle tents) — next; buttons overlap the life-mode HUD panels; a
controls/settings screen like the phone shooters' (sensitivity, button size and opacity, layout).

Tests: unit 118/0, NET 49/0, MATCH 27/0, OP 27/0, CITY 73/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0,
STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay PASS (Arabic).

### Same day — Life mode's ground: real dunes instead of toy shapes

- The life-mode world stood on a flat plane with sphere "dunes" and ellipsoid "rock hills". Now
  `test_world.ground_height` (pure, seeded) drives `MapKit.build_terrain`, the online maps'
  heightmap terrain with their photo sand (gravelly sand) and rock on steep faces: rounded dunes,
  the three rock hills as broad rises, a climb towards the edge; flat (height 0) where the camp,
  training ground, village and oasis stand and along the three paths, so nothing built there
  moved. Loose rocks now sit on the ground. The far cone mountains are still there (next to
  replace, with the tents, crates and palms).
- Shots: docs/shots/life_world_before.png and docs/shots/life_world_after.png (the camp),
  docs/shots/life_oasis_terrain.png (the oasis among dunes).
- Tests: unit 118/0; autoplay PASS (walks the camp, the training ground, the oasis, the fire at
  night, the menus). The online maps are not touched.

### Same day — Phone controls laid out like the phone shooters, with settings

- The owner: "buttons like the other games". `TouchControls` re-laid out as PUBG / Call of Duty
  mobile: the stick always shown resting at the bottom left (a thumb takes it from where it lands;
  a mark at the top of the ring while pushed far enough to run); a second fire button on the left
  above the stick; aim above the big fire button; jump, crouch and a new prone button (toggles)
  along the bottom right, reload and grenade beside them; pause clear of the minimap and compass.
  Look is slower while aiming. In a match, health and ammo now sit together at the bottom middle
  (they were under the buttons at the corners); in life mode the vitals sit there too in four
  columns; the "press H" toast and key hints are not shown on touch screens.
- Settings (main menu and pause, on touch screens): button size (70-140%), opacity, aiming look
  speed, and the left fire button on or off; saved under [touch] in settings.cfg.
- Settings panel bug fixed on the way: every volume slider shared one value label, so the master
  volume's value showed beside the last slider added; each slider has its own now.
- Life mode's stick now lets go only of what it pressed itself (a keyboard or pad on the same
  device still works; the autoplay, run with --wow-touch, passes).
- Shots (desktop with --wow-touch): docs/shots/touch_layout_match.png (Riyadh),
  docs/shots/touch_layout_life.png (the camp).
- Not yet: dragging buttons to new places (layout editor).
- Tests: unit 118/0, NET 49/0, MATCH 27/0, MOVEMENT 29/0; autoplay PASS (and with --wow-touch).

### Same day — From the owner playing on the phone: look speed, black scope, grenade, button art, layout editor

- "Turning the player left, right, up or down is weak": the touch look used the mouse setting / 10,
  so a whole screen's drag turned the view about 10 degrees. Its own setting now
  (`touch_look_sensitivity`, default about 170 degrees a screen, slider "look speed (touch)").
- "The scope is black when I open it": the view round the scope was blacked out with one arc drawn
  as wide as the screen; on the phone's GPU it filled everything. Now a ring of 64 quads from the
  circle to past the corners. (Desktop looks as before; to be confirmed by the owner on the phone.)
- "The grenade is thrown at once; I want time to aim": a tap on the grenade button now takes one in
  hand (the button lit); hold fire to pull and cook, let go to throw; a second tap puts it away.
- "The buttons' shapes are not good": redrawn smooth (antialiased) and filled where a shape reads
  better: a cartridge for fire, a reticle, a curling arrow with a head, an arrow up for jump, a
  crouching and a lying figure, an open hand with a thumb, a grenade with its lever and ring, two
  solid arrows for swap; glassy discs with a bright rim, orange while on. docs/shots/touch_buttons_v2.png.
- Layout editor (settings, "move the buttons"): every button shown; drag one anywhere; save keeps
  it (Settings.touch_layout, checked to stay on screen), "default layout" puts them back.
- Still open from the owner: "the houses look empty" (next, with the city detail).
- Tests: unit 118/0, MATCH 27/0; autoplay with --wow-touch PASS. NET: the first run after the
  commit had one failure, "client prediction agrees with the server while moving", with the
  machine at load average 134 (other programs); two reruns right after: 49/0 and 49/0. (This entry
  first said NET 49/0 before that run was read; corrected.)

### Same day — The whole map (right half of the screen); running only past the stick's ring

- The owner: "I should be able to open the map" and "the map should take the right half of the
  phone screen when I open it". A map button (folded-map icon) beside pause, and M on a keyboard,
  toggle `HudMinimap.full`: the whole imaged district, north up, on the right half of the screen
  (the stick on the left keeps working), with the player's arrow where the player is and facing
  the view's way, teammates, enemies who just fired (red, as on the minimap), the circle, flags,
  shells and grenades. Tool flag `--wow-hitch-map=<s>`. Shot: docs/shots/full_map_right_half.png.
- The owner: "the player runs too fast". The stick pushed all the way was a sprint (7.2 m/s); now
  a full push is a jog (run speed) and running needs the thumb well past the top of the ring (a
  run mark there lights up), as in PUBG; sprint speed 7.2 -> 6.4 m/s (BalanceConfig).
- Tests: unit 118/0, MOVEMENT 29/0, NET 49/0, MATCH 27/0, BOT 9/0.

### Same day — Third-person view (PUBG's)

- The owner: "I can only play in this view". `NetPlayer.third_person`: the camera eases out over
  the right shoulder (0.55 m right, 0.25 m up, 2.5 m back from the eyes, pulled in front of a wall
  that would come between) with the player's own soldier shown; aiming brings the view back into
  the eyes (as PUBG's aim), and the killcam takes it as before. Toggled with V or the new eye
  button (top of the screen, beside pause and the map). Shots still leave from the eyes (the
  server decides as before); the camera only moves.
- Tool flag `--wow-hitch-tpp=<s>`. Shot: docs/shots/third_person.png (Riyadh, over the shoulder).
- Tests: unit 118/0, NET 49/0, MATCH 27/0, KILLCAM 10/0.

### Same day — Townspeople run into the houses when the shooting starts

- The owner: "when the shooting starts the people should go into the houses". Gunfire within
  45 m now sends each townsperson into the open house (CityMap.shelters: the ground-floor rooms
  of the enterable houses with their way in) that is quickest to get into without running towards
  the shot. They weigh the 5 nearest within 40 m; the way in along the streets must be at most
  65 m, or straight to the doorway when it is in sight. They run there, at most 5 to a house, and
  go through the doorway exactly. Walking the way in exactly keeps them out of the walls: they
  slow and turn short there, where they used to circle the point at a run or cut through a corner.
  They stay in until it has been quiet for 18-32 s (another shot keeps them in longer), then come
  out by the same doorway and go back to their day. Where there is no house close, they run along
  the streets as before. A person on their way out cannot be stopped to talk in the doorway.
- In a big house the shelter spot is 2.5 m inside the doorway, not the middle (a long block's
  middle was 73 m in, so nobody chose it).
- City test (each district): 14 people in the streets within 40 m of the middle of the fighting area, the shot there.
  - Riyadh 1/1, Cairo 9/9, Damascus 11/11, Dubai 4/4 of those with a house close by went in.
  - All were inside 25 s later, 0 steps through a wall, and all came back out after a minute of quiet.
  - Abu Dhabi has no open house near the middle (2 in the district), so people there run along the streets.
  - Riyadh has few open houses near the middle, so most there still run along the streets.
- Tool flag `--wow-hitch-shelter=<s>`: six people stand before the nearest open doorway; a shot
  9 s later. Cairo run: 0 of 6 inside 2 s after the shot, 2 after 4 s, 5 after 8 s. Shots:
  docs/shots/shelter_before.png and docs/shots/shelter_after.png (one seen inside the doorway).
- docs/REFERENCE_GAMES.md: what was seen in PUBG Mobile (a recorded match and the after-match
  screens) and Call of Duty Mobile (lobby and every settings tab, nothing changed), and the next
  steps taken from them. The owner wants their basics first; his own idea comes after.
- Tests: unit 118/0, CITY 81/0, NET 49/0, MATCH 27/0, OP 27/0, BOT 9/0, MOVEMENT 29/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0.

### Same day — Turning by swipe speed and a look speed while firing (as CoD Mobile)

- From CoD Mobile's sensitivity page (docs/REFERENCE_GAMES.md): turning with "acceleration" and
  its own sensitivity while firing. A look drag on the phone now turns further the faster the
  thumb moves. Slower than 250 px a second (at 720 px screen height), it turns exactly as before
  (fine aiming). From there it rises smoothly to 1 + 2.5 x the setting at 1800 px a second.
  At the default 0.5 a flick turns 2.25 times as far for the same distance, so a quick swipe
  turns the soldier round, which the owner found weak.
  `TouchControls.turn_gain`, the time between a finger's drags measured per finger.
- While the fire button is held, the look speed is its own share (default 0.85) to hold the recoil.
- Settings (touch screens): "تسارع اللف مع سرعة السحب" (0-100%, default 50%) and "حساسية أثناء
  الضرب" (30-150%, default 85%), saved with the others. Shots: docs/shots/settings_turn_before.png
  and docs/shots/settings_turn_after.png (the two new sliders at the end; desktop with --wow-touch).
  Tool: tools/menu_showcase.gd `--wow-menu-settings`.
- Unit test test_touch_turn: the same 300 px as 75 slow drags and as 3 fast ones. The slow drag
  turns exactly as without acceleration; the flick turns more than 1.8 times as far; firing
  turns 0.85 as far.
- Tests: unit 120/0, CITY 81/0, NET 49/0, MATCH 27/0, OP 27/0, BOT 9/0, MOVEMENT 29/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Same day — Weapons and health at the bottom middle, as Call of Duty Mobile

- From a recorded CoD Mobile match (docs/REFERENCE_GAMES.md): `HudWeaponBar` draws the two
  carried weapons side by side at the bottom middle.
  - Each slot shows the weapon's name and its ammo as "magazine/reserve"; the one in the hands is framed amber.
  - Beside the slots, a round grenade chip with the count.
  - Under them, a thin health bar, with the vest's and the helmet's as thinner lines while worn.
  - The magazine number turns orange at a quarter or less and red when empty.
  - Left of the crosshair a word in colour: "ذخيرة منخفضة" (yellow) while low with more to
    load, "إعادة التلقيم…" (green) while reloading.
  - It replaces the corner ammo number and the health box (kept hidden, for their values only).
  - The reserve carries a left-to-right mark so Arabic shows "/120", not "120/".
- Tool flag `--wow-hitch-lowammo=<s>`: the host's weapon is left with 5 rounds. Shots (Riyadh,
  phone layout, 5 rounds): docs/shots/weapon_bar_before.png (old: a big "5" and a health line)
  and docs/shots/weapon_bar_after.png.
- Unit test test_hud_weapon_bar covers the colours at 30, 8, 7 and 0 of 30, and the words:
  nothing when full, low at 5, reloading while reloading, nothing when no rounds are left at all.
- Tests: unit 122/0, CITY 81/0, NET 49/0, MATCH 27/0, OP 27/0, BOT 9/0, MOVEMENT 29/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0.
- Autoplay with --wow-touch: the first run failed one check, "looking at the fire targets it"
  (the life-mode campfire, which this change does not touch), with the machine at load average
  ~41. Two reruns right after: PASS, PASS.
- docs/REFERENCE_GAMES.md: notes from the owner's two CoD Mobile battle royale games, 3 minutes
  each: the plane and jump, looting and the buy station, inventory, the big map, the airstrike
  tablet, grass and pines.

### Same day — Score bars at the top left and a kill feed with weapon pictures (as CoD Mobile)

- **The score** sits at the top left, as CoD Mobile shows it.
  - Our number with a blue bar over theirs with a red bar; each bar is the share of the score to win, with that score at the end.
  - The match clock is under them. It was the big centred row under the compass, now hidden.
  - A combat operation's bars are out of the bigger side.
- **The kill feed** sits at the left under the score: killer, a picture of what it was made with, then the victim.
  - A headshot mark follows the picture. The rows read right to left in Arabic, with the muzzle pointing at the victim.
  - It used to show the names with an arrow.
- **The pictures** are `WeaponIcon`: flat silhouettes drawn from a few polygons each, so no image
  files and no real weapon's outline. There is one for the rifle, DMR, shotgun, pistol, grenade,
  mortar shell and knife. The weapon slots show them too.
- **The server sends what each kill was made with.** It goes in the kill RPC: the weapon's id
  for a shot, "grenade" or "mortar" for a blast, "" for the circle or bleeding out. Range keeps
  it in `last_kill_with` before `kill_feed`. PROTOCOL 12 -> 13, because the RPC gained an argument.
- Tool flag `--wow-hitch-kill` now kills with the rifle (a headshot), then the pistol, then a grenade.
- Shots (Riyadh team match, phone layout, after three kills): docs/shots/kill_feed_before.png
  and docs/shots/kill_feed_after.png.
- Tests:
  - New MATCH check: a bot's shotgun kill reaches client A's feed as "shotgun".
  - New unit test: every weapon in data/weapons, the grenade and the mortar have a picture.
- Tests: unit 123/0, CITY 81/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0, MOVEMENT 29/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Same day — Fire modes on the phone (Call of Duty Mobile's "simple" and "ADS fire")

- New setting "طريقة الضرب" (touch screens; `Settings.touch_fire_mode`, saved), with three choices:
  - "زرار الضرب": the fire button, as before.
  - "بسيطة": the weapon fires by itself while the crosshair is on an enemy; the fire button still works.
  - "تصويب وضرب مع بعض": the fire button aims down the sights as it fires.
- How simple fire decides (`Range.crosshair_on_enemy` and `auto_trigger`):
  - The trigger pulls itself when an enemy that the line of sight reaches before any wall is under the crosshair, within the weapon's range.
  - The body is shaped as the server's hit test shapes it, where this client draws it.
  - Teammates and killcam stand-ins are left out.
  - It only presses the trigger: the aim stays the player's own, and the server judges every shot as before.
- Shots: docs/shots/fire_mode_before.png and docs/shots/fire_mode_after.png (the settings
  panel, desktop with --wow-touch; the new choice above the turning sliders).
- New test `tests/run_fire_mode_tests.gd` (server and client over ENet, the town), FIRE MODE 10/0:
  - An enemy 10 m ahead under the crosshair is on target, and simple fire pulls the trigger; played that way, the server's bullets hit it (hp 100 -> 75 / 50 in two runs).
  - It does not fire with the crosshair 40 degrees off, with the fire-button mode, or at a teammate.
  - Nor at an enemy standing past a wall, where the same aim with no wall would be on it (that control check was added after the first version passed for the wrong reason: the enemy had been put inside the building's solid block and pushed below ground).
- Tests: unit 123/0, FIRE MODE 10/0, CITY 81/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Same day — Dry grass in the city districts (as the phone shooters' open ground)

- The districts had bare ground between the houses; PUBG and CoD Mobile have grass over every
  open patch. `CityMap._grass` plants dry grass tufts (the town's tuft mesh, knee-high clumps,
  a few up to the thigh) where the ground is open:
  - Where: vacant lots, yards, verges and the sand past the houses.
  - Not there: on a street (half its width plus a metre), within half a metre of a building, or in front of a doorway.
  - In patches from a value noise, within the fighting area and 40 m round it.
  - Darkened to an olive-straw (a new `tint` on the grass shader) so it reads against pale sand and stone; greener in old Damascus.
  - Thinner in the paved old cities. Fewer tufts on lower graphics (35% / 65% / 100%).
  - Drawn to 70 m, in 100 m chunks, with no shadows.
  - Seen only: no collision, so it hides nobody from the server; built on clients only.
- Counts at the medium setting: Riyadh 6987, Cairo 2182, Damascus 2598, Dubai 3391, Abu Dhabi 5216.
- Frame rate (Cairo, 40 s, third person, desktop, no vsync): 64.8 fps with the grass, 63.1
  without, within run-to-run noise. Not measured on the phone yet (it was not connected).
- Shots: docs/shots/grass_riyadh_before.png / _after.png and docs/shots/grass_cairo_before.png / _after.png.
- City test: in each district the tufts are more than 500, none inside a building, none on a street (CITY 86/0).
- Tests: unit 123/0, CITY 86/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0, MOVEMENT 29/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.
- FIRE MODE failed once in this run ("the server's bullets hit the enemy", hp 100 -> 100) and
  once more in four reruns. That turned up a real fault in the last step's simple fire:
  - It judged the crosshair from the look alone. The camera, and the bullets, add the weapon's recoil, so in a long burst the crosshair on screen climbed over the head while simple fire kept firing.
  - `crosshair_on_enemy` now adds the recoil, as the camera does.
  - New check: with the weapon kicked 8 degrees up it stops firing. It fails without the fix (control run) and passes with it.
  - The bullets check now fires aimed down the sights, since from the hip the first rounds can spread past a body 10 m away while the test's aim stays fixed.
  - After that: FIRE MODE 11/0 in 3 of 3 runs, and 10/0 in 6 of 6 runs before the recoil check was added.

### Same day — Footsteps you can hear (an enemy running near is plain, as in Call of Duty)

- The owner asked for audible footsteps. Measured first (tool flag `--wow-hitch-steps=<s>`: the
  bots quiet and parked, one enemy sprinting to and fro 10 m in front of the standing host for
  4 s, then the host sprinting alone; it prints the loudest the SFX bus got in each, from
  AudioServer's bus peak meters; Riyadh team match, desktop, two runs each).

  | | enemy sprinting 10 m off | own sprint |
  |---|---|---|
  | before | -14.3 / -14.2 dB | -3.3 / -2.8 dB |
  | after | -6.5 / -6.7 dB | -5.7 / -5.5 dB |

  Before, an enemy 10 m off was 11 dB under the player's own steps. Now it is as loud.
- What changed:
  - The step voices' unit size is 3 -> 7 m and their reach 30 -> 40 m, so they fade later.
  - The player's own steps are -8 -> -18 dB. They sound 1.6 m under the camera, inside the unit size, where the 3D voice boosts them; the first try at -11 dB left them at 0 dB.
  - The sand step (the snow crunch played lower) is pitched 0.88-1.0, up from 0.78-0.9, for phone speakers.
  - Crouching, walking and prone keep their lower levels.
- No picture changes, so no before/after shot; the table above is the measurement.
- Tests: unit 123/0, FIRE MODE 11/0, CITY 86/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.
- Installed on the phone (TECNO KJ6) at 20:10 with the grass and the simple-fire fix.

### Same day — Phone frame rate: checked against the old build

- After installing today's build the phone ran a Riyadh team match at about 16.5 fps, against the
  30-36 fps recorded on 1e0f01a. Measured back to back on the phone (TECNO KJ6; battery 9-10% and
  charging over USB, battery saver off, thermal status 0, 27 C), the same match from the menu,
  logcat's queueBuffer rate 55-70 s in:
  - today's build: 16.4-17.0 fps
  - today's build with the grass switched off (a test build, not kept): 17.4-18.0 fps
  - the old build 1e0f01a, rebuilt and installed: 18.0-18.7 fps
- So most of the drop is the phone's state (most likely the low battery), not today's changes.
  Today's changes cost about 1.8 fps at this state, about 10%: the grass about 1.2, the rest about 0.6.
- To measure again once the phone is charged. If the grass's share still shows, the low setting's 35% density can go lower.
- The current build is back on the phone.

### Same day — Third-person camera by a wall (the owner: "houses sometimes show from inside")

- The owner: "the houses sometimes show from inside while I am outside". Not yet seen happen:
  - A 75 s recording of the owner's phone showed it standing in the open.
  - Neither the walls' winding (footprints are made counter-clockwise) nor culling (the inside faces only face inward) explains it.
- The case reproduced: the third-person camera with the player's back to a house wall (tool flag `--wow-hitch-wallback=<s>`).
  - The old camera put itself 0.25 m short of the ray's hit but at least 0.2 m out.
  - Backed against a wall, that left it inside the player's head: the shot shows the inside of the helmet.
- First fix tried: a ball swept instead of the ray. It slipped through the houses' thin walls, and the shot showed the room behind the wall. Dropped.
- Now:
  - Five rays (the middle and four 0.15 m round it); the camera stops 0.3 m short of the nearest wall they meet, with no minimum.
  - When a wall pulls it within 0.6 m of the eyes, the view is shown as first person: the own body hidden, the weapon in view.
  - Shots: docs/shots/tpp_wall_before.png (inside the helmet) and docs/shots/tpp_wall_after.png (first person, outside).
- New CITY checks, per district:
  - Back to an open house's wall, the camera stays outside it: 0.32 m in front of the wall.
  - Out in the open it sits back over the shoulder: 3.1-3.2 m.
  - The old code passes the wall check too (0.18 m in front), so this case is not the owner's.
- That stays open: the owner is asked for a screenshot when it happens.
- Tests: unit 123/0, CITY 96/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Same day — More natural palms and grass (the owner: "the trees and the grass do not feel natural")

- **Palm** (`CityMap._palm_mesh`):
  - The trunk wears a bark of old leaf bases: a drawn texture of overlapping diamond scales, darker towards the foot.
  - The crown is 18 green fronds, a few standing up young in the middle. Each is a stem with leaflets either side, folded up in a V, cut out of a drawn texture (alpha scissor), yellow-green at the base and dark green at the tip.
  - Under them hangs a skirt of 7 dead brown fronds.
  - It used to be a smooth pole and 14 flat beige strips.
  - The first try had thin leaflets with wide gaps: they vanished in the far mipmaps and the palms down a street stood as bare poles. The leaflets are now broad with thin gaps, and the scissor threshold is 0.35.
  - About 1,100 triangles a palm, up from about 250.
- **Grass tufts** (`MapKit._tuft_mesh` / `_tuft_texture`, the town and range too):
  - 110 thin blades, tapering to a point and curving over, in straws and khakis with a few still green, lighter at the tips.
  - Four cards, each leaning a little and turned off the others, with normals mostly up.
  - Darker at the roots (the grass shader).
- **Each palm and each tuft a little different** in colour: `_instances(..., vary)` gives each instance a colour from its position (up to 22% / 35% darker or warmer).
- Shots: docs/shots/palm_before.png and docs/shots/palm_after.png (Riyadh, 7 m from a palm, tool flag `--wow-hitch-palm=<s>`).
- Frame rate:
  - Desktop, the same palm street, 40 s: 68.5 fps against 71.0 before.
  - Phone, a Riyadh team match: 16.0-16.2 fps against 16.4-17.0 earlier today. That view had few palms; the battery was 23%, and 9% before.
- Tests: unit 123/0, CITY 96/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.
- Installed on the phone at about 22:35.

### Same day — Furnished houses: a majlis of floor cushions and a rug (the owner: "the houses look empty")

- `CityMap._furnish` furnishes each open house's ground floor:
  - Floor cushions with back rests along every wall 2 m or longer, but the doorway's and the stair's, 0.6 m clear of the corners, each wholly inside the room.
  - A rug in the middle, half the room or less: `_rug_texture`, our own weave in the sadu manner (a red ground, black and white bands, diamonds).
  - One fabric a house (red, maroon, green, saffron or blue); houses over 250 m2 (whole blocks) get none.
  - Seen only (no collision), so nobody is held up and the room's middle, where the townspeople shelter, stays open.
  - Clients only, drawn to 45 m, as MultiMeshes.
  - `furniture.gdshader` gives them the bounced light the walls inside get (`bounce` 0.9), since a red cushion in a shaded room read as brown or black.
  - The first run placed no cushions: they stood 0.03 m off the wall, outside the room shrunk by 0.05 m that their corners are tested against. Now 0.08 m.
- Counts: Riyadh 792 cushions / 21 rugs, Cairo 3681 / 151, Damascus 2437 / 85, Dubai 1010 / 38, Abu Dhabi 45 / 2 (2 open houses).
  These are laid out in the city test without stairs; in a game the stair walls have none.
- Shots: docs/shots/room_riyadh_before.png / _after.png and docs/shots/room_cairo_before.png / _after.png
  (inside the doorway of the nearest open house, tool flag `--wow-hitch-room=<s>`, `--wow-hitch-room-turn=<deg>`).
- City test: every cushion's and rug's corners are inside its house, no cushion is within 1.2 m of a doorway, and there are at least 5 cushions a house on average.
- Tests: unit 123/0, CITY 101/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Same day — Feet that keep to the ground (the owner: "people move as if they were sliding")

- The townspeople's and soldiers' walk / run blend did not match the speed over the ground:
  - The townspeople's walk-run blend began at 1.2 x the walk and played at speed / run (clamped from 0.7), so a 2 m/s jog moved its feet at about 1.26 m/s and slid 0.7 m a second.
  - A slow walk played at 0.7 or more, its feet ahead of it.
  - The soldiers' blend switched its reference clip at the blend's halfway marks, so the rate jumped there.
- `SoldierModel.gait(speed, clips)`, used by both:
  - Between two moving clips the blend follows the speed, so the mix travels exactly as fast as the body at the clips' natural rate.
  - Slower than a walk, the walk is slowed to half and then faded into the idle, with the rate easing back to the idle's own.
  - Faster than the last clip, that clip is sped up, at most x1.4.
- Unit test test_gait:
  - From half a walk to the top speed, the clips carry the body as fast as it moves (within 0.01 m/s; both clip sets, soldiers 1.4 / 3.6 / 6.0 and townspeople 1.3 / 3.6).
  - Blend and rate change smoothly with the speed (steps under 0.05 for 0.01 m/s).
  - The first version jumped 0.19 at the stop threshold; the fade is continuous now.
- No still picture shows it (it is in the motion); the numbers above are the check.
- Tests: unit 125/0, CITY 101/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — Frame-rate cap, shadows and explosion shake on the graphics page (as CoD Mobile)

- From CoD Mobile's graphics page (docs/REFERENCE_GAMES.md), three new settings, saved with the others:
  - "عدد الإطارات" (frame rate): no limit, 30 or 60, as `Engine.max_fps`. A cap steadies a phone and saves its battery; a value not offered falls back to none.
  - "الظلال" (shadows): off turns the sun's real-time shadows off whatever the graphics tier, applied at once in a match (`Quality.apply`).
  - "اهتزاز الشاشة مع الانفجار" (shake on explosions): off keeps the view still when a grenade or a shell goes off near.
- Riyadh, the palm street, desktop: 81 fps with shadows (medium tier), 114 fps with them off.
  Shots: docs/shots/shadows_on.png and docs/shots/shadows_off.png; the settings page before and
  after: docs/shots/gfx_options_before.png / _after.png. Tool flag `--wow-hitch-noshadows=<s>`.
- An on/off toggle in this theme reads as a pill with an amber frame when on, and a dot when off
  (checked with both directions drawn side by side; the new toggles show on, as their defaults).
- Unit test test_graphics_options:
  - A 30 fps cap reaches the engine; 45 (not offered) falls back to none.
  - High graphics with shadows on casts them; with shadows off it casts none.
- Tests: unit 127/0, CITY 101/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — The phone's graphics setting; a clearer end of match (as the phone shooters')

- **The phone's settings** (read from its settings file with run-as): graphics 2 (high), automatic lowering off, field of view 100.
  - The 30-36 fps of 1e0f01a was on low, after automatic lowering, so most of today's 16-17 fps is that setting, not the build.
  - Measuring high / medium / low with and without shadows on the phone was started, but its screen locked; the settings file was put back as it was (high, as the owner chose).
  - Asked the owner to keep the screen on for it, and to try medium or low with the shadows off.
- **End of match** (`MatchHud`):
  - The result is a big banner in its colour: gold for a win, red for a loss, grey for a draw.
  - Under it, your own kills, deaths and score in large type.
  - Under the teams, when the next match starts and a "الرجوع للقائمة" (back to the menu) button, as PUBG's and CoD's end screens; it was the pause panel only.
  - While the results are up, the on-screen controls step aside (they covered the board) and the pointer is free (`RangeHud.set_results`), as for the pause panel.
- Shots (Riyadh team match, phone layout, after three kills and the match ended by the tool): docs/shots/results_before.png and docs/shots/results_after.png.
- Tests: unit 127/0, CITY 101/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — Weapon carried at the low ready, raised to aim and fire (the owner: "realistic weapon holding")

- The soldiers held the rifle level along the look all the time, standing and running, as if always aiming.
  - Now they carry it at the low ready: muzzle 0.42 rad (about 24 degrees) down.
  - It comes up level while aiming or firing, and for 1.6 s after the last shot; it stays low while sprinting.
  - It eases up fast (about 0.17 s) and down slowly (about 0.4 s).
  - On this machine a remote body's shots are known from the shot messages (`NetPlayer.shot_at`, set by `_show_remote_shot` and by our own shots), so bots and other players raise theirs as they fire.
- The rifle model's long stock passes through the torso in this hold. Turned about the chest's middle (and then about the shoulder), it rose out through the back.
  - The low-ready turn is now about the stock's end inside the torso (`SoldierModel.SHOULDER`), so only the muzzle dips.
  - Moving the rifle 7 cm back, to put the stock at the shoulder, made that worse and was dropped.
- `animate(..., raised)`: the killcam's stand-ins keep the default (raised). `tools/soldier_preview.gd` takes a `raised` argument.
- Shots (side view):
  - docs/shots/rifle_hold_before.png: standing, the rifle level.
  - docs/shots/rifle_hold_after.png: standing at the low ready, and raised.
- Tests: unit 127/0, CITY 101/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — The place's name on the minimap (as CoD Mobile)

- CoD Mobile names where you are under the minimap. `CityMap.place_name` names the spot from the real map data:
  - A named landmark (mosque, fort, souq, palace...) when you are in it or within 8 m of it.
  - Else the named street whose middle is nearest, within its half width plus 6 m.
  - Arabic, or English when there is no Arabic name. Riyadh's bare street names get "شارع" before them, as on its signs.
  - Looked up through a 20 m cell index, twice a second.
- `RangeHud` shows it on a dark strip along the minimap's foot, fading in on a change. Under the minimap it ran into the phone's aim button.
- City test, per district: street points within 100 m of the fighting's middle that get a name — Riyadh 89/94, Cairo 109/109, Damascus 33/45, Dubai 34/85, Abu Dhabi 78/99. Inside a named mosque or fort its own name comes first:
  - "جامع الإمام تركي بن عبد الله", "مسجد الحسين", "قصر العظم", "مسجد دبي الكبير"
  - Abu Dhabi's "Sheikh Khalifa Mosque" has no Arabic name in the data, so it shows in English.
- Shots (Riyadh, the palm street, phone layout): docs/shots/place_name_before.png and docs/shots/place_name_after.png ("شارع الإمام تركي بن عبدالله").
- Tests: unit 127/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — Gunfire on the compass (as CoD Mobile's red marks)

- `HudCompass._draw_gunfire`: an enemy heard firing within the last 2.5 s and 90 m shows as a red bar along the compass band's foot, at its bearing.
  - Stronger the nearer and the newer, fading out.
  - Beyond the band's 120 degrees (to the side or behind), it shows as a red wedge at that edge.
  - The minimap already marked such shooters; now the band shows the direction while looking ahead.
  - Uses the same `shot_seen` the minimap reads (each remote shot as this machine heard it), so it is no more than any player hears.
- Unit test test_compass_gunfire: bearings dead ahead, 90 degrees right (beyond the band, at its edge), behind, and dead ahead when facing east.
- Shots (Riyadh team match, phone layout, an enemy firing from ahead, tool flag `--wow-hitch-killcam`): docs/shots/compass_gunfire_before.png and docs/shots/compass_gunfire_after.png (the red bar under the heading marker).
- Tests: unit 128/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — F8 re-checked after today's new textures; the squad list (as PUBG)

- **F8** (the texture leak at exit, fixed on Oct 23): re-checked after today's drawn textures (bark, fronds, rug, grass). A Riyadh and a Cairo match (with an open house's room in view) and an autoplay run quit with no leak lines.
- **Squad list** (`MatchHud._draw_team`): beside the score at the top left, as PUBG lists the squad.
  - Each teammate's name, in joining order, and a health bar from the snapshot's hp.
  - White when healthy, red under 35 hp, yellow and blinking when knocked down (combat operations), grey with the name dimmed when down.
  - Nothing new over the network: hp and knocked were already sent for every player.
- Tool flag `--wow-hitch-mates=<s>`: one teammate left at 20 hp, another killed by the circle.
  Shots (Riyadh team match, phone layout): docs/shots/team_list_before.png and docs/shots/team_list_after.png.
- Unit test test_team_list: the four states from alive, knocked and hp.
- Tests: unit 129/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — Life mode: the player's body crouches and punches

- `LifeBody` (the life-mode player's Rocketbox body) ignored crouching and the training strike: the body stood still for both.
  - Crouching: `SoldierModel.crouchable` adds a crouch blend over the unarmed tree (the shared crouch clip), set from the player's crouch (none while sitting). Townspeople leave it off.
  - The strike: there is no punch clip, so `SoldierModel.punch` drives the right fist straight ahead at shoulder height and back with an arm IK (TwoBoneIK3D). Its influence follows the strike: out by 30%, back from 55%. The idle or walk shows at both ends. The IK is made on the first punch.
- Shots (three bodies: standing, crouch 1, strike at 40%): docs/shots/life_body_before.png (all three standing) and docs/shots/life_body_after.png.
- Tests: unit 129/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, BOT 9/0, MOVEMENT 29/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay PASS, autoplay with --wow-touch PASS.
  - OP failed one check in the full run: "a teammate holding USE beside them revives them" came back with 35.5 hp, over REVIVED_HP 25. That is likely the health regenerating before the check read it; this check has been flaky before.
  - Three reruns right after: OP 27/0, 27/0, 27/0, each back with 25.0.
  - This change touches only the unarmed body. Open: read the revive's hp at the moment of revival.

### Oct 26 — The flaky revive check

- OP's "a teammate holding USE beside them revives them" read the revived hp after the wait. Once it saw 35.5 (over REVIVED_HP 25).
  - The range has no regeneration, so something added to it after the revive, most likely a health pickup the fallen bot stood on in the operation.
  - The check now reads the hp on the first frame back up and prints it beside the hp at the end.
- OP 27/0 twice: "back with 25.0, 25.0 now". Only the test changed.

### Oct 26 — Life mode: the oasis with real palms and grass

- The life world's oasis had the old palms: six trunk cylinders and nine flat green boards for fronds.
  - They are now the date palm the city districts plant (`CityMap._palm_mesh`: bark of old leaf bases, leaflet fronds folded in a V, a skirt of dead fronds), one mesh shared by all nine, at each one's height and turned its own way.
  - The date picking, the collision and the sway with the wind are kept. The sway now leans the whole palm a little from its foot; the old one bent the top half.
- Grass tufts on the oasis's green round the 7 m pool (`MapKit.grass`, 900 tried), thickest at the water's edge.
- Shots (autoplay's oasis view, the same spot and wind): docs/shots/oasis_before.png and docs/shots/oasis_after.png.
- Still plain in the life world: the tents (pyramids), the crates (boxes) and the far mountains (white cones). Next.
- Tests: CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; unit 129/0; autoplay PASS (with the oasis shots),
  autoplay with --wow-touch PASS.
- OP failed the revive check once more. The check now prints why when it fails, and one of six runs caught it:
  - The helper (the client's player) was itself knocked down: 0.80 m off, USE held, same team, revive progress 0.00. A knocked player cannot revive, as in play.
  - The test's earlier steps had left it outside the circle and under the red zone's shells, and the revive started where the fallen bot stood.
  - So the 35.5 earlier was not a pickup, as written above: it was a revive that never happened, read while still bleeding out. That guess is corrected here.
  - The test now puts both inside the circle, clear of the red zone, the helper standing and at full health, before the knock.
  - OP 27/0 in 6 of 6 runs after that, each "back with 25.0".

### Oct 26 — Life mode: Bedouin tents instead of pyramids

- The camp's three tents were prisms of beige canvas. Now each is a "house of hair" (`_tent_mesh`):
  - A low, wide roof of dark woven cloth on three rows of poles (2.0 m at the front, 2.2 m in the middle, 1.4 m at the back), sagging between them.
  - A back wall and side walls hanging to the ground and flaring a little; the front open.
  - Our own weave texture: warm blacks and browns in strips with a pale thread between.
  - The city houses' sadu rug inside. One mesh shared by all three.
- The sleep interaction and the footprint (3.6 x 3.6 m) are kept. The collision is a 1.8 m box over the footprint; it was a convex prism.
- A rolled front flap was tried and dropped: drawn with the poles' material, it read as a pale wooden beam.
- Shots (autoplay's third-person camp view): docs/shots/tents_before.png and docs/shots/tents_after.png. At night the campfire lights the cloth.
- Tests: unit 129/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay PASS (with the
  tent shots), autoplay with --wow-touch PASS.

### Oct 26 — Life mode: a ring of mountains instead of nine cones

- The life world's distant mountains were nine seven-sided cones (the owner had called such shapes toys).
  - They are now one ring of rocky ridges from 250 to 360 m out, all round the world (`_mountain_ring`), crests 45-95 m from a ridged noise along the ring.
  - The ring rises from 6 m under the ground at its inner edge, so its foot meets the terrain's climb, and falls a little behind the crests.
  - Drawn with the terrain's own material, so steep sides are rock and gentle ones sand; no shadows, one mesh (220 x 10 quads).
- Shots (autoplay's oasis view, the same spot): docs/shots/mountains_before.png and docs/shots/mountains_after.png.
- Tests: unit 129/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay PASS (with the
  mountain shots), autoplay with --wow-touch PASS.

### Oct 26 — Life mode: wooden crates

- The camp's three crates were plain brown boxes. `_crate_material` draws our own crate face on all six sides:
  - Planks with dark gaps and grain, a darker frame round the edge, a diagonal brace.
  - A BoxMesh lays its faces out in a 3 x 2 grid of UVs, so the texture repeats 3 x 2.
- With the oasis palms, the Bedouin tents and the mountain ring, nothing in the camp is a bare primitive now except the benches and the village houses.
- Shots (autoplay's camp view, cropped on the crates): docs/shots/crates_before.png and docs/shots/crates_after.png.
- Tests: unit 129/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay PASS (with the
  crate shots), autoplay with --wow-touch PASS.

### Oct 26 — Life mode: Najdi mud houses in the village

- The village's six houses were coloured boxes with an overhanging slab on top. Each is now a Najdi mud house, as Riyadh's old town builds them and the city districts draw:
  - Walls of the districts' clay plaster (`MapKit.building`: its dust band at the foot, each house its own tint).
  - A low parapet round the flat roof with a row of triangular crenellations, 0.7 m apart.
  - A wooden door in a dark frame, and small dark windows.
  - The collision is unchanged (the house's box).
- Autoplay now also shoots the village from its road ("05e_village").
  Shots: docs/shots/village_before.png and docs/shots/village_after.png.
- Tests: unit 129/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay PASS (with the
  village shot), autoplay with --wow-touch PASS.

### Oct 26 — Scorestreak slots beside the weapons (as CoD Mobile)

- CoD Mobile shows its scorestreak slots left of the weapons, grey until earned. Ours fire by themselves (the UAV at 3 kills in a row, the mortar at 5), but the player could not see how near they were.
  - `HudWeaponBar._draw_streaks`: two square slots left of the weapon slots, the UAV (a small drone) and the mortar (its shell).
  - Each has a bar of the kills towards it, and turns amber with a frame once earned on this life.
- The streak is counted on this machine from the kill feed, as the server counts it: our kill adds one (not one by our own mortar), our death ends it. Nothing new over the network.
- Shots (Riyadh team match, phone layout, after three kills): docs/shots/streak_slots_before.png and docs/shots/streak_slots_after.png (the UAV lit, the mortar at 3 of 5).
- Unit test test_streak_from_the_feed: ours adds, others' do not, the mortar's does not, our death ends it.
- Tests: unit 130/0, CITY 106/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.

### Oct 26 — Parked cars along the wide streets

- The district streets had no cars; every street in these cities is lined with them. `CityMap._parked_cars`:
  - Where: at the kerb on both sides of streets 12 m or wider (not footways or lanes), every 12 m where a hash of the spot says so (about 40%), clear of doorways, buildings, palms and lamps.
  - The cars: a sedan, or one in four a pickup with an open bed, our own simple shapes with no makes. The cabin has a raked windscreen and rear window with glass all round, a painted roof, dark bumpers and wheels.
  - Paint in the common colours (mostly white, silver, black, beige, grey, a dark red, a dark blue), as MultiMesh instance colours.
  - Each has a solid box, on the server too, so cover is the same for everyone; built the same on every machine.
  - Spawn and street points keep 0.6 m clear of them (`_room_for_body`).
- Counts: Riyadh 159, Cairo 126, Damascus 10, Dubai 26, Abu Dhabi 280.
- Abu Dhabi (the most cars), 40 s, third person, desktop, no vsync: 51.2 fps with them, 51.3 without.
- Shots (Riyadh, the palm street, third person): docs/shots/cars_before.png and docs/shots/cars_after.png.
- City test, per district: cars present, none with a corner in a building, none before a doorway, no street point and no spawn inside one.
- Tests: unit 130/0, CITY 111/0, FIRE MODE 11/0, NET 49/0, MATCH 28/0, OP 27/0, BOT 9/0,
  MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay with --wow-touch PASS.
- MATCH on Riyadh (`-- riyadh`, run to see bots among the cars): 23 checks, 1 failed, "bots hold still during the warm-up".
  - The same check fails with the cars taken out (run right after), so it was there before this change.
  - It is open: next to find whether the phase or the bots' stillness fails there.

### Oct 26 — MATCH on a district: the map failed to build in the test (my grass change)

- The Riyadh MATCH failure ("bots hold still during the warm-up") was found: the bots were falling through empty space.
  - They stood at the range's spawns and dropped 6.9 m in a second: the server had no map at all.
  - In this runner `CityMap` did not compile: the test script names CityMap, so it is compiled before the autoloads exist, and `_grass` (added Oct 25) named the `Settings` autoload.
  - So the earlier note above ("was there before this change") was true only of the cars: it came in with the grass, and it broke MATCH on any district since then. The game itself was not affected (the autoloads exist before a map is built).
- `_grass` now looks the Settings autoload up at build time.
- New MATCH check: "the server built the <map> map", so a district that fails to build is named at once.
- MATCH on Riyadh: 24/0.
- Tests: unit 130/0, CITY 111/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0 (town), MATCH on Cairo
  24/0, OP 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0;
  autoplay with --wow-touch PASS.

### Oct 26 — A hint when the game runs slowly on a tier chosen by hand (as PUBG Mobile)

- The owner's phone has graphics on high with automatic lowering off (his own choice), and ran a Riyadh match at about 16 fps with nothing said.
  - `AutoQuality` now counts how long the frame rate stays under 25 while automatic lowering is off (slow frames count up, fast ones count down twice as fast).
  - After 12 slow seconds it shows a message once a match: "اللعبة بطيئة: جرّب تقفل الظلال أو رسوميات أقل من الإعدادات", or without the shadows part when they are already off.
  - His choice is not changed. With automatic lowering on, it lowers the tier as before.
- Tool flag `--wow-hitch-slow=<s>`: holds the game at 20 fps with automatic lowering off (neither saved) and saves `slow_hint.png` a second after the hint.
  Shots (Riyadh, phone layout): docs/shots/slow_hint_before.png (slow, nothing said yet) and docs/shots/slow_hint_after.png.
- Unit test test_slow_hint_clock: 6 s at 15 fps counts 6; 2 s at 40 fps takes 4 off; never below 0.
- Tests: unit 131/0, CITY 111/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay
  with --wow-touch PASS.

### Oct 26 — Sensitivity presets; the settings form scrolls (its end was cut off)

- **Sensitivity presets** (as CoD Mobile): "الحساسية" sets the four touch sensitivities together. Each is [look, aiming, turn acceleration, while firing]:
  - low: 0.35 / 0.40 / 0.25 / 0.75
  - medium (the defaults): 0.55 / 0.55 / 0.50 / 0.85
  - high: 0.85 / 0.70 / 0.80 / 0.95
  - The sliders follow the choice. It reads "مخصّصة" (custom) once one is moved by hand (`Settings.apply_touch_preset`, `touch_preset`).
- **The settings form outgrew a 720 px screen and did not scroll.** Its last rows were cut off with no way to reach them: the touch sensitivities, the layout editor ("تحريك الأزرار"), automatic lowering, invert, the back button.
  - That was so on the phone too since the touch rows were added (Oct 25's shot docs/shots/fire_mode_after.png ends at the turn slider).
  - It is now in a scroll container (`SettingsPanel.in_scroll`), dragged by a finger or scrolled with the wheel, in the main menu and in the pause menu.
  - Shots: docs/shots/settings_scroll_before.png (cut off) and docs/shots/settings_scroll_after.png (scrolled to the end: the preset, fire mode, the sliders, the layout editor, the back button).
  - Tool: tools/menu_showcase.gd scrolls each scroll container to its end, twice.
- Unit test test_sensitivity_presets: high and low applied and recognised; a slider moved by hand reads custom.
- Tests: unit 132/0, CITY 111/0, FIRE MODE 11/0, MATCH 29/0, MATCH on Riyadh 24/0, OP 27/0,
  BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay PASS,
  autoplay with --wow-touch PASS.
- NET failed "the pistol hit takes 21 HP (100 -> 79)" once in the full run and once in three
  reruns. The message rounded to whole numbers.
  - The players' distance at the shot varies (5.8, 8.9, 9.2 m seen in later runs), so past the pistol's falloff start a hit takes a little under 21, which then shows as 79.
  - The check now expects the pistol's damage at the range it was shot from, within 0.5, and prints it to two decimals.
  - NET 49/0 three times after: "at 5.8 m (21.00; 100.00 -> 79.00)", 8.9 m, 9.2 m.

### Oct 26 — The other screens at 720 px; life mode's pause menu

- After the settings form was found cut off, the other screens were looked at in autoplay's phone-layout shots (1280 x 720).
  - Character creation and the character sheet already scroll.
  - In life mode the touch buttons stayed drawn behind the pause menu, the fire button under its middle buttons.
  - The menu pauses the tree, so the buttons took no taps then; it was clutter, not a block.
  - They now hide while the pause menu is open, as in a match.
- Shots (autoplay with --wow-touch, the pause menu at night): docs/shots/life_pause_before.png and docs/shots/life_pause_after.png.
- Tests: unit 132/0, CITY 111/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0; autoplay
  PASS, autoplay with --wow-touch PASS (the shot run).

### Oct 26 — "المَعلم": the owner's control point at a city landmark (first piece of his mode)

- This is from the owner's GDD (an Arab-world war mode with control points at a city's landmarks).
  - This first step is one zone, at the district's landmark, held all match.
  - It is scored as Hardpoint: a team alone in it earns a point a second, both teams in it is contested, first to 150 wins. Unlike Hardpoint it never moves.
  - Mode id "cp", a button "المَعلم" / "Landmark" next to Hardpoint for every map.
- **Choosing the landmark** (`CityMap.landmark()`, the same on every machine since it comes from the map data):
  - A named fort inside the fighting area first; else a building named palace, fort, khan, wakala or souq (in Arabic or English); the one nearest the fighting's middle wins.
  - **Never a mosque, church, school, university or hospital** (by kind and by name).
  - It must have streets round it: a street point within 30 m of its middle, or a place inside it the bots can reach (a fort's courtyard, through its gate; Masmak's middle is 37 m from a street).
  - It also needs at least three street points on each side 55–110 m off for the teams to start from.
  - Without one, the zone is the fighting area's middle, named after the nearest place.
- What each district gets:

  | District | Landmark | Notes |
  |---|---|---|
  | Riyadh | قلعة المصمك (the courtyard) | |
  | Dubai | حصن الفهيدي | |
  | Damascus | خان التتن | |
  | Cairo | none | middle, "شارع درب الطبلاوي"; Wekalet Bazar'a is too near the district's edge |
  | Abu Dhabi | none | middle; Qasr Al Hosn stands alone in its square with no street within 110 m |
  | Town | none | the square |
- **Spawns near it.** The districts' team spawns are at their ends, 300 m and more from a landmark in the middle.
  - The first test run had bots still on their way after the 60 s it allowed (traced: 300+ m to go).
  - In this mode each team now starts on its own side of the landmark, 55–110 m off (`CityMap.landmark_sides`).
  - The town keeps its gates (70 m).
- The match display reads "امسك قلعة المصمك: أول فريق يوصل ١٥٠" and under it "معانا" / "مع العدو" / "عليه اشتباك" / "محدش ماسكه".
  - There is no countdown: it never moves. The zone's clock is INF, which the display clamps.
- New test tests/run_cp_tests.gd (`-- <map>`, Riyadh by default). It covers:
  - one zone at the landmark (Masmak on Riyadh), not a mosque;
  - spawns near it on both sides (cities);
  - the client has the zone, the limit and the landmark's name;
  - alone in it earns; an enemy too contests it;
  - it never moves on;
  - bots reach it.
  - Riyadh 11/0, Cairo 10/0, Damascus 10/0, Dubai 10/0, Abu Dhabi 10/0, town 9/0.
- Shots:
  - docs/shots/landmark_menu_before.png and docs/shots/landmark_menu_after.png (the online menu, the new button on every row);
  - docs/shots/landmark_masmak.png (a bot-driven match on Riyadh: the goal line, "معانا", 7–0, Masmak's walls on the right).
- Seen in that shot and not fixed: a beige wall face cuts across the top-left corner of the view.
  - It is probably a wall right by the camera. It may be the owner's "houses show from inside"; to look at next.
- Tests: unit 132/0, CITY 111/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, HP on Riyadh 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay with --wow-touch PASS.
- The beige face across the corner of docs/shots/landmark_masmak.png is the slab of a canopy (a
  "roof" building) with nothing under it. The shot before it (killcam) shows it floating 6 m up
  over the square, with no posts. Not the houses' inside showing; next step.

### Oct 26 — Canopies stand on posts

- The map data's "roof" buildings (a shade over a square, a covered souq: 7 in all) were drawn as a slab 6 m up with nothing under it. Riyadh's floated over the square by Masmak and cut across the view in the landmark match shot.
- They now stand on 0.3 m posts, solid to walk into and to bullets as the slab is (`CityMap.canopy_posts`):
  - one at each corner, then about every 5 m along the edges;
  - set 0.35 m in from the edge.
- In Damascus's covered souq the posts line the street like an arcade.
- City test, per district: canopies on posts (at least four each), none within 1.3 m of a doorway's front, nor within 0.7 m of a street point or a point on the bots' way into a house:
  - Riyadh 1 on 13, Cairo 2 on 44, Damascus 3 on 67, Dubai 1 on 6, Abu Dhabi none; all 0 / 0.
- tools/city_showcase.gd `--wow-city-canopy`: each canopy from 14 m off at eye height.
- Shots (docs/shots/):
  - canopy_riyadh_before.png and canopy_riyadh_after.png;
  - canopy_damascus_before.png and canopy_damascus_after.png.
- Tests: unit 132/0, CITY 116/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0,
  CP on Damascus 10/0; autoplay with --wow-touch PASS.
- CP on Riyadh failed once in the full run: "bots make their way to the landmark (nearest bot 58 m)". The Android export ran at the same time and slowed the run, so I suspect load.
  - Reruns alone: 11/0 three times, nearest bot 7 m each.
  - Not proven that the posts play no part (Riyadh's canopy is about 70 m from Masmak); watch for it.
- Installed on the phone (TECNO, connected):
  - The settings scroll to the end with a finger swipe: the preset, fire mode, the layout editor, back.
  - The online menu shows "المَعلم" on every row.
  - The owner was playing a town team match when I went to try the landmark match, so I stopped tapping. The phone's fps counter showed 15–21 in that match.

### Oct 26 — Gyroscope aiming; the landmark's bots (posts on their way, a straight walk, a one-gate courtyard)

- **Gyroscope aiming (PUBG Mobile's)**, in the phone settings: "الجيروسكوب" off (the default) / while aiming / always, and its sensitivity (30–300%, 100%: the view turns as far as the phone).
  - Turning the phone left turns the view left; tilting its top towards you looks up.
  - Under 0.03 rad/s (a still hand, the sensor's drift) nothing turns.
  - It reads `Input.get_gyroscope()` (rad/s about the screen's axes) in TouchControls while the controls are shown (`TouchControls.gyro_turn`).
  - Unit test test_gyro_turn: off; aiming only; left; up; sensitivity; drift; a sideways tilt does nothing.
  - **Not tried on the phone yet**: the owner was playing. The directions in landscape need checking by hand.
  - Shots: docs/shots/gyro_settings_before.png and docs/shots/gyro_settings_after.png (the settings, its two rows above the turn acceleration).
- **The landmark test failed in the full runs** ("bots make their way to the landmark (nearest bot 58 m)", and 4 in 4 once). It was traced, bot by bot:
  1. **Canopy posts on the bots' way.** Riyadh's canopy spans a street, and a post stood on the line between two street points; the canopy test looked at the points only.
     - Posts now keep 1.5 m from every street's centre line.
     - The test now checks the lines between linked street points too. Against the old posts it fails in Riyadh (1) and Dubai (1); with the new ones, 0.
     - Dubai's canopy, mostly over a street, keeps 3 posts; the test asks three a canopy.
  2. **Straight at a sound through a wall.** A bot that heard someone, or lost sight of them, went in a straight line to the spot. A player last seen in Masmak's courtyard kept a bot at its south wall for the rest of the run.
     - Beyond 20 m it now goes along the streets (`BotBrain.STRAIGHT_WITHIN`).
     - Within 20 m it still goes straight. Routed every time, a bot shut in a house walked away from its door instead of opening it (MATCH's door check failed 3 in 3; passes again).
  3. **The zone in a one-gate courtyard.** Masmak's zone was in its courtyard: one 2 m gate in, a choke point to camp.
     - The zone is now on the square before the gate (61, -36), its 7 m taking in the gateway; bots route to it through the fort's way in (`CityMap.route` takes a point on a house's way in).
     - Dubai: before Al Fahidi's gate (-150, 0).
- **Tried and dropped:**
  - Linking a gate on a square to its 6 nearest street points: building Riyadh slowed enough for the client to drop while loading ("a control-point match starts with a zone" failed, runs with no output).
  - Spawns limited by the walk along the streets (140 m): Masmak, Khan al-Tutun and Cairo's choice were left without three a side, and Damascus fell back to its middle.
- **Found while trying:** the fallback (no landmark) was named after the nearest place, and in Damascus that is the Umayyad Mosque. A mosque, church, school or hospital's name is never used now ("الساحة").
- **Still open:** a team starting east of Masmak walks round the fort, about 200 m, to the gate. With the spawns 55–110 m off as the crow flies, the test gives the bots 90 s (traced: none blocked, all on their way at 60 s). Spawns balanced by the walk are to do.
- CP: Riyadh 8 in 8 with the zone at the gate (5 at 90 s, then 3 more after the last changes); Dubai, Damascus, Cairo, Abu Dhabi and the town pass.
- Tests: unit 133/0, CITY 116/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, HP on Riyadh 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay PASS, autoplay with --wow-touch PASS.
- One full run before the bot changes (gyro only) had OP fail once: "one inside does not lose it to the circle (95.2 -> 89.3)". It did not come back in the two full runs since. Not looked into; recorded.
- Shots of a bot-played Riyadh landmark match:
  - docs/shots/landmark_gate_match.png: "امسك قلعة المصمك", "محدش ماسكه", on Imam Turki street.
  - docs/shots/landmark_gate_results.png: the results, a 0–0 draw.
  - The showcase cuts the match short after about a minute, and in that minute no team held the zone alone (the courtyard version's showcase was 7–0 by then). One sample, but it points the same way as the 90 s above: the spawns' walk to the gate is the thing to fix next.

### Oct 26 — Combat operation: players left, your kills, the circle's banner (from the PUBG round)

- From a whole PUBG Mobile round the owner played (9 minutes recorded, looked at a frame every 5 s; notes and a new "next" list in docs/REFERENCE_GAMES.md; the recording stays out of the repo). First item of that list:
  - **Players left and your kills** beside the clock at the top left, in yellow: "متبقي ٨ · قتلاتك ٠". It shows in a combat operation only; the team bars stay.
  - **The circle's banner:** an orange strip under the compass for 4 s.
    - "⚠ الدايرة هتقفل بعد 0:40" when a wait starts, and again as the wait passes 60, 30 and 10 s.
    - "الدايرة بتقفل — ادخل جوه" when it starts closing (`MatchHud.zone_banner`).
- Unit test test_zone_banner: a new wait, in between, 60 s, 10 s, starting to close, closing on.
- Shots: docs/shots/op_banner_before.png and docs/shots/op_banner_after.png (an operation on Riyadh a second into play, under the parachute).
- Set aside, not in this commit: the spawns balanced by the walk to the landmark (a line through it turned to even the two teams' walks).
  - Its edit had been written when the owner stopped that step to have his PUBG round recorded; it was never run.
  - Kept as a patch outside the repo, to finish next.
- Tests: unit 134/0, CITY 116/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 27/0, OP on Riyadh 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 26 — Landmark: spawns as long a walk away for both teams

- The landmark mode's spawns were street points 55–110 m off as the crow flies, a team on each side along the district's longer side. A team behind Masmak walked round the fort, about 200 m.
- Now (`CityMap.landmark_sides`) each spawn is more than 55 m off and **at most 150 m' walk** along the streets (`CityMap.walk_length`). The two teams stand on either side of a line through the landmark, turned in 16 steps to make their average walks the most alike.
- Where no line gives three a side, the spawns are as before, as the crow flies, rather than dropping the landmark (`landmark_sides_straight`).
  - Masmak is on the district's south edge, with nothing south of it and the streets north-east of the fort 170 m and more round to its gate. Measured by direction from the gate: north-west 7 points within 150 m' walk, north and north-east none.
- The fallback (no landmark) gets its spawns the same way, worked out once.
- What each district gets:

  | District | Landmark | Spawns | Average walk (team 0 / team 1) |
  |---|---|---|---|
  | Dubai | Al Fahidi | balanced | 116 / 115 m |
  | Cairo | **Wekalet Bazar'a**, now a landmark (it was too near the edge for the old sides) | balanced | 139 / 137 m |
  | Damascus | Khan al-Tutun | balanced | 125 / 103 m |
  | Abu Dhabi | middle | balanced | 124 / 121 m |
  | Riyadh | Masmak | as the crow flies | 265 / 219 m |
- `CityMap.landmark()` takes 2–22 ms in each district (measured); the client works it out too, for the name.
- CP test: the balance checked where there is one (average walks within 30 m, none over 150 m); bots must reach it in 60 s there, 90 s on Masmak.
  - Riyadh 11/0 three times; Dubai, Damascus, Cairo, Abu Dhabi 10/0; town 9/0.
- Shots: docs/shots/landmark_cairo_before.png ("امسك شارع درب الطبلاوي") and docs/shots/landmark_cairo_after.png ("امسك وكالة بازرعة", "مع العدو", 0–12 at 7:10).
- Tests: unit 134/0, CITY 116/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 27/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0
  (and 10/0 on Cairo, Dubai, Damascus, Abu Dhabi); autoplay with --wow-touch PASS.

### Oct 26 — PUBG's "nearby" list: tap what to take

- With the phone controls, whatever lies within reach is listed between the screen's middle and the right thumb's buttons (`HudNearby`), up to 5 rows, nearest first:
  - a weapon's silhouette, its name and its rounds (magazine + spare);
  - a vest's, helmet's or first-aid kit's name.
- A tap on a row asks the server for that one (`request_pickup` → `_rpc_pick`). The server checks the sender is alive, not knocked down and still in reach (`_server_pick_up(p, want)`), as before for the nearest.
- The use button / F still takes the nearest.
- The phone turns touches into mouse clicks (the project default), so the rows take taps; the panel stays clear of the touch buttons.
- OP test, new checks:
  - two things underfoot, a long gun nearest and a vest 0.9 m off: the client lists both, gun first;
  - asking for the vest takes the vest (worn 76 → 100), and the nearer gun stays;
  - the vest leaves the client's list.
  - OP 30/0 on the town and on Riyadh.
- Unit test test_nearby_rows: which row a tap falls on, at 720 px and at twice that.
- tools/match_showcase.gd `--wow-match-loot`: an operation, the warm-up cut short, the player put on a street point with a gun, a vest and a kit dropped round them, one shot.
  - The first tries wrote nothing: a run left before still held port 7777.
- Shots: docs/shots/nearby_before.png (only "التقط: بندقية هجومية") and docs/shots/nearby_after.png (the list: assault rifle 90, vest, first-aid kit).
- Not done from PUBG's version: a crate of everything a killed player had, and ammo picked up by walking over it.
- Tests: unit 135/0, CITY 116/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 30/0, OP on Riyadh 30/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 26 — PUBG's death crate in combat operations

- A player killed in a combat operation (not knocked down: out for the round) leaves a **crate** where they fell, with round it (`KIND_CRATE`):
  - their long gun, if it has rounds (everyone starts the round with an empty one, which stays out);
  - their vest and helmet, **as worn as they were** (the condition rides in the pickup's "ammo"; 0 means new, as the loot lying about).
  - The crate itself is not listed nor taken. It goes once nothing lies within 1.5 m of it (`_clear_empty_crates`), and with the other dropped things after 90 s.
  - The crate is a wooden box with a darker lid, seen by everyone.
  - The other modes still drop the gun only.
- The non-weapon pickup kinds were listed three times (drop, visual, the client's add); now one `ITEM_KINDS`. The client's copy had been missed at first, so the crate did not show on clients ("the client sees the crate" failed).
- **Bug found:** an unarmed bot (pistol only) took "the nearest thing in reach" to get a gun, so it took a dead player's helmet off their crate. It now takes only a gun (`_server_pick_up(p, want, guns_only)`).
- OP test, new checks:
  - killed with a loaded gun, a vest at 60 and a helmet at 40: a crate, the gun, a vest at 60 and a helmet at 40 round it;
  - the client sees the crate;
  - the helmet is taken at 40 and the crate stays while the vest lies there; the vest is taken at 60;
  - with nothing left the crate goes, on the client too.
  - The checks take nothing over frames where a bot could pass: an unarmed bot took the gun during a 2 s wait once and the crate went early.
- OP's "one inside does not lose it to the circle" failed now and then: 95.2 → 89.3 today, 83.3 → 77.4 here. The bots now hold their fire for those 90 frames.
  - A stray shot is the likely cause (about 6 a time, as a bullet), not proven. 4 in 4 after.
- tools/match_showcase.gd `--wow-match-crate` (with `--wow-match-loot`): a bot with a vest and a helmet falls 1.8 m in front.
- Shots: docs/shots/crate_before.png (its empty gun only: "بندقية هجومية 0") and docs/shots/crate_after.png (the crate and the helmet by it; the list: vest, helmet).
- Tests: unit 135/0, CITY 116/0, FIRE MODE 11/0, NET 49/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 35/0, OP on Riyadh 35/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 26 — Smoke grenades (from the PUBG round: cover in the open)

- Everyone carries one smoke grenade beside the two frags (`Loadout.SMOKES`, back at each respawn).
- **Choosing it:**
  - NetInput.SMOKE, a level as SECONDARY: the throwable chosen is a smoke. Choose it with T on a keyboard, or the touch controls' new small button (a can with a cloud, lit when chosen) beside the grenade button.
  - The grenade button then cooks and throws a smoke from its own count.
  - The weapon bar's chip shows the chosen one's count, a cloud and an orange rim for a smoke.
- **When it goes off** (`_server_smoke` → `_rpc_smoke`):
  - A cloud on every machine for 25 s (`Range.smokes`), reaching 3.2 m round over 2.5 s.
  - Drawn as 34 soft grey billboard puffs from the ground to about head height and over (`SmokeCloud`); they swell, drift up and thin out over the last 4 s.
  - It hurts nobody. The can is pale grey in flight. Bots do not run from it as from a frag.
- **Bots cannot see through it:** their line-of-sight test goes false where the line passes within the cloud's radius (`smoke_between`). Bullets still go through (as real smoke).
- Loadout state sent to clients: + the smoke count and whether the one cooking is a smoke (8 + 2 weapons). PROTOCOL 13 → 14 (the grenade RPC carries the kind).
- Tests:
  - Unit test test_smoke_grenade: a smoke from its own count, none pulled with none left, a frag still from the grenades, clients get the count, respawn gives it back. test_choosing_the_primary's array length: 8 → 10.
  - NET, new checks: A throws a smoke (its count 1 → 0, frags kept) and it clouds on the server and both clients; it hurts nobody; it stands between two points either side of it and not between two points 9 m off; once it has cleared, it stands nowhere.
- tools/match_showcase.gd `--wow-match-smoke` (with `--wow-match-loot`): a smoke 7 m in front, a shot 3 s on.
  - The first look had the puffs as separate balls high up (the view pitched down); now they are denser, lower and bigger, and the view level.
- Shots: docs/shots/smoke_before.png and docs/shots/smoke_after.png (the same street on Riyadh, the smoke across it).
- Tests: unit 136/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 35/0, OP on Riyadh 35/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay PASS, autoplay with --wow-touch PASS.

### Oct 26 — Tried and dropped: the helmet shown only when worn

- PUBG shows what someone wears. Trying the same here: the avatar's helmet is its own surface (`sm002_helmet`), hidden by making its material clear.
- The soldier preview showed the bare head right, but **the goggles stayed floating above the hair**: they belong to the head's surface, not the helmet's.
- The vest cannot go either: the plate carrier is painted into the uniform's own texture (`sm002_equipment` is only the headset wire and pouches).
- Not kept (no commit of it). It needs the goggles cut out of the head mesh, or another avatar with the helmet whole.

### Oct 26 — Combat operations start in a plane (PUBG's)

- A round no longer starts with everyone already under parachutes over their team's half. **Everyone boards a plane** (`_drop_in`):
  - It crosses the fighting area 90 m up at 32 m/s, from 40 m before one edge to 40 m past the other, in a direction of the round's, passing near the middle.
  - Riders are carried behind and above it (9 m up, 38 m back: a first-person view sees the plane ahead and the district below).
  - They are unseen, cannot shoot, and their weapon is put away. On boarding the view turns the way it flies, 0.3 rad down.
- **JUMP** leaves it under a parachute, keeping a quarter of its speed (`NetPlayer.leave_plane`).
  - Bots jump each at its own point, 15–80% along the path (seeded by the round).
  - Anyone still aboard when it leaves the area is put out. The plane goes a while after.
- The plane is in the match state ([from, velocity, start tick, end tick]; 10 → 11 entries), so clients draw it and predict their own ride.
  - A player's parachute field carries 2 for "in the plane".
  - PROTOCOL 14 → 15.
- `PlaneModel`: a grey four-engined high-wing transport from boxes and cylinders, about 30 m long, drawn where the plane is now.
- The hint at the bottom says "اقفز للنزول [⬆]" (Space on a keyboard).
- OP test, the drop's checks replaced:
  - the round starts with everyone in the plane, 96 m up;
  - the client has the plane and sees itself aboard;
  - it carries the riders about 32 m a second;
  - jump: out under a parachute;
  - bots jump along the way (43% flown);
  - nobody aboard by the time it leaves (66%);
  - the parachute brings the player down to land.
  - OP 40/0 on the town and Riyadh.
- First shots: the seat was 16 m back, so the wing filled half the view, and the pistol was still in the hands. Moved back and up; the weapon hidden aboard.
- tools/match_showcase.gd: the player looks the plane's way while aboard (its bot would otherwise look down).
- Shots: docs/shots/plane_before.png (the old start, under a parachute) and docs/shots/plane_after.png (the plane ahead over Riyadh, the jump hint).
- Not done: the plane's path on the map, a steered free fall before the parachute, following a teammate's jump.
- Tests: unit 136/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 40/0, OP on Riyadh 40/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 26 — The plane's path on the map; Masmak's spawns evened out

- **The plane on the map** (PUBG's): while it flies, the minimap (and the whole map, the same drawing) shows its path dashed from end to end and a small yellow arrow where it is now (`HudMinimap`, from the match state's plane).
  - Shots: docs/shots/plane_path_before.png (no path) and docs/shots/plane_path_after.png (the dashed line through the player's arrow, the plane's arrow ahead).
- **Masmak's spawns.** CP on Riyadh failed "bots make their way to the landmark (nearest bot 55 m)" in the full run (the minimap change does not touch bots); alone 1 in 4 more (22 m).
  - Its fallback split, along the district's longer side, had the teams walking 265 and 219 m on average.
  - The fallback now turns the split line too (16 steps) and takes the one with the most alike, shortest walks (`landmark_sides_straight`): 203 and 206 m.
  - CP on Riyadh 5 in 5 alone, then 11/0 in the full run. The other districts keep their balanced split.
- Tests: unit 136/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 40/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0;
  CP on Cairo, Dubai, Damascus and Abu Dhabi 10/0, on the town 9/0; autoplay with --wow-touch PASS.

### Oct 26 — Ammo boxes, taken by walking over them (PUBG's)

- A combat operation's loot now includes ammo boxes (`KIND_AMMO`, 13 in 100 loot spots). The guns' share is down from 55 to 48 in 100; OP still finds at least 5 long guns.
  - The box is Poly Haven's CC0 ammo box, already in the repo and in docs/ASSETS.md.
- **Walking over one** (within 1.2 m) puts 3 magazines into the long gun's spare rounds, up to what it can carry, and the box goes (`_walk_over_ammo`, server, each tick of play).
  - With only a pistol, or carrying all it can, the box stays.
  - It is also in the nearby list (tap to take) and taken with the use button.
- OP test, new checks:
  - walking over a box takes the spare rounds from 5 to 35 (the most this gun carries);
  - the box goes on the client too;
  - carrying all it can, the box stays.
  - OP 43/0 on the town and on Riyadh.
- tools/match_showcase.gd: the loot shot also drops an ammo box 1.6 m ahead (listed, outside the walking reach). The player is now taken out of the plane too: its first shot showed "اقفز للنزول" on the ground.
- Shots: docs/shots/ammo_before.png (the list without one) and docs/shots/ammo_after.png (with "صندوق ذخيرة").
- Tests: unit 136/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 43/0, OP on Riyadh 43/0, BOT 9/0, MOVEMENT 29/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 26 — Measured on the phone: what the "high" tier costs (a hidden switch to measure it)

- **Conditions:** the owner's phone (TECNO KJ6), his settings (graphics 2 = high, automatic lowering off), battery 85%, 24–34 °C. A Riyadh team match, standing at the start; fps from the system log's queueBuffer lines, 20 s (about 20 one-second samples) after 45 s.
- **The switch:** `Settings.perf_off` from settings.cfg [debug] perf_off ("haze,glow,msaa,shadows,grass,far,lod,scale,atlas,soft"). Not in any menu; each part of the tier can be switched off to measure what it costs (`Quality.apply`, `CityMap._grass`).
  - The owner's file was copied off first and put back after (same MD5: afba03c2…).
- **Results (fps):**

  | Switched off | fps | Note |
  |---|---|---|
  | nothing | 16.0 | also 13.4 later and 14.7 earlier: about ±1.5 as the phone warms |
  | haze | 16.1 | |
  | msaa | 16.1 | |
  | glow | 17.5 | |
  | shadows | 19.4 | |
  | 0.75 scale | 18.0 | |
  | grass | 15.0 | |
  | far | 15.1 | |
  | lod | 13.9 | a first run, 12.0 on only 6 samples, had not finished loading |
  | soft (filter quality 3 → very low) | 14.5 | against 13.4 that run |
  | atlas (4096 → 2048) | 15.1 | |
  | soft + atlas | 16.9 | |
  | glow + scale | 20.6 | |
  | shadows + glow | 18.1 | |
  | shadows + glow + scale | 29.3 | |
  | everything | 35.6 | |

- **Reading:** this phone is held by the graphics chip, not the processor (35.6 with everything off, with the server and 7 bots still running on it).
  - It is the cost per pixel (shadow sampling, glow) times the pixels drawn: each alone gains 1–3, together much more.
  - The heat haze, MSAA, grass and the view distance cost next to nothing here.
- Not acted on yet: whether "high" on a phone should change. The owner chose high; to be put to him with these numbers.
- **The owner was using the phone during part of the measuring** (his messages came in meanwhile; the script relaunched the game every 1.5 min). Stopped at once; his settings put back (MD5 checked) and the game closed so it could not save the test settings.
- Also looked at at his request: Call of Duty Mobile's and PUBG Mobile's opening, from launch to the lobby (notes in docs/REFERENCE_GAMES.md).
  - PUBG's own age question ("are you over 18?") was left on screen for the owner to answer.

### Oct 26 — The owner's notes from playing (1): speed and jump to life size; the roof stairs

- The owner, after playing on his phone, sent several notes. This step covers "the player is very fast and the jump unreal".
  - Movement was walk 2.0, jog 4.6, sprint 6.4, crouch 1.9 m/s, and a jump of 4.6 m/s up (1.08 m high).
  - Now, for a soldier with a rifle and kit (`BalanceConfig`): walk 1.6, jog 3.8, sprint 5.6, crouch 1.6 m/s, and a jump of 3.2 m/s (0.50 m, measured).
  - Climbing onto things is its own move (vault / climb) and is unchanged.
- **Found by it:** a house's flight to the roof rises up to 4.4 m in 4 m (44–48°), over a body's default walkable 45°.
  - At 4.6 m/s a body got up by its speed; at 3.8 it stopped 0.1 m below the roof (CITY, Riyadh: "reaches a place on a roof (3.8 m off, 7.5 m up)").
  - Traced: under it a 44° ramp, nothing in the way.
  - Players now walk slopes up to 50° (`NetPlayer.floor_max_angle`). Riyadh, Damascus and Dubai roofs reached again.
- Tests changed with the speed:
  - MOVEMENT's vault run-ups 0.3 → 0.4 s (0.3 s at 3.8 m/s left the player at the edge of the reach).
  - CITY's route walk 90 → 120 s ("about 400 m" at the new jog).
  - New MOVEMENT checks: "a jump rises about half a metre (0.50 m)", "a jog runs at 3.8 m/s, a sprint is 5.6".
- No shot: a picture does not show a speed; the measured numbers are above.
- Tests: unit 136/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 43/0, OP on Riyadh 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay PASS, autoplay with --wow-touch PASS.
- **The owner's other notes, still to do:**
  - crawling looks like swimming and moving crouched like sliding. There is no crouch-walk or crawl clip: Rocketbox has crouch idle/in/out only. A CC0 library (Quaternius) has them, but downloading needs his approval, and its rig must be retargeted to Bip01;
  - every on-screen button working, and pinch to zoom the map;
  - buildings "like glass, seeing inside" (wall winding checked: the code makes every footprint counter-clockwise first; needs his screenshot);
  - the opening screens as CoD's / PUBG's;
  - under the parachute, turning makes the view tilt up and down (not found in code; his settings have the gyroscope off; to see on his screen);
  - the real Riyadh, not only Al-Dirah (which areas: asked).

### Oct 26 — The owner's notes (2): the HUD answers taps; the whole map zooms and moves

- "When I press any button on the screen it should work, and the map should zoom in and out." The touch controls' own buttons worked; the HUD drawn round them took no taps.
- A tap that hits no button now goes to the HUD first (`TouchControls.tap_handler` → `RangeHud.touch_tap`), as PUBG's HUD takes them:
  - a weapon slot draws that weapon (`HudWeaponBar.tap_at`);
  - the grenade's chip switches frag / smoke;
  - the minimap opens the whole map.
  - A tap the HUD takes does not turn the view.
- **The whole map:**
  - two fingers pinched zoom it (1 to 5 times) about the point between them, which stays under them; one finger drags it; on a computer, the wheel zooms where the pointer is.
  - It never moves past its edge, and it opens whole each time.
  - Fingers on it move it instead of turning the view (`TouchControls.map_rect`, `HudMinimap.zoom_map` / `drag_map`).
  - While it is open, only its own button (to close it) and pause stay over it, and the stick still walks, as PUBG's. First shot: the fire and aim buttons sat on the map.
- Unit tests:
  - test_map_zoom_and_pan: the point under the fingers kept (0.00 px off); no closer than 5; dragged far, it stops at its edge; zoomed out, whole and unmoved.
  - test_map_fingers_and_hud_taps: one finger drags with the view still; two spreading zoom in; a tap the HUD takes does not turn the view.
- tools/match_showcase.gd `--wow-match-map` (with `--wow-match-loot`): the whole map open, then 2.5x about the player.
- Shots: docs/shots/map_whole.png (the whole map, the buttons gone from over it) and docs/shots/map_zoomed.png (2.5x).
- Tests: unit 138/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0;
  autoplay PASS, autoplay with --wow-touch PASS.

### Oct 26 — The owner's notes (3): a lobby as CoD's and PUBG's

- "The opening screen feels lacking, not like PUBG or Call of Duty." Their lobbies were recorded (docs/REFERENCE_GAMES.md). The title screen (a title and five buttons over a drawn desert) is now a lobby:
  - **In the middle, the player's soldier in a lit place** (`LobbyStage`, its own 3D world in a SubViewport):
    - the Rocketbox soldier in team 0's uniform, at ease with the rifle at the low ready, a little turned towards the camera;
    - on gravelly sand, before a plastered mud-brick wall with its crenellations (the cities' textures), three date palms over it, crates by it;
    - a dusk sky, a low warm sun from behind, a cool fill and a soft warm key light on the soldier.
  - Top left the player's card (a badge with the initial, the name and the level of the latest good save, "محارب جديد" without one). Top right settings, language, quit (on a computer).
  - Down the right the modes (team match, operation, landmark, Domination, Kill Confirmed, Hardpoint).
  - Bottom left the chosen mode and map ("مباراة فرق · الرياض — الديرة", the map changed with "الخريطة ◂") and a big yellow **"انطلاق"**: that mode on that map in one tap.
  - The choice is kept in the settings ([lobby] mode, map).
  - On the left: the warrior's life (new game, continue) and "كل مباريات الأونلاين" (the full list as before).
  - Laid out left to right in both languages, as theirs are; a shade down the sides and the foot keeps the writing readable.
- **Fixed on the way:**
  - the soldier first had his back to the camera (the model faces -Z);
  - the fog washed the scene to one orange-brown, the plain wall too: thinned, the cities' plaster put on;
  - the open panel (the full list, settings, saves) sat in the row and pushed the modes off the screen; it is now centred over everything.
- tools/menu_showcase.gd also saves the lobby itself (menu_lobby.png) before opening the full list.
- Shots: docs/shots/lobby_before.png (the old title screen), docs/shots/lobby_after.png (the lobby), docs/shots/lobby_all_matches.png (the full list open over it).
- Still to do for the opening: a logo screen and a loading screen with a picture and a bar, as theirs.
- Tests: unit 138/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay PASS,
  autoplay with --wow-touch PASS.

### Oct 26 — The owner's notes (4): a logo at launch and a loading screen

- As Call of Duty Mobile and PUBG Mobile open (docs/REFERENCE_GAMES.md):
  - **The logo** (`scenes/boot/splash.tscn`, now the main scene): the game's emblem (two crossed swords in a gold ring) and its name on dark, fading in and out over 2.4 s; a tap skips it.
    - Run by a tool or a test (any --wow- argument), it goes straight to the lobby, so they find it where they expect it.
  - **The loading screen** (`scenes/boot/loading.tscn`, `GameState.go_loading`): every match from the lobby goes through it.
    - It shows the mode and the place in large letters ("مباراة فرق" / "الرياض — الديرة") and one of seven tips (the smoke, the crate, ammo, the plane, the landmark, leaning, reviving), over the dusk dunes.
    - A bar fills as the match's scene loads on a worker thread; the district is built once the match starts.
- tools: `--wow-boot-shots=<dir>` shows the logo as on a plain launch, photographs it, goes on to a Riyadh team match's loading screen, photographs it and quits.
- Shots: docs/shots/boot_splash.png and docs/shots/boot_loading.png.
- Tests: unit 138/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay PASS,
  autoplay with --wow-touch PASS; the menu shots tool still finds the lobby.
- The owner asked to compare with PUBG / CoD on his phone whenever something may differ. The crouch-walk and the crawl are next to compare, in PUBG's training ground: its age question is his to answer first.

### Oct 26 — The owner's notes (5): a real crouched walk

- "Crouched, it moves as if sliding." The crouch idle clip (Rocketbox has crouch idle / in / out, no crouch walk) was blended over the walk, which held the feet still while the body moved.
- Now, crouched and moving, the walk plays on:
  - `CrouchStep`, a skeleton modifier run first, notes where the walk puts each foot, lowers the pelvis 0.32 m and leans the back 0.25 rad forward;
  - two leg IKs (thigh–calf–foot, knees bending forward) put the feet back where the walk had them, so the knees bend and the feet step;
  - the hands' IK on the weapon runs after it, on the lowered body.
- Crouched and still: the crouch clip as before. Prone: unchanged.
- First try: 0.4 m down with the back upright; the back knee nearly touched the ground. Lowered less, and the lean added.
- tools/soldier_preview.gd: an 8th argument, crouch 0..1.
- Shots (the soldier preview, 1.6 m/s crouched): docs/shots/crouch_walk_before.png (the crouch idle sliding), docs/shots/crouch_walk_after.png (mid-step, knees bent, leaning), docs/shots/crouch_walk_front.png.
- **Still to do:** the crawl (prone, the walk on a body lying down: "like swimming"). It needs a crawl clip; a CC0 library (Quaternius) has one, its download awaiting the owner's yes.
- Tests: unit 138/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 29/0, MATCH on Riyadh 24/0,
  OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0;
  autoplay PASS, autoplay with --wow-touch PASS.

### Oct 26 — The lobby's loadout (as Call of Duty Mobile's)

- "العتاد" in the lobby opens the loadout over it (`LoadoutPanel`): the long guns (assault rifle, marksman rifle, shotgun), each with its silhouette and four bars out of the best of them:
  - damage (all of a shot's pellets), fire rate, range (where full damage ends), magazine.
- The one picked is the primary a match starts with (`Settings.loadout_primary`, kept in [lobby] primary); the pistol is always the second.
  - Applied on the first life (`Range._loadout_applied`). A combat operation starts everyone empty-handed, so not there.
- **Found by its test:** a choice reached the server after the 6 s "just spawned" grace, because a client loads the map for several seconds, so it waited for the next respawn.
  - Through a team match's warm-up, when nobody can fight yet, a choice now applies at once (`_apply_choice`).
- First shot: four stat lines spilt out of each row onto the next; now two a line, with smaller silhouettes.
- MATCH test, new check: "a player whose loadout is the marksman rifle starts the match with it (server 2, client 2)". It is set without saving, then everyone is put back on the rifle for the checks after.
- tools/menu_showcase.gd `--wow-menu-loadout`.
- Shots: docs/shots/loadout_before.png (the lobby without it) and docs/shots/loadout_after.png (the panel, the assault rifle picked).
- Tests: unit 138/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 30/0, MATCH on Riyadh 25/0,
  OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0;
  autoplay PASS, autoplay with --wow-touch PASS.

### Oct 26 — Two bugs of today's own making, found measuring on the phone

1. **The minimap's picture spread over half the screen.** The whole-map zoom step (a6d494e) set `clip_contents = full`, which switched the minimap's clipping off whenever it was small. It had always been on (`_ready`).
   - Its picture, drawn round the player at the minimap's scale, then covered the right of the screen with outlined buildings.
   - Seen on the owner's phone at the start of a Riyadh match; reproduced on the computer (docs/shots/minimap_clip_before.png) and gone with the line removed (docs/shots/minimap_clip_after.png).
   - It was on the phone from the 22:43 install. The owner's earlier note, "buildings like glass, seeing inside", came before it, so it is not that note's cause.
   - No test checks a picture; the shots are the check.
2. **The logo screen sent a launch straight into a match back to the lobby.** With `--wow-host` / `--wow-join` GameState goes to the match while the splash, seeing an argument, went to the lobby after it.
   - Every match screenshot tool wrote nothing (none taken between the splash's commit and this). Not the phone, which launches without arguments.
   - The splash now leaves such a launch alone.
- Tests: unit 138/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 30/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with
  --wow-touch PASS; the menu, boot and match shot tools all write their shots (3 match shots).

### Oct 27 — The phone's three graphics levels measured from the lobby

- `measure2.sh` (outside the repo) starts a Riyadh team match from the lobby's "انطلاق" on the owner's phone. It uses his settings with one change, measures 20 s after 50 s, and puts his file back after (MD5 checked).
  - It stops if the phone is on another app.
- **Results (fps):**

  | Setting | fps |
  |---|---|
  | high (his setting) | 14.0 |
  | medium | 23.0 |
  | low | 29.9 |
  | high, shadows and glow off | 18.9 |

  - Battery 30–32 °C.
- **A first batch was invalid and is not counted:** zsh did not split the loop's "none own" into two arguments, so the graphics line was written empty (30.1, 33.0, 31.9, 31.1). They were repeated by hand, above.
- To put to the owner: on this phone "high" gives 14 fps and "medium" 23.
- The owner chose medium on the phone (asked with the numbers above). His settings.cfg on the phone was changed in that one line (graphics=2 → 1), the rest as it was.
  - The game's own default is already medium; his phone was on high by his own choice before.

### Oct 27 — The results show your team on a stage (PUBG's end screen)

- At a team match's end, the results now have your team standing on the lobby's stage (`LobbyStage` with `count` soldiers, in your team's uniform):
  - up to four, 1.5 m apart, the best score in the middle and the next either side (`MatchHud.stage_order`);
  - each one's name (yours in blue) and kills under them, placed under their soldier from the camera's own view (`LobbyStage.gap_share`).
- Built when the results come up and freed after: its 3D scene is not drawn during play.
- First shots:
  - the stage at 230 px pushed the board past the screen's foot (the way back to the menu out of sight): now 170 px;
  - the soldiers stood bunched in the middle under names spread across: spaced, and the names put under them;
  - the low sun glared off the sand: softened.
- Unit test test_stage_order: one alone; three with the best in the middle; four.
- Shots: docs/shots/results_stage_before.png (the board as it was, the earlier results shot: this step's own before-shot run was cut off by its time limit and wrote nothing) and docs/shots/results_stage_after.png (a draw in the town, the four on the stage).
- Tests: unit 139/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 30/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with
  --wow-touch PASS; menu shots PASS.

### Oct 27 — The owner's notes (6): the weapon held "from the side", the red dot "shows nothing"

- "The scope does not show what is in front, and the weapon comes from the side, not held right." Both reproduced on the computer at his phone's shape (2460×1080 at half size) and his field of view, 100 (`--wow-fov=N`, new: this run only).
- **The field of view was the screen's height's.** Settings.fov 100 on a 2.28:1 phone made about 140° across, which stretched the world and swung the weapon in from the bottom middle at a slant.
  - It is now across the width, as PUBG's and Call of Duty's (`keep_aspect = KEEP_WIDTH` on the player's camera, life mode's, the spectator's).
  - Default 90, range 70–110; his 100 stays 100, now across. The crosshair's spread gap uses the width's focal length to match.
- **The weapon in the hands keeps its own field of view (75° vertical, the one it was laid out at),** whatever the view's, as shooters draw it.
  - A holder between the camera and it scales it across the screen by the view's vertical half-angle tangent over its own (`NetPlayer.viewmodel_squeeze`).
  - Without it, the narrower vertical view on the phone drew the rifle huge and cut off.
  - At 100 on his phone it now sits at the right, pointing ahead, as CoD's.
- **The assault rifle's red dot had an opaque lens** (the model's sight): aimed, one saw the dark housing and the red ring, nothing behind.
  - First person now builds its own (`Viewmodel.build_red_dot`): a slim mount, a hood (sides and top, open front and back), clear faintly tinted glass, and a glowing red dot with a ring on it.
  - The sight line is 12 mm higher so the rail sits low in the window.
  - The marksman rifle's scope was already fine (docs/shots/dmr_scope.png). The third-person soldiers keep the model's sight.
- tools/match_showcase.gd `--wow-match-ads` (with `--wow-match-loot`; `--wow-match-primary=N`): aiming for a second, one shot.
- Unit test test_viewmodel_squeeze: unchanged at the matching view; squeezed in on the phone at 100; less at 110.
- Shots (at his phone's shape, FOV 100):
  - docs/shots/fov_before.png and docs/shots/fov_after.png;
  - docs/shots/red_dot_before.png (the dark lens) and docs/shots/red_dot_after.png (the street through the glass).
- Tests: unit 140/0, CITY 116/0, FIRE MODE 11/0, NET 53/0, MATCH 30/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay PASS,
  autoplay with --wow-touch PASS.

### Oct 27 — Vehicles, first step: a car to drive (PUBG's)

- **The car** (`Vehicle`, an AnimatableBody3D): an arcade model moved by the server from its driver's input, the movement stick:
  - forward is the throttle; back brakes, then reverses; sideways steers;
  - top 19 m/s (about 70 km/h) forward, 5 back; accel 6.5, brake 14, coasting 2.5 m/s²; turning 0.11 rad a metre driven.
  - A ray keeps it on the ground; one ahead stops it at a wall.
  - It is solid to walk into and to bullets (cover), and drawn with the parked cars' sedan mesh in one of four paints.
- **Placed** by the server once the map is up (`_place_vehicles`):
  - one near each team's start on a street point 8–45 m from it, off every start point, along the street;
  - on the range, one on open ground.
- **In and out:**
  - USE (F / the hand button) within 4 m gets into a free car as its driver (not knocked down, nor in the plane or under a parachute);
  - USE again gets out on its left (or right, or behind, whichever is clear), on the ground;
  - a driver killed is put out.
- **While driving:** the server sits the driver's body in the seat each tick, with no moving on foot nor shooting, the body and weapon hidden.
  - The camera is behind and above the car, turned by the look (as PUBG's car camera).
  - The hint says "اركب العربية [F]" by a free car and "انزل [F]" in one.
- **Sync:** cars go to clients with the snapshots (`_rpc_vehicles`: [id, position, yaw, speed, driver]); clients ease them there and know who drives which. PROTOCOL 15 → 16.
- **NET test, new checks:**
  - a car is placed on the range, and B has it too;
  - USE by the car: A drives it, on the server and on A;
  - held forward it drives off (12.9 m in 2 s, 12.9 m/s), A in its seat;
  - B sees the car where the server has it (1.0 m off);
  - USE again: A gets out beside it (2.1 m from its middle);
  - left alone it rolls to a stop.
  - NET 59/0.
- tools/match_showcase.gd `--wow-match-drive` (with `--wow-match-loot`).
  - First try: the player stood 4.6 m off, beyond the reach; the "drive" shot was on foot. Now from beside it.
- Shots: docs/shots/vehicle_car.png (standing by the car in Riyadh) and docs/shots/vehicle_drive.png (driving, the camera behind, "انزل").
- **Not done yet:**
  - the touch controls' driving buttons (the fire buttons stay shown);
  - running people over;
  - passengers;
  - an engine's sound;
  - a better car;
  - a remote client's own driving is not predicted (it follows the server's car by about its ping).
- Tests: unit 140/0, CITY 116/0, FIRE MODE 11/0, NET 59/0, MATCH 30/0, MATCH on Riyadh 25/0,
  OP 43/0, OP on Riyadh 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — Driving: the weapon buttons step aside

- In a car the touch controls show only the stick (to drive), the use button (to get out), the map, the view and pause (as PUBG's driving screen drops the weapon buttons; `TouchControls.driving`, set by the HUD each frame). The hidden ones do not answer either.
- Unit test test_driving_buttons: no fire, aim or jump while driving; get-out, map and pause stay; on foot again, fire is back.
- Shots: docs/shots/driving_buttons_before.png and docs/shots/driving_buttons_after.png (driving in Riyadh).
- Tests: unit 141/0, CITY 116/0, FIRE MODE 11/0, NET 59/0, MATCH 30/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with
  --wow-touch PASS.

### Oct 27 — Running people over

- A car going faster than 4 m/s hits whoever is in its way (`Range._run_over`, `Vehicle.in_way`: its box grown 0.35 m):
  - 6.5 damage per m/s (a hit at about 15 m/s kills), once a second each;
  - the body is thrown off the car's side;
  - the driver's team rules apply (no running over teammates); a driverless car rolling hits anyone.
- The kill feed shows a car's silhouette for it (`WeaponIcon` "vehicle").
- NET test, new check: "driving into B runs B over (100 -> 0, thrown clear)". NET 60/0. The icon test checks the car's icon.
- Shots: docs/shots/run_over_before.png and docs/shots/run_over_after.png.
  - Driving in Riyadh with an enemy bot held 16 m ahead: it is hit and thrown beside the car.
  - It survives: the car had not got up to speed before a parked car stopped it.
- **OP failed once in the full run:** "one inside does not lose it to the circle (95.7 -> 41.6)". 54 at once is no stray bullet (about 6 each).
  - Alone it passed 3 in 3.
  - The cause is not known. Every hit now notes who dealt it and with what (`last_hit_by`, a meta on the player), and that check prints it if it fails again.
- Tests: unit 141/0, CITY 116/0, FIRE MODE 11/0, NET 60/0, MATCH 30/0, MATCH on Riyadh 25/0,
  OP 42/1 in the full run (then 43/0 three times alone), BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — The car's engine

- Each car has an engine sound: our own synthesised loop (`tools/audio/make_engine_sound.py` → assets/audio/world/engine_loop.wav, no samples).
  - A four-cylinder at 900 rpm: each firing a short pulse through the exhaust's resonances, a little intake hiss, a slight unevenness between cylinders.
  - Exactly 54 firings (1.8 s), so it loops without a seam.
- In the game (`Vehicle._engine`, an AudioStreamPlayer3D on the SFX bus, heard to 70 m):
  - silent parked; idling with someone at the wheel;
  - pitch from 0.8 at a standstill to about 2.4 flat out (`engine_pitch`), and louder with speed (`engine_db`, -12 to -2 dB).
- Checked in a drive (tools/match_showcase.gd `--wow-match-drive` prints it): "engine before: false", then "playing true, pitch 2.17, -3.4 dB, at 16.2 m/s".
- Unit test test_engine_sound: idle pitch; flat out higher and louder; reverse as forward; the loop is there at 1.8 s.
- No shot: a sound.
- Tests: unit 142/0, CITY 116/0, FIRE MODE 11/0, NET 60/0, MATCH 30/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with
  --wow-touch PASS.

### Oct 27 — Passengers: a car carries four

- A car has four seats (`Vehicle.seats`: the driver's, then three passengers', as PUBG's cars carry a squad). USE by a car takes its first free seat.
  - The hint says "اركب العربية" when the wheel is free, "اركب جنب السواق" when not.
- Only the driver's input drives. Each seat's body is kept in it by the server. A passenger's USE gets them out on their own side (left seats left, right seats right; else the other side; else behind).
- Clients get the seats with the car ([id, position, yaw, speed, seats]) and know who sits where (`NetPlayer.seat`).
- **NET test, new checks:**
  - with A driving, B's USE by the car takes the passenger's seat;
  - the passenger goes where the car goes (11.1 m);
  - B's USE gets B out on the right, A still driving.
  - NET 63/0.
- **The test needed two fixes of its own.** The game is unchanged by them:
  - B, run over and killed just before, had been put back by hand; the game's own respawn after its time then moved B 30 m off, so the test now waits for that respawn;
  - A got out beside the car, and in the shotgun check after it the car stood between A and B and stopped the pellets (cover, as it should). A is now put back where A stood before the car.
- tools/match_showcase.gd `--wow-match-ride` (with `--wow-match-drive`): a teammate bot at the wheel, the player offered the seat beside it, then in it.
- Shots: docs/shots/ride_prompt.png ("اركب جنب السواق") and docs/shots/ride_seat.png (riding, the camera behind the car).
- Tests: unit 142/0, CITY 116/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH on Riyadh 25/0,
  OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0;
  autoplay with --wow-touch PASS.

### Oct 27 — The drivable car's look

- The car to drive was the parked cars' sedan of boxes in one colour. It is now its own (`CarModel`, built in code, our own work):
  - the side profile drawn out across its width: front bumper, hood, windscreen's foot, belt line, rear window's foot, trunk, rear bumper, in paint (metallic 0.45);
  - the cabin above it narrower, in dark glass, under a painted roof, with pillars;
  - round tyres with silver rims standing a little out;
  - headlights and tail lights that glow, a black grille, mirrors.
  - The parked cars keep the lighter box sedan (many in each district, drawn in one batch).
- First shot: one side of the body was missing (the faces wound the wrong way: Godot's front faces wind clockwise); turned round.
- Shots: docs/shots/car_model_before.png (the box sedan), docs/shots/car_model_after.png (the new one beside the player in Riyadh) and docs/shots/car_model_drive.png (driving it).
- Tests: unit 142/0, CITY 116/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with
  --wow-touch PASS.

### Oct 27 — Medium on the phone measured part by part

- With the owner's medium setting (Riyadh team match from the lobby, 20 s after 50 s; his settings put back after, MD5 checked):

  | Changed | fps |
  |---|---|
  | as set | 23.1 |
  | shadows off | 21.6 (no gain; the noise is about ±1.5) |
  | render scale ×0.75 | **34.0** |
  | the lower detail level everywhere | 22.6 |
  | no grass | 26.0 |

  - Battery 24–28 °C.
- **The phone is held by the pixels drawn.** A quarter fewer lines across gives about 47% more frames. On the 6.8" screen the picture is a little softer (docs/shots compare: not kept; the two phone shots are in the scratchpad).
- Not changed: how sharp the game should look is the owner's call. It is to be put to him (a render-scale choice for medium on phones, or his own setting's render scale, which the settings already offer).
- The owner chose the middle (render scale 0.85 on his phone; his settings.cfg changed in that one line, render_scale=1.0 → 0.85).
  - Four runs: 35.5, 25.8, 29.8, 25.7 fps, about 29 on average, against 23 at full scale.
  - The runs spread widely because each match starts at another of the team's points, facing another view; one run is no measure.

### Oct 27 — Grass batched in 20 m cells

- The grass was in 100 m chunks, each one shown or hidden whole by its middle's distance (70 m). So tufts up to about 120 m off were drawn, and tufts beside the player could be hidden with their chunk.
- Now in 20 m cells (`CityMap.GRASS_CELL`), each drawn within 35 / 50 / 70 m by graphics level (`GRASS_FAR`: low, medium, high).
- CITY test, new check: one grass batch per 20 m square the tufts stand in, and the draw distance (Riyadh 470 for 470, Cairo 428, Damascus 353, Dubai 404, Abu Dhabi 482; 50 m at medium).
  - Two first tries measured nothing: the batches' sizes and the tufts' places read back zero in the headless renderer, and passed. They are now counted instead.
- **On the phone** (his settings, medium at 0.85; four Riyadh runs): 33.0, 28.1, 29.0, 26.5, about 29.2 on average, against 35.5, 25.8, 29.8, 25.7 (about 29.2) before.
  - No change in the frame rate within the runs' spread. The gain is the grass no longer vanishing beside the player, not speed.
- No shot: the difference is grass popping in and out as one moves.
- Tests: unit 142/0, CITY 121/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH on Riyadh 25/0,
  OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0;
  autoplay with --wow-touch PASS.

### Oct 27 — Prone crawl instead of a walk on the belly

- The owner: prone "moves as if swimming". Lying, the walk clip played on a body tilted flat, so its legs kicked up and down in the air.
- Now (`ProneCrawl`, a skeleton modifier, built by `SoldierModel._prone_crawl`):
  - lying, the walk under it stops (the idle pose holds);
  - while moving, each knee in turn turns out on the thigh, comes up beside the body along the ground and goes back straight;
  - the back sways a little with it, at a pace with the speed (`CRAWL_STROKES`).
- A first try swung the thigh forward. On a body lying face down that drove the knee into the ground; it now turns out to the side.
- `tools/soldier_preview.gd`: a 9th argument `1` draws the soldier lying as a prone player and saves four views from above, 0.2 s apart.
- Shots, from above, four moments of the crawl: `docs/shots/crawl_before.png` (legs straight, kicking), `docs/shots/crawl_after.png` (the knees out in turn).
- Compared on the owner's phone, CoD training ground: from the third-person camera behind, a crawling body shows little more than the back and the boots. So the knees out to the side are what shows from there too.
- Still not a recorded crawl: a motion-captured clip (Quaternius CC0) is better, waiting for the owner's approval to download.
- Tests: unit 142/0, CITY 121/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — The red dot: the rail ahead no longer fills the window

- The owner: aimed, "the weapon's head shows and blocks the view and the aim". Reproduced at his phone's shape and FOV 100: the rifle's top rail ran up the middle of the window to the dot.
- **Why:** the rail runs along the line of sight, so in perspective it reaches towards the middle of the view, where the dot is, whatever its height. Raising the sight alone (the earlier 12 mm) could not clear it.
- **Now, as shooters draw it:**
  - the dot sits on a riser (`RED_DOT_RISE` 34 mm over the model's sight);
  - its window is larger (`RED_DOT_WIDTH` 52 mm, `RED_DOT_WINDOW` 46 mm high);
  - aimed, the rifle's nose dips 4° (`RED_DOT_TILT` 0.07 rad), turned about the sight so the dot stays where the eye looks. The rail ends low in the window.
  - Per weapon (`_ads_tilt`, kept in its kit): the marksman rifle's scope, the pistol and the shotgun are unchanged.
- Checked in the shot: the dot at the screen's middle (615, 271 of 1230×540). The marksman rifle's scope shot looks as before.
- Compared on his phone in CoD's Battle Royale training ground: the sight's window is large and clear, the gun under it. The owner's five reference clips (CoD console campaigns) show the same.
- Shots (2460×1080 at half size, FOV 100): `docs/shots/red_dot_rail_before.png`, `docs/shots/red_dot_rail_after.png`. The bot spawns differ, so the backgrounds differ.
- **OP test fix:** "a player outside the circle loses health" failed once at 0.0 -> 0.0. The player was already dead before the measure (the red-zone shells or a bot), and the dead lose nothing. Both players are now stood up before it. Passed 3 runs after.
- Tests: unit 142/0, CITY 121/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0 (after the fix; 42/1 before it), BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — The weapon moves with the body (the owner's console clips)

- The owner sent five clips of CoD console campaigns: "the same graphics and the same smoothness". Their photoreal look is beyond his phone in this engine (the Unreal port's job). Their weapon handling is not, and it was missing here.
- The weapon in the hands now (`Viewmodel`, presentation only):
  - **trails the body's movement** a little, smoothed (`MOVE_LAG`, 6 mm per m/s);
  - **rolls into a sidestep**, clockwise to the right (`strafe_roll`: 0.028 rad per m/s, at most 0.12);
  - **dips on landing** by the fall speed (`land_dip`: nothing from a step down below 2 m/s, at most 7 cm) on a spring back up;
  - aimed, 85% of all three goes (`AIM_STEADY`), so the sight stays steady.
- Measured (`tools/match_showcase.gd --wow-match-strafe`, new: 0.6 s sidestep to the right, then a jump; prints the weapon's roll and its height after landing):

  | | before | after |
  |---|---|---|
  | roll in the sidestep | 4.2° (the hip cant and the bob) | −1.2° to −2.4° (rolled into the step) |
  | sideways offset | 0.187 m | 0.157–0.171 m (trailing) |
  | lowest after a jump's landing, against settled | 2 mm | 10 mm |

- The first landing dip (0.009 per m/s) measured 7 mm; it is now 0.014.
- Unit test test_viewmodel_moving: rolls each way, its limit, mostly steady aimed, no dip from a step down, a jump dips, a long fall at most the limit.
- Shots: `docs/shots/strafe_roll_before.png`, `docs/shots/strafe_roll_after.png`, mid-sidestep. The spawns differ; the motion shows better in the numbers above.
- Tests: unit 143/0, CITY 121/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.
- The owner, after: he wants **stories** in the game and the **graphics raised**. Next steps alternate between the two: first the colour and air of his clips, then a first story mission.

### Oct 27 — A film's grade, dusty air and the lens's dark edge (the owner's console clips)

- From the owner's clips: their pictures are calm in colour, deep in shadow, and the air between holds dust. Ours was bright and flat.
- `TimeOfDay.base_environment` (written to `env/main_env.tres` with tools/make_env.gd; the diff is only these lines):
  - contrast 1.08 → 1.15, saturation 1.0 → 0.9, the grade's middle a little lower (0.51 → 0.48);
  - aerial perspective 0.55 → 0.7, ground haze 0.025 → 0.04;
  - noon: the sky's energy 1.6 → 1.35, haze 0.0042 → 0.0052.
- `RangeHud.VIGNETTE`: a constant soft dark edge (`lens` 0.3) under the hurt and outside-the-circle edges. It is the same full-screen rect the damage edge already drew every frame, so no new pass.
- Shot: `docs/shots/grade_before_after.png` (Riyadh street, same view from tools/city_showcase.gd: before above, after below).
- Not measured on the phone on its own: it goes to the phone with the next step (a dressed street) and is measured with it.
- Tests: unit 143/0, CITY 121/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS; phone APK exported.
- **The owner, after:** "so far the game does not please me". He has only this Mac, so Unreal stays blocked. He chose one big step over small ones: one Riyadh street at the best quality reachable, with real CC0 models and textures (download approved), shown to him as a video.

### Oct 27 — A dressed street: worn plaster, things by the walls, real parked cars

- The owner's call: one big visible step instead of small ones, shown as a video. He has only this Mac; CC0 downloads from Poly Haven, ambientCG and Quaternius approved.
- **Downloaded from Poly Haven (CC0):** 2 texture sets and 10 models, all credited in docs/ASSETS.md and assets/models/polyhaven_credits.json.
  - Four of the models I had picked were already in the project from the 21st; those were used, not duplicated.
  - Left out as too heavy for phones: the concrete barrier (61k triangles), the street lamp (31k), the small rocks (24 MB).
- **Walls** (`building.gdshader`, `MapKit.building(..., bricks)`): the Najdi plaster now has patches where it has fallen off and the mud bricks show (`clay_block_wall`).
  - The patches come from a seamless noise (`MapKit.wear_noise`, one repeat per 11 m), with more of them low on the wall and a soft broken edge.
  - The bricks alone were tried first and read as sandpaper (15 cm blocks); as patches on the plaster they read as old mud walls.
- **Things by the walls** (`CityMap._clutter`, `CLUTTER`, `DOOR_CLUTTER`):
  - crates (two kinds and a military one, sometimes stacked), barrels, a cabinet, jerrycans, rubbish bags, boxes and an old tyre against the walls;
  - a plastic chair, a clay pot or a vase by doorways;
  - air conditioners 2.3 m up on houses at least 3.2 m tall.
  - Placement: every 3.5 m where a hash says so (one in three), with 1.8 m of open ground in front, the footprint's corners all in the open, clear of doorways, cars, palms and lamps.
  - The bigger ones are solid (a box each, on the server too) and kept off spawns.
  - Each model's parts are merged into one mesh (`MapKit.merged_mesh`) and drawn as MultiMesh in 20 m cells, within 25/30/45/45 m by graphics level, with shadows from high up.
  - Riyadh 346 (214 solid), Cairo 1179, Damascus 894, Dubai 632, Abu Dhabi 180.
- **Parked sedans** are now the drivable car's model (`CarModel.parked_mesh`: glass, wheels, lights; paint from each instance's colour) instead of our first boxes. The pickups keep theirs for now.
- The sky low down is hazier (`fog_sky_affect` 0.2 → 0.45).
- `tools/street_walk.gd` (`--wow-street-walk=<s>`, new): an easy run along the street graph with the HUD hidden, for `--write-movie` videos.
  - The owner's videos: ~/Desktop/WoW_Riyadh_before_after.mp4 (the same 45 s run at the commit before this step, above, and now, below) and ~/Desktop/WoW_Riyadh_street_new.mp4. They are not kept in the repo (size).
  - Shots: `docs/shots/street_walk_before.png` and `docs/shots/street_walk_after.png` (frames every 5 s), `docs/shots/worn_plaster.png`.
- CITY test, new check: things by the walls in every city, none in a building, at a doorway, on a street point or a spawn.
  - It first failed in three cities: 3 in Riyadh, 2 in Cairo, 9 in Damascus stood partly inside a neighbour at corners. Footprint corners are checked now.
- **Phone** (his settings, Riyadh team match from the lobby): 23.4, 20.8, 26.6, 24.6 (about 23.9) against about 29.2 before. The phone was hot after the owner's own CoD game (33–36 °C, against 24–28 °C before).
  - An A/B with `perf_off` "clutter" and "worn" (new keys) as the phone heated to 38 °C read 16.9–27 with no clear order. **Not settled.**
  - The things by the walls were cut to 30 m without shadows on medium after it; to be measured again on a cool phone.
- A failure on the way: DOM and MATCH-on-Riyadh failed once while the before-video's game hosted on the same port in the other checkout. Both passed alone (DOM 7/0, MATCH riyadh 25/0, OP riyadh 43/0).
- The owner played CoD while I recorded his screen (asked by him). He was in menus and a top-down crossover mode, then his home screen. Notes kept; the recordings were deleted (they showed his home screen and apps). None left on the phone.
- Tests: unit 143/0, CITY 126/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH riyadh 25/0, OP 43/0, OP riyadh 43/0,
  BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — A hazy sky (Riyadh's, not a deep blue to the horizon)

- The noon panorama (goegap) drew a deep blue down to the horizon, unlike Riyadh's pale, dusty sky.
- `env/hazy_sky.gdshader` (new sky shader) draws the preset's panorama with the same lookup (SKY_COORDS), so the measured sun stays where it was:
  - greyer by `sky_saturation`, and brighter as it greys (`lift` 1.6): a pale sky, not a dark grey one (the first try greyed it to slate);
  - the haze colour (the preset's fog colour) low on the sky, fading out by 45° up, by `sky_haze`;
  - the sun's disc and glow kept as they are.
- Per preset: noon 0.55 / 0.65, morning 0.75 / 0.5, sunset 0.9 / 0.35; night unchanged.
- Unit test test_presets_build_from_the_main_environment: the sky is the hazy shader with its panorama; noon paler and hazy low down.
  - My first edit of it reused the sunset's light for noon before checking the sunset's colour, and failed; reordered.
- Shot: `docs/shots/hazy_sky_before_after.png` (Riyadh, same views; before left, after right).
- Tests: unit 143/0, CITY 126/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — Najdi wall wood: beam ends and rain spouts

- The owner's clips and the street video: the long house walls read plain. Old Riyadh's houses show the ends of their roof and floor beams in a row, and wooden rain spouts (marazim) out over the street.
- `CityMap._najdi_wood` (Najdi style, every house wall facing open ground, not mosques nor canopies):
  - beam ends 12 cm square standing out 28 cm, every `NAJDI_BEAM_GAP` (1.2 m), under the roof line and each floor;
  - rain spouts 16 × 14 cm, 76 cm out, every `NAJDI_SPOUT_GAP` (5 m) at the top of the wall.
  - `_obox`, new: an oriented box's six faces, wound as the openings are.
  - Drawn into the facade meshes (the same chunks, built on the worker threads).
- The first wood colour read near black in the shade; lightened to a wood brown (`NAJDI_WOOD`).
- Shots: `docs/shots/najdi_wood_before_after.png` (same view, before left), `docs/shots/najdi_wood_close.png` (close, the first darker wood).
- Not measured on the phone yet (owed: one cool-phone run for the dressed street and this together).
- Tests: unit 143/0, CITY 126/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH riyadh 25/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — Stories, first step: the mission logic and the first mission's script

- The owner: "I want the game to have stories". Missions are data (`data/story/<id>.json`) run by pure logic (`core/story/story_mission.gd`, `StoryMission`), decided by the server and sent to clients as [state, step, seconds held].
- **Step kinds:**
  - `goto` reach a place;
  - `clear` no enemy left near it;
  - `hold` stay there for N seconds (being away pauses it);
  - `extract` reach the car, which ends it, won.
- Each step carries an objective and radio lines (`who`, `say`, `after` seconds).
- Places are names the map resolves (to be wired next): `landmark_approach`, `landmark`, `extract`.
- `problems()` reports bad data: no extract at the end, a hold without seconds, a clear without a count, missing places or objectives.
- **The first mission, `m1_dirah_sunset`, "Sunset over Al-Dirah" (Riyadh, at sunset):**
  - mercenaries hold the square before Masmak, and Rashid's section is pinned at the fort's gate;
  - reach the gate, clear the square (5), hold the gate 60 s, get to the car west of the square;
  - a three-line briefing and 8 radio lines from Captain Salem and Rashid.
  - English and Arabic (Saudi speech for the characters, in Riyadh): 23 new keys in localization/strings.csv.
  - Fictional people and an unnamed mercenary force: no real nations or armies, as the owner's GDD asks. No fighting in mosques.
- data/story/*.json added to both export presets' include filters, so the phone gets the missions. (export_presets.cfg is git-ignored, as it holds the signing setup: the change is on this Mac only.)
- Unit tests, test_story (5):
  - the data is sound;
  - every text has English and Arabic;
  - a run through all four steps with the lines at their times, the hold pausing away from the gate;
  - failing; to clients and back;
  - bad data reported.
- No shot: nothing on screen yet. Next: the mission in the game (briefing screen, objective, radio lines with the speaker's name, a marker to the place, enemies sent at each step), then a video.
- Tests: unit 148/0, CITY 126/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0; autoplay with --wow-touch PASS.

### Oct 27 — Stories, second step: the first mission in the game

- **Match mode "story"** (`Range.MATCH_MODES`, PROTOCOL 17):
  - the lobby's first mode, "Story: Sunset over Al-Dirah";
  - played on the mission's own map and light (Riyadh, sunset) whatever the lobby's map;
  - `--wow-story=<id>`, default `m1_dirah_sunset`.
- `StoryDirector` (scenes/range/story_director.gd), on the server:
  - **Places:**
    - the landmark (CityMap.landmark: Masmak's gate);
    - the start, chosen by the walk (about 110–130 m; the first try by the straight line was 96 m across the houses and a 400 m walk);
    - the end of the approach, 25 m before the gate along the way;
    - the car, 40 m off to the west.
  - **Enemies:** team 1, bots, labelled as bots like every bot.
    - Clearing: 5 round the square. One that wanders past 1.5× the radius has fled (one hid for minutes and held the step).
    - Holding: a wave of 2 every 18 s, at most 4 alive. A first 14 s / 6 was too much for the test player, who died 19 times.
    - The fallen stay down, taken away after 6 s.
  - **Rashid's section:** two friendly bots at the gate.
  - **A fall:** back after 3 s at the place the last step led to (at first where the player had stood, 80 m off the gate to hold). The first step's checkpoint is the start.
  - The state and the place go to clients 2–4 times a second (also on the briefing, for whoever joins), and the radio lines as they come.
- `Range`:
  - no drivable cars in a story (one stood on the street point the player was led along and held him at the start);
  - story rules: no bot filling, no clock, kills score nothing;
  - `_remove_bot`; `request_story_begin` (a client's Start goes to the server).
- `StoryHud` (scenes/range/story_hud.gd), new:
  - the briefing (eyebrow, title, the three lines, Start);
  - the objective under the compass (the top left fell on the minimap once the Arabic layout mirrored it), with the seconds left to hold;
  - a diamond marker on the place with its distance, held at the screen's edge;
  - the radio lines at the bottom, "speaker:  line", 5.5 s each, three at most;
  - "Mission complete".
  - `MatchHud` is hidden in a story: it showed a team score of 1073741824 and "first to 30 kills".
- `tools/story_play.gd` (`--wow-story-play=<s>`, with `--wow-story-auto`): plays the mission by itself for a video.
  - The player is driven straight to the step's place along the streets when far, and fights as a bot when near.
  - **Not reliable yet:** it got stuck leaving Masmak's courtyard at the same spots bots do. A route problem to look at; no full video yet.
- **New test, run_story_tests.gd (22):** a server and a client over ENet on Riyadh.
  - The briefing on both; Start from the client; places found (a 112 m walk); the first radio line on the client; the marker.
  - Reaching sends 5 enemy bots; clearing them moves on; they stay down and are taken away.
  - Holding brings a wave and counts on both, pausing away.
  - The car ends it, won, seen by the client; each step's first radio line in order.
  - The player is moved by the test; bots hold their fire.
- **OP test:** the flake "one inside does not lose it to the circle" is explained by its last_hit_by line: [0, "", 11.7], no one and no weapon, a red-zone shell. The red zone is now paused during that measure, as the bots' fire is. Passed twice after.
- Shots (phone shape, Arabic):
  - `docs/shots/story_briefing.png`;
  - `docs/shots/story_play.png` (objective, marker at 51 m, Captain Salem's line);
  - `docs/shots/story_lobby.png`.
- Tests: unit 148/0, CITY 126/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH riyadh 25/0, OP 43/0 (after the fix; 42/1 before), BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay PASS, autoplay with --wow-touch PASS.

### Oct 28 — Routes out of houses and courtyards; the first mission played through

- The story's auto player (and bots) stuck at the same spots round Masmak. `CityMap.route` joined the street graph at the nearest point even through a wall. From inside a house or the fort's courtyard it had no way out but straight through it.
- `route` now:
  - **from a house's spot, or a point on a way in:** back out along that way in, to its first point past the street (outside the doorway, before the gate), then on from there.
  - **from well inside an open house** (`_room_of`, 0.6 m in or more: someone against a wall reads a few centimetres in, and Cairo's townspeople were sent through walls): to its room's spot first, then out. And into one the same way.
  - **joining the graph** (`_entry`): the nearest street point that can be walked to without a building (of the 8 nearest).
    - Only the points in use: points cut off from the main network are disabled, and picking one left Cairo's route across the district empty.
    - Shut in with none (a walled courtyard): to the nearest way-in point that can be, and out along it.
  - An empty path with those points falls back to the nearest points, as before.
  - The way-in match is 0.5 m. 1.5 m took a street point by another house's doorway for inside it, and a Cairo townsperson leaving a shelter stuck.
- Tried and reverted: walking into a way in whose first leg is long (Masmak's starts 80 m across the square) from its second point. It broke Cairo's "reaches a place upstairs", and the walk to Masmak's gate stayed the same (that is the square's real way in).
- **The mission:**
  - The car is chosen by the walk too (40 m across the square from the gate was a 200 m walk).
  - The last two still alive a minute into clearing have fled (one stuck behind a wall 4 m from the player held it for minutes).
- **The first mission played through by `tools/story_play.gd`:**
  - this version: reached at 1 s, cleared by 68 s, held by 387 s, won at 399 s;
  - an earlier run of this step: won at 365 s.
  - The auto player dies often while holding (it is a bot against four); a real player should be quicker.
  - Video for the owner: ~/Desktop/WoW_Story_Mission1.mp4 (6 min, recorded mid-step, before the last route fixes). Frames every 30 s: `docs/shots/story_mission_frames.png`.
- Tests: unit 148/0, CITY 126/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH riyadh 25/0, OP 43/0, OP riyadh 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay with --wow-touch PASS.
  - CITY failed on the way: route across Cairo (empty), townspeople through walls, one not back out, a place upstairs. Each fix above came from one of those.

### Oct 28 — The weapon in the hands lit as the console shooters light it

- In every frame the red dot read as a black box, and in a building's shade the whole rifle was a black shape (the owner's clips: their weapons always show their metal).
- **The red dot** (`Viewmodel.build_red_dot`):
  - anodised grey (0.2, metallic 0.5, roughness 0.5) instead of near black;
  - a raised lip round the hood's front, whose edge catches the light;
  - two buttons on the base.
  - A fine roughness grain was tried and dropped: close to the eye it sparkled blue with the sky.
- **A fill light for the weapon and hands only** (`FILL_ENERGY` 0.45, `FILL_AT`, `FILL_RANGE` 1.8 m), an OmniLight3D above, right and behind the weapon, on their own render layer (`VIEWMODEL_LAYER`, 20).
  - A DirectionalLight3D kept to that layer lit nothing in this renderer; with all layers it lit the world too. Hence a point light, short of reach.
  - At 1.2 it whitened the sight when aimed (close to the light); now 0.45, further off.
- Shots (phone shape, the same match tool; the spawns differ, so sun and shade differ; before left, after right):
  - `docs/shots/weapon_fill_before_after.png`, hip above, aimed below;
  - `docs/shots/weapon_fill_tries.png` (the directional try: no change).
- Not measured on the phone: it is not connected. The light touches only the weapon's meshes, but it is an extra light pass for them: to measure.
- Tests: unit 148/0, CITY 126/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay PASS, autoplay with --wow-touch PASS.

### Oct 28 — Fixed: the route changes of this morning looped for ever on Cairo's landmark

- **A regression committed earlier today** (867739b, routes out of houses): `CityMap.landmark()` on Cairo ended in a stack overflow. So a control point or a story on Cairo would have failed.
  - Not caught: the CITY test does not ask for the landmark, and CP / MATCH ran on Riyadh only.
  - Found while picking the second mission's city. Confirmed: the city file from before that commit finds Cairo's landmark (Wekalet Bazar'a).
- **Two loops:**
  - From a point inside a doorway (0.6 m in, on a way in), the "from inside an open house" rule sent it to the room's spot, and out of the room led back to that point.
  - The "shut in" fallback in `_street_route` went to the nearest way-in point; from there it was shut in again and went to the next one, between two points, for ever.
- **Fixed:**
  - `route(from, to, depth)` and `_street_route(..., depth)` carry a depth; past `ROUTE_DEPTH` (4) only the street graph is used.
  - The inside-a-house rule is not used from or to a point on a way in (`_on_a_way_in`).
  - The shut-in fallback skips the point it stands on.
  - An entry left unset falls back to the nearest point (one call asked for point -1).
- **New CITY checks:**
  - the landmark is found (all but Abu Dhabi, which had none before too);
  - routes from the street into every open house's spot and back out come back whole (Riyadh 68, Cairo 239, Damascus 108, Dubai 94, Abu Dhabi 7: 0 wrong).
- MATCH and CP now also run on Cairo: 25/0 and 10/0.
- Tests: unit 148/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH riyadh 25/0, MATCH cairo 25/0, OP 43/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, CP riyadh 11/0, CP cairo 10/0, STORY 22/0;
  autoplay with --wow-touch PASS; the first mission played through, won at 385 s.

### Oct 28 — The second mission (Cairo) and the story's order

- **`m2_cairo_dawn`, "Dawn on Al-Muizz Street":**
  - the same mercenaries have moved their stores into a merchants' hall (Cairo's landmark, Wekalet Bazar'a), and Hana, who knows the lanes, meets the player before it;
  - reach her, clear the street (6), cover her 45 s while she wires the stores, get to the car.
  - A three-line briefing and 7 radio lines (Hana in Egyptian speech, Salem and Rashid as before), English and Arabic: 16 new keys.
  - First made at night: the street was too dark to read (worse on a phone), so it is at dawn now.
  - At night the lit windows also showed as big white panels close to the camera: a defect of the night look, left for later. `docs/shots/story_m2_night_too_dark.png`.
- **The order:**
  - `data/story/order.json`; `StoryMission.order()` and `next_id(done)` (the first not done, the last again once all are).
  - `Settings.story_done` ([story] done, written once something is done); set when a mission is won (StoryHud).
  - `Range._story_id()`: `story_id` (tests), `--wow-story`, else the next one. The mission's own map and light as before.
  - The lobby's mode is now "Story", its line "Story · <the next mission's title>", and the loading screen names its city.
- **Start and car need room for a body** (`CityMap._room_for_body`). The auto player stuck in Cairo, though the cause was its own: it passed a route point at 2 m and cut a lane's corner into a house. It now passes them at 0.8 m (`tools/story_play.gd`).
- **Tests:**
  - test_story: every mission translated; the order; the second in Cairo at dawn; the next mission.
  - run_story_tests takes a mission id (`-- m2_cairo_dawn`; the enemy count and the first lines come from the mission's own file): 22/0 for both missions.
- **Played through by the auto player:** the second won at 177–184 s (three runs), the first at 418 s.
- Shots: `docs/shots/story_m2_dawn.png` (frames every 20 s, phone shape, Arabic).
- Tests: unit 149/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH riyadh 25/0, OP 43/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0, STORY m2 22/0; autoplay with --wow-touch PASS.

### Oct 28 — The story's mercenaries in their own dark uniform

- In a story the enemies wore team 1's woodland camouflage, the same soldier as the player's side. They now wear a dark grey urban one, as hired men would.
  - `_team2` textures made from the grey base uniform with ffmpeg (credited in docs/ASSETS.md).
- `NetPlayer.look` / `set_look()`: the uniform worn when it is not the team's. Looks only; the team is unchanged.
- `Range.MERC_LOOK` (2): set on clients for team 1 in a story. The killcam's stand-ins wear what the players wear.
- Shots:
  - `docs/shots/story_mercenaries.png` (Cairo, at dawn: a mercenary in black, Rashid's men in desert, the killcam);
  - `docs/shots/merc_uniform_textures.png`.
- Tests: unit 149/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0, STORY m2 22/0; autoplay with --wow-touch PASS.

### Oct 28 — Lit windows at night: warm rooms, not cream boards

- At night a quarter of the windows glowed as flat cream panels of one strength, the ground floor's large and close to the camera (seen while making the second mission at night).
- `scenes/maps/lit_windows.gdshader` (new), the lit windows' material:
  - a warm glow (1.0, 0.62, 0.3), softer towards the frame;
  - a curtain's fold down one side, a little brighter at the top;
  - each window at its own strength (0.45–1.0, from a hash, carried in the vertex alpha).
  - By day it is the same glossy dark glass as the others. `set_night` sets its `night`.
- No ground-floor window is lit (shops shut at night).
- UVs across an opening only for the lit windows (`_opening(..., with_uv)`): they are a mesh of their own. Giving all openings UVs broke the facade meshes (678 "format" errors, since a mesh's vertices must all have them or none).
- Shot: `docs/shots/lit_windows_before_after.png` (Cairo, `--wow-time=night`, same views; before left, after right).
  - The showcase lights its views as by day but turns the windows on, so the change shows: warm, varied, none at the ground.
- Tests: unit 149/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay with --wow-touch PASS.

### Oct 28 — A mission's end: the summary and the way on

- A mission won showed only "Mission complete". `StoryHud` now shows, 3 s after that banner, a panel:
  - the mission's title;
  - the time it took, kills and falls (`TdmMatch.stats`);
  - **Next mission** ("Play again" after the last) and **Back to the menu**.
- `StoryHud._play_next` starts the next mission as the lobby would, naming it in `GameState.net_launch["story"]`. `Range._story_id` takes that before a `--wow-story`, so the end screen goes on even when the first was started from the command line.
- `tools/story_play.gd --wow-story-next`: after the win, presses Next mission and waits for it to load.
  - Run: the first won at 408 s, the panel shown ("Time 6:46 · Kills 3 · Falls 19"), Next → the second mission, on Cairo.
  - A first run went from m1 to m1 (the `--wow-story` that started it won over the next one); hence net_launch first.
  - That run writes `story_done` to this Mac's own settings.cfg: backed up before and put back after, MD5 checked (55d22452…).
- Strings: story.next, story.again, story.end_stats (English, Arabic).
- Shot: `docs/shots/story_end_screen.png` (the last metres, the banner, the panel).
- Tests: unit 149/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0, STORY m2 22/0; autoplay with --wow-touch PASS.

### Oct 28 — A campaign's enemies shoot worse than a match's bots

- **`BotBrain.skill`** (1.0 by default, unchanged for matches). Lower:
  - the first aim on a new contact further off (the spread over skill);
  - the error closing slower (`exp(-dt * skill)`);
  - a slower reaction (REACTION over skill).
- A story's mercenaries are at `StoryDirector.ENEMY_SKILL` 0.6. At 1.0 the auto player fell about 20 times in the first mission.
- The auto player (a bot itself, at 1.0), mission by mission. Runs from the same start repeat exactly, hence two equal ones:

  | | before | at 0.6 |
  |---|---|---|
  | first (Riyadh) | won 365–418 s, 19–20 falls | won 592 / 592 / 605 s, 15 / 15 / 13 falls |
  | second (Cairo) | won 177–184 s | won 151 s, 8 falls |

  - Fewer falls in both. The first is slower: its time goes in walking back to Masmak's gate the long way round the square after each fall (the auto player's way, not the enemies).
- No shot: it shows in play, not in a still.
- Tests: unit 149/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 43/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0, STORY m2 22/0; autoplay with --wow-touch PASS.

### Oct 28 — The drop: a free fall before the parachute (the owner's note "the drop needs improving")

- Out of the plane the parachute opened at once, 90 m up. Now, as in PUBG:
  - the plane flies at **220 m** (`DROP_HEIGHT`);
  - out of it the player **falls free** (`NetPlayer.freefall`, sent as S_CHUTE 3). Looking level, it glides across fast (24 m/s) and falls at 22 m/s; looking down (to 1.2 rad), it dives at up to 48 m/s and glides at 10 (`fall_steepness`). The movement keys steer.
  - the parachute **opens by itself 55 m over whatever is below** (`height_over_ground`, a ray down, so a roof counts), or on JUMP once below 150 m.
  - **HUD:** "{h} m · {v} km/h — look down to dive", and "Open the parachute [key]" once it can.
- OP test: "jump: out of the plane, falling free"; "the parachute opens by itself low down (55 m over the ground)" (new); landing as before. Unit test test_freefall_steepness.
- `tools/match_showcase.gd --wow-match-jump`: out at 40% of the way, diving, then under the parachute.
  - Shot `docs/shots/freefall_drop.png` (frames every 2 s: the plane, the dive over Al-Dirah, the parachute, near the street).
- **Tried and reverted:** thinning the haze with height while in the air (the city looks washed out from above). No difference in the frames: it is the sand and the walls being one bright colour from above, not the haze.
- **Note:** OP's "bots jump along the way" first read "0% of it flown", checked after the new wait for the parachute, when the plane had gone.
  - Fixed after: the bots are checked straight after the jump again. The parachute's opening height is noted while waiting on them (the player lands about 18 s after the jump, often before all are out).
  - Now: bots out at 43%, all out by 66%, opened 55 m up. OP 44/0.
- Tests: unit 150/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, OP riyadh 44/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay with --wow-touch PASS.

### Oct 28 — Tried and reverted: greyer, stained roofs (the city washed out seen from the drop)

- Roofs (faces up, over 2–3 m) in the building shader: a greyer, darker plaster with big water stains, and less settled sand on them.
- Compared with the same deterministic free-fall run (frames 200, 240, 270), the near roofs at most a shade greyer; the far city is drawn simpler and unchanged. PSNR of the aerial shot 34 dB: no clear change to show.
- Reverted, with the haze try before it. Al-Dirah is one beige from above, as the real old town is. PUBG's colour from the plane is its fields, roads and roofs of many colours, which a mud town does not have.

### Oct 28 — An exit leak again (F8's kind): the results' names row

- Every match quit with "1 RID of type CanvasItem was leaked" and "2 ObjectDB instances were leaked at exit".
  - `--verbose` named them: an HBoxContainer with a "separation" override (UIKit.hbox), and an Object.
- `MatchHud` takes the results stage's names row (`_stage_names`) off the stage on each rebuild and puts it back only when there is a stage. A match left in between left it out of the tree, never freed.
  - `MatchHud._exit_tree` now frees it when it is out of the tree.
- After: a Riyadh team match, a story, a combat operation, autoplay with --wow-touch and the menu all quit with no leak lines (`--verbose` too).
  - Runs with `--write-movie` still report "resources still in use", from the movie writer, not the game.
- No shot: it is in the log at exit.
- Tests: unit 150/0, CITY 135/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay with --wow-touch PASS.

### Oct 28 — Jeddah (Al-Balad), the owner's third phase-one city, from his own map file

- The GDD's first phase is Riyadh, Jeddah and Cairo; Jeddah was missing. Its data came from the owner's own Geofabrik extract (`gcc-states-261024.osm.pbf`, given on the 25th), with no download.
- **`tools/maps/pbf_extract.py`** (new): a pure-Python PBF reader, with no library and no network.
  - It reads the protobuf blocks in one pass: nodes, then ways, then relations.
  - It writes `osm.json` / `relations.json` in the shape the Overpass fetch gives, so `import_city.py` reads it unchanged.
  - The GCC file (256 MB) took 3 minutes.
  - A first cut kept ways with a node anywhere in the 440 m margin: Jeddah's Qishla came in 500 m off, past the ground's edge, and the CITY test's sprinting player fell through below it. Ways now need a node in the box itself, as Overpass's bbox query does.
- **`import_city.py`:**
  - `jeddah` (Al-Balad, bbox 21.4815–21.4895 N, 39.1825–39.1915 E, 4 levels, "gulf" style for now). OpenStreetMap only (an empty footprint file), 254 buildings and 170 streets, 932 × 884 m.
  - Named points (museums, attractions, places of worship) name the unnamed building they stand in: Naseef, Matbouli, Baeshen houses, Ribat Al-Khunji.
  - A place of worship's point makes its building a mosque. `KNOWN_MOSQUES` marks Jeddah's Al-Shafi'i Mosque, tagged only as an attraction: it came in as a house, a place it could have been fought in.
- **`CityMap.CITIES` and `Range.MAPS`** include `jeddah`; its traffic sound level.
- **The landmark:** a named historic house or museum (`_landmark_house`: بيت, متحف, رباط, house, museum, ribat) ranks after forts, palaces, khans and souqs. Jeddah's is the Matbouli House Museum (Bab Jadid's fort lies outside the fighting area); the other five cities keep theirs (checked).
- **CITY:** Jeddah passes all its checks.
  - The names under the minimap expect 25% there instead of 40%: the data names 15 of its 170 streets (Riyadh 78 of 158), and names are not made up. 20 of 64 named.
- Documentation: docs/CITIES.md (Jeddah, how it was cut), docs/ASSETS.md, CREDITS.md (OpenStreetMap through Geofabrik, ODbL 1.0).
- Shot: `docs/shots/jeddah_albalad.png` (arrival, from the air, its lanes, Al-Maamar Mosque's street; Arabic, phone shape).
- Known: fewer buildings than stand there (the footprint tile would need a download, not approved); Jeddah's own look (coral stone, rawasheen bays) still to come.
- Tests: unit 150/0, CITY 158/0 (six cities), FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH jeddah 25/0, MATCH riyadh 25/0, OP 44/0, OP jeddah 44/0,
  BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, CP jeddah 10/0, CP riyadh 11/0, STORY 22/0;
  autoplay with --wow-touch PASS.

### Oct 28 — Jeddah's own look: white plaster over coral stone, and the rawasheen

- Style **"hijazi"** (`data/maps/jeddah.json`, `import_city.py`):
  - **Walls:** white rough plaster fallen off in patches over the coral stone (manqabi), by the same worn-plaster system as the Najdi walls. Two CC0 Poly Haven textures (white_rough_plaster, plaster_stone_wall_02; credited in docs/ASSETS.md). Paved lanes.
  - **The rawasheen** (`_mashrabiya(..., wood, width)` now takes a colour and a width): wide (2 m) wooden bays up two floors at a time, on the floors above the ground, on every other window. Each house's is painted its own colour (`ROSHAN_COLOURS`: dark wood, green, teal, blue).
  - Mosques face Makkah from Jeddah (QIBLA 103°); palms and grass a little sparser; lanes as in the other old towns.
- Shot: `docs/shots/jeddah_hijazi_before_after.png` (same views, gulf look left, hijazi right).
- Tests: unit 150/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, MATCH jeddah 25/0, OP 44/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, CP jeddah 10/0, STORY 22/0; autoplay with --wow-touch PASS.

### Oct 28 — The third mission (Jeddah): the phase-one trilogy, Riyadh → Cairo → Jeddah

- **`m3_jeddah_noon`, "Noon in Al-Balad":**
  - the Cairo stores' papers show the mercenaries' next shipment comes in through Jeddah, and their paymaster keeps his records in a merchant's house, the Matbouli house (Jeddah's landmark);
  - reach it with Yasser, a local who grew up in its lanes; clear the lanes round it (6); hold 50 s while he takes the records; get to the car.
  - A three-line briefing and 7 radio lines (Yasser in Hijazi speech), English and Arabic: 16 new keys.
- `data/story/order.json`: the three in order; the second's end screen now offers the third.
- **Tests:**
  - test_story: three missions in order, the third after two done, the last again after all;
  - run_story_tests `-- m3_jeddah_noon`: 22/0 (the start a 135 m walk from the house).
- **Played through by the auto player:** won at 92–93 s, 2 falls.
- Shot: `docs/shots/story_m3_jeddah.png` (frames every 10 s: the coral-stone lanes and painted rawasheen, a mercenary in black by Rashid's men, the sight, the radio lines).
- Tests: unit 150/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0, STORY m2 22/0, STORY m3 22/0; autoplay with --wow-touch PASS.

### Oct 28 — The briefing's map

- A mission's briefing showed only words. It now has a tactical map beside them, as the console campaigns open a mission (`StoryBriefMap`, scenes/range/story_brief_map.gd).
  - It shows the district's real streets (at their widths) and buildings round the mission's places, drawn from the city map the client has built.
  - Markers: the start (blue), the place it is about (a gold diamond), the car out (green); a legend under it.
- The places reach clients with `Range._rpc_story_places` (sent with the state on the briefing, then once in a while: they never change); `Range.story_places`.
- The first draw ran its streets right across the screen past the map's frame; drawn inside it now (`clip_contents`).
- Shots: `docs/shots/story_briefing_map.png` (Riyadh's Masmak and its square; Jeddah's lanes round the Matbouli house), `docs/shots/story_briefing_map_unclipped.png` (the first draw).
- Tests: unit 150/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0, STORY m3 22/0; autoplay with --wow-touch PASS.

### Oct 28 — The crawl clip: left for the owner to fetch

- Quaternius' Universal Animation Library (CC0; its free Standard pack has crawling) is on itch.io behind its "name your own price" purchase flow, even at $0.
- Not scripted: a purchase flow is the owner's to go through, not mine.
- Asked the owner to download `Universal Animation Library[Standard].zip` (15 MB) from https://quaternius.itch.io/universal-animation-library into ~/Downloads. The crawl will be fitted to the soldier from there, replacing the code-made `ProneCrawl`.

### Oct 28 — Choosing a mission in the lobby

- With Story chosen, the lobby's map button reads "Mission ▸" and goes round the missions open to play (`StoryMission.open_ids`: every one done, and the next), as a campaign's mission list does. The line shows the one chosen ("Story · Dawn on Al-Muizz Street").
- `Settings.lobby_story` ([story] chosen); `main_menu._story_choice()`: the one chosen if open, else the next not done.
- Go passes it on in `GameState.net_launch["story"]` with its map.
- Unit test test_open_missions.
- Shot `docs/shots/lobby_story_mission.png`. This Mac's settings.cfg was set for it (story mode, two done, the second chosen) and put back after, MD5 checked (55d22452…).
- Tests: unit 151/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay with --wow-touch PASS.

### Oct 28 — The story's radio squelch

- A radio line came up in silence. Now each line comes in with a field radio's squelch (`radio_in`: a key click, a burst of band-limited hiss with a weak signal's wobble, the release click) and ends with its tail (`radio_out`) as the line fades.
- Our own sounds, synthesised by `tools/audio/make_radio_sounds.py` (credited in docs/ASSETS.md). Played on the UI voice (`StoryHud._on_line`).
- Unit test test_radio_sounds (both loaded, short).
- "Shot": `docs/shots/radio_squelch_wave.png`, the two sounds' waveform.
- Tests: unit 152/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay with --wow-touch PASS.

### Oct 28 — Parked pickups as trucks, not boxes

- The parked pickups in every city were still our first boxes; the sedans had become `CarModel`'s. `CarModel.build_pickup` (new), as the sedan is made:
  - a 5.2 m pickup: its nose and the cab's lower half from a side profile (`PICKUP_NOSE`), the cab's dark glass (`PICKUP_CAB`) under a painted roof;
  - an open bed with a floor, sides and tailgate;
  - bigger tyres with rims, headlights and tail lights.
- `parked_pickup_mesh()`: merged into one mesh, painted by each instance's colour (`_paint_by_instance`, now shared with the sedan's).
- `CityMap._car_mesh` and `_frustum`, used by nothing else, removed.
- Shot `docs/shots/pickup_model.png` (the pickup by the sedan, rendered on their own). In the street-walk run's frames no pickup came into view, so there is no street before/after.
- Tests: unit 152/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 22/0; autoplay with --wow-touch PASS.

### Oct 28 — The companions' names over their heads

- Each mission names its two friendly soldiers (`"allies"` in its file; `StoryMission.allies`): Riyadh "Rashid" and "Rashid's man", Cairo "Hana" and "Rashid", Jeddah "Yasser" and "Rashid".
  - The server sends their ids once the mission begins (`Range._rpc_story_friends`, `story_friends`).
  - `StoryHud._draw_allies` writes the name over each head in light blue, within 60 m and in front of the camera, as the campaigns name their companions.
- At first the names looked missing in the shrunk contact sheets. A debug print showed them drawn where the heads are; they were small (15 px), now 18 px.
- Tests: the translation check covers the allies; run_story_tests checks the client knows who they are: 23/0 for each of the three missions.
- Shot `docs/shots/story_ally_name.png` ("ياسر" over Yasser in Jeddah's lane).
- Tests: unit 152/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 23/0, STORY m2 23/0, STORY m3 23/0; autoplay with --wow-touch PASS.

### Oct 28 — A mission can be lost: the position overrun

- A mission could not be lost: a fall only put the player back at the last place reached. Now, as the campaigns do, **a hold is lost** if the player is away from the place while `OVERRUN_ENEMIES` (3) or more enemies are in it for `OVERRUN_TIME` (12 s) (`StoryMission.overrun`; it recovers as fast while not).
  - Two enemies alone never take it; falls still only send the player back.
  - `to_array` carries it (4th; older arrays read as 0).
- **HUD:**
  - while overrun, the objective adds "Get back! It falls in N s";
  - lost, after the banner, the end panel in red: "Mission failed: the position fell", **Try again** (the same mission, `StoryHud._play(id)`) and Back to the menu.
- **Tests:**
  - test_overrun: not lost at 8 s, recovering on return, two never take it, four take it, a client sees it lost;
  - run_story_tests: away while they take it, it starts to fall, seen by the client. Its radio-line check now allows other lines between each step's first (a longer step says more): 24/0 for each mission.
- The auto player still wins: the first at 651 s, the third at 93 s.
- Shot `docs/shots/story_overrun_failed.png` (the warning at the top; the failed panel). A throw-away tool forced it and was deleted after.
- Tests: unit 153/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, STORY m2 24/0, STORY m3 24/0; autoplay with --wow-touch PASS.

### Oct 28 — Night: shaded walls no longer black

- At night every wall out of the moon's light was black (Cairo's lanes could not be read; seen making the second mission at night).
- **Why:** ambient light came from the night sky panorama, which is near black, so `ambient` 0.8 lit nothing.
- **Night preset:** its own ambient colour (`"ambient_color"`, a faint moonlit blue 0.26/0.31/0.44, energy 1.8; `TimeOfDay.environment` sets the source to that colour when a preset has one), and the moon 0.28 → 0.42.
  - Tried on the way: moon 0.42 with sky ambient 1.25 (no change); the colour at 0.16/0.2/0.3 × 1.0 (no visible change after the tone curve).
- Shot `docs/shots/night_ambient_before_after.png` (the same Cairo street walk at night, frames 60/150/250; before above, after below): the shaded fronts show their windows, still night.
- Tests: unit 153/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — A new kind of objective: set a charge

- Every step was reach, clear, hold or get out. **`"plant"`** (StoryMission.KINDS): at the place (within `radius`), hold USE for `seconds`. What is set stays set when let go.
  - `tick(dt, dist, enemies, using)`; the director passes the player's held USE (the server's "use_held").
  - HUD: "Setting: N s".
- **Cairo's mission**, after covering Hana: "One left, by the door. Hold it there till it's set" (6 s, within 4 m), then the car. When the mission is won, what was planted goes up (the grenade blast at that place, on every client).
- `tools/story_play.gd`: at a charge, it holds USE.
- **Tests:**
  - test_plant: out of reach or not holding sets nothing, kept when let go, done on the rest. Cairo's steps include it.
  - run_story_tests: at it but not holding, nothing is set; holding use (sent by the client as a player would) sets it: STORY m2 26/0.
- The auto player won Cairo at 157 s (the charge set from 142 to 154 s). In the recording the blast is behind it as it reaches the car, so it is not in the frames.
- Shot `docs/shots/story_plant.png` (Hana's line and the objective, setting it, mission complete).
- Tests: unit 154/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, STORY m2 26/0, STORY m3 24/0; autoplay with --wow-touch PASS.

### Oct 28 — Tried and reverted: a muzzle-flash light on the surroundings

- An OmniLight at the muzzle for the flash's 50 ms (warm, no shadows), so a shot lights the walls and ground round the player, as the console shooters do.
- At 2.2 / 5 m and then 5.0 / 8 m, in a night fight on the range (`--wow-fight-shots`, frames 116–117, before and after), the ground and the walls showed no change you could point to. The weapon's own flash glow (already there) is what shows.
- Reverted: an extra light per shot for nothing seen.

### Oct 28 — The briefing opens on the scene

- Behind the briefing was only the player's view of the ground. Now, as a campaign opens on its scene, a camera of its own (`Range._brief_cam`) circles slowly over the place the mission is about while the briefing is up.
  - 38 m out, 22 m up, looking down at it, 0.06 rad/s, starting from the side the player will come from.
  - The player's camera comes back when the mission starts.
- The first recordings came out grey: the function and its camera variable shared a name, so range.gd did not compile (the unit test that compiles every script would have caught it). The variable is `_brief_camera` now.
- Shot `docs/shots/story_briefing_camera.png` (Masmak's square, Al-Muizz's roofs, Al-Balad behind the three briefings).
- The auto player still wins the first: 662 s.
- Tests: unit 154/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, STORY m2 26/0, STORY m3 24/0; autoplay with --wow-touch PASS.

### Oct 28 — The on-screen controls step aside for the briefing and the end

- On a phone the touch buttons were drawn over the briefing and the end panel. `StoryHud` hides them while either is up, as the results screen does.
  - It shows them again only if it hid them (`_hid_touch`): the pause panel hides them too, and setting them back every frame would have undone that.
- **Looked into, not confirmed:** `TouchControls._input` marks every screen touch handled, so a panel's buttons might not take a finger.
  - A probe pushing touch events found no button pressed even with no touch controls at all: a pushed touch does not make the emulated mouse click a real phone sends. The probe proves nothing and was deleted.
  - Unchanged; the owner has tapped the pause panel on the phone before. To check on the phone.
- Shot `docs/shots/story_briefing_clean.png` (Jeddah's briefing, no buttons over it).
- Tests: unit 154/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — Cairo's walls: fallen plaster over red brick

- Cairo's walls were plain grey plaster. They now wear through in patches to red brick, as old Cairo's do, by the same worn-plaster system as Riyadh's mud brick and Jeddah's coral stone. Red Brick Plaster Patch 02, Poly Haven CC0, 9 MB, credited in docs/ASSETS.md.
- Each of the trilogy's three cities now shows what its walls are made of.
- Shot `docs/shots/cairo_brick_before_after.png` (the same fixed views from tools/city_showcase.gd, before left, after right).
  - A street-walk comparison was dropped: its two runs did not take the same way.
- Tests: unit 154/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, STORY m2 26/0; autoplay with --wow-touch PASS.

### Oct 28 — Domination's flags named after the places they stand at

- A step towards the owner's control points as real places: each flag's letter in the match HUD has, under it, the name of the place it stands at (`CityMap.place_name`: a street, a souq, a landmark), in the player's language. Cairo: "شارع درب الكاشف", "شارع درب الطبلاوي".
  - Two flags on one street show the same name: the map's, not made up.
- Shot `docs/shots/dom_flag_names.png` (a Cairo Domination match, Arabic).
- **Phone:** connected again (it asked the owner to allow this Mac's USB debugging). Installed the APK built just before this step (everything up to Cairo's red brick; this step's names come with the next build).
  - The owner's settings.cfg was the same before and after (MD5 6f3e8d60…). It had changed since the last backup from his own play (last lobby: Domination in Dubai); the backup is now his current one.
  - The frame rate since the dressed streets is still not measured on the phone: owed when he leaves it free.
- Tests: unit 154/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — Hana and Yasser come along

- The companions stood at the place from the start. Now a mission says whether they come with the player (`"allies_follow"`, `StoryMission.allies_follow`):
  - Cairo's and Jeddah's do: Hana and Yasser wait where the player meets them (the approach) and then keep 3 m beside and behind the player through reaching, clearing and getting out. They hold the place while it is held.
  - Riyadh's do not: Rashid's section is pinned at Masmak's gate, as the briefing says.
- **First run: they fell 100 m behind.** A bot on patrol keeps walking its way to its first goal. They now take a new way once the player has moved 6 m on (`FOLLOW_REPLAN`), not every tick.
- **Measured** (tools/story_play.gd now prints their distance every 10 s), Jeddah:
  - before: 42 → 53 → 100 → 119 m;
  - after: 61 m (waiting at the meeting point), then 3–4 m, staying close through the hold.
- Unit test test_allies_follow. The auto player still wins: Cairo 169 s, Jeddah 91 s.
- No shot: following shows in motion; the distances above are the measure.
- Tests: unit 155/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, STORY m2 26/0, STORY m3 24/0; autoplay with --wow-touch PASS.

### Oct 28 — A new rifle: the carbine

- The owner: the weapons look weak. Approved: better free weapon models with a clear licence. The rifle is now "Assault rifle M4A1" by bobeer (Sketchfab, CC-BY-4.0; credited in CREDITS.md and docs/ASSETS.md). It is a carbine with a vertical foregrip, a tan stock and rails, much finer than the Adaptive Combat Rifle, which is removed (12 MB).
- **Cleaned before use:** the holographic sight carried its maker's logo; painted out with the housing beside it (checked at full size). The data plates are generic laser-warning text.
- **Lighter:** textures 4K → 2K (base and normal as JPEG): 247 MB → 35 MB.
- **Fitted:** the file is cut by material, not by part (`Viewmodel.build_rifle` rewritten).
  - The sight is the "Spart" meshes; ours is drawn in its place in first person.
  - The magazine is cut out of the mesh by its triangles inside `MAG_BOX` (cached per mesh), so it still comes out on a reload.
  - The left hand goes to the vertical foregrip (`FORE_BOX`).
  - The laser box on the top rail is left off (`LASER_PARTS`): it stood in front of the sight.
  - The same function feeds the third-person soldiers and the weapons on the ground.
- Shots: `docs/shots/rifle_carbine_viewmodel.png` (tools/viewmodel_preview.gd: aimed, hip, side; before above, after below), `docs/shots/rifle_carbine_before_after.png` (a range fight, the same frames).
- tools/viewmodel_preview.gd: its debug line no longer breaks on a mesh under the arms' skeleton.
- Tests: unit 155/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — The pistol and the marksman rifle from the owner's weapons pack

- The owner downloaded weapon packs: Classic Weapons Pack (Stein Games, CC0), Ultimate Gun Pack (Quaternius, CC0), and a smaller copy of the first.
  - Quaternius' is low-poly and cartoon-like: kept out, it does not go with the realistic weapons.
- `ClassicGun` (new) loads a Classic pack weapon and dresses it from its own maps (the FBX files carry no textures; roughness, metal and occlusion are one map's three channels).
  - Each is a skinned mesh in metres with bones for its parts. `bone_at` finds the muzzle (FX_FIRE), the front sight (IRONSIGHT), the magazine (MAGAZINE, or the MP5's MAGASINE), the trigger and the scope mount.
  - `MagDriver`: a node standing at the magazine bone. Moving it moves the skinned magazine, so the reload works as for any weapon.
- `Viewmodel._build_classic(name, scoped, pistol)` places one in the hands by those bones:
  - the eye 0.38 m behind the front post (0.15 on a pistol), or behind a scope on the mount;
  - the right wrist behind and below the trigger (on a pistol, low on the grip: higher, the hands came over the sights);
  - the left hand under the handguard;
  - a long gun drawn at most 0.9 m (`LONG_GUN_MAX`): the M14 at its 1.09 m was past the arms' reach.
- **In the game now:**
  - the pistol is the pack's (our box-built one before);
  - the marksman rifle is its wooden-stocked battle rifle with our scope (the carbine with a scope before).
  - On the ground they show the same (`ClassicGun.on_ground`).
- `tools/classic_gallery.gd`: renders the seven dressed weapons and prints their bone points.
- Shots: `docs/shots/pistol_dmr_classic_before_after.png` (aimed and from the side; before above, after below), `docs/shots/classic_weapons_gallery.png`.
- Tests: unit 155/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — The owner's list of 100 weapons in the game

- The owner sent his list of 100 weapons (a spreadsheet): Arabic names, codes, category, damage, range, rounds a minute, magazine, reload, handling, damage a second, the level that opens each, and the free pack suggested for its model.
- `tools/weapons/import_catalog.py` turns it into `data/weapons/catalog.json`:
  - each row gets an English name (`EN_NAMES`) and the nearest realistic model we have (`MODEL_FOR`);
  - the row's "real kind" is kept as a note only, never shown.
  - 80 rows have a model; the light machine guns, launchers and melee weapons (20) wait for theirs.
- The 100 names in both languages (`weapon.<code>` in strings.csv).
- `WeaponCatalog` (core/weapons/, new) makes a weapon of each firearm row we can draw:
  - the category's built-in weapon is the template (how it kicks, spreads, aims, sounds); the list's numbers are put on it;
  - its falloff is moved in proportion to the listed range, handling scales spread and aim and draw times, machine pistols fire on their own, sub-machine guns sound as pistols.
  - **72 in the game:** 18 assault rifles, 14 sub-machine guns, 10 sniper rifles, 8 marksman rifles, 10 shotguns, 12 pistols.
- `WeaponData`: category, unlock_level, model, icon (`icon_id()`: the category's icon in the weapon bar, nearby list and kill feed).
- `Range.weapon_datas`: the four built-in weapons first (their places the game counts on), then the list's. Loot draws from them all.
- **In the hands:** `Viewmodel._kit_index` makes a list weapon's kit from its model the first time it is held, and keeps it per model (and scope), so not all are built at spawn.
- **On the ground:** `ClassicGun.on_ground(model, scoped)`.
- `tools/viewmodel_preview.gd` takes a list code (ar_01 ...).
- Unit tests (test_weapon_catalog):
  - 100 rows, codes their own, both names, the categories as in the list's summary;
  - its damage a second matches damage × rate;
  - the playable ones usable and named; the templates unchanged.
- Shot `docs/shots/catalog_weapons_in_hands.png`: Falcon (AK), Hornet (MP5-like), Wasp (Mac-like) at the hip, The Hunter (bolt sniper) aimed; and from the side.
- **Not yet:**
  - the unlock levels are kept but nothing locks;
  - the throwables and placed charges (models downloaded: Guns & Explosives, CC0, kept out of the repo until used);
  - third-person soldiers still show the carbine.
- Tests: unit 158/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — The soldiers are NIMR, the owner's character

- The owner sent his character sheet: "النمر" (NIMR), Character 01, assault fighter.
  - Gear: combat helmet, goggles and face mask, red dot, 5.56 carbine, backpack, plate carrier with pouches, multi-environment camo, knee pads, desert boots.
  - Also: a loadout, start stats, a camo palette, three appearance stages, and walk videos.
  - He downloaded a model close to it: DanlyVostok's "Soldier Full Tactical Gear" (Sketchfab, CC-BY; credited).
- **Cleaned:** the helmet map carried a real country's flag patch with its name (chest and back) and a skull badge; painted out (checked on the model, front and back). Textures 388 MB → 6 MB.
- **`NimrModel`** (new): loads it and dresses each material from its maps (the FBX names PNGs that are JPEGs here).
  - `set_team`: our side in khaki/tan from the owner's palette, the mercenaries in black, no team its own olive. Skin, eyes and lenses untinted.
- **`RigCopy`** (new): it is on Character Creator's skeleton (CC_Base_*), and every soldier movement (animation, crouch, crawl, arm IK, ragdoll) works on Rocketbox's (Bip01).
  - The Rocketbox body stays and is hidden. Each frame, after its pose is final, every mapped NIMR bone turns as its Rocketbox bone turns from rest.
  - The rests are lined up first: T-pose against A-pose, each bone swung onto its Rocketbox bone's direction. The hips move with them, scaled by leg length.
- **Arms:** its arms are shorter, so copied, the left hand fell short of the handguard. It has its own arm IK to the same hand targets, on and as strong as the body's.
- `SoldierModel.NIMR` (on) puts it on every armed soldier: bots, other players, the killcam's stand-ins. Townspeople keep their own.
- `tools/nimr_view.gd`: the model on its own (`close`, `only=<material>` to find what is drawn where).
- **Shots:**
  - `docs/shots/nimr_before_after.png`: the Rocketbox soldier in pixel camo, then NIMR, front and side;
  - `docs/shots/nimr_moves.png`: running, walking at the low ready, crouched;
  - `docs/shots/nimr_patch_removed.png`: the chest before, after, and the back;
  - `docs/shots/nimr_teams.png`: the three looks.
- **Not checked yet:** the frame rate on the phone with it (84k triangles a soldier against Rocketbox's). Owed when the phone is free.
- **Next for him:** multicam camo, the backpack, a thigh holster, knee pads.
- Tests: unit 158/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — Phone measure with NIMR; the APK back down; multicam arms in first person

- **Phone, Riyadh team match from the lobby** (the owner's settings, put back after, MD5 checked):
  - his own settings now (graphics 3, the highest, which he chose): about 10 fps with NIMR and without (9.9 / 10.0 / 11.4), so NIMR costs nothing measurable;
  - at medium (1), without NIMR: 23.9 fps, as before;
  - the run with NIMR at medium got no samples: the phone's screen locked during it. Not unlocked, not repeated.
  - To tell the owner: on graphics 3 the phone cannot keep up; medium plays at ~24.
- **APK:** 487 MB after the new weapons and NIMR (323 MB on 2026-10-23).
  - Their maps were larger than the screen needs: the carbine's body stays 2K, its other parts 1K, its sight (ours is drawn there) 512; the Classic pack's colour and normal maps 1K; NIMR's 1K.
  - The unused Guns & Explosives models are kept out of the export (export_presets.cfg, local).
  - Now 405.8 MB. The rest of the rise is this week's wall textures.
  - Shot `docs/shots/texture_shrink_before_after.png`: the AK and carbine close up, before and after; no difference seen.
- **First-person arms in the owner's look** (his six first-person videos: multicam sleeves, full coyote gloves).
  - `tools/textures/make_fp_arms_camo.py` remakes the arms' colour map: the sleeve cloth becomes our own multicam in his palette, with the folds kept; the leather and the bare finger tips become coyote, so the gloves are full ones.
  - Sleeve or glove is told by the colour of the area round a pixel (blurred 24 px). Tried by the pixel, the sleeve's light wrinkles were taken for leather.
  - Shot `docs/shots/fp_arms_multicam_before_after.png`.
- **Next:** the weapon held lower and bigger in the frame, as in his videos.
- Tests (after the texture changes): unit 158/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0,
  MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — At the hip: the rifle's own sight, held lower like the owner's videos

- At the hip our red dot (a hood with clear glass, built in code) showed as a black box on top of the rifle, the "weapon's head" the owner complained of.
  - Now the carbine's own holographic sight is drawn at the hip.
  - Ours takes its place from `SIGHT_SWAP` (0.55) of the way to the eye, so aiming still looks through clear glass (the model's lens is opaque).
  - `Viewmodel.show_sight(ads)`, used by the game and by tools/viewmodel_preview.gd; the sights are per kit.
- The hip pose lower, closer and turned a little more inward, as in the owner's first-person videos: `HIP_OFFSET` (0.19, -0.1, -0.2) → (0.17, -0.155, -0.11), `HIP_ROT` yaw 0.09 → 0.14.
- Shot `docs/shots/hip_sight_before_after.png` (left before, right after; top at the hip, bottom aimed).
- Owner: a list of 27 Gemini prompts (camo fabrics, screens, mode cards, icons, walls, signs) written to ~/Downloads/طلبات_جيميناي_عالم_المحاربين.txt, with what Gemini cannot make and where it comes from.
- Tests: unit 158/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — The lobby's five modes (the owner's list)

- The owner asked for five modes: training, a PUBG-like battle, team against team, the war of armies, and one of my own (the story).
- The lobby's seven-name mode list is now five cards (`LOBBY_CARDS`), each a title with one line under it:
  - التدريب / Training: the range (Go starts it there; no map button);
  - معركة البقاء / Battle: the combat operation, with the plane, the drop and the circle;
  - فريق ضد فريق / Team against team: its kinds in a row right under it while chosen (`TEAM_KINDS`: team match, Domination, Kill Confirmed, Hardpoint, Landmark);
  - الحرب / War: shown, locked, "Soon" (not built);
  - القصة / Story.
- Lobby mode "training" is new; the old mode ids stay as they were (the team card's kinds are them).
- The column is a fixed 310 px: without the kinds row it was narrower.
- Shot `docs/shots/lobby_five_modes_before_after.png` (before above, after below; NIMR in the middle).
- Tests: unit 158/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — Two long guns and the pistol (PUBG's two primaries)

- A player carried one long gun and the pistol; a gun picked up took the long gun's place. Now there is a second long gun (`Loadout.primary2`, slot 2; none at a respawn).
- **Picking up** (`Loadout.take`):
  - into an empty slot: the first if it has nothing to fire, else the second if there is none; nothing is dropped;
  - with both full, it takes the place of the long gun in the hands (the first when the pistol is), and that one is left on the ground;
  - the same gun as one carried replaces that one.
- **Choosing:**
  - `NetInput.WEAPON2` (a level, as SECONDARY);
  - keys 1 the first long gun, 2 the pistol, 3 the second (`weapon_third`); the switch key and the touch swap button go round the three;
  - tapping a weapon in the bar picks it on a phone.
- **The weapon bar** shows the three (`HudWeaponBar.shown_slots`).
- **Death** drops both long guns. **Ammo boxes** go to the long gun in the hands.
- **Found while checking:**
  - The weapon followed the input level every tick. A gun the server put in the hands on a pickup was pulled straight back out until the client's request caught up (a round trip later). The network test caught it.
  - Now the weapon changes when the request changes (`asked_last`, sent to clients).
  - The client's choice also follows a pickup (`Range._follow_pickup`).
  - A respawn holding the second gun now puts the first in the hands (it gave the pistol).
- PROTOCOL 18.
- **Tests:**
  - test_picking_up_a_weapon (rewritten for two slots), test_two_long_guns (choosing, the latch, an emptied second gun, to clients);
  - run_net_tests 3f: A takes a marksman rifle as the second gun with the rifle kept and nothing dropped, then a shotgun takes its place with the marksman rifle left on the ground, seen by B.
  - One run had the movement prediction check fail (a correction while moving). It passed on the next two runs; noted as possibly flaky.
- Shot `docs/shots/two_long_guns_hud.png` (the Falcon, AK-like, picked up with USE and in the hands; the bar: assault rifle, Falcon, pistol).
- Tests: unit 159/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — The owner's pictures in the game: splash, loading, mode cards

- The owner made his pictures with Gemini to the list of prompts (two batches of 20 and 31): screens, mode cards, missions, radio faces, the logo, the app icon, camo swatches, 26 gear icons, 4 ranks.
  - Looked at all of them: no flags, logos or writing (but the game's name on the logo).
  - Each carried Gemini's sparkle mark near its bottom-right corner.
- `tools/textures/prepare_owner_art.py`:
  - finds the mark (a solid light-grey spot standing out of its surroundings, thin lines like a swatch's grid blurred away first, three passes from strict to loose) and covers it with the patch beside it, feathered;
  - the app icon is its middle (the phone rounds an icon itself);
  - the gear icons become white on clear (assets/ui/icons/).
  - Checked by eye on every corner. On the way: a fixed corner box missed the mark (it sits 40–130 px in, varies); a grid-blind first pass missed the swatches.
- `OwnerArt` (ui/owner_art.gd): the paths, `cover()` (a picture cut to fill) and `shade()` (a dark band so letters read).
- **In the game:**
  - the splash shows his emblem (the falcon in the shield) over the game's name;
  - the loading screen and the in-match loading layer show his picture (soldiers and a helicopter at sunset) darkened under the words; a story mission shows its own city's (Masmak, Al-Muizz, Al-Balad), training shows its card's;
  - the lobby's five cards have their pictures behind their words, dimmed unless chosen, an amber frame on the chosen one, the war greyed.
- Shot `docs/shots/owner_art_screens.png` (splash, loading, lobby).
- Owner's question, answered: Gemini cannot sit in this chat, but with his approval it is driven in his own Chrome (his Gemini account). First four wall/ground textures made that way are in ~/Downloads/gemini_wow, not in the game yet.
- Tests: unit 159/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 9/10 then 10/0 twice on its own, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.
  - The streak miss was "the client sees one (mortar shell) falling above its mark": a timing check. Nothing here touches it; noted as flaky.

### Oct 28 — Gemini wall textures tried, not used; the city showcase shot the wrong camera

- With the owner's approval, Gemini was driven in his own Chrome (his account): four textures (Najdi mud brick, Jeddah coral stone, war-damaged concrete, sandy asphalt) into ~/Downloads/gemini_wow.
- `tools/textures/make_texture_set.py`: one colour picture into a set named as Poly Haven's (diff, nor_gl, rough, ao at 1K/2K):
  - made tileable by blending with itself shifted half;
  - relief, roughness and occlusion from its brightness.
- `tools/wall_preview.gd` (new): walls side by side in the same light and camera.
- **Compared** (`docs/shots/gemini_walls_compared.png`):
  - the Gemini coral stone was no better than Poly Haven's scanned plaster_stone_wall_02 under Jeddah's plaster;
  - the damaged concrete repeats visibly every 2 m.
  - Not used. The sets are kept out of the repo (scratch), the tools kept.
- **Found on the way:** tools/city_showcase.gd shot its views before the facades were drawn and the player had come in. With the new models both now come later, and the player's camera, made current when it arrived, took the view back, so every shot was the player facing a wall.
  - It now waits for both (up to 90 s).
- The prepared gear icons, ranks and Yasser's picture (assets/ui/) are imported (their .import files).
- Tests: unit 159/0, CITY 158/0 (tools only otherwise).

### Oct 28 — Shop signs on the street fronts (the owner's pictures)

- The owner's last batch (83 pictures) adds: ten shop signs, five wall posters, a Najdi and a Hijazi door, a shop shutter, ranks 5–10, and the rest again.
  - Looked at each. The signs name shops that do not exist (Al-Noor grocery, Al-Shifa pharmacy, Al-Anaqa salon, Al-Asala restaurant…).
  - Poster 3 is a municipal election poster with a palm emblem like a real government's: political, left out.
- `tools/textures/crop_signs.py`: the board alone out of each sign picture (boxes by eye; checked on a contact sheet). The first boxes were in the wrong order: the sheet ran down columns.
- **`CityMap._shop_signs`:** on every house front on a street in the fighting area, over the shut door the facade draws in the middle of the longest wall, a sign (one of ten), its width the door's and more, under the roof. One MultiMesh per sign; drawn only. Riyadh 27, Jeddah 40.
  - **Found by looking:**
    1. Signs on walls with no door: the facades take each building's outline counter-clockwise and draw the door only on an edge facing out; the signs now do the same.
    2. One sunk in the plaster: now 14 cm out.
    3. Some never drawn: a visibility range on a MultiMesh is measured from the node (the map's middle), not from each sign; removed.
- `tools/city_showcase.gd --wow-city-signs`: three signs from across the street (sign_N.png); its props line prints the count.
- Shot `docs/shots/shop_signs.png` (three in Riyadh, three in Jeddah).
- Tests: unit 159/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 28 — The radio speakers' faces beside their lines

- A story mission's radio lines now carry the speaker's face (the owner's pictures: Salem, Rashid, Hana, Yasser), in a small amber frame beside the line, as the campaigns show who is on the radio (`OwnerArt.RADIO`; a voice without one is the line alone).
- **Found by looking:**
  - the taller line grew down over the weapon bar: the lines box now grows upwards;
  - a wrapping label in a row has no width of its own, so it was drawn none wide (the line vanished): 640 px.
- Shot `docs/shots/radio_faces.png` (Yasser's lines in Jeddah).
- Tests: unit 159/0, CITY 158/0, FIRE MODE 11/0, NET 63/0, MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, STORY m2 26/0, STORY m3 24/0; autoplay with --wow-touch PASS.

### Oct 29 — Auto pick-up (the owner's list, as PUBG)

- Walking over things picks them up, as PUBG's auto pick-up (`Range._walk_over_ammo`, now run every server tick in every mode; it ran in the combat operation only):
  - ammo boxes, as before;
  - a vest or helmet better than the one worn;
  - a long gun when a long-gun slot is free (the first has nothing to fire, or there is no second) and it is not the same gun as one carried.
- Not by themselves:
  - a gun with both slots full (USE: it would leave one on the ground);
  - first-aid kits;
  - a death crate's things (`_by_a_crate`). A teammate kneeling by the fallen emptied the crate without a look; as PUBG, the crate is opened.
- **Tests:**
  - run_net_tests 3f: walked over with a free slot, a gun is taken by itself; with both full, walking by does not take it, and it is in reach for F.
  - **Test set-ups fixed, not the game:**
    - op: the nearby-list check dropped its gun and vest inside the walk-over reach (taken before the check), now 1.3 and 1.8 m;
    - net: the first gun at 1.8 m, so the clients see it before A walks onto it (a race);
    - net: the ground by the car cleared before B's USE (B's own rifle, dropped when run over, was taken instead of the seat; this failed once in three runs);
    - net: the respawn check clears the ground first.
  - run_net_tests: three runs in a row 65/0 after the fixes.
- No shot: picking up shows in motion; the network checks are the measure.
- Tests: unit 159/0, CITY 158/0, FIRE MODE 11/0, NET 65/0 (×3), MATCH 30/0, OP 44/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — Bandages and first-aid kits (PUBG's), carried

- **Bandages and kits are carried** (`Loadout.bandages`, `kits`) and put on with HEAL (`NetInput.HEAL`; H, or the touch "+" button):
  - a bandage gives 15 over 4 s, a kit brings the player to 75 over 6 s, never above 75;
  - no firing meanwhile; sprinting or jumping stops it with the item kept;
  - a respawn gives two bandages (none in a combat operation);
  - up to 10 bandages and 3 kits.
- **On the ground:** kits are carried now, not used where they lie, plus bandage packs (`KIND_BANDAGE`, three rolls of gauze); both picked up by walking over them; loot has both.
- **HUD:** a red cross with the counts beside the throwable; "Healing: N s" and a filling bar over the crosshair.
- Sent to clients in the loadout's state (16 fields now).
- **Tests:**
  - test_healing: bandage 40→55, no shot meanwhile, sprint stops it, kit to 75, nothing above 75, to clients.
  - op: a kit picked up goes with the player; HEAL with it 30→75.
  - Measured in a live run without bots: hp 40 at 2 s with 4 s left, 75 at 6.4 s, the kit used. A first try with bots died in it, and its 100 was the respawn: not taken as proof.
- Shot `docs/shots/healing_kit.png`.

### Oct 29 — Three modern districts from the owner's OpenStreetMap downloads

- `tools/maps/osm_xml_to_json.py`: his openstreetmap.org exports (.osm XML) into what import_city.py reads.
- **Riyadh Al-Olaya** (530 buildings), **Jeddah Al-Hamra** (122: the map data there is thin), **Downtown Cairo** (485); in the lobby's lists.
- **`"strict_names"`:** a name is kept only for a public, historic, religious or government place, museum, theatre or market. Their data named banks, hotels and companies (no real brands in the game).
- Minor ways running deep through a building are dropped; a building on a road goes.
- **Landmark:**
  - for a nameless modern district, "the tower" (24 m or more), else "the compound" (900 m² or more), measured from its walls to the street;
  - never a ministry, council, embassy or place of worship (`_never_fought_in`).
  - The old cities keep theirs (Masmak, Matbouli, Wekalet Bazar'a, Khan al-Tutun, Al Fahidi).
- **Tests:**
  - city: the route check takes a straight two-point route along a street;
  - cp: the bots' time grows with the walk along the streets (Al-Olaya's tower is 106 m away as the crow flies, 262 m round its blocks).
- Shot `docs/shots/new_districts.png`.

### Oct 29 — Character creation on the new graphics; the opening scene; signs 3 and 10 Arabic only

- **Creation:**
  - the preview is NIMR in its own idle over the owner's picture of an old city at dusk (it was boxes on grey);
  - "outfit" tints the camo (olive, khaki, black, sand, grey, green; `NimrModel.OUTFIT_TINTS`, swatches to match), "build" makes it a little wider or narrower;
  - `tools/creation_shot.gd`. Shot `docs/shots/creation_nimr_before_after.png`.
- **The opening scene** (`scenes/boot/intro.gd`), after the splash: the owner's video of soldiers running into line and saluting, with the game's name over its last seconds; a tap or key skips it.
  - Its corner mark cropped out. No Theora encoder here, so it is 240 pictures at 24 a second plus its sound (vorbis), 6.9 MB.
  - Shot `docs/shots/intro_scene.png`.
- The owner's second takes of signs 3 and 10 (Arabic only) replace the first.
- Tests (all, then cp on the new districts): unit 160/0, CITY 205/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 45/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, CP riyadh_olaya 10/0, CP cairo_downtown 10/0,
  CP jeddah_hamra 10/0 (with the walk-based time), MATCH on each new district 25/0; autoplay with --wow-touch PASS.

### Oct 29 — Phone: the new build installed and measured

- Installed the build with everything up to the opening scene; the owner's settings the same before and after (MD5 6772302…).
- **Riyadh team match from the lobby, medium graphics, a cool phone (27–28 °C):**
  - 29.5 fps as the game is (NIMR on);
  - 31.1 fps with NIMR off (`perf_off "nimr"`);
  - NIMR costs about 1.6 fps.
  - Medium was ~24 on a warm phone before.
- The APK is 480 MB (406 before the owner's pictures, the opening scene and the new districts): to look at.

### Oct 29 — Real grenade models; a test set-up mended

- Thrown grenades and the one in a soldier's hand are the owner's Guns & Explosives models (3dmodelscc0, CC0): a ribbed egg frag grenade 9 cm tall, a smoke can 13 cm (`GrenadeModel.build_kind`).
  - Each is dressed from its own maps at 512 px (assets/weapons/grenades/, 1.3 MB); the built ones remain if a model is missing.
  - The smoke can's real military model number ("M18 SMOKE WHITE") painted out. The frag's generic stencil ("GRENADE FRAG, HAND") kept.
- `tools/grenade_preview.gd`; shot `docs/shots/grenades_real.png` (the built one, the frag, the smoke).
- **run_net_tests:** "B's weapon lies on the ground" relied on B's rifle from being run over, which the car's seat check now clears (Oct 29). A rifle is put down 12 m off when the ground is empty. Two runs 65/0.
- Tests: unit 160/0, CITY 205/0, FIRE MODE 11/0, NET 65/0 (×2 after the fix), MATCH 30/0, OP 45/0, BOT 9/0, MOVEMENT 31/0,
  KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — The owner's second batch: map cards in the lobby and the loading screen; streak icons

- Round two of his pictures (18): nine map cards, finer camo, NIMR's three stages, four streak icons.
  - Looked at all of them; Gemini's corner mark removed.
  - The airstrike icon sat in a black square inside a white frame: the square kept.
- **Map cards** (`OwnerArt.MAP`):
  - over the chosen map's name in the lobby (a story's mission's city, training's card);
  - behind the loading screen when a match starts on that map.
  - Shot `docs/shots/lobby_map_card.png`.
- **Streak icons:** the UAV and mortar slots by the weapons draw his icons (white on clear, `assets/ui/icons/streak_*.png`) instead of the drawn ones. Shot `docs/shots/streak_icons.png`.
- NIMR's stage pictures and the finer camo are prepared (assets/ui/art), not used yet.
- Tests: unit 160/0, CITY 205/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 45/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — Footsteps from the owner's download: boots on stone, gravel on sand

- His "Footsteps on different surfaces" pack (OpenGameArt, congusbongus; the three zips in Downloads are the same file).
  - Boots on stone: nine takes, CC-BY 3.0, credited in CREDITS.md and ASSETS.md. Now every hard surface.
  - Gravel: ten takes, CC0. Now sand and earth, at its own pitch; it was Kenney's snow crunch pitched down.
  - Kenney's sets stay on disk.
- `RangeFx.step_sound`; test_audio checks the new names.
- Waveforms of old (grey, top) and new (amber, bottom): `docs/shots/footsteps_old_new.png`.
- Grass, metal, wood, water and tile are in the pack, unused for now.
- Tests: unit 160/0, CITY 205/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 45/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — A recorded shot for each kind of weapon; the catalog's rifles and pistols had none

- From The Free Firearm Sound Library (CC0; the owner's link, downloaded in full: 194 MB, 56 recordings).
- `tools/audio/import_firearm_sounds.py` takes four more pairs (close, far): a 12-gauge pump shotgun, a 9 mm sub-machine gun, a .30-06 bolt-action rifle, a 7.62x39 carbine.
  - Each is checked to hold one shot. 1.6 MB.
  - Real firearm names stay in the credits only.
- **Which weapon plays which:**
  - shotgun: `shotgun` (was the rifle played at 0.68);
  - marksman rifle: `dmr` (was the rifle at 0.82);
  - catalog sub-machine guns: `smg` (were the pistol);
  - catalog sniper rifles: `sniper` (were the marksman's).
- **Bug found by the new test:** a catalog weapon took its template's `sound` empty, which falls back to the id. So the 18 assault rifles and 12 pistols of the 100-weapon list looked for "ar_01"… and fired silently.
  - Fixed: `WeaponCatalog.make_data` keeps the template's recording before the id changes.
  - test_audio: every weapon, built or catalog, comes to one of six kinds, each with both takes.
- Live: the range fight (3 bots) played 37 far rifle shots. Own shots are 2D and not counted there.
- Shot `docs/shots/gunshots_by_kind.png` (rifle, pistol, smg, shotgun, dmr, sniper: the close takes' waveforms).
- Tests: unit 160/0, CITY 205/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 45/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — Battle royale opens with the owner's drop video

- His `intro_battle.mp4`: soldiers jump from a cargo plane's ramp, free-fall and float down under parachutes over a desert city.
  - Cropped clear of the maker's corner mark (1013×570 from 1280×720), 240 pictures at 24 a second, 768×432, plus its sound (vorbis).
  - assets/ui/intro/battle/, 8.9 MB.
- **`scenes/boot/intro.gd` plays any clip of `Intro.CLIPS`:**
  - "opening" after the splash, as before, under the game's name;
  - "battle" under "Battle royale".
  - `GameState.intro_clip` and `after_intro` choose it and what follows.
- **"Go" on battle royale in the lobby:** the video (a tap skips it), then the match's loading.
  - `tools/battle_intro_check.gd`: the intro scene with clip "battle" first, then range.tscn after 12.0 s, match "op".
  - `--wow-intro-clip=battle` with `--wow-intro-shot`.
- Shot `docs/shots/battle_drop_intro.png` (at 4 s: the free fall over the city; at 10 s: the canopies and the title). The opening clip re-shot after the change, unchanged.
- Tests: unit 160/0, CITY 205/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 45/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — The backpack: see what you carry, drop from it (PUBG's)

- **`HudBackpack`**, opened with I or the new bag button at the top (the owner's backpack icon).
  - A row for each thing carried, with its picture and amount, and "Drop" by what can be left: the two long guns with their rounds, bandages, first-aid kits. The pistol, the grenades, the vest and the helmet are shown and kept.
  - On a computer it frees the pointer; the gun cannot fire meanwhile.
  - Numbers read left to right in Arabic too.
- **`Loadout.drop(what)`:**
  - a long gun leaves with its rounds and the hands go to the other long gun, else the pistol, drawn;
  - bandages leave in a roll of up to three, kits one at a time;
  - nothing leaves while one is being put on.
- **Server:**
  - `Range.drop_item` → `_rpc_drop` → `_server_drop`, checked: alive, not knocked, not in a vehicle;
  - the thing lies 0.9 m in front, marked `left_by`. Walking over it does not take it back for that player (USE still does); anyone else's walk does.
  - A roll left holds what was left (picked up as that many). `_drop_pickup` returns the new id.
- **Tests:**
  - unit test_dropping_from_the_backpack (12 checks);
  - OP: from the client over ENet, a roll of 3 from 4 bandages on the ground for both, 1 kept, not walked up again (47 checks).
  - Live `tools/backpack_check.gd` (`--wow-bag-shots`): shotgun and a roll dropped in front, the rifle back in the hands, standing on them a second leaves them there.
- Shot `docs/shots/backpack_drop.png` (open with the shotgun and 5 bandages; after dropping).
- Tests: unit 161/0, CITY 205/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay touch PASS, autoplay keyboard PASS.

### Oct 29 — Hit feel: an arc for each shooter, with a point (Call of Duty's)

- Already there: red at the screen's edges, the view's flinch, a blood puff on whoever is hit, hit markers. One arc showed the last hit only, 130 px whatever the screen.
- **Now** `Range.hurt_marks`, up to four `[from, ms]`:
  - a hit from the same place (within 3 m) renews its own;
  - `_note_hurt` for shots and near blasts.
- **The HUD draws one arc per mark**, 150 px at 720, with a point outwards. It turns with the view and fades over 1.6 s (was 1.2). `RangeHud.hurt_angle` is the screen angle.
- **Tests:**
  - unit test_hurt_angle (front up, right, behind down, left, turned);
  - unit test_hurt_marks (two places two marks, same place renewed, four at most).
  - Live `tools/hurt_shot.gd` (`--wow-hurt-shots`): standing in the open with 3 bots, a hit from -18° drew its arc there.
    Only one shooter reached the player in 40 s, so two arcs at once are shown by the unit test, not a picture.
- Shot `docs/shots/hurt_arcs.png`.
- Tests: unit 163/0, CITY 205/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — Amman's Al-Balad from the owner's Jordan extract; ways to doors kept clear of props and cars

- **`amman`:** cut from jordan-261024.osm.pbf with `tools/maps/pbf_extract.py` (29 s), imported with strict names.
  - 1217 buildings, 256 streets, 1039 × 884 m; style "damascene" (the Levant's limestone), 3 floors by default.
  - In `CityMap.CITIES`, `Range.MAPS` and the Levant wardrobe.
  - Never fought in: Al-Husseini Mosque and the others, the Byzantine church, the hospital, and now a police station ("شرطة", "police" added to `_never_fought_in`).
  - The landmark is "the compound".
  - The ground is flat: the real Al-Balad climbs hills. Every map has flat ground.
- **Fix for every city:** a house's way in from the street (`_keep_reachable_house_spots`) checked its straight line for buildings only.
  - In Amman a crate against a wall stood on a 30 m line across a courtyard to a door; a walker stuck 6 m short and the city test failed ("reaches a place upstairs", 6.6 m off).
  - `_clear_line` now also refuses a line within 0.75 m of a thing by a wall, a palm or a lamp (`_by_a_prop`, on `_props_grid`) or 0.4 m of a parked car.
  - The same walk reaches 3.4 m up.
- Tests: CITY 228/0 (twelve cities), MATCH on amman 25/0, CP on amman 10/0 (103 s for a 131 m walk), unit 163/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0,
  OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, CP jeddah_hamra / riyadh_olaya / cairo_downtown 10/0 each; autoplay with --wow-touch PASS.
- Shot `docs/shots/amman_balad.png` (the entry title "عمّان — وسط البلد"; a street of limestone houses).

### Oct 29 — Deira (Dubai) from the owner's GCC extract; shop adverts kept out of names

- **`deira`:** 753 buildings, 661 streets, 1107 × 884 m, style "gulf", 3 floors by default; cut in about 4 minutes from the 244 MB extract.
  - The landmark in the fighting area is "the tower".
  - Mosques never fought in (Al Futtaim, Al Iman, Al Zarooni, Saifee); Naif Market and the Women's museum keep their names.
- **Kuwait's Al-Mubarakiya was cut and imported first, and not kept:** 164 buildings; Seif Palace (the seat of government) and a family court in the box; 17 of its named buildings mosques.
- **`import_city.public_name`:** a name with a digit or a price or "محل" is not kept. Deira's map named a building with a phone-charger shop's advert and its price.
- **run_city_tests:** the townspeople's shelter check took street points within 40 m of the fighting's middle, and Deira's middle is close lanes with none.
  - Townsfolk.setup took a random one of none (modulo by zero; a script error, the checks still passing).
  - The test now takes the dozen nearest. Townsfolk.setup places nobody when given no streets (the game gives every street point).
- Tests: CITY 249/0 (thirteen cities), MATCH on deira 25/0, CP on deira 10/0 (168 s for a 248 m walk), unit 163/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0,
  OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.
- Shot `docs/shots/dubai_deira.png`. The mountains behind it are every map's backdrop: Dubai has none (to do).

### Oct 29 — Phone: tonight's build installed; the opening videos' pictures compressed (−80 MB)

- **Built with everything up to Deira and installed** (the owner's settings MD5 6772302… the same before and after both installs).
  - Riyadh team match, medium, 26 °C: 29.4 fps, as before.
- **The APK had grown to 541 MB.** The two opening videos' 480 pictures were imported lossless: 93 MB in the APK against 15 MB of JPEGs.
  - Now lossy (WebP, quality 0.8): about 33 KB a picture, against about 194 KB.
  - A frame of the drop compared before and after at 1280×720: no difference to see.
  - **APK 461.3 MB.**
- Tests for this change: unit 163/0, battle_intro_check (the video then the match after 11.5 s), autoplay with --wow-touch PASS.
  It changes import settings only, so the full suite was not rerun; it ran in full on the code just before.

### Oct 29 — The cities' noon sky has no mountains in it

- Noon's panorama (Poly Haven's Goegap) is a South African desert with rocky mountains on its horizon. They stood behind Riyadh, Dubai and every district, most of them flat. The other times of day are pure skies.
- **New preset `TimeOfDay.PRESETS["noon_city"]`:**
  - Poly Haven's "Qwantani Noon (Pure Sky)" (CC0, downloaded: 1k 1.1 MB, 2k 4.2 MB), credited in ASSETS.md;
  - the same light as noon; its sun measured with tools/hdri_sun.gd at 49.6° up (Goegap's 46.8°).
  - `Range.sky_preset()` uses it at noon on a city map. The range and the town keep Goegap's hills.
  - Not one of the times to choose (`NAMES`).
- **Tests:** unit test_city_noon_sky (a pure sky that is there; its sun within 5° of noon's, high; not listed). test_graphics' "every listed time has a preset" checks names, not counts.
- **Shot `docs/shots/city_sky_no_mountains.png`:** Riyadh's edge, the same view with the old sky (a rocky mountain behind the houses) and the new (open desert horizon).
  - Taken at medium with auto quality off: this Mac's auto quality lowers to low (40 fps) and had left it saved at low. Its settings restored after, graphics back at medium.
- Tests: unit 164/0, CITY 249/0, FIRE MODE 11/0, NET 65/0, MATCH 30/0, OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — Stun grenade (Call of Duty's flashbang)

- **Carried and thrown:** one a life (`Loadout.flashes`, `FLASHES`), thrown with GRENADE + the new `NetInput.FLASH` bit, from its own count.
  - The throwable goes round frag → smoke → stun: T on a keyboard; the touch smoke button or a tap on the HUD's chip.
  - The chip shows the owner's stun-grenade icon and count; a row in the backpack.
  - The model is the owner's Guns & Explosives "Flashbang" (CC0, assets/weapons/grenades/Flashbang, 12 cm; no lettering on it).
- **Protocol 19:** the grenade's RPC carries a kind (`GRENADE_FRAG / _SMOKE / _FLASH`), not a smoke flag. The loadout's state has two more fields (`Loadout.FIXED` = 16).
- **Server (`_server_flash`):** nobody is hurt. Everyone alive with a clear line from it to the eyes and no smoke between is blinded, friend or foe:
  - `flash_strength_at`: 0 beyond 20 m, up to 1 close and facing it, a quarter looking away;
  - up to 4.5 s (`FLASH_MAX`);
  - a bot blinded sees nobody and fires at nothing (`BotBrain.blind`);
  - a player gets `_rpc_flashed`: white over the screen, held then fading (`RangeHud.flash_white`), and a ringing in the ears.
    `flash_ring.wav` is our own, synthesised: two close high tones beating, a little hiss, 3.6 s.
- **Everyone sees it go off** (`RangeFx.flashbang`): a sharp high bang, a white flash bigger than a frag's, light thrown round; no fire, smoke or scorch.
- **Tests:**
  - unit test_stun_grenade: its own count; the server reads the kind; none left none pulled; clients get the count; respawn gives it back;
    close-facing 0.75+, far less than half, looking away under 40%, out of range nothing; the white held, fading, gone.
  - test_net's cheat clamp now sends bits above the 17 known.
  - NET: thrown by A from A's count, it blinds B on B's own client (strength 0.81, 3.6 s); nobody hurt; B saw and heard it (67 checks).
  - Live `tools/flash_shot.gd` (`--wow-flash-shots`): thrown 3.5 s before, strength 0.38 for 1.7 s; the white as it went off, clear 2.5 s on.
- Shots: `docs/shots/stun_grenade.png` (going off; 2.5 s on); `docs/shots/grenades_real.png` now with the stun grenade.
- Tests: unit 165/0, CITY 249/0, FIRE MODE 11/0, NET 67/0, MATCH 30/0, OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0,
  STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay touch PASS, autoplay keyboard PASS.

### Oct 29 — Phone: last night's two measures were of the menu; real numbers, 4v4 and 10v10

- **Correction.** "Riyadh team match, medium: 29.5 fps (31.1 with NIMR off)" (Oct 29, early) and "29.4 fps" (with the APK size fix) were **not** measured in a match.
  - Since the opening scene plays at every launch (the same night), the measuring script's tap on "Go" came while the video played: it skipped the video and left the phone on the lobby, where the frames were counted.
  - Found when a 10-against-10 measure gave the same number as 4-against-4 and its screenshot showed the lobby.
  - The script now taps once to skip the video, then "Go"; its screenshot is checked to show the match.
- **Real numbers** (Riyadh team match from the lobby, medium graphics, the owner's settings otherwise, phone 28–29 °C):
  - 4 against 4: **22.5 fps**;
  - 10 against 10: **16.1 fps**.
- **`Settings.debug_team_size`** (settings.cfg `[debug] team_size = N`, kept when settings are saved) plays every team mode N against N, the story aside; for measuring.
- **So the combat operation stays 4 against 4 for now.** 20 players on this phone needs the cost per soldier brought down first: the bots' thinking, their bodies' simulation, their models. Next: find which.
- Shot `docs/shots/phone_4v4_10v10.png` (the phone's own screenshots, both in the match). The owner's settings MD5 the same before and after.
- Tests: unit 165/0 (the debug setting changes nothing unless set). The full suite ran on the code just before (the stun grenade).

### Oct 29 — What a soldier costs on the phone: not the shadows, the animation or the bots' thinking

- 10 against 10, Riyadh, medium graphics, the owner's settings otherwise; one switch off at a time (settings.cfg `[debug] perf_off`):
  - first session (28–30 °C): nothing off 16.1 fps; NIMR off (the Rocketbox body drawn) 17.8; shadows off 15.9;
  - second session, a new build (30–31 °C, the phone warmer): nothing off 13.1; animation still (`anim`, new: `_tree.active = false`) 12.8; bots standing still (`bots`, new: no thinking, no moving) 14.2.
- The numbers drift with the phone's warmth (16.1 → 13.1 for the same thing two sessions apart): only the same session compares. Neither the animation, nor the bots' thinking and walking, nor the shadows is the cost; NIMR's bone copying is a little of it.
- Left to try: the server's work per player each tick (lag-compensation history, snapshots), the soldiers' draw calls (each one several meshes: body, gear, NIMR), the townsfolk. The phone left to cool; measuring stops here for now.
- Tests: unit 165/0 (the switches change nothing unless set).
- **On the Mac** (`tools/cost_probe.gd`, `--wow-cost-probe --wow-team-size=N`, medium graphics, auto quality off for the run then restored):
  - 8 players 19.2 fps, physics 5.08 ms a frame, 691 draw calls, 781k primitives;
  - 20 players 17.6 fps, physics 7.27 ms, 700 draw calls, 673k primitives.
  - The process time read 131 and 53 ms: spikes, not to be trusted.
  - So the extra soldiers add hardly any drawing; they add physics time (the server's simulation of every body, every tick).
  - On the phone at ~20 fps each frame runs about three 60 Hz physics ticks, so that cost is paid three times a frame: the likeliest place to look next.
  - This Mac's old GPU makes it a poor stand-in for the phone; the phone decides.

### Oct 29 — The phone's per-soldier cost is the physics ticks; bots now think and move at 30 a second (15 far)

- **On the phone, 10 against 10, one session:**
  - 13.7 fps;
  - 21.0 fps with the whole world stepped 30 times a second instead of 60 (`perf_off "tick30"`, for measuring only: a server and clients must agree);
  - 13.8 fps back at 60.
  - At ~20 fps every frame runs about three physics ticks, and what each tick costs grows with the players.
- **Inside a tick** (`--wow-cost-probe` now prints each part of the server's tick, ms a tick, on the Mac):

  | Part | 8 players | 20 players |
  |---|---|---|
  | bots | 1.01 (thinking 0.34, bodies 0.52) | 2.69 (thinking 1.16, bodies 1.26) |
  | the human players | 0.28 | 0.28 |
  | townsfolk | 0.49 | 0.56 |
  | snapshots | 0.11 | 0.21 |

  - The bots' thinking grows faster than their number (each one looks at every enemy).
  - Jolt Physics (built into this Godot) tried for the bodies: 7.9 ms of physics a frame against 7.3; not kept.
  - The `perf_off "bots"` switch measured earlier still ran the bots' thinking and only threw it away, so it did not show its cost: corrected here.
- **The fix:** a bot thinks and moves every `BOT_EVERY` = 2 ticks (2 ticks' worth at a time) near a player, every `BOT_EVERY_FAR` = 4 far from every one (was 1 and 2).
  - Each bot takes its turn by its id, so the cost spreads over the ticks. Its model is drawn between its steps, as the far ones' already were.
  - Mac, 20 players: bots 2.69 → **1.54 ms** a tick (thinking 0.61, bodies 0.71); 8 players 1.01 → 0.55.
- **Not yet measured on the phone:** it was unplugged before the measure (adb: no devices). To do when it is back.
- Tests: unit 165/0, BOT 9/0, CITY 249/0, FIRE MODE 11/0, NET 67/0, MATCH 30/0, OP 47/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0,
  DOM 7/0, KC 9/0, CP 11/0, STORY 24/0, CP amman / deira / riyadh_olaya 10/0 each; autoplay with --wow-touch PASS.

### Oct 29 — Footsteps on tile inside the houses

- **`CityMap.indoors(pos)`:** within a building's footprint with a ceiling over it (a ray up 6 m), so on a roof is outside. `RangeFx.step(..., indoor)` plays "Footsteps on different surfaces" boots on tile there (nine takes, CC-BY 3.0, congusbongus from swuing and ceberation; credited); landings too.
- **First try wrong:** indoors was asked only on hard ground, and the houses' floors stand on the sand, so a walk in a Riyadh house played sand. Now asked everywhere.
- **Live `tools/step_check.gd`** (`--wow-step-check`), 4 s walking each:
  - Riyadh: a house's room 8 tile steps, the street 11 sand;
  - Cairo: 9 tile, 10 sand.
- **City test:** indoors in every open house's room, outdoors in the first 60 street points and on every roof spot, in every city with open houses (Riyadh 30/60/17 … Deira 39/60/0); 258 checks.
- **Tests:** unit 165/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, MATCH 30/0, OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, STORY 24/0; autoplay with --wow-touch PASS.
  - CP 10/11 in the suite: "bots make their way to the landmark", nearest bot 15 m with 152 s for a 220 m walk.
  - Run again alone twice: 11/0 both (7 m with 163 s for 239 m; 7 m with 208 s for 321 m). The walk changes with each run's landmark. Flaky, to watch; not from this change (no bot code touched).
- Shot `docs/shots/footsteps_stone_tile.png` (boots on stone, amber; on tile, blue).

### Oct 29 — The owner's notes on the drop (plane, jump, parachute, gauge, zone); buttons only at the thing; the team and story openings; his icons and pictures

- **"The plane, the jump, the parachute, the icon, the speed and the zone don't look good."** He then sent eight PUBG Mobile screenshots as reference (kept out of the repo).
  - **The plane:** a real model now. A four-engined transport, Dave Love on Sketchfab, CC-BY 4.0, credited; downloaded with his key, never printed.
    - Its tail's emblem and serial ("A97-002", a real air force's), its roundels and a texture credit line painted out (a numpy fill from the edges).
    - The old texture bytes removed from its .bin too (5.2 → 1.7 MB); 25,500 triangles.
    - `PlaneModel` loads it, nose to -Z (turned PI, checked from above), 30 m long; the boxes-and-cylinders plane when it is missing.
  - **The jump:** watched from behind (PUBG's): third person from the jump to the ground, then back to the player's own view. The camera sits 2× further back in the fall, 2.6× under the parachute.
    - Out of the plane with nothing in the hands (his note), the weapons hidden (`SoldierModel.set_empty_handed`).
    - Falling free, belly to the ground (the body tipped 1.2 rad, eased), the arms spread out.
    - Under the canopy, both hands up on the lines. The weapon back in the hands on landing.
  - **The legs ran in the air** (his note, the drop and every jump): the walk/run clip followed the ground speed off the ground too.
    - Now in the air (not grounded, falling, under a parachute, aboard) the legs ease into the standing pose (`NetPlayer._air`).
    - Live (`tools/jump_shot.gd`): running grounded _air 0.00; at the top of a jump 1.00, speed 5.6.
  - **The parachute:** a square ram-air canopy (`ChuteModel`, ours, in code): 9 cells across an arched 7.4 m span in two colours, an aerofoil section, the cells' mouths dark along the front, 30 lines to the shoulders. It was a dome.
  - **The gauge (PUBG's):** a bar up the left in the plane, the fall and under the parachute. The marker at the height over the ground with "N م" by it, an amber tick where the parachute opens by itself, the speed in km/h under it.
  - **The zone:** a blue wall with thin bright stripes rising, a band sweeping down and a glowing foot, strong low and fading high, the stripes 4 m apart whatever the circle's size. It was a faint pale curtain.
  - Tools: `tools/plane_preview.gd` (plane from above and the side, the parachute), `tools/match_showcase.gd` with --wow-match=op --wow-match-jump.
  - Shots `docs/shots/drop_before_after.png` (top: the plane level, the fall and the parachute in first person with the pistol; bottom: the real plane, the fall from behind, the parachute with hands on the lines) and `docs/shots/plane_chute_models.png`.
- **"Icons that are there only when you're at the thing: picking up when there's a weapon or gear, and the car too."**
  - `Range.use_context()`: "pickup", "car", "exit", "door", "revive" or "", in the server's order. The touch use button shows only when there is one, with his icon (hand, car, revive). It redraws when the context changes; it had kept its first drawing.
  - Live (`tools/use_button_shot.gd`): in the open hidden; at a rifle on the ground the hand; by the car the car. Shot `docs/shots/use_button_context.png`.
- **His opening videos for the other modes:**
  - the team modes (tdm, dom, kc, hp, cp) open with intro_tdm (two teams in a mud-brick lane in smoke), "Team vs team" over its end;
  - the story with intro_story_v2 (a soldier with a radio on a rooftop at sunset), "The story".
  - Cropped clear of the maker's mark and the second's letterbox bars; 240 pictures each, lossy-compressed, with their sound.
  - intro_story.mp4 (20 s) was the lane fight then the rooftop, so v2 was used.
  - Shot `docs/shots/intro_team_story.png`.
- **His icons:**
  - the 18 HUD icons (the second batch without the maker's star), the 61 flat white ones on clear (buttons, vehicle buttons, weapons, ammo), the 7 map icons (the teammate's cut clear of a faint square frame round its circle);
  - the touch buttons draw them (`TouchControls.BUTTON_ICONS`): fire, aim, jump, crouch, prone, reload, throw, swap, heal, settings, map, backpack; the throwable's shows the one chosen, the use button its context's.
  - Each is drawn from the part its shape takes (its picture's used rect), fitted to 70% of the button (the fire button's 50%); they had wide empty margins.
- **His realistic pictures** (`assets/ui/items/`, 256 px):
  - the backpack's rows show them: weapons by kind (the marksman rifle its own, new), grenades, bandages, the first-aid kit (a heart on it, his change from a red cross), the vest;
  - the 18 clear-backed ones (.png) where he has sent them so, the grey-backed first batch (.jpg) for the rest until his next batch.
- **The Sketchfab models he chose** (one link each, in his woww_sketchfab_models.md): the backpack, knee pads, RPG, Mi-24, MG 42 and Ka-Bar downloaded to the scratchpad, all CC-BY 4.0 (each glb's own licence line).
  - The knife's blade says "USMC"; the helicopter has small red marks to look at. Not in the game yet.
- Tests (before the icons and pictures): unit 165/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, MATCH 30/0, OP 47/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0,
  KC 9/0, CP 11/0, STORY 24/0, battle_intro_check (video then the match at 12.0 s); autoplay touch PASS, autoplay keyboard PASS.
  - Run earlier the same round: MATCH failed to load net_player.gd ("ChuteModel" not declared). It started in the moment the new class was named before the project was imported, so the parachute is now loaded by its path. MATCH passed in the run above.
- After the icons and pictures: unit 165/0, autoplay touch PASS, autoplay keyboard PASS. Shots `docs/shots/touch_icons.png`, `docs/shots/backpack_pictures.png`.
- Credits: the plane and the six models (when used) in CREDITS.md and ASSETS.md.

### Oct 29 — The plane watched from above (PUBG's); the circle counts from the ground

- From the owner's PUBG Mobile screenshots: aboard, the view is high over the plane and behind it, looking down on it and the land below.
  - Ours was level with it. Now `NetPlayer` places the camera `PLANE_VIEW` = 46 m from the plane (`ride_anchor`, set each frame by the session), turned round it by the look (pitch kept between -0.9 and -0.15, 0.2 lower).
- **The circle hurt and tinted riders:** in the plane (and in the fall, and under the parachute) a player outside the circle got the blue edges, "outside the circle, N m to safety", and lost health on the server.
  - Now none of that until the feet are on the ground (PUBG's): `_tick_zone` and the HUD skip `in_plane`, `freefall`, `chute`.
- **OP test:**
  - the player put outside is put on the ground first (it was teleporting one still aboard; with the change it lost nothing and the check failed: 100.0 -> 100.0);
  - new check: under a parachute outside the circle nothing is lost (97.0 -> 97.0). OP 48/0, twice 47/0 before the new check.
- Shot `docs/shots/plane_view_no_zone_tint.png` (before: level, blue edges and the warning; after: from above, none).
- Tests: unit 165/0, OP 48/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, MATCH 30/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0,
  STORY 24/0; autoplay with --wow-touch PASS.

### Oct 29 — The owner's map icons on the minimap and the whole map

- Teammates his helmet-in-a-ring icon in blue (20 px); a knocked-down one his downed icon in amber; enemies (when they fire, or under a UAV) his icon in red.
- The plane his plane seen from above in amber, turned the way it flies (28 px), along its dashed path.
- The supply drop his crate under a parachute; the cars his car (they were not on the map at all).
- Each falls back to the old dot / arrow / square if its icon is missing.
- Shot `docs/shots/minimap_icons.png` (a battle royale on Riyadh: aboard, the plane's icon over its path; after the jump, teammates' icons).
- Tests: unit 165/0, OP 48/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, MATCH 30/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, STORY 24/0; autoplay touch PASS, autoplay keyboard PASS.
  - CP 10/11: "bots make their way to the landmark", nearest bot 47 m (126 s for 172 m).
  - The second such failure since bots think and move every 2 ticks (15 m the first time). Being measured: the same test three times each way.

### Oct 29 — Bots think every 2 ticks but move every tick; the war mode's video from its card

- **The landmark test's bots fell short three times** since bots thought and moved every 2 ticks (15 m, 47 m, 8 m against 7).
  - Three runs each way: every 2 ticks passed 2 of 3, every tick 3 of 3.
  - Moving two ticks at a time walked them more clumsily.
- **Now split:** a bot's body moves every tick near a player (every 2 far, as before the change); it thinks every `BOT_THINKS` = 2 ticks (4 far) and keeps its last decision between.
  - Held buttons go on; a jump or USE is not pressed twice; nothing while aboard or before play.
  - `_bot_last` is cleared with the bot.
  - Landmark test: 4 of 4 then 1 of 1 in the suite, plus Amman and Deira.
  - Mac tick cost at 20 players: bots 2.67 ms in a run where the human players' part also rose 0.28 → 0.41 (this Mac's readings vary): about 1.8 ms adjusted, against 2.69 thinking and moving every tick and 1.54 doing both every 2. Not yet on the phone.
- **The owner's intro_war.mp4** (a column of armour and soldiers on a palm boulevard into a modern city at dawn): cropped clear of the mark, 240 pictures, lossy, with its sound (assets/ui/intro/war).
  - The war mode is not built: its lobby card, greyed and disabled before, now plays the video with "War" over its end and goes back to the lobby.
  - `tools/war_card_check.gd`: the card found and enabled; the intro scene with clip "war"; back in the lobby after 10.5 s.
- Shot `docs/shots/intro_war.png`.
- Tests: unit 165/0, CP 11/0, BOT 9/0, OP 48/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, MATCH 30/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, STORY 24/0,
  CP amman 10/0, CP deira 10/0, war card check; autoplay with --wow-touch PASS.

### Oct 29 — The owner's win and defeat videos behind the results

- His win.mp4 (soldiers on a rooftop at dusk raising their rifles) and lose.mp4 (smoke settling over a ruined street): cropped clear of the maker's mark, 240 pictures each, lossy, with their sound (assets/ui/intro/win, lose).
- `MatchHud._show_ending`: when the results come up, the one for the result plays behind them once (dimmed to 75%), 24 a second, held on its last picture, with its sound. A draw shows none.
- `tools/match_showcase.gd --wow-match-end=win|lose` puts the local team ahead or behind as time runs out.
  - A Riyadh team match each way: "Victory" over the rooftop, "Defeat" over the ruined street (5-1, 1-5). A 0-0 run, a draw, showed none.
- Shot `docs/shots/results_win_lose.png`.
- Tests: unit 165/0, MATCH 30/0, OP 48/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay touch PASS, autoplay keyboard PASS.

### Oct 29 — Firing feels natural: a second, softer recoil; the phone measured again

- **"When I shoot, the hands' movement feels artificial."** The first-person weapon answered each shot with one stiff spring (back and muzzle up, returning in about 0.12 s), identical every shot, nothing sideways and no roll.
  - `tools/recoil_strip.gd` traced it through the real `Viewmodel.update_pose`: the same 0.023 / 0.036 / 0.037 m back, again and again, the turn only in pitch.
- **Now two layers:**
  - **the fast kick**, a little softer (stiffness 480, was 600) and a little different each shot (its strength ±12%);
  - **the hands' slower answer** (`_drift`, `_drift_pos`), on a softer spring that overshoots a little and settles (stiffness 140, damping 15): the muzzle climbing, turning a little aside and the weapon rolling, each shot's share drawn at random; the weapon pushed a few mm aside and up. Half of it through the sight (a third of the push).
  - Traced: through a 10-a-second burst the muzzle climbs 0.11 → 0.14 rad, turns 0.13 → 0.146, rolls 0.084 → 0.068, the weapon shifts 1–2 mm; after it, it settles with a small overshoot (pitch 0.038 against 0.040 at rest).
  - The trace's pictures show the stand-in player's body before the camera, so the numbers are the check. The real check is the owner's hands: on his phone.
- **Phone** (the owner's Infinix, reconnected; his settings — changed by him since, MD5 c6c3… — backed up and put back the same):
  - the build with everything to here installed (495 MB: +34 MB for the five new videos, the plane, the icons);
  - Riyadh team match, medium: 4 against 4 **23.8 fps** (22.5 before the bot changes), 10 against 10 **15.1 fps** (13.1–16.1 before, by the phone's warmth). 29–30 °C.
  - Both screenshots in the match, the owner's icons on the buttons (`docs/shots/phone_icons_10v10_4v4.png`).
  - 20 players stays out of reach for now.
- Tests: unit 165/0, FIRE MODE 11/0, autoplay with --wow-touch PASS. Viewmodel only; the full suite ran on the code before it.

### Oct 29 — The owner's second batch of clear-backed pictures

- 22 more on clear (woww_items_real_transparent_part2): the pistol, the three helmets and vests, the grenades, the scopes and sights, the grip, the extended magazine, the suppressor, the knife, the syringe, the parachute.
- They replace the grey-backed first batch: all 40 item pictures are now clear-backed (.png); no .jpg left.
- The backpack's rows with them: `docs/shots/backpack_pictures.png` (updated).
- Tests: unit 165/0 (pictures only).

### Oct 29 — A backpack and knee pads on every soldier (the owner's chosen models)

- **`Gear.wear(nimr)`:** each piece fixed to one of NIMR's bones (BoneAttachment3D), placed in his frame at rest and sized by its own extent; so it moves with him.
  - the backpack on `CC_Base_Spine02` (0.6 m, behind the shoulders); the knee pads on the two `CC_Base_*_KneeShareBone`;
  - worn wherever NIMR is (`SoldierModel._wear_nimr`): the bots, the other players, the local player in third person.
- **The backpack** (DanlyVostok's, the same artist as NIMR) drew black: its file uses glTF's old specular-glossiness materials. Now dressed in code from its own textures (as Godot extracted them).
- **The knee pads** came blue and orange and glossy: re-coloured to dark olive and black, matt.
- `tools/gear_preview.gd` (back, side, front, and NIMR's bones printed); third person in the game (`tools/jump_shot.gd`).
- Shot `docs/shots/gear_backpack_kneepads.png`. Credits in CREDITS.md and ASSETS.md.
- Tests: unit 165/0, MATCH 30/0, OP 48/0, KILLCAM 10/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, BOT 9/0, MOVEMENT 31/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay touch PASS, autoplay keyboard PASS.
- Not yet measured on the phone: three more meshes a soldier.
- **Measured on the phone** (`perf_off "gear"` new), 4 against 4, Riyadh, medium, one session, 31–33 °C:
  - with the gear 20.1 fps, without 20.0, with again 23.6.
  - The gear's cost is below the run-to-run spread (which here was 3.5 fps). The build is on the phone.
  - The owner's settings put back the same (MD5 c6c3…).

### Oct 29 — Light machine guns (the owner's chosen model); the realistic button icons as a setting

- **The light machine gun:** DJMaesen's "LMG" (Sketchfab, CC BY 4.0): his second choice, after the first, a WWII MG 42, came with a broken hierarchy (every part scaled ×68.7 and out of place).
  - `ClassicGun.GLB`: models with no bones, their parts' places in their own frame. Measured from the vertices (top and bottom every 5 cm): the barrel out to +0.70, the front sight 0.146 high at 0.475, the feed cover 0.148, the grip, the ammo box. The eye 1.2 cm over the front sight.
  - A first guess from its side view put the eye inside the receiver; a turn added to "fix" it was wrong: removed.
  - The 8 light machine guns of the owner's list are playable with it (`WeaponCatalog.CATEGORY_MODEL`, the rifle's template, sound and icon).
  - First person: aiming, the front sight in the middle (`docs/shots/lmg_hip_ads.png`); at the hip it sits as the assault rifle does.
- **The owner's 38 realistic icons** (woww_icons_real_transparent): in assets/ui/icons_real.
  - Settings → "Realistic button icons" (`Settings.touch_real_icons`, off by default: the flat white ones are PUBG's look) draws them on the touch buttons in their own colours.
- **A stray file removed:** `assets/ui/icons/sheet.png`, a contact sheet of his icons made while looking at them, copied in with them (Oct 29). Every icon and picture is now clear-backed.
- Tests (before the icons setting): unit 165/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, NET 67/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS.
  - OP 47/48: "a teammate holding USE beside them revives them" (revive 0.00 with USE held, 0.80 m off). Run again alone twice: 48/0 both. Flaky; it passed in the three full runs before.

### Oct 29 — Recorded handling sounds, bullets ringing off metal; the match's menu with settings and a plain "leave"

- **The owner's CC0 audio download** (woww_audio_cc0, every item checked CC0 by him on OpenGameArt). Recordings now in place of our synthesised sounds, cut, levelled to -18 LUFS, mono 48 kHz:
  - `mag_in` (a clip load), `mag_out` (a pistol reload's first click), `bolt` (an assault-rifle reload's second);
  - `pump` (a shotgun cock), `shell_in` (a single round), `pin_pull` (a metal interaction: pin and lever), `dry_fire` (a metal button press).
  - New: `weapon_draw` (played when another weapon comes into the hands: there was no sound) and `impact_metal_1..5` (clinks and thuds).
- **`RangeFx.Surface.METAL`:** bright sparks and a clink; the drivable car and every parked car's body are metal; metal counts as hard ground for steps.
- **Live (`tools/metal_check.gd`):** three shots at the range's car, 3 `impact_metal`, 3 `rifle_close`, and `weapon_draw` once on drawing the pistol. Screen sounds are now counted in `RangeFx.played` too.
- **"The leave button, and the settings should scroll."** The match's own menu (the gear button) had no settings; its title read "Shooting range" and its last button "Leave the range", under a long list of weapons; on a phone it ran off the screen.
  - Now "Match", then Resume, Settings (the lobby's panel, back to the menu), "Leave the match" in red, then the weapons; all in a scroll.
  - Any settings scroll takes a finger's drag even started on a slider or button (`scroll_deadzone` 12 px) and has an 18 px bar.
  - `tools/pause_shot.gd`: the menu, its settings, and scrolled to the bottom (1,379 px of it).
- The music and the buttons' sounds (from the same download) are prepared in assets/audio/music and assets/audio/ui: next.
- Shots `docs/shots/match_menu.png`, `docs/shots/match_menu_settings.png`.
- Tests: unit 165/0 (new: the recordings load), NET 67/0, FIRE MODE 11/0, MATCH 30/0, OP 48/0, CITY 258/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS (after the menu change).

### Oct 29 — Music (a lobby playlist, the loading screen, the plane) and the buttons' sounds; Vulkan tried on the phone

- **A Music bus** and its own volume in the settings (`Settings.music_volume`, 0.6).
- **`GameState.play_music(track)`**: one player, a fade between tracks; "" for silence. No music in the fighting itself (steps and shots must be heard, PUBG's way).
  - **The lobby: a playlist** (the owner: one short track looping wears thin). Seven tracks in turn, about 11 minutes before it comes round again; back from a match it goes on where it was (`lobby_next`).
    - yd's "War on Water" menu theme and chapters 1-3, between Alexander Ehlers's orchestral "Great mission", "Flags", "Waking the devil" (both CC0, the owner's download). His 20 s options track left out: too short.
    - MP3 80 kbps, 7.5 MB for the seven: this ffmpeg's vorbis encoder ignores the bitrate (158 kbps, 23 MB).
  - The intro videos: silence (they have their own sound). The loading screen: its loop. Aboard the battle royale's plane: "Battle Theme A" until the jump.
- **The buttons' sounds** (Kenney Interface Sounds, CC0): `UIKit.button` plays a click, the primary buttons ("Go") a confirm. The first click chosen was 10 ms long, barely heard: now `click_001`, 0.1 s.
- **Live:**
  - `tools/music_check.gd`: lobby "menu" → intro "" → loading "loading" → match "" → aboard "plane".
  - `tools/playlist_check.gd`: each track's end (its position jumped to near the end) brings the next; 1 → 7, then 1 again.
  - The button check ("a UI player playing" just after a press) read true twice and false once: the 0.1 s click can end before the next frame's look.
- **Vulkan on the phone ("Mobile" renderer) — no gain, not kept.** Same settings (his, tier 3), a 4v4 Riyadh team match from the lobby's Go:
  - OpenGL (the build in use): **13.8 fps** (18 samples).
  - Vulkan: a first reading of 24.4 was not a match. Its screenshot showed the intro video: the slower first launch (shaders compiled) let the taps land early. Measured again with longer waits, in the match (screenshot): **13.6 fps** (19 samples).
  - The phone put back on the OpenGL build; `project.godot` unchanged. His settings put back the same (MD5 f86c…).
- **The see-through houses, caught on the phone** (the Vulkan run's screenshot, Riyadh, by "شارع عبيدالله الليثي"): a house's near wall not drawn, its inside walls seen. Next.
- Tests: unit 165/0 (the Music bus, the recordings load), NET 67/0 (a first run 65/67, the passenger's seat; again alone twice: 67/0), OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0 (a run 6/7, the enemy bots' own flag; again alone twice: 7/0), KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — The project on GitHub (private) for a second Claude on the look; a handoff file

- **The owner's request:** a second Claude works on the buildings, the light and the materials. This side leaves those alone until he says otherwise.
- **`docs/HANDOFF_GRAPHICS.md`**:
  - the engine and renderer;
  - where the OSM buildings, the light, the sky and the materials are built;
  - how to run every test, and the window-only screenshot tools;
  - the fps now on this Mac and on his phone, the known problems, his ordered wish list, the project's rules.
- **`tools/look_shot.gd` (`--wow-look-shots=<dir>,<name>`):** the same three views of Riyadh every time, for before/after pictures, with the fps at each.
  - **This Mac, 1280x720, vsync off, no bots:**
    - main street 27.0 fps at the highest tier, 56.7 at Medium;
    - turned round 41.0 / 71.7;
    - a lane 67.7 / 121.7.
  - The settings file only sits under user://. The tier was set there, with `auto_graphics=false`, and the file put back the same (MD5).
  - "Before" pictures at the highest tier: `docs/shots/graphics_before_street.png`, `…_back.png`, `…_lane.png`.
- **The see-through houses**, looked for:
  - `tools/house_shot.gd`: open houses from outside, and standing inside open and shut ones.
  - `tools/inside_watch.gd`: whether anyone in a bot match ends up inside a shut building.
  - From outside, every wall is drawn. Inside a shut house its own walls and roof are not, which matches his phone's picture. Two 90 s bot matches: nobody inside a shut building. How he got in is still not found.
- **`.gitignore`** now also keeps out: `google-services.json`, `GoogleService-Info.plist`, `*.p12`, `*.pem`, `*.key`, provisioning profiles, `secrets/`, anything named password or token. History checked: no blob over 40 MB, no keys, the Sketchfab token in none.
- Tests: unit 165/0.

### Oct 29 — The keys' help line: over the weapon slots, for the first minute only

- **The owner's request:** the help line only for the first minute (or in the tutorial), and never over the weapon slot.
- **Before:** on the computer it sat in the bottom row and ran over the weapon slots and the health bar for the whole match (`docs/shots/hint_before.png`). On a phone it was never shown (the buttons stand in for the keys), and that stays.
- **Now** (`RangeHud._place_hint`):
  - It is placed each frame with its last line just above the slots (`HudWeaponBar`'s top), at most 1,100 px wide, centred.
  - It shows for `HINT_TIME` (60 s), then fades over `HINT_FADE` (1.5 s). It still fades while aiming.
- **Live (`tools/hint_shot.gd`, `--wow-hint-shots`), at 1280x720:**
  - 6 s in: shown, alpha 1.00, its bottom at 622 px against the slots' top at 630.
  - 64 s in: alpha 0.00.
  - Shots `docs/shots/hint_after_start.png`, `docs/shots/hint_after_minute.png`.
- Tests: unit 165/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Graphics step 1 (light): a blue sky, a third of the haze; a white patch over the sight found and gone

- **The owner's ordered list for the look**, step 1: much less fog, the far walls seen, a sky not the buildings' colour, a clear sun with shadows, light glow.
  - Branch `stage-12-graphics`.
  - Pictures from `tools/look_shot.gd`: the same three Riyadh views each time, at the highest tier.
- **`env/time_of_day.gd`:**
  - `noon_city` (the cities' noon): sky energy 1.35 → 2.4, saturation 0.55 → 0.95, haze low down 0.65 → 0.25, fog 0.0052 → 0.0016.
  - `noon`, `morning`, `sunset`: fog to 0.0018 / 0.002 / 0.0025, their skies less greyed.
- **`env/main_env.tres` and `TimeOfDay.base_environment()`:** height fog 0.04 → 0.015, fog over the sky 0.45 → 0.2, aerial perspective 0.7 → 0.5.
- **Kept:** AgX, the sun on the panorama's sun (about 50° up at noon) with shadows, glow on High and Highest.
- **A white patch over the lower right of the view** on High and Highest, where the rifle's sight is. It is in every one of today's "before" pictures, but not on the phone's.
  - `tools/blob_probe.gd`, brightness of that patch:
    - Low: 0.23 (none). High and Highest: 0.82.
    - Hiding the weapon, the HUD or the body: still 0.82.
    - Heat haze off: 0.23. Glow off: 0.24. MSAA off: 0.82.
  - The heat haze's screen copy, with glow, under gl_compatibility. The heat haze is now off on every tier (`env/quality.gd`): 0.23 at Highest.
- **This Mac, highest tier, before → after:** main street 27.0 → 28.0 fps, turned round 41.0 → 45.0, a lane 67.7 → 74.0.
- **Shots:**
  - `docs/shots/light_noon_before_after.png` (left before, right after);
  - `docs/shots/light_after_street|back|lane.png` against `docs/shots/graphics_before_*.png`;
  - `docs/shots/light_sunset_before_after.png` (top before, bottom after).
- **Not done:** SSAO (Forward+ only), a per-platform Forward+ path (cannot be tried on this Mac).
- Tests: unit 165/0 (the sky test updated), NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Graphics step 2 (speed), first part: what costs what at the highest tier; two shadow cascades

- **The owner:** "why only 28 fps on the computer? Profile it and tell me the heaviest thing."
- **Measured at the highest tier**, each part switched off in turn by `[debug] perf_off`. Riyadh's three fixed views, 1280x720, vsync off, no bots; `tools/look_shot.gd` now prints draw calls and triangles too.

| Off | Main street fps | Draw calls | Triangles | Turned round | Lane |
|---|---|---|---|---|---|
| nothing | 29.3 | 934 | 1,169 k | 46.7 | 77.3 |
| **shadows** | **50.7** | 531 | 736 k | 80.7 | 121.7 |
| **far** (view distance 260 m) | **43.0** | 747 | 779 k | 46.3 | 78.7 |
| scale (render ×0.75) | 32.0 | 952 | 1,171 k | 53.3 | 93.7 |
| msaa | 31.0 | 992 | 1,174 k | 50.7 | 87.0 |
| atlas, soft, grass, glow, worn, clutter, lod | 29.3-30.7 | | | 47-50 | 77-84 |

- **The heaviest is the sun's shadows:** about 400 draw calls of shadow casters and 430 k triangles. Then the view distance; the rest is 1-3 fps each.
- **Tried on the highest tier's row:**

| Shadow distance / cascades / view | Street | Back | Lane |
|---|---|---|---|
| 160 m / 4 / 900 m (was) | 29.3 | 46.7 | 77.3 |
| 160 / **2** / 900 | 36.3 | 55.7 | 87.3 |
| 100 / 4 / 900 | 29.0 | 46.3 | 74.3 |
| 100 / 2 / 900 | 37.0 | 58.0 | 87.3 |
| 160 / 4 / 500 | 31.7 | 44.3 | 74.7 |
| 100 / 2 / 600 | 38.0 | 56.0 | 86.7 |

- **Kept: two cascades, shadows to 160 m, view distance 700 m** (`env/quality.gd`).
  - Side by side, the near shadows look the same with four cascades or two (`docs/shots/speed_shadow_cascades_4_vs_2.png`).
  - **Now 36.3 / 56.7 / 88.7 fps (+24% on the street)**, 673 draw calls. Shots `docs/shots/speed_after_*.png`.
- **Next for speed:** occlusion culling from the buildings' footprints, fewer shadow casters (the chunks' caster copies), LOD for the far buildings.
- Tests: unit 165/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Speed, second part: occlusion culling tried (no gain, not kept); props and parked cars one surface per material

- **What the scene is made of** (`tools/scene_cost.gd`, `--wow-scene-cost`): per kind, the nodes, surfaces (draw calls), triangles and shadow casters. Riyadh:
  - **The city's own meshes:** 507 nodes, 1,087 k triangles, 223 casting shadows.
  - **Parked cars:** 1,608 triangles, **20 surfaces each**, drawn to 160 m with shadows.
  - **Palms:** 1,080 triangles, to 250 m with shadows.
  - **Shop clutter** (crates, jerrycans, air conditioners…): drawn to 30 m only, so cheap.
  - **Grass:** 470 MultiMesh cells of 8 triangles, to 50 m.
- **Occlusion culling** (an occluder per shut building, a block 0.3 m inside its walls):
  - 35.0 / 57.0 / 88.3 fps against 36.3 / 56.7 / 88.7 without it, and the same triangles.
  - The city is drawn in 100 m chunk meshes; occlusion hides whole instances, and a whole chunk is seldom hidden.
  - Not kept. It would need small per-building meshes, which means more draw calls.
- **`MapKit._merge_parts`:** one surface per material and set of arrays. Before, it was one per part. Used for the parked cars and for every prop model merged for a MultiMesh.
  - A parked car: 20 → 7 surfaces. An old crate: 5 → 1. An air conditioner: 2 → 1.
  - The car looks the same (`docs/shots/speed_parked_car_merge_before_after.png`).
  - **This Mac, highest tier:** main street 673 → **507 draw calls**, fps the same (36.3). Turned round 227 → 225; lane 189 → 156.
  - The Mac is held up by the GPU, not by draw calls. On phones draw calls weigh more: to be measured on the owner's phone.
- Tests: unit 165/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Graphics step 3 (buildings), first part: recessed windows

- **The owner's buildings list:**
  - a wall with a Najdi parapet (already there: `_crenellate`);
  - recessed windows;
  - a wooden door;
  - rain spouts (already there in Najdi towns: `_najdi_wood`);
  - air-conditioner units;
  - a little colour and height difference per building;
  - materials with normal and roughness maps (the walls have them).
- **Recessed windows** (`CityMap._window_frame`, `WINDOW_DEPTH` 0.16 m). The window used to be a dark pane with a flat frame 6 cm off the wall. Now:
  - the surround stands out 0.16 m, with its inside faces (the reveals, the head, the sill: darker, in their own shade) and its outside edges;
  - the glass sits back at the wall;
  - the ledge reaches past the surround.
  - The facade meshes cast shadows, so the head throws one into the window.
  - New `_face()` draws a rectangle wound to face a given direction.
- **`tools/look_shot.gd`** has a fourth view, `wall`: 6 m from an open house's door wall.
  - `docs/shots/buildings_windows_before_after.png`: left before, right after; the reveals show on the side windows.
- **Cost, highest tier on this Mac:**
  - main street 34.7 → 33.0 fps (971 k → 1,152 k triangles);
  - turned round 57.0 → 52.3; lane 88.3 → 83.7; the close wall 55.7 → 52.0.
  - Thousands of windows across the district each have 13 faces now, against 5 before.
- Tests: unit 165/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Buildings, second part: wooden doors; the windows' head and sill put right

- **Wooden doors** (the owner's list). The shut houses' door was a flat brown rectangle; the open houses' doorway had a cream strip for a frame.
  - **`_wood_door`:** five upright planks in two tones with dark seams, two cross battens, an iron ring.
  - **`_door_frame`:** jambs standing `DOOR_DEPTH` (0.14 m) out with their inside faces, and over the doorway a lintel beam running 0.3 m past both sides, as Najdi doors have. Also round the open houses' doorways (`_door_leaf`).
  - `DOOR_WOOD` and `DOOR_FRAME` are dark weathered timber.
- **A mistake in yesterday's recessed windows, found while looking at the door:** the window's head, sill and the top and bottom of its surround had their two sizes swapped. Each was a narrow strip standing about 0.4 m out from the wall instead of a 0.16 m-deep strip along it, seen as a dark slab over some windows. Put right (`_face` arguments), and the same in the door's beam.
- **`tools/look_shot.gd`, a fifth view `door`:** 5 m from a shut house's door (the first four-cornered house of 4 m or more, near the street view, whose door wall is free).
- **Shots:** `docs/shots/buildings_doors_before_after.png`. Top: a shut house's door, before | after. Bottom: an open house's doorway, before | after.
- **Cost, highest tier:** main street 33.0 fps (1,157 k triangles); the shut door's view 31.0 → 30.3.
- Tests: unit 165/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Buildings, third part: each house a little different in height and colour

- **"A little colour and height difference per building" (the owner).** OpenStreetMap gives most houses only their floors, so 230 of Riyadh's 289 houses were exactly 7.6 m, every roofline level.
- **`CityMap._vary_heights()`:** once on the map data, before anything is built. Each house gets −0.5 to +0.7 m by its place (`HEIGHT_VARY`), with its floors kept.
  - The same on every machine, and the look, collision, stairs and roof spots all read the same height.
  - Marked `varied`, so it is not done twice.
- **`_building_tint`** widened: warm/cool ±4% → ±7% (red/blue), up to 12% → 20% darker.
- Shot `docs/shots/buildings_height_tint_before_after.png` (top before, bottom after). Rooflines step a little and the colours repeat less; deliberately slight, as asked.
- The air-conditioner units were already on the walls (`_clutter`), drawn within 30 m. Each is about 13 k triangles, so they are left at that range.
- Highest tier: main street 33.0 fps, unchanged.
- Tests: unit 165/0, CITY 258/0 (stairs, roofs and doors with the new heights), NET 67/0, OP 48/0, MATCH 30/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Graphics step 4 (ground), first part: the paving's repeat broken up, sand and stains

- **The owner's ground list:**
  - decals (stains, cracks, sand on the paving);
  - break up the paving's repeat;
  - props (cars, barrels, sandbags, lamp posts) spread over the streets and squares, not in one place.
- **`scenes/maps/ground.gdshader`, through `MapKit.ground()`**, for the ground, the paving and the roads. They were a standard triplanar material repeating every 2-4 m. Now:
  - **Repeat broken up:** the set is sampled twice, the second time turned 37° and 1.37× larger, and a slow noise (some 12 m patches) chooses between them.
  - **Colour:** broad patches 12% darker to 8% lighter, some warmer.
  - **Sand:** in patches and first in the paving's low parts (its joints), from the set's own brightness. Sand smooths the normal map and the shine.
  - **Stains:** small dark blots. Oil-dark on the roads (0.7), damp on the paving (0.35), few on bare ground (0.2).
  - Faces are flat, so the normal map is turned into world space with a fixed frame and needs no tangents.
- **Settings:**
  - paving: sand 0.55, stains 0.35;
  - roads: sand 0.3, stains 0.7;
  - the ground: sand 0.4 where it is paved (none on bare sand), stains 0.2.
- Shot `docs/shots/ground_before_after.png` (top before, bottom after, the main street's paving).
- Highest tier: main street 33.0 → 34.7 fps. No extra cost: the two samples replaced the triplanar's three.
- Tests: unit 165/0, CITY 258/0, NET 67/0, OP 48/0, MATCH 30/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Ground, second part: cover groups over the open squares (sandbags, barriers, crates)

- **"Props over the streets and the squares, not in one place" (the owner).**
  - The fighting area's open squares and yards had only grass.
  - The clutter (crates, barrels…) stands against house walls only. Palms, lamps and parked cars line the wide streets only.
- **`CityMap._square_cover`:** on a grid every `COVER_STEP` (13 m) over the fighting area, about one spot in three by its place, where:
  - nothing is built within `COVER_OPEN` (6 m, eight ways round);
  - it is at least `COVER_OFF_STREET` (4 m) from every street's line (the bots' routes);
  - it is clear of doorways, cars, other props and the no-combat buildings.
- **One of three groups** (`COVER_GROUPS`):
  - a sandbag wall (12 bags in four staggered rows) with a barrel;
  - two concrete barriers with a barrel behind;
  - two crates, one on the other, with a barrel.
- **Solid** (a box per piece, on the server too), so cover is the same for everyone. Built the same on every machine. Spawns keep off them (`_props_grid`).
- **Counts:** Riyadh 116 groups, Jeddah 98, Amman 37, Cairo 36, Damascus 19, Deira 8. The dense old towns have few open squares.
- **Drawn further than the wall clutter** (`COVER_FAR` 70 / 100 / 140 / 160 m by tier, shadows from Medium): cover in the open has to be seen to be used.
- **Two heavy models replaced with our own:**
  - Poly Haven's concrete barrier is 61 k triangles. `_jersey_mesh()` is 16: a sloped block with a red and white band.
  - The cement sack (844 triangles, a maker's print on it) became `_sandbag_mesh()`: a burlap pillow of 36 triangles in Poly Haven's hessian, khaki.
  - The military crate (10 k) became a lighter wooden crate.
- **`cover_spots`** lists where they stand. `tools/look_shot.gd` has a sixth view, `cover`: 5 m from the group nearest the street view.
- **Shot `docs/shots/cover_groups_before_after.png`:** the square before, after, and the sandbag wall close up.
- **Highest tier:** main street 34.7 → 33.0 fps (1,157 k → 1,449 k triangles); the other views the same.
- Tests: unit 165/0, CITY 258/0, BOT 9/0, CP 11/0, OP 48/0, NET 67/0, MATCH 30/0, FIRE MODE 11/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — Graphics step 5 (screen): the minimap drawn from the owner's match maps

- **"The minimap from the match maps (woww_match_maps.zip), not the beige" (the owner).**
- **Nine pictures** in `assets/ui/match_maps/`, under the game's district names: riyadh, riyadh_olaya, jeddah, jeddah_hamra, cairo, cairo_downtown, damascus, dubai, abudhabi. 14.6 MB, imported lossless.
- **Where the map lies in each picture.** It sits in a frame inside the 2048 px picture, with a title, A-J / 1-10 grid letters, a north arrow and a scale. Its README's bounds are the inner rectangle's.
  - Found from the frame line (scratchpad `mmtools/frame.py`, a run of pale pixels down a column and along a row).
  - Checked against the bounds: Riyadh's rectangle is 1891 x 1691 px, a ratio of 1.118. The bounds in metres give 1.119. Damascus: 1.678 against 1.679.
- **`CityMap.MATCH_MAPS` and `match_map()`:** per district, the picture, its bounds (degrees), the map's rectangle in it (pixels), and the bounds the district was imported with. From those, the picture's rectangle in the world's metres, by the importer's own frame.
- **`HudMinimap._make_from_picture`** (worker thread): the imaged area cut from the picture and scaled to it, with the ground colour where the picture does not reach. Without a picture (Amman, Deira, the old town, the range), the heights as before.
- **Alignment checked:** the old minimap's building outlines laid over the new one in red (`docs/shots/minimap_alignment_check.png`). They fall between the picture's streets, and the four-towered fort sits on its square.
- **North up, as on PUBG's map, when the image is a match map:** its names are written on it and turned with the view they lay sideways. The player's arrow turns instead, and has a dark edge so it shows on the pale streets and names.
- **The credit its licence asks for, "Map data © OpenStreetMap contributors"**, on the whole map (as his README gives it, not translated). Also in CREDITS.md and docs/ASSETS.md.
- **Bounds that differ, for the owner to know:**
  - Cairo (Al-Muizz): the picture's north edge is 30.054, the district's 30.0545. A strip of about 55 m at the top shows the ground colour.
  - The other picture bounds are equal to the district's or wider.
  - Amman and Deira have no picture.
- **Shots:**
  - `docs/shots/minimap_match_map_before_after.png`: the whole map, before | after;
  - `docs/shots/minimap_corner_before_after.png`: the corner minimap, before, then after in three places.
- `tools/look_shot.gd` saves the whole map open too (`look_<name>_map.png`).
- Tests: unit 165/0, CITY 258/0, NET 67/0, OP 48/0, MATCH 30/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — The rifle's sight: a round tube red dot at the hip and aimed

- **The owner: "the weapon's look, the scope's look" against his Call of Duty pictures.** A new `tools/scope_shot.gd` (`--wow-scope-shots`) shows the assault rifle and the marksman rifle at the hip and aimed, down Riyadh's main street.
- **Before:**
  - At the hip, the model's holographic sight.
  - Aimed, ours: a box hood of flat plates with grey glass, swapped in because the model's lens is opaque. It read as a crude square in the middle of the screen.
  - The model's glass is painted in the same texture as its body (eight parts sharing one material), so it cannot be cleared on its own.
- **Now `Viewmodel.build_tube_sight`**, shown at the hip and aimed alike, so the rifle looks the same both ways:
  - a round anodised tube (`TUBE_R` 25 mm, 60 mm long) with a dark matte inside, which rings the view when aimed as a real one does;
  - a wider lens hood at the front and a ring at the back;
  - elevation and windage turrets;
  - a mount and clamp down to the rail;
  - faintly blue glass, and the red dot with its ring.
  - `_tube()` builds the tube's faces. The old box sight (`build_red_dot`) is kept but no longer used.
- Shot `docs/shots/rifle_sight_before_after.png`: top at the hip, bottom aimed; left before, right after.
- **Next for the weapon:** at the hip it sits small at the screen's edge with barely one hand showing; in his pictures the weapon is large at the bottom with both hands and the sleeves. Also the marksman's scope view, a plain black mask with a thin cross.
- Tests: unit 165/0, FIRE MODE 11/0, MOVEMENT 31/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, BOT 9/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — The weapon larger in the hands, higher and nearer the middle, as in the owner's pictures

- **At the hip the rifle sat small at the screen's lower right edge**, most of it under the screen's bottom, with barely one hand showing. In the owner's Call of Duty pictures the weapon is large: its sight about half way down the screen and 70% across. Ours was at 92% down and 87% across.
- **`NetPlayer.VIEWMODEL_FOV` 75° → 64°:** the weapon in the hands is drawn as at a narrower view, about 1.25 times larger. The world's own view is unchanged.
- **`Viewmodel.HIP_OFFSET` (0.17, −0.155, −0.11) → (0.12, −0.095, −0.08):** higher, nearer the middle, a little closer.
- **`HIP_ROT`** turned and canted a little more (0.14 → 0.19, 0.08 → 0.1), so more of its side and the hands show.
- **The tube sight 50 → 46 mm** (`TUBE_R` 0.023): at the new size it read as a black blob.
- Shot `docs/shots/weapon_hip_before_after.png` (left before, right after): the assault rifle at the hip, the marksman rifle at the hip, the rifle aimed.
- Tests: unit 165/0, FIRE MODE 11/0, MOVEMENT 31/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, BOT 9/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — The marksman's scope view: a metal rim, tinted glass, a reflection, a lit centre

- **Before:** a black mask round a circle, with a thin cross and mil dots (`RangeHud._draw_scope`).
- **Now:**
  - the tube's rim round the lens in dark metal, with its upper edge catching the light;
  - the glass faintly cool-tinted, with a soft reflection at its upper left and a thin blue fringe at its edge, inside the shade there was already;
  - a small lit red dot at the centre, black-edged.
- The view through it stays clear: the tint is 6%, the reflections 5-7%.
- Shot `docs/shots/sniper_scope_before_after.png` (left before, right after).
- Tests: unit 165/0, FIRE MODE 11/0, MOVEMENT 31/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, BOT 9/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 29 — How to play: a tutorial for a new player in the lobby

- **The owner:**
  - a tutorial screen for a new player;
  - the keys' help line in a match for its first minute only (done earlier today), and the rest in the tutorial.
- **`ui/tutorial_panel.gd` (`TutorialPanel`):** six pages over the lobby, each with one of the owner's realistic icons, a title, and two or three lines. The text is the phone's buttons or the keys, as the device has them (`TouchControls.wanted()`). The pages:
  1. move and look;
  2. shoot and aim;
  3. reload and change weapons (equip time, grenades);
  4. cover (crouch, prone, lean, jump; sandbags and cars);
  5. health and gear (bandages, pick-ups, the bag, doors);
  6. the map and the team (blue and red marks, the circle, scores).
- **Controls:** page dots, Skip, Back, and Next ("Let's go" on the last).
  - Signals `started` and `finished(skipped)`, for the analytics events the owner listed (tutorial_start, tutorial_complete, tutorial_skip) when they come.
- **Shown once by itself** the first time the lobby opens (`Settings.tutorial_done`, saved under [tutorial]). Not during the autoplay test or the menu showcase. After that, from the lobby's new "How to play" button, by Settings.
- **The key bindings in the text** are the game's own (`core/input_setup.gd`): W A S D, Shift run, Alt walk, mouse fire/aim, R, 1/2 and the wheel, G (hold to cook), C, Z, Q/E, Space, H bandage, F, I bag, M map, Tab.
  - The phone's: the stick pushed fully up runs (`TouchControls`), and the heal, bag and map buttons.
- **Arabic text with key letters in it:**
  - The label is set right to left: a line starting with "W A S D" or "R" was laid out left to right, its sentences out of order.
  - A space after "و" before a key's letter ("و Alt").
- **`tools/tutorial_shot.gd` (`--wow-tutorial-shots`):** each page photographed, then "Let's go" pressed. The run: 6 pages, ended "completed", `tutorial_done` true. The Mac's settings file was put back after (MD5).
- Shot `docs/shots/tutorial_pages.png`: Arabic on a phone (move, cover), Arabic with keys (weapons), English with keys (the map).
- Tests: unit 165/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Loading tips: 7 → 23

- **The owner: more loading tips.** Sixteen more (`scenes/boot/loading.gd` `TIPS`, `tip.*` in `localization/strings.csv`), each about something in the game as it is, its numbers checked in the code:
  - cover (sandbags, barriers, parked cars stop bullets); the circle; the flash (it blinds whoever looks at it: `flash_strength_at` weighs the facing); cooking a grenade;
  - healing behind cover; the weapons' draw time; head shots ×2 (`headshot_multiplier`); prone steadier than crouching (`WeaponSim.spread`);
  - gunfire shows on the enemy's map; open houses and their stairs to the roof; no fighting in mosques, schools, hospitals and embassies;
  - cars and passengers; the bag; vests and helmets; the spy plane (3 kills, 20 s: `UAV_STREAK`, `UAV_TIME`); the map's grid (in most cities: the match maps).
- **Checked:** all 23 tips have English and Arabic (`TranslationServer.translate` on each, 0 missing).
- Shot `docs/shots/loading_tips.png`: two of the new tips on the loading screen. The third shot is the lobby after loading, with How to play showing, as on a first run.
- Tests: unit 165/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Quaternius's animations on the soldiers: a real crouch walk (and three clips made for next)

- **The owner's download:** Quaternius's Universal Animation Libraries 1 and 2 (CC0), "retarget to NIMR". Library 1 (Rigify `DEF-*` bones, 46 clips) has a crouch walk, crouch idle, sitting, driving, rolls, hits. Library 2 (Unreal-style bones, 43 clips) has the slide, a 1 m climb, an overhand throw, eating and drinking.
- **The way in:**
  - The soldiers move a hidden Rocketbox body (Bip01 bones), and `RigCopy` poses NIMR (CC_Base bones) like it.
  - `RigCopy.setup` now takes any pair of rigs (`map`, `aim`, `hips`, `legs`, and `follow` false for copying on call). Rocketbox → NIMR is unchanged (the defaults).
- **`tools/bake_ual.gd`:**
  - Reads the library's glb from where it was unpacked (`GLTFDocument`; not imported into the game, so it adds nothing to the APK).
  - Each frame, at 30 a second, poses its rig by the clip and copies the pose onto a Rocketbox body (Library 1 → Bip01 table, rests lined up by their bones' directions).
  - Records the Bip01 bones' turns and the pelvis's place, and saves a clip for the soldiers' skeleton in `assets/characters/animations/ual/`.
  - Its "speed" meta is the ground speed its feet step at, from the foot's sweep fore and aft of the pelvis.
- **Made:**
  - `crouch_walk` (Crouch_Fwd_Loop, 2.0 s, 0.75 m/s);
  - `crouch_idle`, `sit_idle`, `drive`: made for next (passengers and drivers seated in the car), not yet used.
  - About 80-130 KB each. Checked on the Rocketbox body (`tools/anim_preview.gd`, `docs/shots/ual_baked_clips.png`).
- **`SoldierModel`:**
  - Crouched and moving now plays the crouch walk (`UAL`), its pace the ground speed over its own (0.6-2.2×).
  - It used to be the walk with the body lowered by `CrouchStep` and the knees bent by leg IK. That stays as the fallback when the clip is missing.
  - Crouched and still: the Rocketbox crouch as before.
- **`tools/crouch_preview.gd`:** NIMR, armed, crouch-walking at 1.4 m/s, from the side at four moments. `docs/shots/crouch_walk_before_after.png`:
  - top before: upright, lowered, the legs bent as if kneeling and running;
  - bottom after: bent forward behind the rifle, stepping.
- **Found, not changed in this step: the crouched head's hit box is higher than the head drawn.**
  - Hit box: `Hitscan.HEAD_CROUCH` 1.14 m, over the feet.
  - Head drawn: crouched still, NIMR's head at 0.90 m and 0.34 m ahead. This was so before today; the crouch walk now matches it (0.90 m, 0.31 m ahead; it was 1.23 m).
  - To be put right next, with its own test (the server's rules).
- Tests: unit 165/0, MOVEMENT 31/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — The crouched head's hit box where the head is drawn

- **Found in the last step.** Crouched, NIMR's head is drawn 0.90 m up (its bone) and 0.31-0.34 m ahead of the feet, still or walking. The hit box's head was a sphere 1.14 m up, straight over the feet: a shot at the head one saw went under it, or through the gap ahead of the chest.
- **`Hitscan`:**
  - `HEAD_CROUCH` 1.14 → 1.0 m (the head's middle about 0.1 m over its bone);
  - new `HEAD_CROUCH_AHEAD` 0.25 m, along the way the player faces (`hit_pose`'s yaw), the same on the server for everyone.
  - Standing and prone are unchanged.
- **New unit checks (`test_weapon.test_hitboxes`):**
  - crouched, a shot at the drawn head (1.0 m, ahead) is a head shot;
  - nothing at 1.25 m over the feet, where the head was;
  - crouched facing −X, the head is ahead that way.
- **The bots aim at the chest** (eye height − 0.3 m), not at the head: unchanged.
- **Left as it was:** their cover test's crouched-head height `BotBrain.HIDDEN_HEIGHT` (1.05 m). It was already below the old head's top (1.27 m); the new head's top is 1.13 m, nearer to it.
- Tests: unit 165/0 (three new hit-box checks), FIRE MODE 11/0, MOVEMENT 31/0, BOT 9/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Riders seen in the car: the driver at the wheel, passengers seated, through clear glass

- **Before:**
  - a player in a car was not drawn at all (`_visual` hidden with `in_vehicle`), so the car drove itself;
  - the glass was opaque, near black.
- **`CarModel.build(..., clear_glass)`:** tinted see-through glass (alpha 0.38) for the cars that are driven (`Vehicle.dress`). The parked cars, always empty, keep the dark opaque glass, drawn without transparency.
- **`SoldierModel.set_seated(clip)`** ("drive", "sit", or "" out again):
  - puts the weapon away and lets its IK go;
  - stops the animation tree and plays the clip.
  - Both clips come from Quaternius's library, baked in the last step: `drive` (Driving_Loop, the hands forward on the wheel) and `sit` (Sitting_Idle_Loop).
- **`NetPlayer`:**
  - a rider is drawn in their seat, facing the way the car does, lowered by `SEAT_DROP` (0.72 m) so the pelvis is on the seat and the head under the roof (at 0.5 m the helmets stood through it);
  - the driver's seat (`seat` 0, sent to every machine) drives, the others sit;
  - the local player is drawn too (the car is always watched from behind), their model made if they had none.
- **`tools/ride_shot.gd` (`--wow-ride-shots`):** the local player gets in as the driver and a bot beside them, then shots from the driving camera and from the side. `docs/shots/riders_in_car.png`.
- Tests: unit 165/0, NET 67/0 (cars and passengers), OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 31/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Sliding seen from outside: Quaternius's slide (library 2 baked too)

- **Before:** a player sliding from a sprint was drawn as the crouch, which now means the crouch walk run at its fastest: legs stepping quickly, not a slide.
- **`tools/bake_ual.gd` reads library 2 too.** Its Unreal-style bones (`pelvis`, `spine_01`, `thigh_l`, `upperarm_l`, `index_01_l`…) are found by the tool and mapped with their own table (`MAP_UE`, `AIM_UE`).
- **Baked:**
  - `slide` (Slide_Loop: on the back, feet forward);
  - `throw` (OverhandThrow);
  - `consume` (Consume).
  - The last two are made for next (the grenade throw and the bandage seen from outside); not yet used.
  - Checked on the Rocketbox body: `docs/shots/ual2_baked_clips.png`.
- **`SoldierModel`:**
  - the slide clip over everything else (the tree's last blend), by `slide` (0..1), which `NetPlayer` eases in and out at ×8 a second while `slide_left` > 0 (sent to every machine);
  - the rifle's pivot comes down to 0.62 m with it, to the chest of a body lying back.
- **Shot** `docs/shots/slide_before_after.png` (`tools/crouch_preview.gd ... 5.0 slide`): top before, crouch-walking at speed; bottom after, sliding on the back with the rifle forward.
- **Not changed:** the hit box while sliding is the crouched one (head 1.0 m) for the slide's 0.5 s. The body drawn is lower (head about 0.6 m). To be lined up later, with a test, as the crouch was.
- Tests: unit 165/0, MOVEMENT 31/0, NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Sliding has its own hit box, where the slide is drawn

- **The gap left in the last step:** sliding was hit as a crouch (the head 1.0 m up, ahead of the feet), while the body is drawn lying back.
- **Measured on NIMR sliding:** head bone 0.61 m up and 0.31 m behind the player's place; hips 0.12 m up; feet up to 0.85 m ahead.
- **`FpsMovement.SLIDE` (3):** a stance for the hit boxes only. The movement is still the crouch's slide.
  - `NetPlayer.stance()` gives it while `slide_left` > 0.
  - It goes into the lag-compensation history and the snapshot. `set_stance` takes it as crouched, so the other machines still draw the body low.
- **`Hitscan`:** `SLIDE_HEAD` (0.68 m up, 0.3 m behind), the body a capsule from `SLIDE_BODY_FEET` (0.15 m up, 0.72 m ahead) to `SLIDE_BODY_BACK` (0.36 m up, 0.12 m behind), prone's radius, all turned by the facing.
- **New checks:**
  - unit (`test_weapon.test_hitboxes`): a shot at the drawn head is a head shot; the legs ahead are hit as the body; nothing where a crouched head would be;
  - MOVEMENT: a slide has its own stance; a snapshot carries it and the copy is drawn crouched, not standing.
- Tests: unit 165/0 (three new slide checks), NET 67/0, OP 48/0, MATCH 30/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 33/0 (two new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay keyboard PASS. Autoplay with --wow-touch: one run FAIL ("player moved 4.7 m", needs 6) while the owner's 1 GB push was uploading and loading the Mac; run again alone twice, PASS both (11.9 m).

### Oct 30 — On main from here (the owner's division of the work); voice chat, step 1: the codec and the routing

- **The work is divided** (`docs/HANDOFF_GRAPHICS.md`, "Who does what"):
  - A second Claude, in the cloud, owns the look on the branch `graphics-pass`: light, sky, buildings, materials, ground, street props, drawing speed, the HUD and the minimap.
  - This side owns the rest, on `main`.
  - `main` was fast-forwarded to `stage-12-graphics` (310 commits, no conflict). The full tests passed on it, and it was pushed: `d68b013` on GitHub, with the handoff, 3,215 LFS files (976 MB at the tip).
- **Voice chat (the owner: talk to the team and to everyone by voice), step 1: `core/net/voice_codec.gd` (`VoiceCodec`)**, plain code for the server and the tests:
  - **Sound:** the microphone brought down to 8 kHz mono (`downsample`, a box filter, carrying the fraction between chunks) and coded in G.711 mu-law, a byte a sample: 8 KB/s a speaker, no library on any of the four platforms. Packets of `FRAME` (320 samples, 40 ms).
  - **Routing (`route`):** the server decides who hears a packet.
    - `TEAM`: the sender's team only. With no teams (free-for-all) it reaches nobody. A bad channel counts as team.
    - `ALL`: everyone but the sender.
    - Those who muted the sender are left out.
    - `valid_packet` drops empty or over-long packets (no flooding).
- **`tests/unit/test_voice.gd`, 5 tests:**
  - mu-law round trip within 4% (sign kept);
  - a 440 Hz tone at 48 kHz → 8 kHz → coded → decoded keeps its pitch (88 zero crossings in 0.1 s) and its loudness (peak 0.5-0.65);
  - chunks downsample as one stream;
  - routing by team, everyone, no teams, a stranger, mutes;
  - packet sizes.
- **Next:**
  - step 2, the server's relay over the network, with a net test: a teammate hears, an enemy does not;
  - step 3, the microphone. Android needs RECORD_AUDIO; the Mac would ask the owner for permission, so not without him.
  - step 4, the buttons on the screen. The HUD is the other side's now, so the owner is asked first.
- Tests: unit 170/0.

### Oct 30 — Voice chat, step 2: the server's relay over the network, playback, mutes

- **`Range` (the network part):**
  - `send_voice(channel, bytes)`: a client sends up its packet; a host handles its own.
  - `_server_voice` checks it (`VoiceCodec.valid_packet`, at most `VOICE_PER_SECOND` (30) packets a second from each sender). Then it passes it down to each peer `VoiceCodec.route` names, the teams taken from the match (`tdm.team_of`), people only (bots have no ears).
    - The sender is the server's stamp, not the client's word.
  - `set_voice_muted(peer, on)`: a player stops hearing another, kept on the server.
  - `voice_received(sender, channel, bytes)` is emitted on the hearing machine.
- **`scenes/range/voice.gd` (`Voice`)**, on every client:
  - one `AudioStreamGenerator` stream per speaker at 8 kHz (0.4 s buffer), so two people talking at once are both heard;
  - a speaker quiet for 5 s gives their stream back;
  - `talking` holds who spoke last and when, for the screen.
- **A `Voice` bus** (`AudioSetup.VOICE`), untouched by the room's reverb. `test_audio` now expects 6 buses.
- **New network checks (NET, real ENet sockets):**
  - "to everyone": B hears A, with A's id as the server stamped it;
  - B plays it on a stream of its own;
  - "to the team" with no teams: nobody;
  - B muted A: nothing;
  - a flood of 100 packets: 30 pass in the second;
  - an over-long packet: dropped.
- **New match checks (MATCH, two teams):** "to the team" does not reach the other team; "to everyone" does.
- **Not yet:**
  - the microphone (step 3): Android needs RECORD_AUDIO; on the Mac it would ask the owner for permission;
  - the buttons (step 4): the HUD is the other side's; the owner to be asked.
- Tests: unit 170/0, NET 73/0 (six new voice checks), OP 48/0, MATCH 32/0 (two new), CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Recoil: each weapon kicks in its own pattern, the same every burst

- **Toward Call of Duty's gunplay:** a player learns a weapon's kick and pulls against it.
- **Before:** each shot's side kick was random (`randf_range(-1, 1) * recoil_side`) plus a steady drift (`recoil_side_bias`). A long burst went its own way each time and was carried to the side limit (4°).
- **`WeaponSim.pattern_side(data, burst)`:**
  - the first `PATTERN_STRAIGHT` (3) shots go straight up;
  - then a swing to one side and back over about 18 shots;
  - its side, width and pace come from the weapon's id: each weapon its own, the same on the server and every client.
  - A shot's side kick is now the pattern plus `PATTERN_JITTER` (25%) of randomness. The steady drift is dropped: the pattern takes its place.
- **Shown:** `docs/shots/recoil_pattern_before_after.png`, the assault rifle, three held bursts of 30, side across and up upward.
  - Before: three paths drifting apart to the side limit.
  - After: straight up, a swing aside and back, the three nearly on top of each other.
  - Made with `tools/recoil_trace.gd` and `tools/plot_recoil.py`.
- **New unit check `test_weapon.test_recoil_has_a_pattern`:**
  - the first shots straight up;
  - then aside past 0.6 and back past the middle;
  - the same each burst, each weapon its own;
  - two bursts of 12 end within the jitter of each other.
- Tests: unit 171/0 (one new), FIRE MODE 11/0, BOT 9/0, NET 73/0, OP 48/0, MATCH 32/0, CITY 258/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS. DOM 6/7 once (the known flaky "enemy bots take a flag on their own"); run again alone three times: 7/0 each.

### Oct 30 — Sounds behind walls come muffled

- **Toward PUBG's and Call of Duty's sound:** a shot or a footstep behind a wall comes through muffled, so one knows it is behind the wall and not in the open. Before, it sounded the same as one in the open, only its direction and distance told.
- **A `Muffled` audio bus** (`AudioSetup.MUFFLED`): a low-pass at 900 Hz (`MUFFLED_CUTOFF`), 7 dB down (`MUFFLED_DB`), then into SFX, so the room's reverb still applies.
- **`RangeFx.occluded(space, ear, at)`:** a ray from the listener to the sound, its source taken 0.4 m up, on layer 1 (buildings, walls, cars; not people). Within 1 m, never.
- **`_through_walls`:** each 3D gunshot, impact and footstep goes through Muffled when occluded, else SFX. `played["muffled"]` counts them.
- **Live (`tools/wall_sound_check.gd`, `--wow-wall-sound-check`), Riyadh's main street:**
  - a shot and a step in the open 23 m ahead: SFX;
  - behind the first building the view meets (50 m): Muffled.
- `test_audio`: 7 buses; the muffled one is a low-pass into SFX.
- Tests: unit 171/0, NET 73/0, OP 48/0, MATCH 32/0, CITY 258/0, FIRE MODE 11/0, BOT 9/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Bots play as a team: one that sees an enemy tells its teammates

- **Before:** the bots heard shots, took cover and peeked, threw grenades at a player hiding, ran from grenades and searched the last place they saw someone. But each fought alone: one in a fight told nobody.
- **`BotBrain`:**
  - `report_due()`: a bot fighting an enemy it can see reports at most every `REPORT_EVERY` (2 s).
  - `hear_report(at)`: a bot not already fighting, alive, within `REPORT_RANGE` (60 m) goes to see (investigate), as it would to a shot heard there.
- **`Range._bot_report`** (server, each bot tick): the report goes to the other bots on its team (`tdm.enemies`); none without teams. `bot_reports` counts the teammates who went.
- **New checks:**
  - BOT: a report 30 m off sends the bot to see; one beyond 60 m does not.
  - MATCH, 4 v 4: a bot's report sends its teammate to see; the other team's bots are not told. This test takes the bots' brains away earlier to keep them still, so the check gives three bots brains of their own for it, then takes them away again.
- Tests: unit 171/0, BOT 11/0 (two new), MATCH 34/0 (two new), NET 73/0, OP 48/0, CITY 258/0, FIRE MODE 11/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Battle royale: grenades found as loot

- **F8 (the exit leak) re-checked:** fixed since Oct 23. A Riyadh match quit with no leak lines today. The loop's list being done, the work follows the owner's "better than PUBG and Call of Duty" plan (PROGRESS, Oct 30).
- **Before:** a combat operation's loot was vests, helmets, first-aid kits, bandages, ammunition and guns. The three grenades (frag, smoke, flash) were only carried from the start, never found.
- **`Range`:**
  - `KIND_FRAG`, `KIND_SMOKE`, `KIND_FLASH` (`THROWABLE_KINDS`), in `ITEM_KINDS`;
  - about 12 places in a hundred hold one (`_place_loot`: 5 frag, 3.5 smoke, 3.5 flash);
  - walked over, one more of its kind, up to `Loadout.MAX_GRENADES` (4), `MAX_SMOKES` (3), `MAX_FLASHES` (3). At the limit it stays on the ground;
  - on the ground, the grenade model the hands throw (`GrenadeModel.build_kind`), lying on its side;
  - its name through `pickup_name_key` (`item.frag`, `item.smoke`, `item.flash`; English and Arabic), so the screen's prompts and nearby list (the other side's files) show it with no change there.
- **New OP checks:** each of the three lying underfoot is taken (the count 0 → 1); with the limit carried it stays.
- Shot `docs/shots/loot_grenades.png` (`tools/loot_shot.gd`): frag, smoke, flash and a bandage roll on the range's ground.
- Tests: unit 171/0, OP 54/0 (six new), NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 11/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Voice chat step 3: the talking side (push to talk), the microphone still off

- **Before:** voice packets could be sent, routed by team and played (steps 1-2), but nothing produced them.
- **`VoiceMic`** (`scenes/range/voice_mic.gd`, made by `Range` beside `Voice` when not server-only):
  - held Y talks to the team, held U to everyone (`voice_team`, `voice_all`; `touch_talk(ch)` for a phone button later);
  - reads the microphone through a capture effect on a new muted **Mic** bus (`AudioSetup.MIC`: one does not hear oneself);
  - mono, down to 8 kHz with the carried downsampler, cut into 320-sample (40 ms) packets, handed to `Range.send_voice`.
- **The microphone is not opened** unless `Settings.voice_mic` is on (saved as `[voice] mic`, off by default). Opening it asks the device for leave (a dialog on the Mac, RECORD_AUDIO on Android), which waits for the owner's say-so. Also still off, for the same reason:
  - `audio/driver/enable_input` in `project.godot`;
  - RECORD_AUDIO in the Android export preset;
  - the microphone line on the Mac and iPhone (NSMicrophoneUsageDescription).
- **Not done here:** the screen's talk buttons and the settings switch (the HUD is the other side's; asked of the owner first).
- **Checks:**
  - unit `test_mic_packets`: a generated 300 Hz tone at 48 kHz, fed in ten chunks, makes no packet while not talking, 25 full team packets in a second while talking, none after letting go;
  - `test_audio`: 8 buses, the Mic bus muted with its capture effect.
- No before/after shot: nothing on the screen changes.
- Tests: unit 172/0 (the mic test new), OP 54/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 11/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Voice chat: the microphone turned on (the owner: «افتحه»)

- **Turned on:**
  - `project.godot`: `audio/driver/enable_input=true`;
  - `export_presets.cfg`: `permissions/record_audio=true` in both Android presets (VoiceMic asks for it at runtime the first time). That file is kept out of git (`.gitignore`: it can hold signing passwords), so this lives on the Mac that builds the APK;
  - settings panel: a "Voice chat microphone (hold Y: team, U: everyone)" switch (`settings.voice_mic`, English and Arabic). Off by default, as PUBG's; the player turns it on, and the device asks for leave the first time they talk.
- The Mac and iPhone have no export presets yet. Their NSMicrophoneUsageDescription goes in when those presets are made.
- **Checked for real on this Mac** with `tools/mic_check.gd` (the same muted bus and capture effect, the same downsampling):
  - 8 s: 380,416 frames, rms 0.0010, peak 0.013, 215 packets;
  - 20 s: 907,776 frames, rms 0.0007, peak 0.014, 514 packets (20.6 s of voice).
  - The steady rate between the two runs is 43,947 frames a second, the 44,100 Hz mix rate; the extra in each run is about 0.6 s gathered while starting. The voice is not pitched wrong.
  - The levels are a quiet room's: no one spoke during the runs, so speech itself was not measured.
- **Not yet:** the phone's talk buttons on the screen (the HUD is the other side's files).
- Tests after turning it on: unit 172/0, OP 54/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 11/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Healing seen from outside (third person)

- **Before:** a player using a bandage or a first-aid kit looked to everyone else as if they still held the weapon up.
- **`SoldierModel`:** a "heal" arm move (`set_action`, `ACTION_HANDS`):
  - the weapon let down muzzle-first as for a climb;
  - the left forearm across the chest;
  - the right hand winding round it (`HEAL_WIND` 6 cm, `HEAL_WIND_RATE` 1.6 turns a second).
- **`NetPlayer._arm_action`:** "heal" while `loadout.heal_left > 0`. It comes in over the first quarter second and goes out over the last. Healing time and kind were already in every snapshot, so there is no network change.
- **Shot:** `docs/shots/heal_pose_before_after.png` (`tools/action_preview.gd <out> <action>`): above, healing before (the rifle up); below, after.
- **New OP checks:** the server's body shows "heal" as the kit is begun, fully (1.00) half a second in.
- Tests: unit 172/0, OP 56/0 (two new), NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 11/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Cloud side: the Unreal Engine 5 client started (`unreal/`, branch `unreal-start`)

- **The owner:** start Unreal 5 for real, aiming at S.T.A.L.K.E.R. 2's look and movement. No machine in hand runs Unreal (the Mac is Intel, refused; the cloud session has no GPU): see `docs/UNREAL_SETUP.md` (the Mac side, branch `unreal-prep`).
- **Done here:**
  - the game rules in standard C++, no Unreal types (`unreal/Source/WorldOfWarriors/Rules/WowRules.h/.cpp`): attributes and point-buy, names (Arabic and Latin, UTF-8, letters not bytes), XP and levels, training with diminishing returns and the daily soft limit, aging and wisdom, needs (food, water by hour, sleep, eating, flask), health drain and healing, injury, stamina and fatigue, carry load, surfaces and slopes, deterministic wind. Same numbers as `core/` and CLAUDE.md section 4;
  - `unreal/RulesTests/`: the Godot tests test_progression, test_rules (names, point-buy, vitals, carry), test_needs and test_environment (wind, surfaces, slopes, strain) ported check for check;
  - the project: `WorldOfWarriors.uproject` (engine 5.7), the game module, game / editor / dedicated server targets, Unreal Automation tests of the headline numbers;
  - `Config/`: Lumen GI and reflections with hardware ray tracing where the GPU has it, Nanite, virtual shadow maps, TSR, DirectX 12 SM6; the mobile renderer for phones; Android SDK 26-35 arm64 Vulkan; Arabic and English cultures; Enhanced Input.
- **Test results:** `wow_rules_tests` (g++ 13.3, `-Wall -Wextra -Wshadow -Wconversion -Werror`): "23 tests, 159 checks, 0 failed". The same under AddressSanitizer + UndefinedBehaviorSanitizer: 0 failed. clang `-fsyntax-only` with `-Wsign-conversion -Werror`: clean.
- **Not verified:** nothing has been compiled by Unreal's build tool or opened in the editor (no machine); the Automation tests and the config are untested.
- **For the owner:** a Windows PC with an RTX-class GPU or a cloud GPU machine (`docs/UNREAL_SETUP.md`), then open `unreal/WorldOfWarriors.uproject`. The Android package id `com.worldofwarriors.game` is a placeholder: pick the real one before publishing.
- **Next:** the Unreal adapters (data asset for the balance numbers, data tables), then the first playable slice: first-person character, server-authoritative movement with prediction, one weapon, a Lumen-lit test map, frame rate measured on the target GPU.

### Oct 30 — Cloud side: Unreal rules, step 1: combat and movement (`unreal/`, branch `unreal-start`)

- **Ported to standard C++** (`unreal/Source/WorldOfWarriors/Rules/WowCombat.h/.cpp`, `WowMath.h`):
  - the input frame and its server-side cleaning;
  - movement (wish speed, acceleration, jump, sprint rules, slide, lean, vault / climb heights);
  - weapon data with the four built-in weapons;
  - the weapon simulation: fire rate, semi / automatic, magazine and reload (shell by shell for the shotgun), ADS, spread, bloom, recoil with a per-weapon pattern;
  - hit geometry for standing, crouched, prone and sliding bodies; the lag-compensation pose history;
  - grenades (flight, bounce, roll, fuse, blast, the throw solver);
  - armour (vest -35% and wear, helmet);
  - the loadout: slots, equip time, grenade cooking, smoke and stun counts, bandages and kits, picking up and dropping.
- **Random numbers:** SplitMix64 seeded from (player, input, shot), the same on every machine. The tests pin its first value, so a change that would split server from client fails. Shot directions therefore differ from Godot's (Godot's generator), not the rules.
- **Tests:** `unreal/RulesTests/combat_tests.cpp` ports test_weapon.gd and test_net.gd check for check. Godot-only parts are left out (the payload arrays, the stun grenade's screen white). `unreal/RulesTests/run.sh` builds three ways:
  - g++ 13 `-Werror`: "56 tests, 335 checks, 0 failed";
  - clang `-Wsign-conversion -Werror`: same;
  - ASan + UBSan: same.
- **Not verified:** Unreal's own compiler (no machine).

### Oct 30 — Cloud side: Unreal rules, step 2: matches

- **Ported** (`unreal/Source/WorldOfWarriors/Rules/WowMatch.h/.cpp`): the team match (teams filled with bots, scoring, friendly fire, phases, score / time limit, restart, match XP), the combat operation's shrinking circle (seeded, nested circles, damage outside), Domination and Hardpoint.
- **Tests:** `unreal/RulesTests/match_tests.cpp` (test_tdm, test_zone, test_domination, test_hardpoint). All three builds: "69 tests, 401 checks, 0 failed".

### Oct 30 — Cloud side: Unreal rules, step 3: the economy ledger (CLAUDE.md rule 4)

- **New** (`unreal/Source/WorldOfWarriors/Rules/WowEconomy.h/.cpp`): every reward, purchase, sale, trade, loot pickup, drop and death penalty is one transaction with a unique id, applied all-or-nothing:
  - an id applied twice changes nothing and returns the first outcome; deterministic event ids (`mission:<char>:<mission>`) so a replay cannot pay twice;
  - no account below zero money or items; money in whole units with a limit (no overflow); stacks limited;
  - loot moves from the container's account to the player's in one step: never lost, never doubled;
  - trades swap both sides or nothing; the Life-mode death penalty (20%) is worked out once and recorded;
  - builders refuse negative counts and prices (a "purchase of -5" would be a sale at the buyer's price); a reward can only give;
  - an audit log of every attempt, the refused ones too.
- **A refused transaction is not remembered as done:** the same request can go through later (once), e.g. when the money arrives.
- **Tests:** `unreal/RulesTests/economy_tests.cpp`. One randomized run: 5,000 transactions between six accounts, a quarter of them sent again; checks that no money or items appear or vanish, no account goes negative, and every done id is refused as a duplicate. All three builds: "78 tests, 1427 checks, 0 failed".
- **Found and fixed while testing:** g++ and clang ran the randomized test differently, because function arguments were worked out in a different order (each random draw now has its own statement). The rules code was checked for the same pattern; in the weapon and zone code every draw already has its own statement.
- **Note for later:** floating-point maths (`sin`, `cos`) can differ slightly between Windows, Android and the Linux server. So a predicted tracer may land a hair off the server's. The server's result stands, as designed.

### Oct 30 — Cloud side: Unreal rules, step 4: enemy AI

- **New** (`unreal/Source/WorldOfWarriors/Rules/WowAi.h/.cpp`), following CLAUDE.md section 4:
  - **States:** patrol → investigate (a shot, footsteps, a teammate's report, being shot) → combat → retreat by morale → search the last known place → patrol.
  - **Senses:** a sight cone and range that shrink at night, against a crouched or prone player, and with the player's Tactical awareness; footsteps heard by how the player moves; nothing known without sight, sound or a report.
  - **Combat:** reaction time and burst fire from the test bed's bot. Morale (new) falls with wounds and fallen friends and recovers slowly; low morale and under half health send the bot back.
  - **Output:** an intent (go, look, fire, aim, crouch, sprint), which the Unreal side turns into the same input frames a player sends.
- **Tests:** `unreal/RulesTests/ai_tests.cpp`. All three builds: "87 tests, 1470 checks, 0 failed".

### Oct 30 — Cloud side: the backend (`backend/`)

- **Database (PostgreSQL 16):**
  - `db/migrations/001_init.sql`: players, characters (optimistic-lock version), items, accounts, stacks, transactions and their entries, an append-only audit log;
  - `wow_apply_transaction()`: the ledger as in WowEconomy. Unique ids with a per-id lock (two requests with one id at once: one applies, the other is a duplicate). Accounts locked in a fixed order. Totals per account applied together. CHECK constraints behind it;
  - `002_roles.sql`: the `wow_app` role cannot change money, items, transactions or the audit log except through that function, and opens accounts only empty;
  - `db/migrate.py`: each migration once, in one transaction.
- **API (`app/`):**
  - Starlette, because FastAPI could not be installed here (no package index in the cloud session); Starlette is what FastAPI runs on;
  - v1 routes: players, characters (the game's name and attribute rules), saves with stale-version refusal, economy transactions, accounts, an admin ban with a reason (audited);
  - bearer tokens compared in constant time, a rate limit, a 64 KB body limit, strict input checks;
  - secrets only from the environment.
- **Tests:** `python3 -m pytest backend/tests -q` → "20 passed in 30.77s", on a real PostgreSQL 16.15 cluster the tests start and remove. They cover:
  - duplicates, refusals that change nothing, a refused id going through later once;
  - 8 simultaneous requests with one id (1 applied, 7 duplicates); two players grabbing the last vest at once (one gets it);
  - the app role denied direct UPDATE / INSERT / DELETE on money, items, transactions and the audit log;
  - a 300-transaction randomized run that conserves money and items;
  - the HTTP routes, including an SQL-injection attempt in an account id (refused).
- **Not verified:** `PsycopgDatabase`, the production adapter (psycopg not installable here; the tests run it automatically where it is installed, e.g. on the Mac).
- **Not done:** daily backups and a restore test, the identity service hookup.

### Oct 30 — Cloud side: the Unreal gameplay classes over the rules (`unreal/Source/WorldOfWarriors/`)

- **Written:**
  - the axis and unit conversion (`Core/WowConvert.h`; its formulas tested in `RulesTests/convert_tests.cpp`);
  - the balance data asset with every rules number (generated from `Wow::Balance` by `unreal/Tools/gen_balance_asset.py`) and the weapon Data Table row;
  - the character with the rules' movement: sprint, walk, prone and aim in the saved moves, so Unreal predicts them and the server checks them;
  - the player controller: Enhanced Input made in code, weapons stepped at a fixed 60 Hz;
  - the weapon component, server-authoritative: rate-limited frames, world trace, lag-compensated hits from pose logs, damage; owner prediction with the same seeds and a resync;
  - the vitals component; the game mode, game state and player state (team match, bots filling teams, respawns, team spawns);
  - the bot controller: the rules' brain making a player's input frames, navigation-mesh paths;
  - a Slate HUD with every word from the `WowStrings` string table;
  - `unreal/Tools/make_data.py`: `Content/Data/Weapons.csv` (84 rows: 4 built-in and the owner's 80 playable, the same as the Godot catalog's count and sample rows) and the string table with its Arabic `.po` (644 keys).
- **Checks:**
  - the rules: "88 tests, 1481 checks, 0 failed" (g++, clang, ASan + UBSan), and all of them compiled as one unity file;
  - the generators' `--check` modes: up to date.
- **Review instead of a compiler:** an independent review against the UE 5.7 API found no definite compile errors and eleven likely or certain problems. All are fixed; `unreal/README.md` lists them.
- **Not verified:** nothing has been through Unreal's build tool or editor. `unreal/README.md` has the first-run steps for the Windows machine.

### Oct 30 — Cloud side: grenades in the world (Unreal)

- **Rules** (`WowCombat`, `WowAi`):
  - smoke clouds: the radius spreads, the cloud clears after 25 s, and a test says whether it stands between two points;
  - stun strength by distance and facing (the test bed's numbers);
  - a brain can be blinded: it sees nobody new and fires at nothing.
  - Tests: "91 tests, 1494 checks, 0 failed" on all three builds.
- **Unreal:**
  - `AWowThrowable` is flown by the rules' grenade on the server (static-world traces) and goes off when the fuse runs out:
    - frag: falloff damage to whoever has a clear line (armour takes its share; teammates only with friendly fire);
    - smoke: a cloud kept in `UWowSmokeSubsystem`, which hides soldiers from the bots;
    - stun: blinds the bots (their brain) and whitens players' screens (`ClientFlash`, drawn by the HUD).
  - The weapon component throws when the loadout says a grenade left the hand, cooked as long as it was held.
- Not compiled (no machine).

### Oct 30 — Cloud side: loot, the combat operation and Domination (Unreal)

- **Rules** (`Rules/WowLoot`), the test bed's pickups:
  - taking a gun (into a free slot by walking over it; a swap with USE, the old gun left with its rounds, an empty one not left);
  - ammo boxes (three magazines into the gun in the hands);
  - armour (a better vest or helmet goes on, the worn one stays on the ground);
  - meds and throwables (as many as fit, the rest stays);
  - what a fallen soldier leaves;
  - the start-of-round spread (13% vests, 13% helmets, 7% kits, 9% bandages, 10% ammo, the rest guns).
- **Unreal:**
  - `AWowPickup` (one thing on the ground, replicated) and `UWowLootSubsystem` (walking over and USE, death drops, filling the loot spots);
  - `AWowCombatOpGameMode`: start with a pistol; loot at actors tagged `LootSpot`; the shrinking circle replicated and hurting outside; no coming back; the last team standing wins;
  - `AWowDominationGameMode`: three flags; capture points to the players at a flag; held flags score;
  - the base game mode now has hooks for the modes; the game state carries the circle and the flags;
  - ground and area conversions (`WowConvert`), tested.
- **Tests:** "98 tests, 6326 checks, 0 failed" (g++, clang, ASan + UBSan). `run.sh` now also compiles all the rules as one unity file, as Unreal does: clean.
- Not compiled by Unreal (no machine).

### Oct 30 — Cloud side: backups

- `backend/ops/backup.py`:
  - `dump`: a compressed `pg_dump` with its SHA-256 and the row counts; dumps older than 14 days removed, never the newest;
  - `verify`: checks the checksum, restores into an emptied scratch database and compares the counts.
- Tests (`backend/tests/test_backup.py`, real PostgreSQL 16):
  - a database with money, stock and history restores with every row, and its ledger still refuses a replayed transaction;
  - a damaged dump is caught;
  - pruning keeps the newest.
  - All backend tests: "23 passed in 34.68s".
- For the owner: schedule `dump` daily and `verify` weekly on the database host, and copy the folder off it.

### Oct 30 — Cloud side: the game server records to the backend

- **Rules:** `Rules/WowOutbox`, the server's outbox:
  - transactions are queued once per id and handed out once until answered;
  - back-off 1, 2, 4 … 60 s; refusals are dropped and remembered;
  - what is pending is saved and reloaded, with escaping tested.
  - Tests: "102 tests, 6342 checks, 0 failed", and the unity build is clean.
- **Unreal:** `UWowBackendSubsystem` (HTTP plus JSON; the URL and token from the environment only). The game mode now:
  - loads a player's character on joining (development builds: `?wow_char=`; a shipping server waits for the identity service);
  - applies it to each new body;
  - at the end of a match, queues the match money (one event id per match and character) and saves the experience over the version it read.
  - Not compiled (no machine).
- **Backend:** the API takes whole numbers sent as `300.0`, as Unreal's JSON writer may send them. A real fraction or a true/false is still refused. Tests: "24 passed".

### Oct 30 — Cloud side: recoil on the camera, bots throw grenades

- **Rules, `Rules/WowView`:** the first-person view.
  - Each shot punches the view up and springs back with no wobble: a rifle about 0.3°, a pistol 0.6°, a marksman rifle 1.0°, a shotgun 1.8°; less when aiming, by the weapon's ADS factor.
  - This is only what you see: the bullets follow the weapon's recoil.
  - The ADS zoom comes from the weapon data; the lean rolls the camera.
- **Rules, `Ai::Thrower`:** a fighting bot throws a fragmentation grenade where its target went out of sight (hidden at least 1.5 s), when that spot is 9–26 m away.
  - Never when a teammate is within 8 m of the spot, nor when it is blind, nor when it has no grenades.
  - One throw per 15 s per bot.
  - The low arc when it is clear, else the high lob over the cover.
  - Cooked so it bursts about 0.8 s after landing; easier bots cook less.
- **Tests:** "109 tests, 6385 checks, 0 failed", and the unity build is clean.
- **Unreal:**
  - The camera is turned by `AWowCharacter::UpdateView`: look + recoil (the centre of the screen stays where the bullets go) + punch + lean roll + ADS zoom on the player's machine.
  - The lean's side step moves the eye on every machine, so the server's shots leave from the leaned eye too.
  - Bots hold the grenade button for the planned cook while standing still and facing the throw, then let go: a player's throw rules decide the rest.
  - Not compiled (no machine). The roll direction is to be checked on the first run.

### Oct 30 — Cloud side: the Hardpoint mode, bots play the objective

- **Rules, `Wow::Objective`:** where a bot goes when nothing is going on.
  - Domination: the nearest flag its team lacks; with all of them held, the one being taken back.
  - Hardpoint: the zone, and in its last 10 s the next one.
  - Spots inside the zone are spread by player id, so bots do not stack on one spot.
  - The brain runs to an objective more than 15 m away (a plain patrol still walks).
- **Tests:** "113 tests, 6418 checks, 0 failed", and the unity build is clean.
- **Unreal:**
  - `AWowHardpointGameMode`: one zone of 7 m, moving every 60 s. A team alone in it earns a point a second (first to 250, 10 minutes). Each holder in it gets 5 score per point.
  - The zone, the next one, the holder and the clock are replicated in the game state.
  - HUD: the mode's goal line, plus the hardpoint's state ("Zone ours — moves in 0:42", from the string table, Arabic included) or the circle's.
  - Mode aliases: `?game=tdm/op/dom/hp`.
  - Domination bots now go for the flags too.
  - Not compiled (no machine).

### Oct 30 — Cloud side: the combat operation's drop (plane, free fall, parachute)

- **Rules, `Rules/WowDrop`** (ported from the test bed's range.gd / net_player.gd, same numbers):
  - The plane crosses the area 220 m up at 32 m/s, through its middle, in a direction set by the round (every machine agrees).
  - Jumping keeps a quarter of the plane's speed. Bots jump between 15% and 80% of the path; anyone still aboard at the far edge is put out.
  - Free fall: looking level falls at 22 m/s and glides at 24 m/s; diving falls at 48 m/s and glides at 10 m/s.
  - The parachute opens by itself 55 m over the ground, or on Jump once under 150 m. Under it the fall is 5.5 m/s, steered at 7 m/s.
  - No weapon from the plane until landing. A diving drop takes 12–25 s.
- **Tests:** "118 tests, 7093 checks, 0 failed", and the unity build is clean.
- **Unreal:**
  - The drop is a custom movement mode of `UWowMovementComponent`, with the sub-mode as the phase. Stick, pitch and Jump come from the move itself, so the owner predicts it and the server replays it like walking. Landing goes back to walking.
  - `AWowCombatOpGameMode` boards everyone, replicates the plane's path in the game state, and puts out bots and late jumpers.
  - The circle does not hurt anyone in the air.
  - The weapon is put away on the owner's machine and again on the server, whatever a client sends.
  - Bots steer for their own spot in the circle.
  - HUD: "Jump to drop [Space]" and "Open the parachute [Space]" (string table).
  - Not compiled (no machine). No plane or canopy model yet (licensed models needed).

### Oct 30 — Cloud side: fixes from an independent review of today's Unreal code

A separate review agent read the Unreal changes since `ee6f996`; nothing here is compiled. Fixed:
- **Drop, landing:** `ProcessLanded` only switches to walking from falling. Landing in the custom mode would have landed again and again (effectively endless) and kept the soldier in Chute. Now it falls first, then lands, and the iterations are counted.
- **Drop, Jump:** the engine clears the jump input before the physics runs. Jump is now latched in `UpdateCharacterStateBeforeMovement`, so leaving the plane and opening the parachute early work on the owner, in replays and on the server.
- **Drop, prediction:**
  - Aboard, the body's own velocity is the plane's (not the game state's copy, which may arrive late).
  - Replays after a correction use each saved move's pitch (the fall speed depends on it).
- **Drop, targets:** riders aboard the plane are no longer bot contacts or hitscan targets.
- **Ground height:** the flags, the hardpoint and the plane are placed from a trace under a player start, not from the first pawn found.
- **Backend:**
  - The outbox is written to disk (new file, then moved over the old) on every change, so a crash loses nothing queued. Each server on a machine has its own file (`-WowInstance=`, else the port).
  - Character ids are checked to be UUIDs before any request (no client text in the URL).
  - Saves take the version the backend returns; a refused save reads the record again.
  - A character loaded mid-match no longer heals the body in the fight.
- **Known defect, recorded in the README:** a save refused as stale still loses that match's experience. It should become an idempotent event like money.
- Rules tests unchanged: "118 tests, 7093 checks, 0 failed".

### Oct 30 — Cloud side: experience as an idempotent event, like money

- **Backend migration `003_xp_events.sql`:**
  - `xp_events` table and `wow_add_xp()`: one event per id, with an advisory lock per id and the character row locked.
  - It levels up by the game's rules: round(100 × level^1.5), one free point per level, level 60 at most.
  - The same id twice changes nothing; every attempt goes in the audit log.
  - New column `characters.free_points`.
  - The application role can no longer write `level` or `xp`.
- **API:**
  - `POST /v1/characters/{id}/xp`.
  - A save now carries skills and the points spent. Attributes only go up, by exactly the points spent (else 422 `bad_points`), and level and xp are not saved. Before this, any attributes 1–20 and any level could be saved.
- **Rules:** outbox entries carry their route. Files written earlier, without one, still load as economy entries (tested).
- **Unreal:** the match end queues the experience through the outbox next to the money (`xp:match:<server>:<round>:<character>`). The save over the version read is gone, so the known defect noted earlier is fixed. Free points are loaded and saved. Not compiled.
- **Tests:**
  - Backend "26 passed": XP once and level-up (400 xp from level 1 = level 3, 17 over, 2 points), the duplicate, refusals, the cap at 60, spending points, and the app role refused direct level/xp/xp_events writes.
  - Rules "119 tests, 7099 checks, 0 failed", and the unity build is clean.

### Oct 30 — Cloud side: sounds (footsteps, gunshots near and far, cracks, blasts)

- **Rules, `Rules/WowSound`** (ported from the test bed's range.gd / range_fx.gd, same numbers):
  - A step each stride (0.7 m + 0.08 m per m/s). Loudness by stance: sprint +2 dB, run −3, crouched −8, prone −14; our own 18 dB under.
  - Boots on hard ground, a gravel crunch on sand and grass, tile under a roof.
  - A landing thump after a fall faster than 3 m/s; dust in the sand.
  - Gunshots: close, or the far recording beyond 45 m; our own always close.
  - A crack where a bullet passes within 2.5 m of the ear.
  - New: sound arrives at 343 m/s, so a far shot is heard after its flash.
- **Weapon data:** each weapon carries its recording and pitch (`Sound`, `SoundPitch`, from the test bed's `sound_kind()`). All 84 match the test bed (compared by running Godot: 0 mismatches).
- **Tests:** "123 tests, 7134 checks, 0 failed", and the unity build is clean.
- **Unreal:**
  - `UWowSoundSet` (names to sounds plus two attenuations with occlusion) and `UWowAudioSettings` (which set to play).
  - `UWowSoundSubsystem` (players' machines only): steps for every soldier by the ground's physical surface type; shots from the weapon component's prediction and multicast (the weapon from the replicated state); blasts from the throwable's multicast.
  - `Tools/import_sounds.py`: imports the licensed recordings already in `assets/audio/` (no new downloads; licences in docs/ASSETS.md and CREDITS.md) and builds the set. The editor's Python plugin is listed in the project.
  - Not compiled, and the import script is not run (no machine). If the engine cannot read a .ogg, the script says which.

### Oct 30 — Cloud side: fixes from a second independent review (sounds, XP)

A separate review agent read the sound and XP changes (not compiled). Fixed:
- **Gunshots:** one bang per shot fired, not per pellet (a shotgun played its recording 8 times), and one crack per volley, for the pellet passing nearest.
- **Weapon in the multicast:** the shot multicast now names the weapon. Other machines no longer play the previous weapon's sound right after a switch; the server and the shooter use the loadout.
- **Footsteps on other machines:**
  - Prone now reaches them (a replicated stance; before, a crawling enemy sounded 11 dB too loud there).
  - Sprinting is told by speed.
  - The ground is traced only when a step is heard, within 35 m (before: two traces per soldier every frame).
  - "Indoors" needs a roof tagged `Roof` (a tree or a bridge overhead played tile).
- **Your own gunshot** is a game sound, not a UI one: it stops on pause.
- **Backend:**
  - A 404 is a refusal only when the backend's JSON says so. A plain 404 (wrong address, older backend) is retried, not dropped.
  - After a match the records are read again (10 s later) instead of being levelled up locally, so a later save carries the backend's version and points.
- **Editor script:** uses `EditorAssetSubsystem` (always there) instead of `EditorAssetLibrary` (a plugin).
- **Packaging:** `/Game/Audio` is always cooked (the set is reached through a setting).
- **Still to check on the first real run:**
  - The camera's roll direction when leaning.
  - Whether the engine imports .ogg (the footsteps are .ogg; the script names any it cannot read).
- Rules tests unchanged: "123 tests, 7134 checks, 0 failed".

### Oct 30 — Cloud side: effects, handling sounds, hit markers

- **Rules, `Rules/WowFx`** (ported from the test bed's range_fx.gd, same numbers):
  - Tracers: 420 m/s, 2.2 m long, starting 1.5 m out.
  - Impacts by surface (sand, concrete, metal sparks, blood), each with its sound takes; holes everywhere except flesh, the 64 newest kept.
  - Dust drifting with the wind (0.8 per m/s), with the test bed's dust numbers.
  - The blast's four layers (fireball; rising smoke; low rolling dust; falling grit) and the scorch mark (dark for 15 s, then fading over 15).
- **Rules, `Sound::Handling` and `HitCue`** (range.gd / range_hud.gd):
  - Magazine out at the start of a reload, in at 55%, the bolt at 85% when empty.
  - A dry click, a weapon drawn, the pin, a shell in, and the pump 0.28 s after each pump-gun shot.
  - Hit markers: body, head, kill.
- **Tests:** "128 tests, 7182 checks, 0 failed", and the unity build is clean.
- **Unreal:**
  - `UWowFxSet` and `UWowFxSettings`.
  - `UWowFxSubsystem`, on players' machines only:
    - one generic Niagara puff driven by the rules' numbers, Niagara tracer beams, and decals for holes and scorch marks;
    - a pool of 8 flash lights;
    - impacts found by tracing the shot's end on the client, through the physical surface type.
  - Hooked into the weapon component (one volley per tick), the throwable's blast and the steps' dust.
  - Handling sounds come from the holder's own step. Hit markers come through a server-to-client RPC from the damage.
  - Niagara is in the module and the project.
  - The asset contract is in unreal/README.md, "Effects"; the four assets are still to be made in the editor.
  - Not compiled.

### Oct 30 — Cloud side: fixes from a third independent review (effects)

A separate review agent read the effects code (not compiled). Fixed:
- **The shooter's own impacts:** predicted shots now stop at the static world (as the server's first trace), so the shooter sees his own holes and dust, and his tracers stop at the wall.
- **Blood:** the server tells, per pellet, which shots struck a soldier (a bitmask in the shot multicast). Clients draw blood there and no hole. Before, the client's trace missed the body and put a hole in the wall behind.
- **One hit marker per volley and per blast** (a shotgun sent eight), and one impact sound per volley.
- **Tracers** are placed before they start (no frame at the asset's defaults); `Head`/`Tail` are Position parameters.
- **Puffs** are pooled and started only after their numbers are set.
- **Distance limits:** marks only within 150 m of the camera, flash lights within 50 m. A busy pool reuses the farthest light.
- **Scorch marks:** thin, no longer painting the legs of whoever stands on them; their own ring of 8, so bullets do not evict them early; the fade no longer asks to destroy its owner.
- **Lights:** units set explicitly (unitless).
- **Header:** the forward declaration that was missing.
- Rules tests unchanged: "128 tests, 7182 checks, 0 failed".

### Oct 30 — Cloud side: Life mode's survival in Unreal (eat, drink, cook, gather, death)

- **Rules, `Rules/WowLife`** (ported from the test bed's campfire.gd and test_world.gd):
  - Campfire: one dish at a time; raw meat is grilled after 8 s and burnt 15 s later.
  - Wells and rivers fill you up and refill the flask; the sea is refused.
  - Once a day per character: 3 dates per palm, or the camp's rations (2 raw meat, a bread).
  - Quick eat picks the food that fills the most without waste, raw last.
  - The calendar: one real minute is an in-game hour, starting at 08:00.
  - New numbers in `Wow::Balance` (and the data asset): CookSeconds, BurnSeconds, DatesPerPalm, DailyRations, DeathMoneyPercent 20, StartHour.
  - Found in the test bed: its cooked meat has no `burns_to`, so it never burnt. The Unreal rules give it one; the test bed is unchanged.
- **Tests:** "133 tests, 7220 checks, 0 failed", and the unity build is clean.
- **Unreal:**
  - `UWowVitalsComponent`: `ServerEatBest` and `ServerDrinkFlask` (rate-limited); supplies, flask and today's takes replicated to the owner; needs switched on by the game mode; days from the server's clock.
  - `AWowCampfire`, `AWowWaterSource`, `AWowGatherSpot` (`Survival/WowInteractable`), with numbers from the balance asset. F tries them before the pickups.
  - Keys X (eat) and V (drink). Toasts sent server-to-client from the string table.
  - HUD: the needs line, the F prompt, toasts.
  - `AWowLifeGameMode` (`?game=life`): needs on; after a death the body returns to the `Base` start with its supplies; a `death_penalty` of 20% goes through the backend (once per death).
  - Not compiled.
- **New string:** `needs.err_sea_water` (English and Arabic) in localization/strings.csv, regenerated for Unreal.
- **Godot tests:** "166 tests, 5 failed assertions". The same 5 fail without these changes: they are in the voice chat scripts (`tools/mic_check.gd`, `test_voice.gd` do not compile here), from the earlier voice chat commits.

### Oct 30 — Cloud side: fixes from a fourth independent review (Life mode)

A separate review agent read the Life mode code (not compiled). Fixed:
- **Unlimited food by dying or reconnecting** (today's takes lived on the body): the game mode now keeps per character, across deaths and reconnects, the supplies, flask, armour and the palms and crate taken today. A reconnect no longer hands out a fresh starter kit.
- **Backend characters in Life mode** never got their attributes, skills and level (the record arrived while play was on, and the arena waits for the next body). Life mode applies it at once and keeps the body's health, needs and supplies.
- **One world:** anyone can hurt anyone (no half-and-half teams), and the score line and phase are hidden (`bWorld` in the game state).
- **The HUD's F prompt** is worked out ten times a second by the controller, from a registry of interactables, not every frame from all the world's actors.
- **Interactables use the character's balance** (the cook's numbers taken when the dish goes on), not an empty per-actor setting.
- **The sea** no longer blocks F from picking up what lies on a beach.
- **Death penalty ids** are GUIDs (no clock or id-prefix collisions).
- **Base starts:** a free one at random.
- **Includes:** the missing `Engine/GameInstance.h`.
- **Supplies:** replicated again only when they change.
- **Known, in the README:**
  - After a death the weapons and ammo are a fresh loadout.
  - A death with under 5 money is refused by the backend (logged, not retried).
- Rules tests unchanged: "133 tests, 7220 checks, 0 failed".

### Oct 30 — Cloud side: supplies kept in the backend, weapons kept through a death

- **Backend migration `004_life_items.sql`:**
  - The food and kit items exist in `items`.
  - `wow_apply_transaction()`: a death penalty that comes to 0 is applied as nothing to take, not refused. The function is otherwise copied unchanged from 001, and SECURITY DEFINER is set again.
- **API:** a new character is given its starter supplies (3 dates, a bread) once, in the ledger (`starter:<id>`).
- **Backend tests:** "28 passed". They cover the zero-money death (applied, then a duplicate), supplies gained and used in one transaction, a use beyond what is held refused, and the starter kit.
- **Rules:**
  - `Loadout::Pack` / `Unpack`: the guns by id with their rounds, the throwables, bandages and kits. Values are put back within the limits; unknown guns are dropped; nothing half done carries over.
  - `Life::SupplyChanges`: the difference since last written.
  - `Outbox::bInOrder`: one at a time, oldest first, nothing overtakes a retry.
  - Tests: "137 tests, 7241 checks, 0 failed", and the unity build is clean.
- **Unreal:**
  - The game server's outbox sends in order.
  - The character's account items are read with the record.
  - Life mode takes the backend's items as the supplies, sends each change every 2 s, and syncs before a death or a logout.
  - Weapons and rounds are kept through a death and a reconnect.
  - Not compiled.

### Oct 30 — Cloud side: fixes from a fifth independent review (supplies and gear)

A separate review agent read the supplies persistence (not compiled). Fixed:
- **Compile:** `WowModes.h` now includes the rules it uses (`WowCombat.h`, `WowLife.h`).
- **Reconnects** handed out free supplies and ammo and lost the vest. The keep was looked up by a key that changed when the record loaded.
  - The key is now the character id named at login, the same before and after the record loads.
  - Only the body baselined from the backend sends changes. A first body carries nothing until it has taken the backend's items, which are read once that character's queued changes are in.
- **Logout:** the gear is kept as the body leaves (`AWowPlayerController::PawnLeavingGame`), before the pawn is destroyed.
- **Outbox:**
  - Order is kept per character (a lane), not for the whole server.
  - 400 and 413 are refusals.
  - After 20 failed tries an entry goes to `Saved/WowOutbox-dead-<instance>.txt` with an error log, and the lane goes on.
  - Each entry's end (applied, duplicate, refused, given up) is told to the game mode.
- **Refused supply changes:** that character's later changes are dropped and its items read back from the backend.
- **Gathers:** each is its own transaction (character, source and day in the id). The calendar is the same on every Life server (counted from 2026-01-01 UTC), so a palm is once a day across servers. A duplicate reads the items back.
- **Item reads:** retried until they come; a body is never left syncing from nothing.
- **Starter kit:** if its creation is lost, the backend gives it at the character's next read, once (tested).
- **Weapons on the owner's machine:** the carried guns, smokes and flashes are replicated, so the prediction holds the same guns as the server. A gun carried no longer becomes the class's default.
- **Known, in the README:**
  - Weapons and the flask are kept by the server the player was on.
  - A character on two servers at once is not stopped (it needs a session lease in the backend).
- **Tests:**
  - Rules: "138 tests, 7266 checks, 0 failed" (strict g++ build), and the unity build is clean. The full sanitizer and clang script was started and stopped part way; not re-run for this step.
  - Backend: "29 passed".

### Oct 30 — Cloud side: swimming, drowning, sleep in a tent

- **Rules (`Rules/WowLife`), with the prototype's numbers:**
  - In deep water (over 1.2 m): 42% of the run. Stamina goes at 4 a second moving and 1.5 still, with no regeneration; fatigue rises 0.5 a second; with no stamina left the body drowns at 6 health a second.
  - Sleep: `PlanSleep` allows it when tired or at night, until the wake hour. In a shared world it is a 30 s lie-down (docs/DECISIONS.md), then `Needs::Sleep`.
  - All of these are in the balance asset (101 fields).
  - Tests: "140 tests, 7277 checks, 0 failed" (strict g++ build), and the unity build is clean.
- **Unreal:**
  - Vitals: swimming from the movement, with drowning damage and a drowning warning every 4 s; needs at 1.5 times while swimming. Sleeping is replicated; damage wakes the sleeper; the night's effects apply when the lie-down ends.
  - Character: no weapon while swimming or asleep (on the server too). Asleep, the stick and buttons count for nothing, and the server's max speed is 0.
  - The swim speed comes from the rules; no sprint while swimming.
  - `AWowTent`. HUD: dark while asleep, and a swimming mark.
  - Not compiled.
- **New strings** (English and Arabic): toast.drowning, hud.swimming, hud.sleeping, toast.woken.

### 2026-10-30 — Review fixes for swimming and the tent (on 1e49894)

Completed (Unreal source, not compiled: no engine in the cloud):
- Swimming is gated by the measured depth: `UWowMovementComponent::WaterDepth()` (volume top minus a trace to the bed, cached by position), `IsInWater()` and `PhysicsVolumeChanged()` overrides, walk↔swim switches inside one volume, buoyancy 1.15. Asleep: no jump, crouch or prone.
- Logging out in Life mode: the body stays 30 s, unpossessed and killable (`AWowLifeGameMode::Leave`, `EndLinger`, `OnBodyKilled` via a new `AWowGameMode::OnBodyKilled` hook). Health, hunger, thirst and fatigue are kept and restored on reconnect (not after a death). Killed meanwhile: the death penalty is queued and the player comes back evacuated.
- Supplies locked (`SetSuppliesLocked`) while the backend's items are read for a new body or after a mismatch: no eat, cook or gather.
- Item changes in their own outbox lane `items:<id>`; the read-back waits only for it; settled entries map back to the character (`KeyOfLane`).
- Tent: once a night per character (Daily take "tent" by the wake day), needs must be on; water wakes the sleeper; needs tick at the sleep rate while lying down, the rest of the night at the end.
- Hands busy (plane, deep water, asleep): weapon levels held as they were (`BusyButtons`), so no gun switch; asleep, the server ignores the stick, lean and buttons.
- Bots only react to attacks (not drowning, hunger or the circle); swim drain uses horizontal speed; prompts hidden while hands are busy; OnSettled unbound in EndPlay.

Files: Player/WowMovementComponent.h/.cpp, Game/WowModes.h/.cpp, Game/WowGameMode.h, Game/WowBackendSubsystem.h/.cpp, Survival/WowVitalsComponent.h/.cpp, Survival/WowInteractable.cpp, Combat/WowWeaponComponent.h/.cpp, Player/WowCharacter.cpp, Player/WowPlayerController.cpp, unreal/README.md.

Tests: rules quick build (g++ -Werror) `140 tests, 7277 checks, 0 failed`. Rules were not changed in this step. The Unreal code has not been compiled anywhere yet.

Known open: everything Unreal-side needs its first compile and a PIE run (two clients) on the Windows PC.

Next: independent review of this fix, then the next Life-mode slice.

### 2026-10-30 — Review fixes (5c04ae3) and the first Life job: deliveries

Review of 9c8698b fixed in 5c04ae3: kept supplies only from a body holding the backend's items (a locked first body could wipe them through the lingering path); a reconnect within 30 s takes the same body back; falling into deep water swims; the depth uses the new volume and ignores the water; no jump or crouch asleep even from a modified client; the outbox moves an older run's item entries to `items:<id>` (`Outbox::MoveLanes`, tested). DECISIONS: logging out of the shared world, with its single-server limit.

Deliveries (new):
- Rules `Wow::Jobs` (Rules/WowJobs.h/.cpp): `Def`, `Valid`, `Offer` (a point's jobs in turn by day and done count), `Run` (Take / Deliver / Check / Lose), one parcel at a time, its weight in the load (`Character::JobKg`), late = cancelled, a death loses it, `Balance::JobsPerDay` 8.
- Data: `data/life/jobs.json` → `Content/Data/Jobs.csv` (make_data.py) → `FWowJobRow` (Data/WowJobRow.h). Balance asset regenerated (102 fields).
- Unreal: `AWowJobPoint` (take / hand over, prompt worked out on the owner from the same table), the run in `UWowVitalsComponent` (owner-only replication of destination, deadline, done today; deadline checked each tick; lost on death), kept through a logout (`FKeep::Job`), paid by `AWowLifeGameMode::OnJobDelivered`: money `job:<guid>` and XP `xp:job:<guid>`, retried by the outbox, never twice. HUD line: destination and hours left.
- Strings (en/ar): prompt.job_take, prompt.job_deliver, toast.job_*, hud.job, place.camp/village/oasis.

Tests (real output):
- `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `144 tests, 7317 checks, 0 failed`; `unity build: clean`.
- `python3 -m pytest backend/tests -q`: `30 passed` (new: test_delivery_job_paid_once).
- make_data.py --check and gen_balance_asset.py --check: up to date.
- Godot test bed: `166 tests, 5 failed assertions`, the same voice scripts as before (not from this work).
- The Unreal code is still not compiled anywhere.

Owner: in the level, place job points named camp, village and oasis, and import Jobs.csv as a FWowJobRow table.

Next: independent review of the delivery job.

### 2026-10-30 — Review fixes for the delivery job (on 03b21aa)

- A delivery is paid under `Wow::Jobs::PayId(character, day, slot)` (`job:<16 hex>`, and `xp:` before it), the same on every server: the day's limit of 8 holds across servers and restarts (a ninth on another server is a backend duplicate, and the player is told `toast.job_not_paid`).
- A logout longer than the 30 s loses the parcel with the body (no trip to base with it); a reconnect within 30 s keeps it.
- Falling into deep water swims only on the way down (a water jump out at a ledge is not pulled back); the prompt's pay is cast to `int64` for Linux and Android builds.
- Known, not fixed: the same character connected twice at once gets two bodies, each with its own day count (the pay ids still collide, so the money is not doubled). To refuse a second login of one character is for the session work.

Tests: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `145 tests, 7322 checks, 0 failed`, `unity build: clean`; `pytest backend/tests`: `30 passed`; make_data.py --check: up to date. Unreal code not compiled.

Next: the second Life job (or a shop to spend the pay at), after the owner's say.

### 2026-10-30 — Life mode stalls (spend the pay)

Completed:
- Rules `Wow::Shop` (Rules/WowShop.h/.cpp): `Offer`, `Valid`, `Hand`, `Pending` (one purchase waiting per buyer, handed over once on applied or duplicate, dropped on refusal); `Outbox::HasInLane`. Tests: shop_tests.cpp.
- Data: `data/life/shops.json` → `Content/Data/Shops.csv` (make_data.py checks shops and items against the backend) → `FWowShopRow`.
- Unreal: `AWowShopStall` (one offer, prompt with the price), `AWowGameMode::OnBuy`, `AWowLifeGameMode::OnBuy` / `HandOver` (goods on the synced body, alive or dead, and `Written` grown so they are not sent back; between bodies into the kept supplies), settle handling (refused: "not enough money"; given up: the items read again, nothing dropped), `UWowBackendSubsystem::QueuePurchase` (lane `char:<id>`, after the pay), the items read waits for purchases.
- Backend: migration 005 (shop accounts camp, village, oasis), 006 (a purchase must be one: money nets to 0, one shop paid, goods only to the payer). Tests: a purchase as the game sends it (applied once, duplicate, refused when too dear) and forged purchases refused.
- Strings (en/ar): prompt.buy, toast.shop_paying, toast.bought, toast.shop_no_money, toast.shop_wait, toast.shop_closed.
- Review (independent, before commit) fixed: goods answered while the body is dead were taken back by its next sync; a given-up purchase dropped valid item changes.

Tests (real output):
- `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `148 tests, 7339 checks, 0 failed`; `unity build: clean`.
- `python3 -m pytest backend/tests -q`: `32 passed`.
- Godot test bed: `166 tests, 5 failed assertions` (the same voice scripts as before).
- Unreal code not compiled.

Known: the money is not shown in the game yet. A purchase queued behind a money entry the backend keeps failing holds the body's items read until that entry gives up (about 15 minutes).

Owner: place `AWowShopStall`s (Offer = a row name, Offers = the Shops table imported as FWowShopRow).

Next: show the money on the HUD (read with the items), then more Life jobs.

### 2026-10-30 — Money on the HUD

- `UWowBackendSubsystem::LoadMoney` (the account's balance) and `HasMoneyLane`; `AWowLifeGameMode::ReadMoney` reads it when a body starts or is taken back, and after any answer on the character's money lane, once the lane is through (retry in 5 s on a failed read); `UWowVitalsComponent::Money` replicated to the owner (-1: unknown).
- HUD: "Money N" on the needs line. Stall prompt: "(you have N)" when the known money is short of the price.
- Strings (en/ar): hud.money, prompt.buy_poor.
- Tests: only Unreal code changed (not compiled); make_data.py --check up to date. Rules and backend unchanged this step.

Next: more Life jobs (a second kind of work), or the owner's choice.

### 2026-10-30 — Hunting (Life mode)

Completed:
- Rules `Wow::Hunt` (Rules/WowHunt.h/.cpp): `AnimalDef` (data), `Valid`, `SenseRange` by stance, `HitAnimal` (body capsule along the spine, head sphere, the soldiers' yaw convention), `Animal` (graze / walk near home / flee from a sensed soldier or a heard shot on a steady line, hurt, dead; deterministic by seed), `Carcass` (butchered once). Tests: hunt_tests.cpp.
- Data: `data/life/animals.json` (gazelle, goat) → `Content/Data/Animals.csv` → `FWowAnimalRow`.
- Unreal: `AWowAnimal` (an ACharacter with no controller, the server's mind ten times a second, its own pose ring for lag-compensated hits, top speed replicated to clients, death replicated and hidden), `AWowAnimalSpawner` (Count of one kind, respawn timer, refuses without a Blueprint class), `AWowCarcass` (F: raw meat once, reported through OnGathered: a backend loot under its own id), `ResolveShot` tests animals too (the nearest of soldier and animal is struck), every volley is heard. `AWowInteractable::CanInteract` (a butchered carcass no longer blocks F).
- Strings (en/ar): prompt.butcher, toast.butchered.
- Independent review before commit fixed: clients held a fleeing animal to walking speed, a zigzag flee, a burst of thinks after a stall, invisible spawns without a Blueprint, an unchecked prone/crouch sense order, a butchered carcass blocking F.

Tests (real output): `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `152 tests, 13368 checks, 0 failed` (see the commit's run), `unity build: clean`. Unreal code not compiled.

Known: hitting a running animal depends on how far behind the clients draw it (the view tick assumes 0.1 s); to measure at real latency on the PC. Grenades and melee do not touch animals yet. No daily cap on hunting (raw meat cannot be sold).

Owner: Blueprint children of AWowAnimal (mesh, animation, CarcassClass) and AWowCarcass (mesh), licensed models recorded in docs/ASSETS.md; spawners in the level.

Next: the owner's choice (a caravan escort job, selling meat at the stalls, or the session work: one login per character).

### 2026-10-30 (night) — One server per character, and stalls that buy

Completed:
- 402c565: backend schema 7 (claims: `character_sessions`, `wow_claim_session`, `wow_release_session`, endpoints `POST /v1/characters/{id}/session` and `/session/release`); Unreal `ClaimSession` / `ReleaseSession` / `ServerName`; Life mode: the newest login of a character on a server wins (the older one kicked, its body kept for the new one), claims while the character is here, refuses and kicks when another server holds it.
- Sales: rules `CanSell` / `TakeForSale` / `GiveBack` (tested); `FWowShopRow::bBuys`; stalls that buy meat and dates (data/life/shops.json); `QueueSale` (items lane, after the item changes); `OnSell` (sends the gathered changes first, the goods off the body and off what the backend was told); settle: refused → given back, given up → items read again; the money read waits for sales; backend schema 8 (sale checks, the shops' purses of 50,000 paid in the ledger, checked).
- Independent review fixed before commit: a server reused its old copy of a character that had played elsewhere (claims now name the previous holder; such a copy is dropped and the body started over); items were read before the claim was held; a non-ASCII machine name broke every claim; forged sales (no goods, goods made, two paid) got through; a stall could fill up and stop buying; a claim was released while the character's transactions were still queued; a sale could overtake the gather that covered it; a full stack lost items.

Tests (real output):
- `python3 -m pytest backend/tests -q`: `35 passed` (new: claims with previous holder and lapse, purchase checks, sale checks with six forged sales, purses once).
- Rules quick build (g++ -Werror): `153 tests, 13375 checks, 0 failed`.
- Unreal code not compiled.

Known: a listen-server host's own character cannot be kicked (only remote connections are). The shops' purses are finite (refilled only by purchases).

### 2026-10-30 (night) — Grenades and animals

- `AWowThrowable::Blast` hurts animals in the blast (the grenade's fall-off, a clear line needed) and counts them for the thrower's hit marker; every detonation is heard by the animals (`AWowAnimal::HeardShot`). Melee is not in the Unreal port yet, so nothing to hook there. Unreal code not compiled.

### 2026-10-30 (night) — Caravan escort (Life mode's second job, with combat)

Completed:
- Rules `Wow::Escort` (Rules/WowEscort.h/.cpp): `Def` (data), `Valid`, `Run` (start, roll while the escort is within the leash, wait behind it, lost after LeashSeconds away; raids at even points; raiders at the caravan harm it; arrived with day and slot; abandon), `PayId` ("escort:<hex>"), `Balance::EscortsPerDay` 3 and `EscortStartsPerDay` 6. Tests: escort_tests.cpp.
- Data: `data/life/escorts.json` → `Content/Data/Escorts.csv` → `FWowEscortRow`. Balance asset regenerated (104 fields).
- Unreal: `AWowCaravanRoute`, `AWowCaravan` (World/WowCaravan.*), `AWowEscortPost`; Life mode: `OnEscortStart`, `StepEscorts`, `SpawnRaiders` (bots on team 99, on the ground ahead, facing the way, at most 24), `BotGoal` (raiders go for their caravan), `EndEscort`, pay on arrival through the outbox, "no pay" told on a duplicate, HUD line (progress, health, waiting). `KeyOf` is empty for non-player controllers (bots keep nothing); only players respawn; dead raiders go.
- Strings (en/ar): prompt.escort, toast.escort_*, hud.escort, hud.escort_wait.
- Independent review fixed: a stale escort HUD after a reconnect, the arrival toast promising pay the backend may refuse, unlimited starts calling up raiders, dead raiders piling up, raiders spawned blind or in the ground, "busy" during cleanup, the HUD hiding the parcel line.

Tests (real output): `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `156 tests, 13401 checks, 0 failed`; `unity build: clean`. make_data and balance checks up to date. Unreal code not compiled.

Known: raiders attack any player they meet (and a body left by a logout); they mostly fight the escort rather than reach the caravan (tuning); the caravan's movement is replicated as plain actor movement (steps at the net rate; smoothing on the client is for the PC).

### 2026-10-30 (night) — A Life character's state follows it between servers

Completed:
- Rules `Wow::LifeSave` (Rules/WowLifeState.h/.cpp): `Write` / `Read` of the body's health and needs, flask, armour, kit, the day's takes, the parcel and the day's job and escort counts (versioned text; Write leaves out what would not read back; Read refuses damage whole). `Daily::Days/SetDays`, `Jobs::Run::Save/Restore`, `Escort::Run::GetCounts/SetCounts`. Tests: lifestate_tests.cpp.
- Backend schema 9: `character_life`, `wow_save_life` (only the claim's holder, over the version it read; audited), `GET/PUT /v1/characters/{id}/life`. Test: saved by the holder only, stale versions, refusals.
- Unreal: `LoadLife` / `SaveLife` in the backend subsystem; Life mode reads the state once it holds the claim (the items read waits for it), applies it to the living body without touching the supplies, saves every 60 s and at once on a logout, a death or a body's end, keeps the claim until that save is in, and makes a last save at shutdown (claims left to lapse).
- Independent review fixed before commit: a lost save answer made the server restart a player mid-fight (now the version is adopted and saved again); the day's takes grew without end and could pin a character to a server (only today's are written; a refused save no longer holds the claim); a stale copy was dropped only after a successful read (again at once); an old load's answer could be applied to a newer claim (claim generations); shutdown released claims before saving; a refused second server kept re-claiming; a death or an escort in the load window was overwritten by the older backend state; values Write made that Read refused; a version out of range or a lone surrogate gave a 500.

Tests (real output): rules quick build `159 tests, 13422 checks, 0 failed`; `pytest backend/tests`: `36 passed`. Unreal code not compiled.

Known: a running escort is not saved. Numbers in the state text assume the C locale on the server.

### 2026-10-30 (night) — Fists (melee)

- Rules `Wow::Melee` (Rules/WowMelee.h/.cpp): the prototype's damage (14 × (1 + (Str − 5) × 0.05) × (0.8 + Melee / 250) × the physical factor), the nearest target within reach and a cone ahead, one strike per press and cooldown; the numbers in the balance (`Fist*`, `MeleeConeCos`; asset regenerated, 110 fields). `Input::Melee` (bit 17), part of the hand buttons (none from the plane, in deep water or asleep). Tests: melee_tests.cpp.
- Unreal: the server strikes in `UWowWeaponComponent::StepAuthority` (stamina and fatigue through `UWowVitalsComponent::SpendStrike`; soldiers it may hurt and animals; the hit marker), bound to the middle mouse button and the right stick press. No swing animation or sound yet (art). Melee skill gain is not wired (the skills are the backend's record).
- Tests: rules quick build `161 tests, 13434 checks, 0 failed`. Unreal code not compiled.

### 2026-10-30 (night) — Fist and raider fixes, Life rules in the Unreal automation tests

- Review of cd782d1 fixed: strikes went through walls (now a clear line from the eyes; the next target behind cover is tried), a strike could be added on top of firing, aiming, reloading, healing or throwing (now only with the hands free of the gun), soldiers aboard the plane were not skipped, the extra fatigue doubled the exertion's (now 0.25 on top, about the prototype's 0.8), negative balance values are clamped.
- Raiders keep to their caravan: `AWowGameMode::BotMayTarget` (raiders take for enemies only the escort, players within 40 m of the caravan and whoever hurt them in the last 20 s: `AWowBotController::NoteAttacker / HurtBy`); bots of other modes unaffected.
- `Tests/WowRulesTests.cpp`: a third automation test, `WorldOfWarriors.Rules.Life` (a delivery paid once and its pay id's fixed value, buying and selling, a gazelle's senses, a waiting caravan, the state between servers, the fist formula). Syntax-checked here against the real rules with the Unreal test macros stubbed; not run inside Unreal.
- Tests: rules quick build `161 tests, 13434 checks, 0 failed`. Unreal code not compiled.

### 2026-10-30 (night) — Story missions in the rules

- Rules `Wow::Story` (Rules/WowStory.h/.cpp): the test bed's `StoryMission` ported (goto, clear, hold with the overrun, plant, extract; radio lines at their times; what clients get; problems in the data; the order, the next and the open missions) and a reader for the generated `.story` text.
- Data: `make_data.py` writes `Content/Data/Story/<id>.story` and `order.txt` from `data/story/*.json` (one source for the test bed and Unreal).
- Tests: story_tests.cpp, the test bed's test_story.gd cases against the same three missions, plus every text key found in strings.csv. Rules quick build `165 tests, 13482 checks, 0 failed`.
- Not yet: the Unreal story mode that drives it (places in the level, the enemies for clear and hold, the allies, the radio lines on the HUD).

### 2026-10-30 (night) — Story mode in Unreal

- Rules `Wow::Story::Director` (Rules/WowStoryDirector.h/.cpp): the test bed's story_director.gd without the map (each step's enemies and where from, the hold's waves capped at four alive, the fled and the fallen taken away, the stragglers who come for the player, the checkpoint, the friends, the blasts when won). Tests: story_director_tests.cpp.
- Unreal: `AWowStoryGameMode` and `AWowStoryPlace` (Game/WowStoryMode.*), `?game=story` alias, the missions staged with the game (`Data/Story`), `AWowGameState` story fields and `MulticastBlast`, `AWowPlayerController::ClientRadio`, the HUD's objective line, `AWowGameMode::TeamOf` (Story keeps every player on one side).
- Independent review fixed before commit: SyncState undid the players' side every tick, story bots shared one contact id, a 5 s warmup and late place-finding put the player at a random start, the mission never ended (now it travels on), planted charges never went up, the straggler marker, an unstable hero, the score line showing, the radio's separator not localized, magic state numbers, a CRLF order file, the hold's room counting the fled.
- Tests: rules quick build `167 tests, 13503 checks, 0 failed`. Unreal code not compiled.
- Known: companions re-plan their way every tick while following (the test bed throttles it); a loss by overrun shows the general "Mission failed"; no story progress is saved per character yet.

### 2026-10-30 (night) — Story progress and experience per character

- Backend schema 10: `character_story`, `wow_story_done` (once per character, audited), `GET/POST /v1/characters/{id}/story`. Test: done once, the list in order, refusals.
- Data: each mission has its experience (`xp` in data/story/*.json: 200, 300, 400; the `.story` text carries it; `Wow::Story::Mission::Xp`).
- Unreal: `LoadStory` / `QueueStoryDone` (through the outbox); Story mode reads each player's missions done at login, records a win for every player's character with its experience (an event id of the mission and the character: given once), and travels on to the first mission the player has not done.
- A new string's Arabic column must hold Arabic script (the test bed's localization test caught `story.radio`; fixed). Godot test bed: `166 tests, 5 failed assertions` (the same voice scripts as before).
- Tests: `pytest backend/tests`: `37 passed`; rules quick build `167 tests, 13504 checks, 0 failed`. Unreal code not compiled.

### 2026-10-30 (night) — Townspeople

- Rules `Wow::Town::Townsfolk` (Rules/WowTown.h/.cpp): the test bed's townsfolk.gd server logic without its shelters (goals at stalls, benches and street spots, talking in turns, steering with personal space, running from a shot to the far side by a way that exists, the height following the way). Tests: town_tests.cpp.
- Unreal: `AWowTownSpot`, `AWowTownsfolk` (server ticks at 10 Hz on the level's navigation, one timestamped update replicated; clients keep the last few and draw 0.15 s behind), `AWowTownspersonView` (the look, Speed and Doing for its animation); guns and grenade blasts send them running.
- Independent review fixed before commit: the flee spots picked by distance alone (now a first guess that avoids passing the shot), unreachable spots taken as straight runs, the height frozen at the start, a stale talking flag, interpolation timed by arrival (now by the server's time), the ground trace standing sitters on benches, the update rate, views never destroyed.
- Tests: rules quick build `171 tests, 13560 checks, 0 failed`. Unreal code not compiled.

### 2026-10-30 (night) — An objective marker

- `AWowHUD::DrawHUD`: "[ metres ]" over the story step's place (or the nearest straggler) and over a carried parcel's destination job point, when on screen. Digits only (nothing to translate; the engine font draws it). Unreal code not compiled.

### 2026-10-30 (night) — A whole-mode review of Life mode

An independent review of `AWowLifeGameMode` as a whole (how the features interact), fixed:
- A save in flight cleared a newer "save due" (a death of the body left behind after the logout's save went out): the due stays while the state differs from what was sent, and the claim is held until the latest state is saved.
- A server whose claim lapsed while the backend was unreachable played on and, when it came back, wrote over the other server's state: past the claim's time the supplies wait and nothing is saved; a renewal that names another holder starts over like a fresh claim; a stale save is checked against the backend's text (ours: adopted; another server's: taken).
- A gather whose id was already used here was sent again as a plain supply change: the items are taken back.
- An older load's answer could leave a newer claim never read (the character locked, the claim held forever): the current claim is read then.
- A rejoining character played its old kept copy before the claim answered: the kept path only while this server holds it and has read it.
- After a refusal the claim was asked again every round trip while lanes were pending: it waits, and lanes keep a claim only while held.
- A purchase handed to a dead body with a full stack kept more than it took; the "changed since the claim" mark was reset even when nothing started over; a death's respawn timer could replace a body started over meanwhile (`AWowGameMode::Respawn` is virtual; Life skips living bodies).
- Known: two development guests with the same name share a key.
Unreal code not compiled.
- A verification review of those fixes found and fixed: a refused save sent again forever (and the claim held), the stale-save reload able to leave a newer claim unread, retry delays skipped while a save was due, an older claim's save answer taken for the newer one, the save text built every tick for characters still here, the claim's time counted from the answer instead of the ask, a "picked" toast for a gather taken back (`OnGathered` now says whether it was given).

### 2026-10-30 (night) — Several game servers at once, against the real database

- backend/tests/test_concurrency.py (as the application role, real concurrent connections): 24 purchases racing on a purse of 100 → exactly 6 applied, 18 refused, never below zero; six servers claiming one character at once, five rounds → one claim each round; eight saves over one life-state version → one saved, seven stale; an outbox's entries replayed three times each in a shuffled order and in parallel → all duplicates, the accounts as if sent once.
- `pytest backend/tests`: `41 passed` (run three more times for the concurrency file: passed each time).

### 2026-10-31 (night) — Weather; the ground and the wind in Unreal movement

- Found while starting the weather: the Unreal side never applied the surfaces, slopes or wind to movement or stamina (Milestone B item 2), and `UWowFxSubsystem::SetWind` was never called. The rules had them; now they are wired.
- Rules `Wow::Weather` and `Wow::GoingFor` (Rules/WowWeather.h/.cpp): clear / dusty / sandstorm per calendar period from the clock and a seed, blended; sight, wind, thirst and fog factors; the ground and the wind for one step (speed and effort, as scenes/player/player.gd). `Ai::SightRangeFor` / `CanSee` / `Brain::SightScale`, `Needs::Tick(..., ThirstScale)`. Balance: 9 weather fields (the data asset regenerated: 119 fields). Tests: weather_tests.cpp (7 tests).
- Unreal:
  - `AWowGameState`: `WeatherSeed`, `WeatherForce` replicated; `CalendarNow`, `SkyAt/SkyNow`, `WindAt/WindNow`, static `SkyIn/WindIn`. `AWowGameMode::WeatherSeed` and `InitGameState` (Life 7, combat operation fresh, others clear; `-WowWeather=` in development).
  - `UWowMovementComponent`: `CurrentGoing` (surface by a static-object trace with the physical material at the move's place, slope from the floor, wind at the move's `AirClock`) on the walking gaits; `FWowNetworkMoveData` carries the move's air time; `MoveAutonomous` holds it near the server's clock.
  - `UWowVitalsComponent`: sprint drain × effort, `Strain`, stamina regen / effort; a sprint counted by the gait's own speed (a slowed sprint still costs); thirst × the dust.
  - Bots: `Brain->SightScale` from the dust. `UWowFxSubsystem`: the wind for dust and smoke each tick; the map's `ExponentialHeightFog` eased to the dust's density. HUD (top right): "Wind 24 km/h · headwind", and "Dust in the air", "Sandstorm…", "A sandstorm in N min".
  - Strings: weather.dusty, weather.storm, weather.storm_coming (en, ar).
- Independent review fixed before commit: the wind read at "now" made the owner and the server simulate different speeds (corrections every second or two in gusts): the move now carries its air time; the ground cache by distance differed between the two (now by the exact place); a sprint slowed by sand or a headwind below run pace cost no stamina; an effort cap the test bed does not have; a storm coming not told during dust.
- Tests: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `178 tests, 13623 checks, 0 failed`, unity build clean. Godot `166 tests, 5 failed assertions` (the same 5 voice-script failures as before). Unreal code not compiled.
- To check on the PC: that a landscape's layer physical materials come back from the ground trace; corrections in `p.NetShowCorrections 1` walking into a gust with 100 ms of lag; the fog density that reads as a storm on the real map (balance `WeatherStormFog`).

### 2026-10-31 (night) — Skills train in Unreal (server), recorded by the backend

- Found: `Wow::Progression::Train` was never called on the Unreal side, so skills never grew there (CLAUDE.md section 4: start at 50, grow only from the relevant activity).
- Rules: `Wow::Training::Meters` (sprint and march units as the test bed's player), `Wow::Training::Pending` (the batches: one event per activity within one event's limits and one day), `Wow::Training::Merge` (keep what was learned over an older copy), `TrainResult::Xp`, a NaN intensity refused, activity `aimed_hit`, balance `SprintTrainingMeters`, `MarchTrainingUnits` (data asset regenerated: 121 fields). Tests: training_tests.cpp (4).
- Backend schema 11 (`011_skill_events.sql`): `skill_events`, `character_practice`, `training_activities`, `wow_add_skill` (audited; gains 0–5; skills held to 100; the activity's own skills only; the day's practice); `wow_add_xp` refuses an id reused for another character; skills revoked from the application role; `POST /v1/characters/{id}/skill`; the character's `practice` in its GET; a save ignores skills.
- Unreal:
  - `UWowVitalsComponent::Train` / `TrainAimedHit` (players only, not before the record arrives); the meters in the tick; a jump costs `JumpStaminaCost` (it was free) and trains when paid; a landed blow or shot on a training target trains.
  - `AWowGameMode::IsTrainingTarget` (Life: game and raiders), `OnTrained` (the record keeps it; summed per character and activity), `FlushTraining` (30 s, the day, the limits, logout, EndPlay), `WorldCalendarNow`, `WorldDay`.
  - `UWowBackendSubsystem::QueueSkill` (lane `char:`), the record's `practice` parsed; respawns and record refreshes keep what was trained (`Merge`).
- Independent review fixed before commit: free jumps farmed fitness and experience; hits on friends, sleepers and bodies left behind trained; skills still writable by a save (double counting); a skill at 100 dropped the training's experience; one event per unit would have flooded the outbox and the database (now summed); a reconnect then a death could lose training (merged back into the record); training before the record arrived; a reused id answered with another character's data; a tiny number raised an error in the database; any activity could raise any skill.
- A verification review of the fixes found them in place; on its advice the batching moved into the rules with a test.
- Tests: see the run below. Unreal code not compiled.
- Run: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `182 tests, 13663 checks, 0 failed`, unity build clean; `pytest backend/tests`: `43 passed`; Godot `166 tests, 5 failed assertions` (the same 5 voice-script failures).
- Manual step for the owner, on a deployed backend: run `python3 backend/db/migrate.py <owner connection>` to apply schema 11 (correction: an earlier draft of this entry said it applies itself on start; it does not).

### 2026-10-31 (night) — The character sheet; points spent as events

- Unreal: `FWowProgress` (owner-only, on the vitals: level, experience, next level, points, age, proficiency, attributes, skills), `UWowVitalsComponent::ServerSpendPoint`, `AWowGameMode::OnPointSpent` (the record by name, the training held sent first), `UWowBackendSubsystem::QueuePoint`; the controller's Tab / view button (`IsSheetOpen`, `SpendPoint`); the HUD's sheet (`SWowHud::MakeSheet`). String `sheet.close_hint` (en, ar).
- Rules: `Wow::Training::Merge` keeps levels and their points and no longer touches attributes; `Balance::MaxFreePoints` (AddXp holds to it; data asset: 122 fields). Test `training_merge_keeps_levels_not_attributes`.
- Backend schema 12 (`012_point_events.sql`): `point_events`, `wow_spend_point` (once per id, never below 0 points or past 20, an id of another character refused, audited); `POST /v1/characters/{id}/points`. Test `test_points_spent_once`.
- After a match, `RefreshRecords` reads a character again only once its `char:` lane is empty, again if something was sent meanwhile, every 5 s and then every 30 s until read (a warning after a minute).
- Independent review fixed before commit: a default (guest) body's attributes merged into the character as if spent; level-ups earned on the body not on the record (the same point given twice); a refused point kept on the record; "+" kept focus (Space pressed it again); clipped text; the cap typed in the HUD; a click swallowed by the eat/drink pace, and spending while dead or asleep; a progress copy built every tick. A verification review then found and fixed: a point spent while the record was being read lost from it; the refresh giving up after a minute and reading everyone again each try; the free-points bound named by the level cap; a spend sent though the record had no such point.
- Tests: see the next run. Unreal code not compiled.
- Run: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `183 tests, 13670 checks, 0 failed`, unity build clean; `pytest backend/tests`: `44 passed`; Godot `166 tests, 5 failed assertions` (the same 5 voice-script failures).
- Manual step for the owner, on a deployed backend: `python3 backend/db/migrate.py <owner connection>` (schemas 11 and 12).

### 2026-10-31 (night) — Section 4 audit: rules that were not applied in Unreal

- An audit (every item of CLAUDE.md section 4 against the Unreal call sites) found, besides the two fixed earlier tonight (the ground and wind; training): aging never happened; Tactics had no activity; bots never had night, never shared sightings, never lost heart for a fallen friend; the spread ignored Marksmanship, Reflexes and fatigue; natural healing went past the injury threshold after one tick (also in the test bed). All closed, see DECISIONS. Still open from the audit: guns, ammunition and armour weigh nothing in the carry load; Reflexes do not touch the fist's cooldown or the jump; loot in a combat operation lies for anyone, not "for the killer"; no wind ambience sound or bullet drift.
- Rules: `Progression::AgeOnDay`, `CatchUpBirthdays`, `Character::StartDay`, `Balance::WorldDaysPerYear`; `Vitals::AimFactor` (+ 4 balance fields), `Loadout::AimFactor`, `WeaponSim::AimScale`; `Wow::Weather::Sun` (+ 5 balance fields); activity `operation`; `Vitals::IsInjured` and the heal cap inclusive (also `core/vitals.gd`, `core/needs.gd`). Data asset: 132 fields. Tests: aging, aim factor (and a tighter cone on the loadout), the sun and moon across the day, the injury cap over 100 ticks (C++ and Godot).
- Backend: GET character gives `created` (unix seconds: the age counts from that day); schema 13 (`013_training_operation.sql`).
- Unreal: the vitals catch up birthdays (quietly on a new body, a toast on the day); bots report the foe they see to the bots that may fight it, every 2 s, and `TellFriendDown` from `OnSoldierKilled`; Life bots' night by the world's hour; `UWowFxSubsystem::StepSun` (moved only when it changed); escorts and first-time story wins train Tactics; the weapon steps take the body's `AimFactor` (the owner from its replicated sheet). Unreal automation checks for the aim, the sun, aging and the going.
- Independent review fixed before commit: a body healed to exactly 30% was capped but not injured; raiders heard about another caravan's player; a replayed story mission trained when the done-list had not been read; the night light shone from under the ground (now the moon's, from above, the light out in the twilight); the sun moved every frame; dust did not dim maps without fog; aging at the test bed's rate would have aged every account by real time in weeks (now 30 real days a year); the aim's float rounding. A verification review checked the sun's light with a 1 ms sweep over the day (no flash at the sun/moon switch).
- Tests: see the next run. Unreal code not compiled.
- Run: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `186 tests, 13711 checks, 0 failed`, unity build clean; `pytest backend/tests`: `44 passed`; Godot `166 tests, 5 failed assertions` (the same 5 voice-script failures); `gen_balance_asset.py --check` and `make_data.py --check` up to date.
- For the owner on the PC: the map's sun must be a Movable directional light for day and night (and Lumen needs it so anyway); a deployed backend needs `migrate.py` (schema 13).

### 2026-10-31 (night) — The audit's next items: gear weight, Reflexes, Agility

- Data: `data/weapons/weights.json` → `make_data.py` → `Weapons.csv` columns WeightKg, RoundKg → `FWowWeaponRow` → `WeaponData`.
- Rules: `Loadout::WeightKg`, `Armour::WeightKg`, `Character::GearKg` in `Vitals::LoadKg`; `Loot::WantsAuto(..., RoomKg)`; `Melee::Striker::Step(..., TimeFactor)`. Tests: gear weight and overload, auto pickup by room, Reflexes and the fist.
- Unreal: the server's weapon step gives the vitals the weapons' weight (the armour added there); `FWowProgress` LoadKg, CarryKg, bOverloaded (the sheet's "Carried load: x / y kg", the HUD's "Overloaded"); the loot subsystem passes the room left; the fist's cooldown by Reflexes; `UWowVitalsComponent::JumpFactor` sets the jump each tick (server and owner). String `hud.overloaded` (en, ar).
- Independent review fixed before commit: an auto-picked heavy gun could overload a body unasked; an empty second long gun weighed nothing though carried; the overload not shown anywhere; a NaN row weighing 30 kg; the vest's weight for what it stops. Known: crossing the capacity changes the replicated speed factor, so the owner is corrected once per crossing (as an injury already does).
- Tests: see the next run. Unreal code not compiled.
- Run: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `189 tests, 13729 checks, 0 failed`, unity build clean; `pytest backend/tests`: `44 passed`; Godot `166 tests, 5 failed assertions` (the same 5); generators up to date. On the PC: reimport `Content/Data/Weapons.csv` (two new columns).

### 2026-10-31 (night) — Wounds; the wind's sound

- Rules: `Wow::Wounds` (Rules/WowWounds.h/.cpp: ZoneOf, DamageFactor, OnHit, Bleed, Bandage, Mend, SpeedFactor, AimFactor); `Character` BleedRate, bLegWound, bArmWound; `Vitals::SpeedFactor` limps; `Needs::TickHealth` does not heal a bleeding body; `Loadout::HealChoice` with `bBleeding`/`bLimbHurt`; `LifeSave` keys; 11 balance fields (data asset: 143). `Wow::Sound::EnclosureOf`, `WindDb` (the test bed's ambience). Tests: wounds_tests.cpp (4), the wind's loudness.
- Unreal: the shot's zone from the victim's pose at the shot's view tick, the zone's damage, armour only on torso and head, `UWowVitalsComponent::Wound` / `Treated` / the bleed tick (credited, no bot reaction), `ApplyDamage(..., bArmoured, bReact)`, `LastThrough`; FWowProgress bleeding/leg/arm (the HUD's "Bleeding", "Leg hurt", "Arm hurt"); an arm wound on the aim (server and owner); bots bandage themselves out of a fight; Life keeps wounds through a logout and between servers. `UWowSoundSubsystem::StepWind` (a looping 2D wind, louder in a gale and a storm, muffled under roofs and inside walls); `import_sounds.py` imports `assets/audio/ambience` as loops. Strings hud.bleeding, hud.leg_wound, hud.arm_wound.
- Independent review fixed before commit: bleed-outs credited to nobody; bots never treated wounds (and then held the button for nothing); the vest covered limbs and was judged after it wore; flank shots nearly all arms (then nearly none: now by the angle round the body); the wind as a UI sound playing in a pause and in menus, its rays meeting people and trees; the credit kept after a treatment or lost at the most bleeding; a kept bleed not held to its most; a key name in a hint.
- Known: an arm wound or a kit changes the aim's cone on the server a round trip before the owner draws it.
- Tests: see the next run. Unreal code not compiled. On the PC: run `import_sounds.py` again (the ambience folder).
- Run: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `194 tests, 13777 checks, 0 failed`, unity build clean; `pytest backend/tests`: `44 passed`; Godot `166 tests, 5 failed assertions` (the same 5); generators up to date.

### 2026-10-31 (night) — Falls and broken legs

- Rules `Wounds::Fall` (+3 balance fields: data asset 146). Test: from 1, 3, 4, 6, 15 m.
- Unreal: `AWowCharacter::Landed` (the fall's speed before the movement zeroes it) → `UWowVitalsComponent::Fell` (server: the damage, unarmoured; a "leg broken" toast). String toast.leg_broken (en, ar).
- Not separately reviewed yet (small); in the next review batch.
- Grenades too: what a blast's fragments put through the armour opens a wound (a leg when it went off below the waist), credited to the thrower.
- Bots following a goal that walks (companions keeping with the player, the mode's objective) ask for a new way once it has gone 6 m on, or when they are there (the test bed's FOLLOW_REPLAN), not on every metre: the "companions re-plan every tick" item is closed.
- The caravan on clients: no longer plain replicated movement (it stuttered). The server sends its place on the route, its pace and the time (`FWowCaravanTrack`) only when the pace changes, the clients' reckoning would be half a metre off, or every 2 s; each client moves it along the route itself between, eased onto each correction. Closes the "caravan movement without client smoothing" item. Unreal code not compiled.
- Review of the last four small changes (falls, fragments, followers, the caravan) fixed: a caravan destroyed while moving ran on for 3 s on clients (now halted); fragments never struck a crouched soldier's legs (measured from the feet now) and the vest took a leg's blast; the route looked up by name every frame on a client (now the route actor itself is sent); a big first correction glided (snaps beyond 3 m); a "leg broken" toast for a fall that killed. Known: a raider set down on a tree's canopy could fall far enough to be hurt; a game teleport keeps the body's velocity.

### 2026-10-31 (night) — Bullet drift in the wind

- Rules: `Wow::Ballistics::DriftAt`, `Drifted` (WowWeather.h/.cpp), `WeaponData::DriftK`. Test: drift at 30 and 300 m, head- and tailwinds, the other side, the 3° cap, unit length.
- Data: `drift_k` per class in `data/weapons/weights.json` → `Weapons.csv` DriftK (written without an exponent) → `FWowWeaponRow`.
- Unreal: the hit test follows the bullet's way (see the drop entry below: `BulletWay`, `ResolveShot` by segments; the first version's single bend from `FirstContact` was replaced before release). On the PC: reimport `Weapons.csv`. Unreal code not compiled.
- Run: `sh unreal/RulesTests/run.sh`: each `196 tests, 13794 checks, 0 failed`, unity build clean; Godot `166 tests, 5 failed assertions` (the same 5); generators up to date.
- Bullet drop too: `Ballistics::DropAt`, `Dropped`; the bullet's way `Ballistics::Path` (drift and drop, the slope's cosine), `MostStray`, `AimFor` (bots); `WeaponData` MuzzleSpeed, ZeroRange from `weights.json` → Weapons.csv columns MuzzleSpeed, ZeroRange → `FWowWeaponRow`; the server's hit test (`UWowWeaponComponent::BulletWay`, `ResolveShot` segment by segment) and the owner's tracers follow it; bots allow for it. Tests `ballistics_drop`, `ballistics_path`.
- Independent review fixed before commit: one bend aimed by the straight line's first contact made a hold-over or a hold into the wind miss (and a soldier the bullet passes over could be hit): now the curved way itself is tested; the server and the shooter took the wind at different moments (now at the shot's view tick, clamped); bots never allowed for either; every pellet paid twice for a correction smaller than its spread (now straight when it would stray under 15 cm even in the strongest wind, decided per weapon); slopes dropped as much as level ground. A verification review (a probe of the server's segment test: hold-overs at 500 m and into the wind at 300 m now hit; no miss across a segment's joint) then had the soldiers and game sampled once per shot (not per segment) and only those near a segment tested, the joints overlapped 5 cm, and only gravity's part scaled on a slope. Known: other machines draw a long shot's tracer and its crack along the straight line to its end.
- Run: `sh unreal/RulesTests/run.sh`: each `198 tests, 13817 checks, 0 failed`, unity build clean; Godot `166 tests, 5 failed assertions` (the same 5); generators up to date.
- Raiders are set down on the navigation mesh (walkable ground, never a tree's crown), the trace from above only where there is none; a story teleport stops the body (it kept its speed). Both known items closed. Unreal code not compiled.
- Life mode's key for a guest without an online identity is its connection's number, not its name: two development guests called the same no longer share a body (such a guest is a stranger after a reconnect). Item closed. Unreal code not compiled.
- Shops' purses: `AWowLifeGameMode::TopUpPurses` (checked every minute; once a world day: each shop its stalls name, read with `UWowBackendSubsystem::LoadAccountMoney`, topped up to `ShopPurseFloor` by a reward `purse:<shop>:<day>`). Data asset: 147 fields. The "purses are finite" item closed. Unreal code not compiled.
- Review of the purse top-up fixed: a sale still queued for a shop read as too little money (an overpay): a shop with anything waiting to be sent is skipped until the next minute; the day was marked before the reads, so one failed read lost the shop its day (now kept per shop, marked only after a good read); the day came from the defaults when nobody was in the world (now skipped); a long shop name cut the reward's id (now its checksum); the account filter for reads now matches the backend's own names (`char:`/`container:`/`shop:` and 1 to 60 of `A-Za-z0-9_.-`). A story bot brought back after falling forgets its old path. A world day is 24 real minutes at the default time scale. Unreal code not compiled.

### 2026-10-31 (early morning) — The view's feel and rain (work in progress)

- View feel: `Wow::View::Hands` (the hands' sway behind a turn, the steps' bob, the sprint's lowered weapon, the camera's roll with steps and a sidestep, the aimed breath on the owner's look, faster and wider winded and tired); 11 balance fields. Unreal: `AWowCharacter::Arms` (first-person arms on the camera, owner only; the mesh is set by the art), `StepFeel`.
- Rain: `Weather::Kind::Rain` (out of the clear share: storms and dust unchanged), `Sky::Rain` and `Sky::Wet` (the ground soaks and dries), `SightIn`, `ThirstIn` (thirst may now go down to half), `FogIn`, `HearingIn`, `Held`; `Ai::Brain::HearScale` (rain covers footsteps); 7 balance fields (data asset: 165). Unreal: the effect set's `Rain` (Niagara round the camera) and `Weather` (a parameter collection: Wet, Rain, Dust), fog and sun from the whole sky, the HUD's rain line (string weather.rain), `-WowWeather=rain`.
- Run: the quick rules build (g++ -Werror): `200 tests, 13858 checks, 0 failed`. Not run yet (the run was stopped): the full `run.sh`, the generators' check, Godot. Not independently reviewed yet. Unreal code not compiled.
- Five CC0 Poly Haven texture sets (docs/ASSETS.md, 2026-10-31); city roads now real asphalt. Not yet seen in a render (the comparison run was stopped). Texture imports of seven earlier sets corrected to VRAM compression with mipmaps. Note: the branch `unreal-prep` (the owner's Mac, 24 commits of Godot work today) and `unreal-start` (this branch) have diverged from main; a merge between them awaits the owner's yes.

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

### Oct 30 — Movement feel as the owner's S.T.A.L.K.E.R. 2 clip (branch `unreal-prep`)

- **Before** (measured on a fixed course, `tools/feel_clip.gd` under Godot's movie maker at 60 fps):
  - the weapon's sway answered only mouse and touch movement, per frame (so more at low frame rates); a gamepad or scripted turn of 1.2 rad left it dead still;
  - nothing moved standing still;
  - the view rolled only with steps and sidesteps.
- **`Viewmodel`:**
  - the sway is taken from the view's own turn rate (yaw, pitch per second), so every input feels it. The weapon is held back `SWAY_LAG` (0.03 s) of the turn, at most `SWAY_MAX` (0.12 rad), on a spring (`SWAY_STIFF` 110, `SWAY_DAMP` 15) stepped at 120 Hz;
  - breathing when still: `BREATH_AMP` 0.007 rad at `BREATH_RATE` 0.25 a second, with a slower drift to the side; a third of it aimed, none at a walk;
  - static `sway_target`, `sway_step`, `breath` for the tests.
  - `add_look` is gone, with its two calls in `Range`.
- **`NetPlayer`:** the view rolls into a turn, `turn_roll(rate)`: `TURN_ROLL` 0.006 rad per rad/s, at most `TURN_ROLL_MAX` 0.018 (about 1°), eased, mostly gone aimed.
- **Unchanged:** the step bob. It was already by speed, two steps a second walking to three running, raised to 3.4 cm on the owner's word "flat, as if 2D" (Oct 28).
- **After, the same course:**
  - turning right at 2.4 rad/s, the weapon falls behind to 0.071 rad (about 4°) at the end of the half-second turn;
  - on the stop it catches up in about 0.25 s, swings 0.007 rad past the middle and settles;
  - the view rolls 0.0135 rad into the turn, level again in about 0.4 s;
  - standing, the weapon rises and falls 0.0068 rad with the breath;
  - walking, the camera's roll is as before (±0.0095 rad).
- **Shots:**
  - `docs/shots/feel_turn_before_after.png`: the weapon at the peak of the turn, before (left) and after (right);
  - the side-by-side video is `feel_before_after.mp4` in the session's scratchpad (not in the repo).
- **New unit tests** (`tests/unit/test_feel.gd`, 4 tests):
  - the sway trails each way, its limit, at most a fifth past the middle, back within 0.6 s, a quarter aimed;
  - the same end at 30, 60 and 120 fps;
  - breathing: its size, none walking, a third aimed;
  - the turn roll: its direction and limit.

### Oct 30 — Bots heal themselves (PUBG's bots), and the crouched healing pose fixed

- **Before:** a hurt bot stayed hurt until it died or the round ended; it carried bandages but never used them.
- **`BotBrain`:**
  - below `HEAL_BELOW` (60) health, carrying a bandage or a kit, and with no enemy in sight for `HEAL_HIDDEN` (3 s) or not fighting, it crouches where it is, faces where the enemy was last seen and heals (`_wants_heal`, `_heal_step`);
  - an enemy coming into sight sends it back to the fight.
  - The time out of sight is its own count (`_out_of_sight`). The fight's count stops while the bot hides on purpose, and that is just when it should heal; with that count, a bot behind cover in the game never healed (found on the first in-game try, `tools/bot_shot.gd`).
- **Found in the game:** crouched, the healing hands stayed at the standing chest's height (1.3 m), above the crouched head, so the bot looked as if it gave itself up. `SoldierModel` now lowers them with the crouch (0.5 m, from `animate`'s crouch; `ARMS_CROUCH_DROP` since the next entry). `tools/action_preview.gd` takes `crouch` to show it.
- **New BOT checks:**
  - a bot at 40 health with a bandage and nobody in sight starts a bandage, crouched;
  - it reaches 55 with one bandage left;
  - at 70 health it does not heal.
- **Shot:** `docs/shots/bot_heal_before_after.png` (`tools/bot_shot.gd`: a bot 4 m off at 40 health, blinded, 8 s). Before, it stands; after, it crouches with the bandage (the log: 2.2 s of it left).
- Tests (both steps): unit 176/0 (four new), OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 14/0 (three new), MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Crouched grenades: the arm in reach, the grenade in the hand

- **Before** (seen in `tools/action_preview.gd <out> cook crouch`): crouched, a cooked grenade's hand target stayed at the standing height (1.72 m), 0.81 m from the lowered shoulder, out of the arm's reach. The arm stretched straight up and the grenade, carried by the target, hung in the air above the hand. A throw's arm went over the head the same way.
- **`SoldierModel`:**
  - every arm move but a climb is lowered with the crouch (`ARMS_CROUCH_DROP` 0.5 m, the healing fix's drop made general);
  - static `action_hands(arm, crouch)` places the hands.
- **Shot:** `docs/shots/grenade_crouch_before_after.png`. Above, before: the cook, with the grenade in the air, and the throw. Below, after: the grenade in the hand behind the head, the throw at head height.
- **New unit test** `test_arm_moves_reach_crouched`: standing and crouched, the cook's, throw's and heal's hand is within 0.68 m of the shoulder; a climb is not lowered. The old placement fails it (cook crouched 0.81 m).
- Tests: unit 177/0 (one new), OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 14/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Bots and other players drawn smoothly (their judder found and fixed)

- **Found:** measuring smoothness after the owner's clip, `--wow-hitch` (Riyadh, 6 bots, window in front) showed frames where a bot's or player's drawn model moved more than 1.6 times as far as the frame before: 12.6%, 9.7%, 10.7% and 5.7% at 50-60 fps. The townspeople were at 0.1%. The earlier attempt (Oct 24) had been reverted with the cause not found.
- **Cause:**
  - two new measures in `tools/hitch_log.gd`: the bodies tick by tick, and each body step against the step before it. The bodies step every other tick (85-95% of ticks still), evenly: 0.0-0.3% jumps step to step, so the movement itself was smooth.
  - The drawing was not. `NetPlayer._between_steps` noticed a new step in the frame and stamped it with the tick count then; when a frame ran two ticks, a step was put a tick late and the model jumped.
- **Fix:** `NetPlayer._physics_process` (server's bodies only) takes note of each step in the tick it is made. The Range moves the bodies earlier in the same tick. `_between_steps` only draws between the last two.
- **Measured** (`--wow-hitch=50`, Riyadh, 6 bots; new `--wow-hitch-fps=<n>` holds the frame rate, not saved; before and after run back to back):

  | Frame rate | Before | After |
  | --- | --- | --- |
  | 45 fps (a phone's) | 17.9% | 0.0% |
  | 30 fps | 1.3% | 0.1% |
  | about 67 fps | 2.7% | 0.0% |

  Townspeople unchanged (0.1%).
- **New BOT check:** at 45 fps a walking bot's drawn place (body plus `_between_steps`) moves evenly: 0.0% of 179 frames jump. With the old code the same check fails: 6.4% of 125.
- **No still shot:** the change is in how evenly the models move from frame to frame, which one picture cannot show; the numbers above are the before/after.
- **Note:** during the low-fps runs the automatic quality step lowered the saved graphics tier (Medium to Low). The owner's `settings.cfg` was restored from its backup (MD5 checked).
- Tests: unit 177/0, OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 15/0 (one new), MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — The first seconds of a match without the stutter: shaders compiled under the loading screen

- **Found:** `--wow-hitch` (Riyadh, 6 bots) now prints, for each long frame, what came into the scene the frame before (`node_added`), whether the player is alive, and whether the frame was under the loading screen. The first second of play ran 15 frames of 40-140 ms with nothing new on screen: the map's shaders compiled on its first sight, after the loading screen had gone.
- **`Range`:**
  - `_hide_loading` (now awaited, host and client) first runs `_warm_view`: a camera at the start of play looks round `WARM_TURNS` (8) ways, two frames each, while the screen is still up; then the screen goes.
  - The host's server starts after it, so nobody plays under the screen longer.
- **Measured** (the first 5 s after the loading screen; two runs each, back to back; the owner's `settings.cfg` restored after each):

  | | Before | After |
  | --- | --- | --- |
  | Frames over 40 ms | 40 and 35 | 17 and 9 |
  | Their total | 2,563 and 2,282 ms | 780 and 480 ms |
  | Worst frame | 150 and 146 ms | 59 and 67 ms |

  13 long frames moved under the screen, which stays up about a second longer.
- **Also seen, not fixed yet:**
  - the moment the player dies, a 150 ms frame: the killer's weapon model (`Spart_*` parts) is drawn the first time;
  - the first near hit, 142 ms.
  - On this run the player was killed by a bot 2 s after spawning (spawn too near the bots), a separate fault to look at.
- **No still shot:** the change is in how long frames take, which a picture does not show; the numbers above are the before/after.
- Tests: unit 177/0, OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 15/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Free-for-all spawns away from enemies

- **Found:**
  - the first-seconds run above had the player killed 2 s after spawning;
  - `--wow-hitch` now prints the nearest living enemy at each of the player's spawns;
  - in free-for-all (the default mode) on a city map, players and bots respawned at a place picked by number alone (`randi() % 8`). The first bot started at street points 0-4, next to the player's 0-1.
- **Before** (Riyadh, 6 bots, 60 s, two runs):
  - nearest enemy at spawn 36.0, 7.2, 8.1, 3.7, 5.1, 10.0, 34.8 and 17.3 m: 7 deaths in a minute;
  - then 12.0, 5.9, **0.0**, **0.1**, 60.0 and 15.3 m: twice on top of a bot.
- **`Range._ffa_spawn`** (as Call of Duty's): of `SPAWN_TRIES` (12) places, the one farthest from the nearest living other body (static `farthest`). It is used for every free-for-all respawn and a bot's first spawn; team modes keep their team ends.
- **After**, the same runs: 84.0 and 65.7 m (one death in the minute), then 84.0 and 51.6 m.
- **New unit test** `test_spawn.gd`: the place farthest from one enemy; with two, the nearest enemy decides, not the average; with nobody else, the first place.
- **No still shot:** this is where bodies start, not how anything looks; the distances above are the before/after.
- Tests: unit 178/0 (one new), OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 15/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — The death stall and the late stalls looked into (no game change)

- **`tools/death_probe.gd`** (`--wow-death-probe`):
  - a bot model's fall the first time (the ragdoll built) is 0.9-2.5 ms, again 0.2-0.3 ms;
  - after the player is killed, the longest of the next 30 frames is 32 ms on the range and 15-17 ms in Riyadh (two runs).
  - The 150 ms frame seen at a death in the first-seconds run (at 1.95 s) is not there any more: it was in the first seconds' shader compiling, which the loading screen covers now.
- **`--wow-hitch`** now also counts the point and spot lights on at each long frame.
  - The late stalls of a minute in Riyadh (90-150 ms at 10.9, 15.5, 33.6 and 46 s; one stretch of 120-150 ms frames from 40 to 46 s) had nothing new in the scene and the same one light on.
  - The worst frames had 128-133 ms of processing and 55-194 ms of physics: the whole machine was slow, not the drawing.
- **The machine's load:** the 1-minute load average was 14.4 on four cores. Unreal's ZenDashboard (started with the engine) took 93% of a core, and a virtual machine (`com.apple.Virtualization`, 3 GB) about 20%.
  - Frame-time numbers taken today vary with that load; before and after were always run back to back.
  - Left to the owner whether to close them (not this side's processes).

### Oct 30 — Bots smoke before healing; smoke goes off on the ground; the bots' clocks ran at half speed

- **Bots' smoke** (`BotBrain._wants_smoke`, as PUBG's bots):
  - when: hurt below 60, in a fight seen within the last 3 s (so no healing yet), with a smoke and a bandage or kit, the enemy 18-45 m off;
  - what: the bot stops and lobs the smoke between them, halfway, at least `SMOKE_MIN_THROW` (10.5 m) out and 6 m short of the enemy; at most once in 20 s;
  - then: it heals behind the cloud. The bots could not see through smoke before this; now they make use of it.
- **What the first tries found:**
  1. A low throw 5 m out hit the ground at 18 m/s and rolled on its whole fuse, to the enemy's feet (13.7 m of 16).
  2. A throw leaves at most 1.4 rad up (`GrenadeSim.throw_velocity`), so the shortest lob is about 10.5 m.
  3. Thrown on the move, the bot's own speed carried it 10 m on, so the bot stops first.
  4. A high lob is in the air about its whole 3.5 s fuse, so **every smoke lobbed high went off 4-5 m up**, hiding nobody (players' lobs too).
- **`GrenadeSim.waits_to_land`** (smoke only): a fuse spent in the air waits for the first touch of the ground (at most `LAND_WAIT` 10 s late); `landed` is set on a ground hit. Frags and flashes go off where their fuse ends, as before. Server and clients step the same sim.
- **The bots' clocks** (`Range`):
  - the bug: a near bot thinks every `BOT_THINKS` (2) ticks but was given one tick's time, a far one every 4 given 2. So every clock in the brain ran at half speed: its turning (`TURN_SPEED`), the 3 s before healing (6 s), the grenade waits, a flash's blindness, losing the enemy (`LOSE_AFTER`).
  - the fix: the brain is given the time since it last thought.
  - The side effect: bots turn at their intended speed, twice what they did, and see a player sooner. They are harder. The out-of-sight healing check now blinds its bot, as its words always said; it had only passed because the slow bot had not turned to the player yet.
- **New checks:**
  - unit: a smoke lobbed high goes off on the ground after its fuse, a frag thrown the same way up in the air;
  - BOT: a hurt bot fighting the player 24 m off throws a smoke; it goes off between them (12.2 m towards the player of 24, 0.4 m off the line) on the ground (0.1 m up), and the bot heals behind it.
- **Shot:** `docs/shots/bot_smoke_heal.png` (`tools/bot_shot.gd --wow-bot-smoke`: the bot 24 m off at 40 health with a smoke).
  - Left, 1.5 s after the cloud: the cloud on the ground between them, the bot behind it.
  - Right, 3 s later: the bot crouched with its bandage (3.2 s of it left), half beside the cloud: it had sidestepped in the fight before healing. It does not yet move behind its own smoke.
- **Before:** the bots never threw a smoke (no picture: there was nothing to show).
- Tests: unit 179/0 (one new), OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 19/0 (four new), MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — The bot hides behind its smoke, and the smoke hides it to the ground

- **Seen in the last shot:** the bot healed half beside its cloud.
  - It reached a point behind the cloud in 2 s, before the cloud had spread (2.5 s), then the fight took it on sideways and forward through the smoke. It healed 3.6 m past the cloud on the player's side (the new check's first run).
  - The cloud itself was bare at the bottom: every puff drifted 0.8 m up over its life, and a crouched bot behind it showed under it.
- **`BotBrain`:**
  - after a smoke throw the bot goes `SMOKE_BEHIND` (4 m) behind where it goes off, on the line from the enemy;
  - it **waits there crouched**, facing the enemy, until it can heal (at most `SMOKE_GO` 9 s in all);
  - healing comes first once it may.
- **`SmokeCloud`:** the first `LOW_PUFFS` (14) keep to 0.35-0.9 m up, nearer the middle (0.55 of the radius) and a quarter bigger, and do not drift; the others as before.
  - Tried in turn: 10 low puffs across the whole cloud (the bot faint), 14 (much the same), 14 near the middle (hidden).
- **The BOT check:** the bot heals behind the cloud: 4.6 m beyond it from the player, 0.6 m off the line.
- **Shot:** `docs/shots/smoke_hides_bot_before_after.png`, the bot healing 4.5 s after its cloud. Left, before: the bot plain to see in front of the cloud's gap. Right, after: hidden behind it.
- Tests: unit 179/0, OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 19/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Bots flash and push (Call of Duty's)

- **Before:** bots carried a stun grenade and never used it.
- **`BotBrain`:**
  - when: with the enemy hidden 5-18 m off (`FLASH_NEAR`, `FLASH_FAR`), a bot with a stun grenade throws it there; always with no frag left, else `FLASH_SHARE` (40%) of the time. Cooked like a frag to go off on landing, lobbed over cover if the low way is blocked;
  - then: it keeps its back to it until it goes off (`_look_away_left`) and rushes, sprinting, where the enemy was for `RUSH` (3 s), fighting as soon as the enemy shows.
- **What the first tries found:**
  - the look-away was timed by the flight; a lob over cover flies longer than its fuse (3.7 s against 3.5), so the bot was still looking away 1.5 s after the flash and never rushed. It is now the fuse left after the cooking, plus 0.2 s;
  - the checks after it had picked up its leftovers. Each part now starts clean: no stun grenade in the frag check, the flash timers reset before the smoke check.
- **New BOT checks** (the player behind a wall 12 m off, the bot with no frag and one stun grenade):
  - the stun grenade is thrown;
  - the bot is blinded only 0.6 s by it (its back turned);
  - it is 4.9 m closer two seconds after it went off.
- **Shot:** `docs/shots/bot_flash_push.png` (`tools/bot_shot.gd --wow-bot-flash`, a camera above and to the side). Left, the flash going off over the wall the player hides behind, the bot back at its place. Right, two seconds later, the bot at the wall, 3.1 m from the player.
- Tests: unit 179/0, OP 56/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 22/0 (three new), MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — Leg hits do less (PUBG's and Call of Duty's limb damage)

- **Before:** a shot was a headshot (x2) or a body shot; a hit on the shins did what a hit on the chest did, and a vest took its share off it.
- **What else was looked at first:**
  - a bot shot from behind turns and fights in 1.0-1.2 s (three tries; the one that did not had the smoke of an earlier check in between), so no change there;
  - a bot already fighting one enemy still ignores being shot by another (`hear_shot` returns in combat). That is left for a check with two enemies.
- **`Hitscan.hit_pose`:** a body hit standing or crouched below `LEGS_TOP_STAND` (0.82 m over the feet, the hips) or `LEGS_TOP_CROUCH` (0.45 m) is `"legs": true`. Lying or sliding counts no legs.
- **`WeaponData.leg_multiplier`** (exported, 0.75 for every weapon now): `damage_at(distance, headshot, legs)`.
- **`Range._damage(..., legs)`:** the vest does not cover the legs (as PUBG's): a leg hit is taken whole and leaves the vest as it was.
- **Checks:**
  - unit `test_leg_hits`: 0.5 m standing is the legs, 1.2 m the body; crouched 0.6 m the body, 0.3 m the legs; lying none; a leg hit does 0.75; a headshot stays a headshot;
  - OP: with a vest, a 15-point leg hit takes 15 and leaves the vest at 88.
- **Shot:** `docs/shots/leg_hits_before_after.png` (`tools/hit_zones_shot.gd`): the zones drawn over the soldier standing and crouched. Left, before: head and one body. Right, after: the legs in blue, up to the belt; crouched, lower.
- **The first full run found two NET checks aiming at 0.8 m over the feet:** the lag compensation's three shots and the pistol's damage. That is the legs now (25 + 18.75 + 18.75 taken, and 15.75 for the pistol's 21). They mean body shots, so both now aim at the chest (1.05 m).
- Tests: unit 180/0 (one new), OP 57/0 (one new), NET 73/0 (two runs after the aim change), MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 22/0, MOVEMENT 33/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 30 — The ground underfoot: sand is slower than road (CLAUDE.md's surfaces)

- **Before:** online, every ground was the same. The surfaces table (`BalanceConfig.surfaces`: road 1.0, sand 0.86, rock 0.9, ...) was only used by the old survival world.
- **`FpsMovement`:** `step_velocity(..., ground)` scales the wanted speed (walk, run, sprint, crouch; not a slide); `surface_speed(cfg, name)` reads the table.
- **`NetPlayer._read_ground`:** after each move, the floor's collider's `surface` tag gives the share. Sand is sand; stone, metal and untagged ground are road. It is the same on the server and the client, so prediction holds.
- **A city's ground is one collider tagged sand under its streets** (`CityMap._ground`; the streets are drawn on it). Going by the tag alone, Riyadh's asphalt would be as slow as sand. So:
  - **`RoadGrid`** (`scenes/range/road_grid.gd`): the streets' cells (1 m) from the map's street data (points and width), asphalt and paving alike;
  - `NetPlayer.road_at` asks it;
  - Riyadh: 158 streets, a 2,209 x 2,831 m grid, 4% road. It takes 302 ms to build, so it is built under the loading screen (`_hide_loading`); the first 5 s after it showed 6 frames over 40 ms, the worst 54 ms.
  - The map's files (the other side's) are not touched.
- **Checks:**
  - unit `test_ground.gd`: the grid on a street, 3 m from its middle, off it at 6 m, round a bend, nowhere without streets; sand 0.86, road 1.0, an unknown ground 1.0; running reaches 3.80 m/s on road, 3.27 on sand;
  - MOVEMENT (a real body in a physics world): running on the untagged floor 3.80 m/s; on a patch tagged sand 3.27; on that sand where a street runs 3.80.
- **Shot:** `docs/shots/riyadh_road_grid.png`, the middle of Riyadh's grid (road grey, sand tan; tool `--wow-road-shot`). Speed itself does not show in a picture; the before is the same map with no ground counting anywhere.
- Tests: unit 182/0 (two new), OP 57/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 22/0, MOVEMENT 36/0 (three new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — A bot shot by a second enemy turns to them

- **Before:** a bot fighting one enemy ignored being shot by another (`hear_shot` returns in combat). Shot from behind while fighting someone in front, it kept on the one in front.
- **`BotBrain.was_hit(from, shooter)`** (called by `Range._damage` for a bot that is hit):
  - not fighting: as a heard shot;
  - fighting: the shooter takes its attention when its target is out of sight or the shooter is nearer. The shooter then counts as its target, in view out of the cone when near (as a target is), so the bot turns and sees them.
  - Hit by its own target, or by someone further than the target it sees: no change.
- **New MOVEMENT checks** (real bodies and a real `BotBrain` in the test's physics world):
  - fighting A 15 m in front;
  - hit by A: still on A;
  - hit by one 40 m behind while A is seen: still on A;
  - hit by B 10 m behind: turns to B (0.01 rad off) and fights B.
- **No still shot:** an in-game picture needs a second enemy for the bot, which the range with one player does not have; the checks above are the before/after (before, the bot stayed on A).
- Tests: unit 182/0, OP 57/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 22/0, MOVEMENT 40/0 (four new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — Tactical sprint (Call of Duty's)

- **Before:** one sprint speed (5.6 m/s).
- **`NetInput.TAC_SPRINT`:**
  - keyboard: Shift tapped twice within 300 ms, held on the second (`Range._tac_held`);
  - phone: the thumb pushed past the run mark to a second mark above it (`TouchControls.TAC_PAST`, 2.1 rings; the mark shows while running and lights up when in it).
- **`NetPlayer`** (server-decided, predicted the same way):
  - `TAC_SPEED` (1.25) times the sprint for `TAC_TIME` (3 s), then a plain sprint; `TAC_REST` (6 s) before the next;
  - stopping the sprint cuts it short and it rests all the same (`_step_tactical`);
  - its state (`tac_left`, `tac_rest`) rides in the snapshot as `S_TAC` (the ack moved to 21).
  - `FpsMovement.step_velocity(..., tactical)` applies it to the sprint only. On sand it is 0.86 of that too: 6.02 m/s measured on the range.
- **`Viewmodel`:** the rifle comes up before the face, muzzle up, while it lasts (`TAC_OFFSET`, `TAC_ROT`).
- **New MOVEMENT checks:**
  - 7.00 m/s against 5.60;
  - a snapshot carries it;
  - back to 5.60 after 3 s, resting;
  - not again while resting; again once rested;
  - stopping cuts it short.
  - The keyboard's double tap and the phone's mark are not driven by a test (the checks feed the button).
- **Shot:** `docs/shots/tactical_sprint_before_after.png` (`tools/sprint_shot.gd`). Left, a sprint: the rifle low. Right, a tactical sprint: the rifle up.
- Tests: unit 182/0, OP 57/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 22/0, MOVEMENT 46/0 (six new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — Uphill slower, downhill a little faster (CLAUDE.md's slope rule)

- **Before:** a dune was run up as fast as flat ground.
- **`FpsMovement.slope_speed(cfg, normal, dir)`** (BalanceConfig's existing values):
  - uphill: -(grade x 1.8), at most -65%;
  - downhill: +(grade x 0.5), at most +12%;
  - across the slope, standing or flat: nothing.
- **`NetPlayer.floor_normal`:** read with the surface after each move. The share multiplies the ground's share in `step_velocity`.
- **Natural ground only** (tagged sand: the range's and towns' terrain, a city's ground): the first try counted a house stair's sloped collider as a hill, and the MOVEMENT check of walking up to the upper floor failed (y 1.83). Stone, metal and untagged ground count as flat.
- **Checks:**
  - unit `test_slope`: 1 in 10 up 0.82, down 1.05, across 1.0; steep up at most -65%, down at most +12%; flat and standing 1.0;
  - MOVEMENT, a 1-in-6 sand ramp in the physics world: up 2.29 m/s, down 3.54 m/s (each the expected value, with sand's 0.86). The stair checks pass again.
- **No still shot:** the change is in speed; the numbers above are the before/after (before, 3.27 m/s either way on that sand).
- Tests: unit 183/0 (one new), OP 57/0, NET 73/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 22/0, MOVEMENT 48/0 (two new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — Bullets that fly and fall (PUBG's long-range shooting): the DMRs and snipers

- **Before:** every weapon hit at once, in a straight line, at any range.
- **`WeaponData.bullet_speed`** (0: at once, as Call of Duty's): the DMR 850 m/s (`dmr.tres`), the catalogue's DMRs the same (their template), its snipers 900. The rifles, SMGs, shotguns and pistols stay instant.
- **`Range` (server):**
  - such a shot becomes a bullet in `_bullets`. The shot's sound, flash and the first stretch of its tracer go out at once (`_fire_bullet`);
  - each tick (`_step_bullets`) it flies a tick's stretch, falling (9.8 m/s^2). On the way it meets a wall, or a player **as they stood at that moment of its flight** (its view tick plus its age: a moving player has to be led);
  - it hurts by the distance flown (the weapon's fall-off), and its impact goes to every machine where it landed (`_rpc_bullet_lands`). At most 2 s or the weapon's range.
  - The hit test and the damage are now shared with the instant shots (`_bullet_best`, `_apply_bullet`, `_heard_shot`): the same rules for both.
- **The shooter's own client** draws only the shot and the start of its tracer for such a weapon (no predicted hit); the server says where it lands.
- **New NET checks** (on a clear 60 m lane of the range, the bullet slowed to 100 m/s for the check: 0.60 s of flight, 1.8 m of drop):
  - the shot does nothing at once;
  - aimed at B's chest it falls short (B still 100);
  - aimed above by the drop it hits, 0.61 s after the shot.
- **Not yet:**
  - the tracer drawn along the fall (it is drawn straight for its first stretch);
  - the scope's range marks for the drop;
  - bots leading and lifting their aim for it (their DMR shots fall short at long range).
- **No still shot:** the flight is in time; the check's numbers above are the before/after (before, B was hit at once wherever the aim was).
- Tests: unit 183/0, OP 57/0, NET 77/0 (four new), MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 22/0, MOVEMENT 48/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — Bots lead and lift their aim for bullets that fly

- **Before** (the step above left it open): a bot with a DMR aimed straight at the chest, so at range its bullets fell short and missed a moving target behind.
- **`BotBrain._aim_point`:** with a weapon whose bullet flies, the bot aims where the target will be when the bullet gets there (its velocity times the flight) and above it by the fall (g t^2 / 2). Only on a target it sees; the aim error and the recoil control are as before.
- **New BOT check:**
  - the setup: the bot holds the DMR, slowed to 100 m/s for the check (1.8 m of fall over 60 m), kept at its post 60 m off on the clear lane, the player kept on their feet, a hit read from the server's `last_hit_by`;
  - the result: it hits (`[-1, "dmr", 52]`). With the old aim the same check fails ("no hit").
- **No still shot:** the change is in where the bot aims; the check above is the before/after.
- Tests: unit 183/0, OP 57/0, NET 77/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0 (one new), MOVEMENT 48/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — Injured: a quarter slower below 30% health (CLAUDE.md's injury rule)

- **Before:** online, a player at 5 health ran as fast as one at 100. `BalanceConfig.injury_health_fraction` (0.3) and `injury_speed_penalty` (0.25) were only used by the old survival world.
- **`NetPlayer.injured()`:** alive and below the share. The step's speed share takes the penalty with the ground's and the slope's.
  - Health is in every snapshot, so the client predicts it the same.
  - No mode heals by itself online: it lasts until a bandage or a first-aid kit brings the player over 30%.
- **`FpsMovement`'s header** said ground, slope and injury were not applied; it now says what is.
- **New MOVEMENT checks:** at 25% health, injured, 2.85 m/s; at 40%, not, 3.80 m/s.
- **Not yet:** a limp to show it (first person and third), and bots weighing it.
- **No still shot:** the change is in speed; the checks above are the before/after (before, 3.80 m/s at any health).
- Tests: unit 183/0, OP 57/0, NET 77/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 50/0 (two new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — The injury felt: a limp in the first-person view

- **Before:** an injured player was slower (the step above) but the view walked as a sound one's.
- **`NetPlayer._camera_feel`:** injured and walking, the head drops `LIMP_DIP` (5 cm) on the hurt leg's step and leans to it (`LIMP_ROLL`, 0.035 rad), by the speed as the bob. Presentation only, on this machine.
- **Measured** with `tools/feel_clip.gd` (new `--wow-feel-hurt`: the player held at 25 health; new camera height column), the same fixed course, the 1.4 s of walking:
  - sound: camera 1.590-1.651 m, roll -0.0078 to 0.0086 (even);
  - injured: 1.571-1.643 m, roll -0.0063 to **0.0300** (to one side, each hurt step).
- **Shot:** `docs/shots/limp_well_hurt.png`, the same moment of the walk, sound (left) and injured (right: the horizon tipped to the hurt side). The video `limp_well_hurt.mp4` is in the session's scratchpad.
- **Not yet:** the limp on the third-person model.
- Tests: unit 183/0, OP 57/0, NET 77/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 50/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — The limp seen from outside (third person)

- **Before:** an injured soldier walked as a sound one, to everyone else (and in the third-person view).
- **`NetPlayer`, drawing:** injured (health rides in every snapshot, so every machine knows), walking, not riding or lying, the body dips `LIMP_BODY_DIP` (6 cm) and leans `LIMP_BODY_ROLL` (0.07 rad) on the hurt leg's step. The step phase is its own (`_limp_t`, a stride of `LIMP_STRIDE` 1.6 m), by the speed drawn.
- **Shot:** `docs/shots/limp_third_person.png` (`tools/bot_shot.gd --wow-bot-limp=<health>`: a bot walking across 8 m off, four frames a quarter second apart).
  - Above, at 100 health: upright, 1.38 m/s.
  - Below, at 25: leaning on the hurt steps, 1.04 m/s.
  - The first try put the bot at the player's height on rising ground, under the terrain; it stands on the ground's height now.
- No check of its own: it is drawing only (the injury itself is checked in MOVEMENT).
- Tests: unit 183/0, OP 57/0, NET 77/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 50/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — The phone APK still builds, with the microphone permission

- `Godot --headless --export-debug "Android Phone" builds/android/world_of_warriors_phone.apk` (the branch `unreal-prep` as of 5300279): done, signed (debug) and verified, **558 MB** (551 MB on Oct 29).
- `aapt dump`: package `org.worldofwarriors.testbed` 0.1.0, min SDK 24, arm64-v8a; permissions INTERNET, ACCESS_NETWORK_STATE, ACCESS_WIFI_STATE and **RECORD_AUDIO** (the voice chat's, from the local export preset).
- Not installed on the owner's phone: that waits for his word that the phone is free. The APK is not in git (`builds/` is ignored).

### Oct 31 — A flying bullet's tracer goes where it comes down

- **Before:** a DMR's or sniper's tracer was drawn straight for its first 68 m only (0.08 s of flight). A far shot's tracer stopped short of the target and never fell.
- **`Range.bullet_path(origin, dir, data)`:** the bullet's flight against the world (walls and ground; players aside), falling, tick by tick as the server flies it. The tracer is drawn to where it comes down, by the server for everyone (`_fire_bullet`) and by the shooter's own client for its predicted shot. What it hit, and its impact, still come from the server.
- **New NET check:** the slow bullet aimed at B's chest 60 m off: its path comes down on the ground 44.1 m out, short of B (as the bullet itself does).
- **Seen once:** two voice checks failed in one NET run ("voice to everyone: B hears A ... ([])") with the machine's load average at 7-8; the next two runs passed 78/78. Logged as intermittent under load, with the others.
- **No still shot:** a tracer lasts a few frames; the check above is the before/after.
- Tests: unit 183/0, OP 57/0, NET 78/0 (one new), MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 50/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.
- The five new sets' 1K phone copies (the 2K halved; the owner's Mac found the missing copies): Godot unit tests `183 tests, 0 failed assertions` (here, headless).

### Oct 31 — A far shot is heard late, by the speed of sound

- **Before:** another's shot was heard the instant its flash was seen, however far: the "far" recording past 45 m, muffled behind walls, filtered by distance (Godot's own), but never late.
- **`RangeFx.gunshot`:** beyond `SOUND_DELAY_FROM` (25 m) the sound plays `sound_delay` = distance / 343 m/s later. A shot 200 m off is seen 0.58 s before it is heard, after its bullet's crack goes by, as PUBG's. One's own shots are at once.
- **New unit test** `test_sound_delay`: 10 m at once, 200 m 0.58 s, 400 m over a second.
- **No still shot:** it is sound.
- Tests: unit 184/0 (one new), OP 57/0, NET 78/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 50/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — Bots kit themselves out in a combat operation (vests and helmets)

- **Worked in a separate worktree** of `unreal-prep` (the owner's checkout was left on `unreal-start`, as he had asked to test it).
- **Before:** an operation's bots went only for a gun, when unarmed. A vest or a helmet on the floor beside them stayed there.
- **`Range`:**
  - **when:** an armed bot, not fighting, without a vest or helmet;
  - **what:** it goes for the nearest one it lacks within `ARMOUR_REACH` (25 m), inside the circle, not a dead player's (those are taken from the crate), in clear view (`_armour_near`);
  - **how:** straight there and a metre past, set every tick, and walking over it takes it, as a player's walk does.
- **Found on the way** (each from a failing check):
  - the map's way between two points ended elsewhere, round the circle's middle, so it goes straight;
  - a way's point counts as reached 1.2 m short, exactly the reach for taking something, so the bot stopped at the edge and was sent off again. It now aims a metre past;
  - the OP checks' bots are kept standing (`bots_passive`); this check lets them move, holding their fire, and keeps its bot on patrol (a teammate's report sends a bot to see first);
  - the check's lambda had assigned to an outer variable, which GDScript does not carry out, so the check had not run at all.
- **The death crate's check** looked for "the first vest near where they fell". A bot that fell beside a loot vest it was going for made it find that one (condition 100, not their 60). It now looks only at what appeared with the death.
- **New OP check** (three runs, all passed): an armed bot without a vest goes for the nearest and wears it (100).
- **No still shot:** the change is in where bots walk; the check is the before/after.
- Tests: unit 184/0, OP 59/0 (two new), NET 78/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 50/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — Bots fetch bandages or a first-aid kit when they have none

- **Before:** an operation starts everyone without bandages (found in the houses). So the bots' healing (and their smoke before healing) never happened there: they never had anything to heal with.
- **`Range._armour_near`:** also bandages or a first-aid kit, when the bot has neither (within the same 25 m, in clear view, inside the circle), walked over as the vest and helmet are.
- **New OP check** (two runs, both passed): a bot wearing a vest and a helmet, with nothing to heal with, goes for bandages lying 6 m off and takes them (3 bandages).
- **No still shot:** the check is the before/after.
- Tests: unit 184/0, OP 60/0 (one new), NET 78/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 50/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — A reload seen from outside (third person)

- **Before:** a soldier reloading looked to everyone else as if they held the weapon ready: no cue to push on them, as Call of Duty and PUBG give.
- **`SoldierModel`:**
  - a "reload" arm move (`_reload_hands`, its amount how far into it): the left hand leaves the foregrip for a magazine pouch on the vest (`RELOAD_POUCH`), brings it up to the magazine well under the rifle (`RELOAD_WELL`) and goes back;
  - the rifle tips over a little meanwhile (`RELOAD_TIP`);
  - lowered when crouched as the other moves.
  - The rifle's roll is set afresh each frame (it would have built up).
- **`NetPlayer._arm_action`:** "reload" while the weapon reloads, at 1 minus its time left over the weapon's reload time. The time left already rides in every snapshot (the weapon's state), so no network change.
- **New MOVEMENT checks:** reloading, the body shows it (0.25 of the way at a quarter in); done, back to holding the weapon.
- **Shot:** `docs/shots/reload_third_person.png` (`tools/action_preview.gd`, the reload swept over four frames). Above, before: the hand on the foregrip throughout. Below: at the pouch with the rifle tipped, up at the well, back.
- Tests: unit 184/0, OP 60/0, NET 78/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 52/0 (two new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — unreal-start's new textures cost nothing measurable (checked against unreal-prep)

- **The question:** the owner's look-shot run on `unreal-start` (6c95d4b) gave the lane view 80 fps, against 127.3 in the handoff's figures of Oct 30. Was it the other side's new texture sets and asphalt roads?
- **Measured** back to back, the same command (`--wow-host --wow-bots=0 --wow-map=riyadh --wow-look-shots=...,mac`, Medium, 1280x720), `unreal-prep` (4d9eb84, a separate worktree) and `unreal-start` (6c95d4b, the owner's checkout), two rounds each, the owner's `settings.cfg` restored after each; the machine's load average 4.5-7:

  | View | unreal-prep (1st / 2nd) | unreal-start (1st / 2nd) |
  | --- | --- | --- |
  | street | 54.7 / 52.7 | 54.0 / 55.0 |
  | back | 71.3 / 70.3 | 69.3 / 71.7 |
  | lane | 83.3 / 98.3 | 110.3 / 86.0 |
  | wall | 71.7 / 67.0 | 74.3 / 71.7 |
  | door | 53.0 / 52.7 | 55.7 / 56.0 |
  | cover | 45.3 / 45.3 | 45.3 / 46.3 |

- **Result:** no difference between the branches beyond the noise. The lane view swings 83-110 within one build with the machine's load. The 127.3 of Oct 30 was taken on a quieter machine.
- **Still on unreal-start:** its unit test `test_every_2k_file_has_a_phone_copy` fails: the five new texture sets have no 1K copies for the phones (the other side's files; told to the owner).

### Oct 31 — Bots use corners: hidden standing, leaning out to shoot

- **Before:** a bot took only low cover (crouched behind it, standing up to shoot). A wall's edge was no cover to it, and it never leaned.
- **`BotBrain`:**
  - `_cover_kind(spot)`: low cover (2); a corner (-1 or 1: standing hidden from where the enemy was, the eye leaned out to that side seen: `FpsMovement.lean_offset`); or none;
  - the cover search takes either. At a corner the bot hides standing and peeks leaning out (`_lean_now`: LEAN_LEFT or LEAN_RIGHT, in a fight only) instead of crouching and standing up.
  - The server's hitbox already leans with the body, so what shows can be hit.
- **New MOVEMENT checks** (a 3 m wall just in front of a bot, to its left as it faces an enemy 20 m off):
  - the spot is a corner, leaning right;
  - open ground is no cover;
  - the middle behind the wall (hidden even leaning) is no use;
  - fighting at the corner the bot leans out right (lean 1.00).
- **Shot:** `docs/shots/bot_corner_lean.png` (`tools/bot_shot.gd --wow-bot-corner`, from the player 12 m off).
  - Left: hidden behind the wall's edge (a sliver of a shoulder shows: hidden is judged at the eye).
  - Right: leaning out and firing (the player's hit marker above).
- Tests: unit 184/0, OP 60/0, NET 78/0, MATCH 34/0, CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 56/0 (four new), KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### Oct 31 — A team's UAV tells its bots too

- **Before:** a team's UAV (3 kills in a row) showed the enemy on its players' minimaps only. Its bots went on patrolling as if it were not up.
- **`Range._uav_sweep`** (server, each tick):
  - every `UAV_PING` (2 s) while a team's UAV is up, each of its bots not fighting goes to see its nearest living enemy within `UAV_REACH` (100 m);
  - that is further than a teammate's report carries (60 m): `BotBrain.hear_report(at, reach)` takes the reach now;
  - `uav_reports` counts them.
- **New MATCH checks** (two runs, both passed):
  - with A's team's UAV up, its bot goes to see its nearest enemy (2 UAV reports in the wait);
  - the other team, without one, is not told.
  - The check first asked for the enemy put 80 m off; another enemy was nearer, and the bot rightly went to that one.
- **No still shot:** the check is the before/after (before, no UAV report existed).
- Tests: unit 184/0, OP 60/0, NET 78/0, MATCH 36/0 (two new), CITY 258/0, FIRE MODE 11/0, BOT 23/0, MOVEMENT 56/0, KILLCAM 10/0, STREAK 10/0, HP 8/0, DOM 7/0, KC 9/0, CP 11/0, STORY 24/0; autoplay with --wow-touch PASS, keyboard PASS.

### 2026-10-31 (afternoon) — Review of the view's feel and rain

- Full run of the 18c32a0 work: `sh unreal/RulesTests/run.sh`: g++, clang++, ASan+UBSan each `200 tests, 13858 checks, 0 failed`, unity build clean; generators up to date; Godot `184 tests, 0 failed assertions`.
- Independent review fixed: a game-set turn of the look (teleport, respawn, server correction) swung the arms to their limit (a jump over 30° in a frame is ignored now); the breath left in the look on death or after a change of pawn (taken back out; the feel reset off this machine's body); a frame of no time snapped the arms to rest; the sidestep's roll leaned away from the step (into it now, test added); rain's thirst floor disagreed with the needs' (both 0.5); a soaking longer than a period could jump (held to the period); a rain effect that would not start was tried every frame (every 5 s); after the rain the HUD said nothing while the ground was wet (string weather.wet; weather.rain reworded). Docs: the effect set's Rain and Weather assets in unreal/README.md ("Effects"); the rain and feel decisions in DECISIONS.md.
- Run after the fixes: rules `200 tests, 13860 checks, 0 failed`; Godot `184 tests, 0 failed assertions`. Unreal code not compiled.

### 2026-10-31 (afternoon) — A compass strip in the Unreal HUD

- Rules: `Wow::Compass` (Rules/WowCompass.h/.cpp: HeadingOf, BearingTo, OffHeading, Ticks, Place), the test bed's hud_compass.gd in standard C++. Tests compass_tests.cpp (2).
- Unreal: `SWowCompass` (UI/WowHUD.cpp), a Slate leaf widget at the top centre: ticks every 5 degrees, numbers every 15, the winds named (strings compass.*), fading to the ends, the heading under a marker; Domination's flags (A, B, C in their holders' colours), the hardpoint and a story's target at their bearing. The score line and the texts under it moved down to make room. Not yet: gunfire on the strip (the test bed's red bars). Unreal code not compiled.

### 2026-10-31 (afternoon) — A marksman's scope reading

- Rules: `Wow::Ballistics::HoldFor` (Rules/WowWeather.h/.cpp): for a shot at a range, the drop past the zero and the drift in the wind, as the hold in milliradians (elevation up/down, wind left/right). Test `ballistics_scope_hold` (a rifle at 300 m in a 10 m/s crosswind: about 1.2 mil high, 3 mil left; low before the zero; none at it; none for a head or tail wind).
- Unreal HUD: aiming down a scope (`bScope`, raised), a line under the centre: the range to what is under the cross (a trace, rounded to 5 m, "Out of range" beyond the weapon's reach) and the hold for it in the wind now (strings hud.scope, hud.scope_far). The reference was the owner's video of a scope showing windage and elevation. Unreal code not compiled.
- Run: rules `203 tests, 13892 checks, 0 failed`; Godot `184 tests, 0 failed assertions`.

### 2026-10-31 (afternoon) — Night-vision goggles

- An item `item.nvg` (0.6 kg) in the rules' table, the test bed's catalog and the backend (migration 014; `make_data.py` now reads the items of every migration); the camp's stall sells one at 900 (data/life/shops.json). String item.nvg.
- Rules: `Wow::NightVision` (Rules/WowView.h/.cpp): `Owns`, `For(light)` (the gain to bring the scene to NvgTargetLight, at most NvgGainMax, as exposure stops; grain by the gain; wash in daylight). 4 balance fields (data asset 169). Test `night_vision`.
- Unreal: `AWowCharacter::bNightVision` (replicated), `ServerNightVision` (the server allows it only carried and alive, and takes them off when they are no longer carried or the body dies); N / d-pad left (`AWowPlayerController::OnNightVision`); the owner's camera post-process (exposure for the Life clock's sun or moon, green, grain, bloom, vignette), cleared when off. README "Life mode". Unreal code not compiled.
- Run: `sh unreal/RulesTests/run.sh`: each `204 tests, 13906 checks, 0 failed`, unity build clean; `pytest backend/tests`: `44 passed` (the migration list updated); Godot `184 tests, 0 failed assertions`; generators up to date.
### Oct 31 — NIMR's bone copy three times cheaper (a 10-against-10 match's soldiers)

- **Where a match's time goes**, first: the `--wow-cost-probe` run (Riyadh, 10 against 10, after ZenDashboard was closed: see below) had `process` at 39-48 ms a frame against 21-24 ms with NIMR switched off (`perf_off "nimr"`, the Rocketbox body drawn instead). NIMR, drawn for every soldier, was about half the frame's processing.
- **Its bone copy measured on its own** (new: `RigCopy.spent_usec`/`copies`, printed by the cost probe; a `perf_off "nimr_copy"` switch for measuring): 3.8-4.5 ms a frame, 0.20-0.24 ms a soldier.
- **`RigCopy`:** what does not change between frames is worked out once at setup (`_prepare`):
  - each pair's rest turned back with its line-up (`_k`);
  - dst space's turn (`_to_dst`);
  - each dst bone's nearest mapped ancestor and the rest turns of the unmapped bones between (`_anc`, `_between`).
  - A frame's copy is then a product and a set per bone, into a fixed array; the old one recomputed the rests and searched each bone's parents recursively in a new Dictionary every frame.
- **Checked against the old copy** (a walking soldier, both copies on the same pose each frame, 120 frames, a check tool since removed):
  - the largest difference in any of the 52 bones' turns 0.056 degrees;
  - the old 0.408 ms a copy, the new 0.171.
  - In the game: **0.060-0.081 ms a soldier, 1.15-1.53 ms a frame** (from 3.8-4.5).
- **Shot:** `docs/shots/rig_copy_before_after.png`, the healing pose with the old copy (above) and the new (below): the same (the winding hand moves with time).
- **Still:** the rest of NIMR's cost (its skeleton, arm IK and gear) is to measure. A headless tool tried for it gave processing times that did not agree with its frame times, so it was removed rather than trusted.
- **ZenDashboard** (Unreal's, running since Oct 22 at 94% of a core) was quit and moved to the Trash at the owner's word; whole-frame numbers taken today still swing with the machine's load (5-25).

### Oct 31 — NIMR's 23 parts on one Skin (was 11)

- **What else NIMR costs:**
  - In the match (10 against 10, two runs each), the gear switched off (`perf_off "gear"`) was no clear change: `process` 49-53 ms against 45-54.
  - NIMR switched off was 26-28 ms.
  - So the cost is the model itself: 113 bones and 23 skinned parts (56,826 vertices).
- **Found:** the parts come on 11 Skins, and all 11 have the same binds (checked: names, bones and poses, at most 2.5e-7 apart). Each Skin is posed apart every frame, all 113 bones, so each soldier was posed 11 times.
- **`NimrModel.instantiate`:** all the parts now share the first Skin.
  - `perf_off "nimr_skins"` (`NimrModel.own_skins`) puts them back on their own, for measuring.
- **Measured** with the new `tools/soldier_cost.gd`: soldiers walking before a fixed camera, a window, the two ways in turn in one run.
  - **20 soldiers, 8 rounds:** one Skin 7.00 ms a frame on average, 11 Skins 7.86. One Skin held the screen's 144 Hz cap in 6 rounds, 11 Skins in 2.
  - **60 soldiers, 4 rounds:** 21.1 against 27.1 ms. One Skin was ahead by 8-17 ms in two rounds and behind by under 1 ms in the other two.
  - In the match (3 rounds each), fps went up in all three: 19.7 → 24.9, 18.3 → 28.9, 22.1 → 50.6.
  - **This Mac swings by up to 2x between rounds, so these are a lean, not a size:** fewer posings for certain, and the timings lean to it.
  - The engine's `TIME_PROCESS` read from a `--script` tool gave times longer than the frames themselves, so it is not used.
- **Shot:** `docs/shots/nimr_one_skin_before_after.png`, the healing pose on 11 Skins (above) and one (below): the same.
- **Next for NIMR:** the 23 parts merged into one mesh per material (9) would also cut its draw calls; the phone would show it best.
- **Tests:**
  - unit 184; op 60, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.
  - The first run had 2 voice checks (net) and the UAV check (match) fail, under load. Run again on their own, net was 78/78 and match 36/36.

### Oct 31 — NIMR drawn as one mesh (its 23 parts merged, a surface per material)

- **`NimrModel._merge`:** the file's 23 skinned parts become one `MeshInstance3D` ("NimrBody") on the shared Skin.
  - There is a surface per material (10): the 11 pouch parts, the 2 helmet, the 2 jacket and the 2 eye parts each become one.
  - Parts weighing 4 bones a vertex are padded to 8 where their material's other parts use 8.
  - The merged mesh is built once and shared by every NIMR.
  - The team tints and the creation screen's outfit tints still find each surface's material by its name.
- **`perf_off "nimr_parts"`** (`NimrModel.as_file`) draws the file's parts as they come, for measuring. It replaces last entry's `nimr_skins`.
- **Test:** `tests/unit/test_nimr_merge.gd`:
  - one mesh;
  - a surface per material;
  - every vertex (56,826), triangle and material kept;
  - on the skeleton with a Skin;
  - the mesh built once.
- **Measured** with `tools/soldier_cost.gd`, 60 soldiers, 4 rounds, the two ways in turn:
  - **merged 12.48 ms a frame, the file's parts 17.96**;
  - merged was ahead in all four rounds (11.8/15.2, 11.8/17.4, 12.1/17.2, 14.2/22.0).
  - The match runs (3 each) did not settle anything: the machine's load went 4 to 26, and two probes caught a screen with 4 draw calls (not the street).
- **Shot:** `docs/shots/nimr_merged_before_after.png`, the healing pose on the file's parts (above) and merged (below): the same.
- **Tests:**
  - unit 185 (with the new merge test); op 60, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.
  - In the full run, dom had "the enemy bots take a flag on their own" fail once. Run again on its own twice, it was 7/7 both times.

### 2026-10-31 (afternoon) — Review of the compass, the scope's reading and the goggles

- Fixed from the independent review: the goggles' request and state were protected on the character, so the controller's call would not have compiled (`IsNightVisionOn`, `ServerNightVision` public now); the scope's line sat on the use prompt (moved down); on a slope the hold disagreed with the server's shot (taken from the same bullet's way now; test on a 30 degree slope against `Path`) and the wind was taken a tenth of a second off the server's (the view tick now); a second pair of goggles could be bought and wasted (`ItemDef::MaxCarry`, `Shop::CanBuy`, `AWowLifeGameMode::OnBuy` refuses with toast.shop_have; the backend's max_stack 1; test `shop_one_pair_of_goggles`); the scope's trace ran every frame (ten times a second now) and the compass looked its labels up every paint (cached); `make_data.py` counted any quoted item id in a migration (only `INSERT INTO items` now). Docs: DECISIONS (compass, scope reading, goggles), README HUD line.
- Known: through the goggles the gain follows the sky's light as it is, while the drawn sun eases into a weather change (a short mismatch); auto exposure and the goggles' bias both brighten at night, to tune on the first run.
- Run: `sh unreal/RulesTests/run.sh`: each `205 tests, 13913 checks, 0 failed`, unity build clean; `pytest backend/tests`: `44 passed`; Godot `185 tests, 0 failed assertions`; generators up to date. Unreal code not compiled.

### 2026-10-31 (afternoon) — Gunfire on the compass

- Rules: `Wow::Compass::GunfireStrength` (the test bed's: 2.5 s, 90 m, stronger nearer and newer). Test `compass_gunfire`.
- Unreal: `UWowFxSubsystem` keeps the latest shot heard from each other soldier (`HeardShots`, from the volleys it draws); `SWowCompass` draws enemies' (anyone's in Life mode, not teammates') as red bars at their bearing, a red edge when beyond the strip. Unreal code not compiled.
- Run: rules `206 tests, 13920 checks, 0 failed` (g++ -Werror).

### 2026-10-31 (afternoon) — The character sheet with a gamepad

- While the sheet is open, the d-pad's up and down choose an attribute (marked on the sheet; eating and drinking on those buttons wait meanwhile) and right spends a free point on it (`AWowPlayerController::OnSheetUp/OnSheetDown/OnSheetSpend`, `SheetPick`). String sheet.pad_hint. Closes the "a gamepad cannot press the sheet's buttons" item. Unreal code not compiled.
- Run: Godot `185 tests, 0 failed assertions` (strings); generators up to date.

### 2026-10-31 (afternoon) — Money on the character sheet

- `FWowProgress::Money` (replicated to the owner with the sheet): the money as last read from the backend; the sheet shows it (string sheet.money), nothing for a guest or before the first read. Closes "the money is not shown in the game yet". Unreal code not compiled.
- Run: Godot `185 tests, 0 failed assertions`; generators up to date.

### 2026-10-31 (evening) — Living World: backend prototype (paid)

- **Design:** `docs/LIVING_WORLD.md`; decision in DECISIONS.
- **Schema 15** (`backend/db/migrations/015_living_world.sql`): `entitlements`, `entitlement_grants`, `living_usage`, `living_missions` and `living_memory`; the functions `wow_grant_entitlement` (once per id, extends), `wow_living_spend` (atomic daily count; refuses a banned player or one with no live entitlement), `wow_living_refund`, `wow_living_offer` (at most 3 open offers; older ones expire), `wow_living_finish` (offered → accepted/failed, accepted → done/failed; done pays the ledger reward and the experience by the mission id, once) and `wow_living_remember`. All audited.
- **`backend/app/living.py`:** loads `data/living/npcs.json` (3 fictional people) and `data/living/tuning.json`, with the mission pieces from `data/life/*.json`; builds the system prompt; parses the reply; validates and clamps the proposal; checks for blocked words as whole words; holds the model client (`AnthropicTalker`, standard-library HTTPS).
- **Routes:** `POST /v1/living/talk` and `POST /v1/living/missions/{id}` (service token); `POST /v1/admin/players/{pid}/entitlements` (admin).
- **Strings:** `living.*` (en/ar).
- **Tests:** `backend/tests/test_living.py`, 15 tests with a stand-in model. They cover locked until paid; a grant once per id that extends; the daily limit; a failed call given back; a banned player locked; a mission from talk clamped and paid once, including a second done and another character; open offers capped; bad requests; validation, parsing, blocking and the prompt.
- **Run:** `pytest backend/tests`: `59 passed in 68.40s`; Godot `185 tests, 0 failed assertions`; `make_data.py` rerun (strings), `--check` clean.
- **Not done:** no real model call made (no key here; the client is untested against the provider); no talk window in Godot or Unreal; no game-server side to run an offered mission; no store purchase; a retried talk is counted again.
- **Owner:** run `python3 backend/db/migrate.py` (schema 15). To try it with a real model, put `WOW_LLM_API_KEY` in the server's environment, never in the client, and grant yourself the feature with the admin route.

### 2026-10-31 (evening) — Real districts into Unreal (glTF blockout)

- **`unreal/Tools/district_to_gltf.py`** (standard library): `data/maps/<name>.json` → 256 m glTF tiles and a `district.json`. Each tile holds buildings (walls and roofs on the real footprints and heights), streets (real widths, cut at the district's box) and ground. UVs are in world metres; materials are `M_<style>_<kind>`, `M_Road_<kind>` and `M_Ground_<style>`. Output goes to `unreal/Import/Districts/` (gitignored).
- **`unreal/Tools/import_district.py`** (Unreal Editor Python): imports the tiles, places them, checks north against WowConvert and turns them if needed, and swaps materials from `unreal/Tools/district_materials.json` (57 names, all empty for now). **Not run: no Unreal Editor here.**
- **`tools/maps/preview_district.gd`:** opens the tiles with Godot's glTF reader and saves a picture.
- **Run:**
  - `python3 unreal/Tools/district_to_gltf.py --all`: all 11 districts, 0 buildings skipped, for example riyadh 36 tiles and 7,215 triangles, cairo 36 tiles and 38,807, riyadh_olaya 36 tiles and 9,790, 14 MB in all.
  - `pytest unreal/Tools/test_district_to_gltf.py`: `4 passed`. The tests cover triangulation, street clipping, reading the GLB back (indices, bounds, front faces), roofs adding up to the footprint area, and every district converting.
  - The first test run caught bounds written in double precision instead of the stored 32-bit values (fixed).
  - Godot's glTF reader opened every riyadh, riyadh_olaya and cairo tile, with the same triangle counts.
  - The Khronos validator could not be installed (npm not reachable here).
- **Owner, on the new Mac:**
  1. run `district_to_gltf.py --all`;
  2. in the editor, run `import_district.py riyadh` in an empty World Partition level;
  3. check north and the scale on the first run.
- **Next:** modular building kits per style over the blockout, and street names on the minimap from `district.json`.

### 2026-10-31 (evening) — The styled districts to Unreal (the test bed's drawing as glTF)

- **`tools/maps/export_city_gltf.gd`:** builds CityMap and writes glTF, with these changes:
  - drops collision, grass, and hidden or shadow-only nodes;
  - turns shader materials into named plain materials with their textures (JPEG);
  - adds box UVs where there were none;
  - turns round surfaces wound against their normals;
  - shares corners and drops tangents.
- **`tools/maps/gltf_compact.py`:** drops tangents and stores colours as 8-bit.
- **`tools/maps/export_cities.sh`:** runs both for every district.
- **`unreal/Tools/import_district.py --full <name>`:** imports the whole scene through Interchange. **Not run: no editor here.**
- **Found on the way:**
  - At first the walls drew black in any glTF viewer. They had no UVs, and they were wound against their normals (54,251 of 54,308 triangles of `M_najdi_clay_plaster`). Both are fixed in the export.
  - The windows' colour is in the vertices, so the preview applies it to `*vertex_colour*` materials, as Unreal will.
- **Run:**
  - Riyadh: built in 4.9 s, exported in 67 s. 507 meshes and 637 instanced sets, 53 materials; dropped 1,356 collision shapes, 470 grass sets and 41 hidden nodes. 213.8 MB, then 134.4 MB compacted.
  - Cairo: built in 13.8 s, exported in 156 s. 282.9 MB, then 172.1 MB.
  - Both opened with Godot's glTF reader and were looked at from above. Riyadh shows its forts, towers, crenellations, windows, palms and cars; Cairo its domes, minarets and multi-storey houses.
  - `pytest tools/maps/test_gltf_compact.py unreal/Tools/test_district_to_gltf.py`: `5 passed`.
  - Godot: `185 tests, 0 failed assertions`.
- **Owner, on the Mac:**
  1. run `sh tools/maps/export_cities.sh riyadh`;
  2. in the editor, run `import_district.py --full riyadh`;
  3. check north (+X), the scale, and the vertex-colour materials.
- **Known:** the instanced props come out as a node each, about 4,300 actors for Riyadh. If the editor is slow with that, the next step is EXT_mesh_gpu_instancing or merging per tile.

### 2026-10-31 (evening) — Living World in the game: people to talk to and missions from a conversation (Unreal)

- **Rules** (`Rules/WowLiving.*`, tested):
  - `CanTalk`: distance, combat, cooldown;
  - `ClampLine`: UTF-8 safe, control and direction-override characters out;
  - `Run`: delivery, escort, hunt and clear, with a deadline, death, giving up, and save/restore.
  - `LifeSave` key `living` (optional; damaged means refused).
  - Balance: `LivingTalkRange`, `LivingCalmSeconds`, `LivingTalkCooldown`, `LivingMaxChars`, and `Living{Delivery,Hunt,Clear,Escort}Hours`, `LivingClearRadius` (178 fields).
- **Unreal** (not compiled):
  - `AWowLivingNpc`;
  - the controller's talk RPCs and `FWowTalkCard`;
  - `UWowBackendSubsystem::LivingTalk` and `QueueLivingState` (outbox, char lane);
  - `AWowLifeGameMode::LivingSay` / `LivingAnswer` and the hooks: job points (`OnJobPointUsed`), animal kills (`AWowAnimal::Hurt` takes the killer, `OnAnimalKilled`), clear raiders (spawn, goal, targets, kills, cleanup, respawn), escorts, deadlines and saving;
  - vitals: `LastCombatAt` / `MarkCombat`, and the replicated mission for the HUD;
  - HUD: the talk window, the mission line and the marker.
- **Review:** an independent review of the uncompiled code found the following, all fixed:
  - a certain compile error: a local `Kind` shadowed `AWowAnimal::Kind`;
  - two likely ones: parameters named like a member; `MarkCombat` inline without `UWorld`;
  - logic mistakes:
    - a clear stuck on pawnless raiders;
    - stale raider keys left behind;
    - the raider cap failing a clear;
    - a line dropped while waiting;
    - a busy accept stranding the backend's offer;
    - keyboard focus lost;
    - the person's root component replaced.
- **Backend:** `living.DevTalker` (`WOW_LIVING_DEV=1`), so the mode can be tried without a model. Test `test_dev_talker_drives_the_real_checks`.
- **Strings:** 31 new `living.*` / `prompt.living_*` (en/ar).
- **Run:**
  - rules (`sh unreal/RulesTests/run.sh`): `215 tests, 13982 checks, 0 failed` (g++ -Werror, clang, ASan+UBSan);
  - `pytest backend/tests`: `60 passed`;
  - Godot `185 tests, 0 failed assertions`;
  - generators up to date.
- **Owner, on the Mac:**
  1. build the project;
  2. place an `AWowLivingNpc` (`Npc` trader_saeed, `Home` village) in the Life level;
  3. run the backend with `WOW_LIVING_DEV=1` (or a real key) and grant yourself `living_world` with the admin route.

### 2026-10-31 (evening) — The Living World's people speak (cloud voices)

- **Backend:**
  - `backend/app/voice.py`: Google Cloud Text-to-Speech and ElevenLabs, from `WOW_TTS_PROVIDER` / `WOW_TTS_KEY`; a WAV's data chunk read past other chunks.
  - `backend/app/adpcm.py`: IMA ADPCM, stream "WVA1"; the first step fits the opening, so a line does not start muffled (the test caught that).
  - Schema 16 `living_voice` (each line once, by a hash of service, voice, language and text).
  - The talk reply's `voice`; `GET /v1/living/voice/{id}`.
  - The psql adapter passes a recording in the script (`\set`), not the command line (Linux caps an argument at 128 KB; tested with a 12 s line).
  - Voices per person in `npcs.json`.
- **Rules** (tested): `Wow::Voice::Decode` against `unreal/RulesTests/data/voice_fixture.wva`, made by the backend's encoder and kept equal by a backend test; `Wow::Voice::Gather`.
- **Unreal** (not compiled):
  - `UWowBackendSubsystem::LivingVoice`;
  - the Life mode sends a line's parts one a tick (`StepVoices`, 1,536 bytes, at most 400 KB, a newer line replacing an older);
  - `AWowPlayerController::ClientLivingVoice` gathers, decodes, and plays at the person with the near fade, stopped when it ends; an older line arriving late is dropped.
  - `UWowSoundSubsystem::NearFade`.
- **Review:** an independent review found two runtime faults that would have stopped most lines: parts past `net.MaxRepArraySize` (2,048), and all parts in one frame (the reliable buffer). Also no fade, the wave never ending, a late older line, and the buffer kept. All fixed.
- **Run:**
  - `pytest backend/tests`: `67 passed`;
  - rules `217 tests, 13999 checks, 0 failed` (g++ -Werror, clang, ASan+UBSan);
  - generators up to date.
- **Owner:** a Google Cloud or ElevenLabs account and key in the server's environment; migration 016.

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

### Oct 31 — From the owner's phone: the spectator's camera inside houses; the last one out of the plane falling forever

- **The owner, playing the new APK on his phone:**
  - "I still see the houses from inside";
  - "and the windows and doors in the air";
  - "in front of the wall, the house's inside shows".
  - His screencap: a combat operation in Cairo, "watching bot 3", the near houses' outer walls not drawn and their window and door surrounds standing in the air.
- **Looked for first in the houses** (the owner said to fix it here; the buildings are the other Claude's):
  - `tools/house_shot.gd --wow-house-roofs` (new): standing on the 6 house roofs nearest the start, looking round.
  - On this Mac with his phone's settings, every wall was drawn.
  - The same on his phone itself (a diagnostic APK: the tool scripts kept, its own start arguments; then the normal APK put back and the shots deleted from the phone): every wall drawn.
  - So not the buildings.
- **Found: `SpectateCam`.** After falling in a combat operation, the view follows a teammate from 2.4 m behind and 0.55 m to the side, with no check for walls. With the teammate's back to a house it stood inside it: its walls are drawn from outside only, and its windows' surrounds are.
  - `NetPlayer.clear_reach` (the third-person camera's five rays, 0.3 m short of the nearest wall, taken out of `_place_tpp_camera`) now places it too.
  - The eased spot is used only where the teammate's eyes see it clear as well.
- **Checked with `tools/spectate_shot.gd`** (`--wow-spectate-shots=<dir>`, new): Cairo, a combat operation, the watched teammate set back to the wall of each of the first 4 open houses.
  - Before: the camera 2.49-2.52 m from the eyes with a wall between, all 4.
  - After: 0.39-0.45 m, clear, all 4.
  - Shot: `docs/shots/spectate_wall_before_after.png` (left before, inside a house; right after).
- **The owner: "why, when he drops at the end of the plane, does he keep falling and not come down to the ground".**
  - `tools/plane_end.gd` (new), a host who never jumps, Cairo: put out at the end of the plane's path, 49 m past the fight area's edge, beyond the map's ground. After 120 s he was still falling, at y −559.
  - **`Range._tick_plane`:** anyone still aboard is put out `PLANE_LAST_OUT` (60 m) before the plane crosses the area's far edge. It was 40 m past it, `PLANE_OVERRUN`.
  - **`NetPlayer.drop_home`** (the fight area's middle, set for every player): falling or under the parachute with nothing below, the body drifts back towards it at full speed (`_drop_steer`).
  - After:
    - Cairo, Riyadh: landed 18 s after being put out, inside the area.
    - The town: landed after 39 s, inside the area.
    - With the old put-out point (the drift alone): landed 17 s after, inside the area (on a roof).
  - **New OP check:** "everyone lands on the ground inside the area", the last bots out included.

- **The owner: "when I move the camera round during the drop it goes back to where it was, and the coming down is very fast".**
  - **Found: `Range._face_after_spawn`.** It takes a move of over 4 m in one frame for a respawn and turns the view to the map's middle. Falling free on his phone (13 fps, up to 48 m/s) moved that far in a frame, so the view was turned back again and again. It now leaves the view alone aboard, falling, under the parachute and in a vehicle.
  - **The drop slowed:**
    - free fall 22-48 → 12-30 m/s;
    - under the parachute 5.5 → 3.5 m/s;
    - the parachute opens by itself at 80 m (was 55), on JUMP from 170 m (was 150);
    - the plane at 260 m (was 220).
    - `tools/plane_end.gd`: put out over Cairo, down in 39 s (was 18). The OP checks wait accordingly.
- **The owner, again: "I still see the houses from inside".** His screencap, standing in front of a tower in Abu Dhabi ("The 1971 Residences", 41 floors): its big windows standing alone, no wall between them.
  - Then on this Mac (`tools/house_shot.gd`; new: `--wow-house-kind=<kind or #index>`, `--wow-house-faces=<kind>`): every mosque the same, in Abu Dhabi and in Cairo.
  - **Found by measuring:** the triangles lying on each wall, and the way they face. Hiding the meshes in turn showed which one held the walls.
    - **Every `CityMap._extrude` wall faced inwards.** From outside, a building's near walls were not drawn: its far walls' insides and its ceiling were seen, and its windows stood in the air.
    - A small house's far wall, a few metres behind the windows, passed for its front, so it was seldom noticed. A mosque's (65 m across) or a tower's could not pass.
  - **`_extrude`:** the walls are now wound from b to a. The parapet's inner face is wound the other way (it faces in, over the roof).
  - **Checked:**
    - every wall triangle of Abu Dhabi's mosques now faces out (0 of 2 before, 2 of 2 after, each wall);
    - the tower from each side: its walls drawn behind its windows;
    - Cairo's streets and roofs: the windows on the walls, and the parapets seen from the roofs.
  - **Shot:** `docs/shots/walls_inside_out_before_after.png`. Top: the tower's side before (through to the neighbours) and after (a wall). Bottom: a mosque before (its ceiling and far walls through the windows) and after.
- **The first circle waits 150 s** (`ShrinkingZone.PHASES[0]`, was 40): with the slower drop the circle was closing on players still in the air.
  - The OP suite's player now jumps once the plane is over the area (30% of its path). Jumping at once, before the area, the slower drop landed it outside the circle, and the health it lost there failed the vest, kit and pick-up checks after.
  - OP 61/61.
- **Tests:**
  - unit 185; OP 61; net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.
  - The OP suite on Cairo (`-- cairo`) did not start play within its 70 s, before these changes too; it is not part of the usual run.
- **`scenes/maps/city_map.gd` is the other Claude's (the buildings).** The owner said to fix it here: only `_extrude`'s wall and parapet winding changed. A note for it is in `docs/HANDOFF_GRAPHICS.md`.

### Oct 31 — Looking up in third person: the camera stays up behind the shoulder

- **Seen in the owner's phone screencap (Abu Dhabi):** looking up in third person, the view sank to the ground and the pack filled the screen.
- **`tools/look_up_shot.gd`** (`--wow-look-up-shots=<dir>`, new): third person, looking up 0, 30, 55 and 75 degrees.
  - **Before:** the camera 1.87, 0.59, 0.32 and 0.33 m over the feet. The spot over the shoulder swung down with the whole look, into the ground, which held it 0.3 m short.
- **`NetPlayer._place_tpp_camera`:** looking up, the spot swings down only as far as `TPP_UP_SWING` (0.2 rad). The view itself still turns all the way up; looking down it swings as before.
  - **After:** 1.87, 1.37, 1.37 and 1.37 m over the feet, 2.57 m from the eyes. The towers and the sky are in view, and the soldier is low in the frame.
- **Shots:** `docs/shots/look_up_before.png`, `docs/shots/look_up_after.png` (0, 30, 55, 75 degrees).
- **Tests:** unit 185; OP 61, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.

### 2026-10-31 (evening) — Missions from a conversation in steps (1 to 5)

- **Rules** (tested):
  - `Wow::Living::Step`; `Card::Steps` / `Title`; kinds `Goto`, `Talk`; `Run::Now()`, `Talked`, `StepIndex`, `Result::StepDone`;
  - the deadline is the steps' hours (`HoursFor`, `LivingStepHours`, 179 fields);
  - LifeSave `living` plus `living_steps`;
  - test `living_a_whole_story`: talk → goto → clear → delivery → talk.
- **Backend:**
  - the prompt lists the step kinds;
  - `validate_mission` checks each step, drops what cannot be played, allows one escort, and caps money and xp at the steps' sum;
  - the DevTalker offers three steps;
  - blocked words are taken out of the title, brief and lines;
  - `max_tokens` 800;
  - tests `test_a_mission_in_steps` and `test_blocked_words_out_of_a_mission`.
- **Unreal** (not compiled):
  - steps parsed (the older one-step form too);
  - the talk card shows the title and steps;
  - each step starts as it comes (a clear's raiders, or giving up when the level lacks its place, post or person);
  - `OnPersonUsed` for talk steps, with who sent the player and why told to that person;
  - the HUD shows the step counter and points the marker by kind.
- **Review:** an independent review found no compile errors. Its logic findings are fixed:
  - the talk step was done before the person heard why;
  - a missing target stuck until the deadline;
  - two toasts on a failed start;
  - string lookups each frame;
  - an authority check.
- **Run:**
  - rules `217 tests, 14016 checks, 0 failed` (g++ -Werror, clang, ASan+UBSan);
  - `pytest backend/tests`: `69 passed`;
  - Godot `185 tests, 0 failed assertions`;
  - generators up to date.

### 2026-10-31 (evening) — The story goes on; giving a mission up

- **Backend:**
  - `living_history`: the last three missions a person gave a character (title, steps, state);
  - the prompt tells the person, and how a story may go on from them;
  - test `test_the_story_goes_on`: offered only → none; accepted → under way; done → done; another person's are their own.
- **Unreal** (not compiled): `AWowPlayerController::AbandonMission` (pressed twice), `ServerLivingAbandon`, `AWowLifeGameMode::LivingAbandon`, and the sheet's button. Strings `living.abandon`, `living.abandon_confirm`.
- **Run:** `pytest backend/tests`: `70 passed`; Godot `185 tests, 0 failed assertions`; generators up to date.

### 2026-10-31 (night) — The Living World in the Godot test bed (try it on the current Mac)

- **Godot:**
  - `core/living/living_run.gd` (the Unreal rules' Run in GDScript; `tests/unit/test_living_run.gd`, 4 tests);
  - `core/living/living_link.gd` (the backend: character, trial grant, talk, mission state, money; tokens from the environment);
  - `ui/living_talk_panel.gd` (the window);
  - `scenes/world/living_world.gd` (the three people, talking, the mission played by walking to places and E at people, the HUD line, the marker, saving in world_flags);
  - four lines in `test_world.gd`.
- **Backend:** `can` in the talk request, the step kinds the game server can play (the prompt and the checks keep to them); test `test_only_what_the_game_can_run`.
- **End to end:** `backend/tests/test_godot_living.py` starts uvicorn on the test database with the stand-in model and runs `tests/living_e2e.gd`:
  `E2E {"accepted":"accepted","connected":true,"money":231,"ok":true,"paid":231,"result":"done","say":"عندي شغل لك.","steps":["talk","delivery","talk"],"told_accepted":true,"told_done":true}`.
- **`tools/living_try.sh`:** one command for the Mac (its own PostgreSQL cluster, the backend, the game). `--check` gave the same E2E line twice here. `tools/living_panel_shot.gd` draws the window; the Arabic shapes and runs right to left.
- **Run:**
  - `pytest backend/tests`: `72 passed`;
  - Godot `189 tests, 0 failed assertions`.
- **Autoplay here:** `player moved (3.0 m)`, `slept until morning` and `sleep cleared fatigue` FAIL in this cloud session. They fail the same without this change, and on the commit before the Mac merge (ac6be25), so this machine's software renderer is the likely cause. The Mac's runs pass. The people do appear in its shots (Mansour by the oasis).
- **Owner, on the Mac:**
  1. `brew install postgresql@16` (once) and `pip3 install -r backend/requirements.txt`;
  2. `sh tools/living_try.sh`;
  3. in the game, Life mode: walk to Saeed in the village, E, «عندك شغل؟».

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

### Oct 31 — Parachutes opened over other players (a stack falling at 260 m over the town)

- **Found with `tools/plane_end.gd`:** a host who never jumps, over the town, was put out at 269 m. The parachute opened 1 s later at 260 m, "0 m over what is below", and he came down only after 75 s (Cairo's: 39 s).
  - The ray down met another player, `P-5`.
  - Over the small town the plane's path is short: the last-out point came before most bots' own jump points, so everyone was put out together at the same seat and fell in a stack.
- **`NetPlayer._below`:** the ray down passes through other players (up to 8), for `height_over_ground` and `ground_below`.
- **`Range._plane_last_out`** (shared by the put-out and the bots' jump points): the bots' jump points are scaled to come before it, so they leave one by one.
- **After:** the town's and Cairo's parachutes open 80 m up, 16 s after leaving; down in 39 s.
- **Tests:** unit 185; OP 61, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.
- (No picture: the fault was in the timings and is shown by the tool's lines above.)

### Oct 31 — The Living World's people in Godot: real bodies and their voices

- **The people:** Saeed, Mansour and Dhafer are now the test bed's Rocketbox avatars (`SoldierModel`, unarmed, manual animation) in a thobe and bisht or a shemagh, with a 3D sound at the mouth. They turn to the player and talk with their hands. Facing fixed to the model's convention (`atan2(-x, -z)`, as the townsfolk).
- **Voices:** `core/living/living_voice.gd` decodes the backend's WVA1 (IMA ADPCM) stream into an `AudioStreamWAV`; `LivingLink.voice(id)` fetches `/v1/living/voice/{id}`; the person speaks the line when the answer has a voice id.
- **Files:** `core/living/living_voice.gd`, `tests/unit/test_living_voice.gd`, `tools/living_people_shot.gd`; changed `core/living/living_link.gd`, `scenes/world/living_world.gd`, `docs/LIVING_WORLD.md`.
- **Run:**
  - Godot `190 tests, 0 failed assertions` (the decoder against `unreal/RulesTests/data/voice_fixture.wva`, the backend's own file);
  - `pytest backend/tests`: `72 passed` (with the Godot end to end);
  - `make_data.py --check`: up to date;
  - `tools/living_people_shot.gd` renders the three people standing, dressed and facing the camera.
- **Not done:** no voice heard (no TTS key here); escort/hunt/clear steps are Unreal-only.
- **Owner:** to hear them, set `WOW_TTS_PROVIDER=google` (or `elevenlabs`) and `WOW_TTS_KEY` before `sh tools/living_try.sh`.
- **Next:** on the Mac, `sh tools/living_try.sh` and talk to Saeed.

### Oct 31 — Graphics pass on the Life world: the campfire, the village, the oasis, draw calls

- **Campfire (found in the shots):** for the first seconds after the world loads, a black disc hung over the fire. On this renderer, particles not yet emitted show as black discs (already noted in `range_fx`). The flames, smoke and embers now start already burning (`preprocess` one lifetime), with their gravity set first so the preprocessed smoke rises and doesn't sink. The same fix was applied to the desert dust and to the air-drop's signal smoke (`range.gd`; local coordinates, so the plume stays at the drop point).
- **Village houses (Najdi mud):**
  - a darker footing of the same plaster;
  - a gypsum band under the parapet;
  - palm-trunk beam ends (marazim) along the roof line;
  - triangular vents;
  - windows with a white surround and half-open wooden shutters;
  - the door in a deep frame with a white surround, a step;
  - a second-floor window on the tall house.
- **Draw calls:**
  - Each house was about 40 separate meshes (the crenellations alone) before these details. Everything but each house's solid wall box is now merged into one mesh per material (`_detail`, `_flush_details`).
  - Autoplay's counts: camp 948 → 344, oasis 693 → 299, night campfire 443 → 156.
- **Oasis:**
  - `scenes/world/water.gdshader`: two layers of ripples drifting with the wind, deep teal looking down and some sky at a glancing angle. The normals are built in world space, so it needs no tangents.
  - `scenes/world/ground_patch.gdshader`: a round patch with a noise-frayed edge. The hard green disc became a patchy green fraying into the sand, with a ring of wet dark mud round the pond.
  - `FX.water_material()` / `FX.ground_patch()`; the world feeds the wind to the water.
  - City maps' water uses the same material (`city_map.gd`).
- **Files:**
  - new: `scenes/world/water.gdshader`, `scenes/world/ground_patch.gdshader`;
  - changed: `scenes/world/campfire.gd`, `scenes/world/fx.gd`, `scenes/world/test_world.gd`, `scenes/maps/city_map.gd`, `scenes/range/range.gd`.
- **Run:**
  - Godot unit `190 tests, 0 failed assertions`;
  - city `258 checks, 0 failed`;
  - net `78 checks, 0 failed`;
  - autoplay shots looked at: camp (smoke plume, no disc), village, oasis.
  - The water and patch shaders were also rendered alone (no shader errors).
  - Cairo city shots were rendered with no shader errors, but none of them showed its water.
- **Autoplay in this cloud session:** it runs at 1.2 fps here (software renderer), so its timed steps fall short: "player moved", "slept until morning", "sleep cleared fatigue". The first-person shot is taken while the sleep fade is still black. Not the game; the Mac's runs pass.
- **Owner:** on the Mac, run autoplay once and look at the village and oasis shots at full speed. The draw-call drop should show in the fps line.
- **Next:** the same merging for the camp's tents, crates and fence posts; more life in the village (doorway rugs, palm-frond shades, a few people).

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

### Oct 31 — Tried and not kept: far soldiers animated every 2nd or 4th frame

- **The idea, as the townsfolk do:** other players' and bots' bodies animated every frame within 35 m of the camera, every 2nd frame to 70 m, every 4th beyond (`SoldierModel.manual_animation`, `step_animation`).
- **Measured** (`--wow-cost-probe`, Riyadh 10 against 10, the two ways in turn, 3 rounds):
  - every frame (as before): 30.9, 29.2, 28.0 fps; process 34.2, 30.5, 31.5 ms;
  - thinned: 25.4, 26.2, 22.6 fps; process 34.0, 36.5, 41.1 ms.
- **No gain to be seen** (if anything the other way). The bodies' IK and the bone copy still run every frame, so the animation tree is a small share. Taken back out; nothing committed but this note.

### Oct 31 — Free look (PUBG's eye): look round without turning

- **Asked for in effect by the owner** ("when I move the camera during the drop..."). PUBG's free look: hold, turn the view round the soldier, let go and it comes back.
- **`TouchControls`:** a new "look" button, an eye with a turning arrow round it, left of the small map (0.79, 0.24; it first sat on the map).
  - Held, the thumb's drag goes to `take_free_look()`, not the view.
- **On the computer:** Alt held, the mouse does the same.
- **`Range.free_look`:**
  - while held: in third person, aboard, falling, under the parachute, in a car;
  - at most 2.4 rad round each way and 1.0 up or down (`FREE_LOOK_MOST`);
  - let go, it eases back (about a third of a second).
  - `NetPlayer.look_free` adds it to the camera only. The player's facing (sent to the server) is untouched, and the third-person camera orbits with it.
- **Checked** (`tools/free_look_shot.gd`, `--wow-free-look-shots`, the touch controls, Abu Dhabi):
  - before: the player faces 0°, the camera 0°;
  - eye held and dragged: the player 0°, the camera 48°;
  - let go: 0°, 0°.
  - Shot: `docs/shots/free_look.png` (before, held, after).
- **New unit test** (`test_touch_turn.test_free_look_button`): the button is where it is drawn; held and dragged it turns the free look, not the view; let go, it stops.
- **Tests:** unit 186; OP 61, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.

### Oct 31 (night) — Life world graphics, round 2: tracks, rocks, the village well, rugs

- **`tools/life_shots.gd` (new):** the Life world from six fixed points (camp, village street, village well, oasis, training ground, open desert) with the HUD hidden, plus the draw calls of each view. It makes its own character under `--wow-save-dir`. 2 min 45 s here against autoplay's 4+, and it needs no playing through: `Godot --path . --resolution 1280x720 --script res://tools/life_shots.gd -- --wow-save-dir=<tmp> --wow-shots=<dir> [--wow-hour=17.5]`.
- **Rugs never showed (bug, also in the cities):**
  - The sadu rug quad (`CityMap._rug_mesh`) was wound the other way from `_box`'s tops, so it faced down and was culled from above.
  - Every rug in the tents and the city houses was invisible. Fixed; seen under the village shade.
- **Paths:**
  - The road to the village was a grey "asphalt" strip and the footpaths flat brown strips with ruler edges.
  - `scenes/world/track.gdshader` (`FX.track`): dirt from a texture in world space (`dirt`, `brown_mud_dry`), edges frayed by noise into the sand, two wheel ruts on the road.
- **Rocks:**
  - 40 boxes became outcrops: a boulder (1.6-3.2 m) with 2-5 fallen stones round it, and single stones between. They are kept clear of the areas and the paths.
  - The shapes are four noise-pushed low-poly lumps with flat undersides, in the rock texture through the building shader (sand settles on their tops).
  - All drawn as one mesh; each collides as its own convex hull; the surface stays rock.
- **Village:**
  - an areesh (palm-frond shade on poles) with a sadu rug by the well;
  - the well in sandstone with a frame, pulley, rope and bucket;
  - two palms between the houses;
  - clay jars by most doors;
  - beam ends on all four walls.
- **Training ground:** its fence and cones are merged meshes; each post keeps its collision.
- **Campfire smoke:** few thick dark puffs read as grey blobs on the sky. Now 48 thin, lighter puffs: a wisp.
- **Desert dust:** unlit and coloured from the sky's horizon. Lit billboards went dark with the sun behind them.
- **Draw calls** (`life_shots`, before this round → after):

  | View | Before | After |
  |---|---|---|
  | camp | 269 | 181 |
  | training | 231 | 109 |
  | open desert | 16 | 6 |
  | oasis | 78 | 69 |
  | village street | 130 | 108 |
  | village well | 82 | 98 (the new shade, palms and well frame) |

- **Files:**
  - new: `scenes/world/track.gdshader`, `tools/life_shots.gd`;
  - changed: `scenes/world/test_world.gd`, `scenes/world/fx.gd`, `scenes/world/campfire.gd`, `scenes/maps/city_map.gd`.
- **Run:**
  - Godot unit `191 tests, 0 failed assertions`;
  - city `258 checks, 0 failed`;
  - net `78 checks, 0 failed`;
  - `life_shots` views looked at after each change.
- **Next:** the dunes' shading and the far mountain ring, the late-afternoon and night light, the tents' look.

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

### Oct 31 — The run lock on the touch stick (PUBG's)

- **`TouchControls`:**
  - Pushed past `LOCK_PAST` (2.9 ring radii, beyond the tactical sprint's mark), a padlock lights. Let go there and the soldier runs on forward by itself (`run_locked`: the move held forward, sprinting).
  - Touching the stick again ends it. Let go short of it, the soldier stops as before.
  - The padlock is drawn while running, lit with the thumb over it; locked, it sits lit over the resting stick.
- **Checked** (`tools/run_lock_shot.gd`, `--wow-run-lock-shots`, the touch controls, Abu Dhabi): in the 3 s after letting go, 21.0 m run (7.0 m/s), sprinting.
  - Shot: `docs/shots/run_lock.png` (left: the thumb over the lit padlock; right: let go, running on, the padlock over the stick).
- **New unit test** (`test_touch_turn.test_run_lock`): let go in the run zone, it stops; over the lock, it runs on forward; the stick touched again, the lock is off.
- **Tests:** unit 187; OP 61, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.

### Oct 31 (night) — Life world graphics, round 3: night and dusk light

- **Found with `life_shots --wow-hour=17.6` and `--wow-hour=22`:**
  - the rugs glowed bright red at night;
  - the mud houses were pure black shapes while the ground beside them showed;
  - the dust shone as light dots in the night sky;
  - the signs' text glowed white.
- **Shader global `daylight`** (project setting `shader_globals`, 1 by default):
  - The furniture shader's bounce light (standing in for light from the sunlit street) is scaled by it, so cushions and rugs no longer glow at night.
  - The Life world sets it from the sun every frame and puts it back to 1 when it leaves, so the cities and the menu stay lit by day.
- **Night ambient:**
  - Part of the ambient is a neutral moonlit grey (`ambient_light_color` b4bccb; the sky's share `lerpf(0.35, 1, day)`; energy 0.45 at night).
  - Measured alone: the building shader does take ambient, but the near-black night sky, or a blue light, on brown mud gave about nothing.
  - The walls now read as dark mud at night, the gypsum catches the moon.
- **Dust:** its sand share is darkened with the daylight.
- **Signs:** the painted text is shaded (dark at night like its board).
- **Files:** `project.godot`, `scenes/maps/furniture.gdshader`, `scenes/world/test_world.gd`.
- **Run:**
  - Godot unit `192 tests, 0 failed assertions`;
  - city `258 checks, 0 failed`;
  - net `78 checks, 0 failed`;
  - `life_shots` at 9.5, 17.6 and 22 h looked at; the day's draw calls unchanged (181/108/98/69/109/6).

### Oct 31 (night) — Round 4: the combat maps no longer float in a void

- **Found with `--wow-city-shots` (Riyadh):** from the air, the view players get from the plane before the drop, the district sat on a slab with a dark blue void round it. Its ground reached only 20 m past the map. The town and the range (terrain maps) end the same way.
- **`MapKit.apron(parent, half, height_fn, material)`:**
  - the desert round a map out to 3 km, drawn only (the play area's walls stop people first);
  - two rings: the inner one meets the map's edge at `height_fn`'s heights sampled every 4 m (no seam with the terrain) and settles to the edge's mean height 40 m out; the outer one lies flat to the horizon;
  - all normals point up: the first try, with the edge's own normals on long thin triangles, drew streaks fanning to the horizon (seen in a picture, fixed);
  - one draw call.
- **Used by:** `CityMap._ground` (sand), `TownMap` and `RangeMap` (the terrain material).
- **Files:** `scenes/maps/map_kit.gd`, `scenes/maps/city_map.gd`, `scenes/maps/town_map.gd`, `scenes/range/range_map.gd`.
- **Run:**
  - Godot unit `192 tests, 0 failed assertions`;
  - city `258 checks, 0 failed`;
  - net `78 checks, 0 failed`;
  - Riyadh city shots (air, edge);
  - the town and the range from 370 m up, rendered alone.

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

### Oct 31 — Peek buttons on the touch screen (PUBG's)

- **`TouchControls`:** "lean_l" and "lean_r", left of the middle above the stick (0.22, 0.4) and (0.3, 0.4).
  - Tapped, the soldier leans that way (`lean`: NetInput.LEAN_LEFT or LEAN_RIGHT each tick) and the button is lit. Tapped again, upright; the other one leans the other way at once.
  - The icon: a body leaning out from behind a wall's edge.
  - On the computer Q and E did this already; the phone had no way to lean.
- **Checked** (`tools/peek_shot.gd`, `--wow-peek-shots`, the touch controls):
  - none: lean 0, camera roll 0°;
  - left tapped: lean −1, roll 8°;
  - right tapped: lean 1, roll −8°.
  - Shot: `docs/shots/peek_buttons.png`.
- **New unit test** (`test_touch_turn.test_peek_buttons`).
- **Tests:** unit 188; OP 61, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.

### Oct 31 (night) — The Living World's words as they are written (streaming)

- **Asked by the owner** («وضيف», after the Firebase AI Logic post). See docs/LIVING_WORLD.md, "The words as they are written".
- **Backend:** `/v1/living/talk` with `"stream": true` answers in NDJSON. Only whole words that pass the blocked-word check go out; the final `done` line is the same checked answer as before. `living.SayReader`, `talk_stream`, `finish` (`talk`'s checks split out); `AnthropicTalker.stream` (server-sent events); `DevTalker.stream`.
- **Godot:** `LivingLink.talk_stream` (`HTTPClient`, NDJSON piece by piece), `LivingTalkPanel.set_live`; `LivingWorld._say` uses them.
- **Run:**
  - `pytest backend/tests`: `77 passed` (5 new);
  - the Godot end to end, streamed: `E2E {"accepted":"accepted","connected":true,"money":231,"ok":true,"paid":231,"result":"done","say":"عندي شغل لك.","steps":["talk","delivery","talk"],"streamed":3,"streamed_last":"عندي شغل لك.","told_accepted":true,"told_done":true}`;
  - Godot unit `193 tests, 0 failed assertions`.
- **Not done:**
  - the Unreal client still asks for the whole answer;
  - the real model's stream is untested here (no key; the event format is read as documented).

### Oct 31 (night) — Round 5: the Arabic menus

- **Character sheet:** in Arabic its scroll bar sits on the left, over the ends of the left column. The experience value ("٨ / ١٠٠") and the statistics' values were cut. The content now has 16 px on both sides. Rendered the pause menu's sheet at 1280×720 before (autoplay shot) and after: the value shows whole.
- **Opening video:** the pale "اضغط للتخطّي" caption was lost on the desert sky. It now has a dark outline, as the title's.
- **Files:** `ui/character_sheet.gd`, `scenes/boot/intro.gd`.
- **Run:**
  - Godot unit `193 tests, 0 failed assertions`;
  - city `258 checks, 0 failed`;
  - net `78 checks, 0 failed`.

### Oct 31 (night) — Night-vision goggles in the Godot test bed

- **Why:** the owner sent a clip of a night raid with goggles (blue-green white-phosphor picture). The goggles existed in the Unreal rules and as an item sold at the camp, but the test bed could not wear them.
- **Rules port:**
  - `NightVision` (`core/night_vision.gd`) is `Wow::NightVision`: worn only while carried (`item.nvg`); the gain lifts the scene to `nvg_target_light` (at most `nvg_gain_max`); grain grows with the gain; washed out in daylight.
  - The same numbers in `BalanceConfig` (new group "Night vision": `sun_night_light` 0.04, `nvg_gain_max` 12, `nvg_target_light` 0.4, `nvg_grain_max` 0.6, `nvg_wash_above` 0.35).
  - `tests/unit/test_night_vision.gd` checks the Unreal test's cases: x10 under the moon, two stops at a tenth of daylight, none and washed out at noon, a NaN, pitch dark held to the most gain.
- **Picture:** `ui/night_vision.gdshader` + `NightVisionView` (a layer under the HUD):
  - the light lifted with a soft ceiling, white-phosphor tint;
  - grain, whitening by day;
  - the corners darker. The first try was a round tube; it hid too much for a shooter, and the clip shows the whole screen.
- **Playing it:**
  - N (`night_vision` in `InputSetup`) puts them on or off, only when carried. They come off by themselves when gone.
  - Strings `toast.nvg_on`, `toast.nvg_off`, `toast.nvg_none` (en, ar).
  - Only the wearer's picture changes: no rule, no bot's sight.
- **`tools/life_shots.gd --wow-nvg`:** the goggles carried and worn. Rendered at 22 h: camp, village, well, oasis readable.
- **Run:**
  - Godot unit `195 tests, 0 failed assertions` (2 new);
  - city `258 checks, 0 failed`;
  - net `78 checks, 0 failed`;
  - `make_data --check` up to date.
- **Not done:** on the combat maps (no clock there yet, as in Unreal).

### Oct 31 (night) — A story mission opens with its card

- **Why:** the owner sent clips of Call of Duty missions. They open with a caption typed letter by letter: the mission's name, the place, the time.
- **`StoryHud`:**
  - when the briefing's Start is pressed, a card types out the mission's title (gold), the place (the map's own name, e.g. "الرياض — الديرة") and the time of day (`story.card_time.*`: dawn, morning, noon, afternoon, sunset, night, en and ar);
  - line after line (0.045 s a letter), held 4 s, faded in 1.2 s;
  - at the start side above the radio lines (the first try sat on the speaker's picture: moved);
  - shaped Arabic types correctly (`VC_CHARS_AFTER_SHAPING`).
- **Seen:** a 10 fps recording of the Riyadh mission in Arabic: "غروب الديرة / الرياض — الديرة / الغروب".
- **Run:**
  - Godot unit `195 tests, 0 failed assertions`;
  - story checks passed;
  - `make_data --check` up to date.

### Oct 31 (night) — Holding the breath through a scope

- **Why:** from the owner's clips ("Hold Shift to steady").
- **`ScopeBreath` (`core/net/scope_breath.gd`):** the drift, holding, the gasp, the breath coming back; see docs/DECISIONS.md. `tests/unit/test_scope_breath.gd`: drifts when scoped, steadier held, gasp after 4 s, rested after it (the key let go), refills, no drift unscoped.
- **`Range._sample_input`:** the drift applied to the owner's look as a change from the last frame. Held standing still, Shift is not a sprint.
- **`RangeHud`:** in the scope, "اثبت مكانك ودوس Shift عشان تثبّت التصويب", then "حابس نفسك", then "نفَسك اتقطع" (red). Strings `range.breath_*` (en, ar).
- **Seen:** `tools/scope_shot.gd` in Riyadh, Arabic: the hint under the cross in the marksman's scope.
- **Run:**
  - Godot unit `197 tests, 0 failed assertions` (2 new);
  - net `78 checks, 0 failed`;
  - movement `56`, op `61`, match `36` checks, 0 failed.
- **Not done:** a touch button for it.

<!-- Merged from unreal-prep (the owner's Mac, 2026-10-31): -->

### Oct 31 — The grenade throw's way drawn while one is in hand (PUBG's line and ring)

- **`Range._show_throw_arc`:** a grenade in hand means cooking (`loadout.cook`), or the touch grenade button readied. The throw is then stepped as the grenade itself is, from where it would leave the hand at the look now:
  - `GrenadeSim` with the same start (`_throw_start`), the same ray and the same physics ticks, bounces and rolling included;
  - it stops where the grenade would rest, or where its fuse would run out.
- **Drawn:** yellow dashes, a ribbon 5 cm wide turned to the camera (one-pixel lines were lost), fading along the way, none within 2.5 m of the eye (by the lens it filled the view). An orange ring marks where the grenade would end. Ours only.
- **Checked** (`tools/throw_arc_shot.gd`, `--wow-throw-arc-shots`, the touch controls; two frags thrown with a tap):
  - stepped by 1/30 s, the drawn end was 0.42 and 1.78 m from where the thrown grenade came to rest;
  - stepped by the game's ticks, 0.00 and 0.00 m.
  - Shot: `docs/shots/throw_arc.png`.
- **Tests:** unit 188; OP 61, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.

### Nov 1 — The writing on screen in a corner (the owner: "better, and not big in the middle")

- **`CornerCaption` (`ui/corner_caption.gd`):** a caption in a corner.
  - Look: a gold strip on the reading side (right in Arabic) and a dark see-through ground; a gold first line (24), a lighter second (17) and a small third (14).
  - Behaviour: typed letter by letter after shaping, held 4 s, faded in 1 s.
  - Kept out of sight under the pause panel without stopping (`suppressed`). The first name, `hidden`, clashed with CanvasItem's signal.
- **The district's name on arrival** was a big title at the top middle. It is now the caption at the bottom corner, above the weapon bar: "الرياض / الديرة / منطقة العمليات" (string `range.place_caption`). In a story mission it is left out: the mission's own card, in the same corner, says where.
- **A story mission's opening card** uses the same caption.
- **Seen:** Riyadh's arrival shot in Arabic.
- **Run:**
  - Godot unit `197 tests, 0 failed assertions`;
  - city, story and net checks: 0 failed.

### Nov 1 — The soldiers' feet no longer slide (the owner: "the player's movement")

- **Measured** (a script reading each Rocketbox clip's root travel over a loop):

  | Clip | m/s |
  |---|---|
  | `m_walk_neutral_01` | 1.01 |
  | `m_walk_neutral_02` | 1.35 |
  | `m_walk_slow_01` | 0.82 |
  | `m_walk_stroll_01` | 0.69 |
  | `m_run_neutral_01` | 2.88 |
  | `m_run_fast_01` | 5.83 |
  | `f_walk_neutral_01` | 1.21 |

  The armed body's gait still used the fixed `CLIP_SPEED` (1.4, 3.6, 6.0). The townsfolk already used each clip's measured speed.
- **Effect:** at the game's speeds (walk 1.6, run 3.8, sprint 5.6 m/s) the feet travelled slower than the body: 0.39 m/s off at 1.4, 0.72 at 3.6, 0.40 at 5.0 (a fifth to a quarter of the speed), "sliding".
- **Fix:** `SoldierModel.gait_speeds(lib)`: the walk, run and sprint speeds measured when the clips load (the meta `_strip_root_motion` already wrote), `CLIP_SPEED` only where one is missing or out of order. `animate` uses them. The same `gait` mapping now gives 0.00 m/s off at every speed.
- **Test:** `test_gait.test_the_soldiers_own_clip_speeds`: male and female libraries, walk < run < sprint, the clips' own speeds.
- **Run:**
  - Godot unit `198 tests, 0 failed assertions`;
  - bot `23`, movement `56`, net `78`, city `258` checks, 0 failed.

### Nov 1 — Holding the breath in the Unreal rules (as the test bed's scope)

- **`Wow::View::Hands`:**
  - `HandsIn::bHoldBreath`: the aimed breath's sway is held to `ViewBreathHeldShare` (0.12) for `ViewBreathHoldSeconds` (4);
  - then a gasp of `ViewBreathGaspSeconds` (2) at `ViewBreathGaspScale` (2.4), and the key must be let go before the next;
  - the breath comes back at `ViewBreathRefill` (0.7 s a second);
  - `HandsOut::BreathState` (0 breathing, 1 held, 2 gasping) for the HUD;
  - the same numbers as `ScopeBreath` in the test bed.
- **Balance:** 5 new fields; `WowBalanceAsset` regenerated (184 fields).
- **Glue (not compiled):** `AWowCharacter` feeds the sprint key standing still (`bWantsToSprint`, under 0.3 m/s) and keeps `BreathState` for a HUD line, not drawn yet.
- **Test:** `view_hold_breath`: sways aimed, steadier held, gasp after the seconds, not held again until let go, held again after, nothing at the hip.
- **Run:**
  - `sh unreal/RulesTests/run.sh`: `218 tests, 14024 checks, 0 failed` (g++, clang++, ASan + UBSan), unity build clean;
  - `gen_balance_asset.py --check`: up to date (184 fields).

### Nov 1 — A film grade and a film layer (from the owner's clips)

- **`Grade` (`env/grade.gd`):** Godot's tonemap adjustments.
  - Contrast 1.04, plus per-channel curves (a 1D colour correction): a quarter grey comes out a little darker and cooler, three quarters a little brighter.
  - Moods "day", "dusk" (warmer highlights), "night" (cool, less saturated).
  - Applied by `TimeOfDay.environment` (the combat maps, by preset) and the Life world ("day").
- **Tried and seen:**
  - first, the curve's points the wrong way round: lifted shadows, lowered highlights, a flat grey picture;
  - then warm highlights: the desert sky lost its blue, grey;
  - now a near-neutral S in daylight.
- **Measured** (`life_shots`, before → after):
  - contrast (the image's standard deviation): camp 40.8 → 45.0, village 64.3 → 66.3, oasis 66.3 → 69.4;
  - the sky's blue over red: 22.3 → 20.7 (kept).
- **`FilmLayer` (`ui/film_layer.gd`):** under the HUD, the corners a little darker (0.28) and a faint moving grain (0.022). An overlay without a screen read (cheap); in the Life world and the combat maps.
- **Seen:** the Life world's six views; Riyadh's street shot (deeper sky, a little more contrast, darker corners).
- **Honest note:** this is a small step. The clips' look comes mostly from their lighting, assets and engine (see the owner talk of Nov 1: Unreal 5 on capable hardware).
- **Run:**
  - Godot unit `198 tests, 0 failed assertions`;
  - city `258 checks, 0 failed`;
  - net `78 checks, 0 failed`.

<!-- Merged from unreal-prep (the owner's Mac, 2026-11-01): -->

### Nov 1 — Healing at a walk (PUBG's)

- **Before:** healing (a bandage or a kit) stopped on sprinting or jumping, but a jog went on at full pace.
- **`NetPlayer.heal_slow`:** while healing, the speed is at most a walk (`walk_speed` / `run_speed`: 1.6 of 3.8 m/s). It is applied in the movement step that the server and the owner's prediction share.
- **Checked** (`tools/heal_walk_shot.gd`, `--wow-heal-walk-shots`, held forward 2 s, then the same with a bandage under way):
  - before: 3.63 m/s plain, 3.59 healing;
  - after: 3.59 plain, 1.49 healing.
  - No picture: the change is in the pace, shown by the numbers.
- **New unit test** (`test_ground.test_healing_walks`).
- **Tests:** unit 189; OP 61, net 78, match 36, city 258, fire_mode 11, bot 23, movement 56, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24; autoplay touch and keyboard PASS.

### Nov 1 — Dry grass across the Life world's desert

- **Why:** the owner's World at War clip: ground thick with plants. The Life world's open desert was bare sand; only the oasis had grass.
- **Change:** `_build_ground_cover`: dry grass clumps (`MapKit.grass`, now with a `size`, here 1.9).
  - Where a slow noise gathers them, none near the areas, on the paths, or on steep dune faces.
  - 16000 tried, 6000 on Low.
  - One multimesh.
  - The first try (0.45 m clumps, 9000) read as specks: made bigger and more clumped.
- **Seen:** `life_shots` before and after (camp, open desert, training ground). Draw calls +2 (camp 181 → 183, open desert 6 → 8).
- **Run:**
  - Godot unit `199 tests, 0 failed assertions`;
  - city and net checks: 0 failed.

### Nov 1 — Unreal 4.27.2: the owner's engine (two passes, not compiled here)

- **Pass 1** (commit f4a01ed): the project, build files, render settings and editor Python tools; see docs/DECISIONS.md and unreal/README.md, "First run on the owner's Mac".
- **Pass 2, a read of all 17,400 lines of glue for what 4.27 lacks:**
  - `SetVariablePosition` (5.1's large-world Niagara positions, 4 uses) becomes `WowSetNiagaraPosition` (WowCompat.h: `SetVariableVec3` on 4.27);
  - a `double` shown to Blueprints (`AWowGameState::PlaneStart`) is now replicated only;
  - `FMath::Max(0.0, -GetVelocity().Z)` mixed double and float (4.27's vectors are float): cast.
- **Checked and fine on 4.27:**
  - every engine header included;
  - Blueprint functions: none take a double;
  - the other `FMath` calls with double literals: their members are doubles;
  - the `.Length()` and `.Dot()` calls are the rules' `Wow::Vec3`. One was wrongly changed to `FVector::DotProduct` and put back.
- **Run:**
  - `sh unreal/RulesTests/run.sh`: `218 tests, 14024 checks, 0 failed`;
  - `gen_balance_asset --check` and `make_data --check`: up to date.
- **The owner:** build on the Mac (unreal/README.md) and send the log of the first error.

### Nov 1 — Unreal 4.27, pass 3: the risky APIs read, and the breath line in the Unreal HUD

- **Read for 4.27, unchanged because the same there:**
  - the movement component's network moves (`FCharacterNetworkMoveData` and its container, `FSavedMove_Character` overrides, `MoveAutonomous`, `UpdateCharacterStateBeforeMovement`: all since 4.26);
  - HTTP (`TSharedRef<IHttpRequest, ESPMode::ThreadSafe>`, `SetTimeout`: 4.26);
  - Enhanced Input (`MapKey`, the swizzle and negate modifiers, `EKeys::Mouse2D`, the input config's classes).
- **Unreal HUD:** under the scope's reading, the breath: "اثبت مكانك ودوس Shift عشان تثبّت التصويب", "حابس نفسك", "نفَسك اتقطع" (red). The test bed's strings, already in the Unreal string table. `AWowCharacter::GetBreathState`. Not compiled here.
- **Run:** `make_data --check` up to date.

### Nov 1 — The first playable on 4.27, written down for the owner

- **unreal/README.md, "The first playable on 4.27":** nine steps from an empty level to two players shooting on a floor, with bots.
  - Checked against the code: the defaults are C++ (`AWowGameMode` sets the pawn, controller, HUD and game state; `GlobalDefaultGameMode` in DefaultEngine.ini).
  - The rules' four weapons stand in without a weapons table.
  - The starts are tagged `Team0` / `Team1` (`ChoosePlayerStart`).
  - The bots need a navigation mesh.
  - The story mode looks for maps under `/Game/Maps`.
  - The sun and the height fog are what the effects code drives.
- **Next steps after it, in order:** the weapons table, the Arabic strings, the Life level.

### Nov 1 — Realistic weapon icons in the HUD (the owner: "like PUBG and Free Fire")

- **`tools/weapon_icons.gd`:** each weapon's own model (the ones the player holds) photographed side-on, muzzle to the right, in a three-light studio, on a transparent ground; cropped. Rifle (the carbine), dmr (the scoped M14), pistol (the 1911), shotgun (our procedural one: flat shapes, it reads plainer than the others).
- **`assets/ui/weapons/<id>.png`:** a light-grey shaded copy for the HUD, as PUBG's slots draw theirs: the colour renders were dark on the dark slots. The first map (0.5-1) washed the shading out; now 0.27-1. Colour originals in `assets/ui/weapons/color/`. Provenance in docs/ASSETS.md.
- **`WeaponIcon.draw_picture`:** the picture fitted to a rect, the drawn silhouette when there is none. Used by the weapon slots (now 176 × 54, the picture 98 × 36) and the nearby list. The kill feed keeps its silhouettes.
- **Seen:** Riyadh with the touch controls in Arabic: the rifle, the scoped rifle and the pistol read in their slots.
- **Run:**
  - Godot unit `199 tests, 0 failed assertions`;
  - net `78`, match `36` checks, 0 failed.
- **Note:** the on-screen buttons are already round and see-through (PUBG's way). The owner's realistic button pictures are a setting ("touch real icons"), off by default.

## 2026-11-01 (night) — Gear levels, syringe, pills, pictures before pickup, steadier run camera (test bed)

The owner, in order:
- «عند عرض الاسلحه والمعدات قبل التقاتها تظهر بصورتها»: show each thing's picture before it is picked up.
- «الخوزه والدرع والشنطه يكون من ٣ مستويات»: helmet, vest and backpack in three levels.
- «حقنه بتزود الدم ... الجرافك ... وصوتها»: a syringe that raises health, shown and heard.
- «حبوب ... مقويات ... بتزود الطاقه»: pills, boosters that raise energy.
- «الكامريه اثناء الجري تكون ثابته»: the camera steady while running.

Completed:
- **The nearby list:** each row shows the thing's picture: the owner's pictures in assets/ui/items, a level's own for the vest, helmet and backpack, and our own model's picture for a gun. The level and a gun's rounds are shown too. The list is now shown with the keyboard and mouse as well, not only on a phone.
- **Vests and helmets in 3 levels:** each level has its own share of a hit and its own wear (DECISIONS 2026-11-01). The level rides in the pickup and in the snapshot.
  - Each level has its own model on the ground (GearModel): a soft black vest, an olive carrier, a heavy tan plate carrier; a steel pot, a combat helmet, a ballistic helmet with a visor.
  - A better one is taken over the one worn, which is left at the feet. A dead player's crate holds them with their levels.
  - Bots go for a higher level.
- **Backpacks in 3 levels** (new pickup): small, medium and large models. A bigger one carries more bandages, kits, grenades, syringes and pills.
- **Syringe** (new pickup, HEAL takes it first): 5 s, up to full health.
  - In first person: the weapon goes down, the left forearm comes across, the right hand brings up the auto-injector, the safety cap comes off, the needle goes in, the red medicine drains in the window, then it comes out.
  - Sounds: syringe_cap, then syringe_inject.
- **Pills** (new pickup, J / the capsule button): 2 s, at any health.
  - +40 energy, shown as an orange bar under the health. The energy heals slowly, and above 60 the run is 6% faster.
  - In first person: the bottle is shaken, the cap pops, the bottle is tipped to the mouth. Sounds: pills_shake, then pills_swallow.
- **Backpack screen and weapon bar:** the backpack screen lists syringes and pills (they can be dropped) and the gear worn with its level. The weapon bar shows the syringe and pill counts with their pictures.
- **Camera:** the eye's bob is smaller running than walking, and least sprinting; the sprint's wider view is halved (DECISIONS).

Files:
- New:
  - scenes/range/gear_model.gd
  - scenes/range/med_view.gd
  - tools/item_pictures.gd
  - tools/med_shot.gd (`--wow-med-shots=<dir>`)
  - tools/audio/make_med_sounds.py
  - assets/ui/items/item_pills.png
  - assets/audio/world/{syringe_cap,syringe_inject,pills_shake,pills_swallow}.wav
- Changed:
  - core/net/loadout.gd (syringes, pills, boost, pack, max_of, use_time; to_array is 4 longer)
  - core/net/net_input.gd (BOOST)
  - core/input_setup.gd (boost: J)
  - scenes/range/net_player.gd
  - scenes/range/range.gd
  - scenes/range/hud_nearby.gd
  - scenes/range/hud_backpack.gd
  - scenes/range/hud_weapon_bar.gd
  - scenes/range/touch_controls.gd
  - scenes/range/viewmodel.gd
  - autoload/game_state.gd
  - localization/strings.csv (+6 keys) and the Unreal string tables (make_data.py)
- Tests:
  - tests/unit/test_weapon.gd: test_syringe, test_pills_and_energy, test_backpack_levels
  - tests/unit/test_hud.gd: test_nearby_pictures
  - tests/run_op_tests.gd: the vest and helmet checks are now by level

Results (this cloud machine, Godot 4.7.2):
- Unit: `203 tests, 0 failed assertions`.
- Net suite: `78 checks, 0 failed`. Op suite: `61 checks, 0 failed`.
- `--wow-med-shots`:
  - all seven shots saved;
  - `MED after the syringe: health 100, syringes 1`;
  - `MED after the pills: energy 40, pills 2`;
  - all four med sounds played.
- The nearby list showed five rows with pictures and levels.

Known defects:
- The first-person hands are simple shapes, readable but not realistic. Real hands and animations come with Unreal.
- Loot: guns are 39% of the finds (were 36%); the other kinds share the rest.
- Not ported to the Unreal rules yet.

Next:
- Port the gear levels, syringe and pills to the Unreal rules (Wow:: Loadout) with tests.
- Then the owner's other asks: natural gunshot and spent-case sounds; the overnight tracer round.

<!-- Merged from unreal-prep (the owner's Mac, 2026-11-01): -->
### Nov 1 — NIMR's merged mesh measured on the owner's phone

- **With his OK, on his Tecno phone:** a measuring APK (the tools kept, its own start arguments: Riyadh, 10 against 10, `--wow-cost-probe`). His settings were saved and put back after (MD5 1530c8…, the same), and the normal APK was installed again.
- **`tools/cost_probe.gd`** now also keeps its lines in `user://cost_probe.txt`; a phone's log may not show prints.
- **Merged NIMR (as the game is now) against the file's 23 parts** (`perf_off "nimr_parts"`), taken in turn, 3 rounds:

  | Round | Merged: fps, process | File's parts: fps, process |
  |---|---|---|
  | 1 | 16.5, 36.4 ms | 15.1, 41.3 ms |
  | 2 | 13.3, 38.9 ms | 12.3, 47.7 ms |
  | 3 | 8.4, 53.0 ms | 8.3, 67.4 ms |

- **Reading:** the processing a frame is 12-21% less with the merged mesh in every round. The phone grew hotter round by round and slowed both alike (16 → 8 fps); a 10-against-10 match is still well under 30 fps on it.
- Unit 189.

## 2026-11-01 (round 14) — Gear levels, syringe and pills in the Unreal rules; spent cases and gunshot echo

Completed:
- **Unreal rules (standard C++, 4.27-compatible):** the vest, helmet and backpack levels, the syringe, and the pills with their energy, the same numbers as the test bed. Details:
  - Armour::Absorb by level;
  - Loot: Take, WantsAuto, DeathDrop and Roll, with levels and the new kinds;
  - Loadout: the heal choice (syringe first), BOOST, the energy's run-down and regeneration, the backpack's MaxOf, Drop, Pack and Unpack, WeightKg.
- **Unreal glue:**
  - FWowLootItem::Level;
  - FWowWeaponState: Syringes, Pills, Boost, Backpack (replicated to the owner);
  - J sends Boost;
  - the weapon component gives HpMax and applies the energy's health;
  - the run's speed factor takes the energy.
- **Test bed:** gear without a level reads as level 2 (NetPlayer.level_of), matching Unreal.
- **Spent cases:** one strike per bounce, ringing on hard ground and ticking in sand (RangeFx.case_sound; 11 new synthesised sounds).
- **Gunshot echo** in the open (RangeFx.echoes, on its own voice).

Files:
- Unreal rules:
  - unreal/Source/WorldOfWarriors/Rules/WowCombat.{h,cpp}
  - unreal/Source/WorldOfWarriors/Rules/WowLoot.{h,cpp}
- Unreal glue:
  - Combat/WowPickup.h, WowLootSubsystem.cpp, WowWeaponComponent.{h,cpp}
  - Player/WowPlayerController.cpp, WowCharacter.cpp
- Unreal tests:
  - unreal/RulesTests/loot_tests.cpp (loot_roll_spread updated, loot_gear_levels)
  - unreal/RulesTests/combat_tests.cpp (syringe, pills_and_energy, backpack_levels)
- Test bed:
  - scenes/range/range.gd, net_player.gd, hud_backpack.gd, range_fx.gd, viewmodel.gd
  - tools/audio/make_case_sounds.py and its new WAVs
  - tools/shot_sound_probe.gd (`--wow-shot-sound-probe=1`)
  - tests/unit/test_audio.gd (test_case_sounds_by_ground, test_gunshot_echo)
  - autoload/game_state.gd

Results:
- `sh unreal/RulesTests/run.sh`:
  - g++: `222 tests, 22164 checks, 0 failed`;
  - clang++: the same;
  - ASan+UBSan: the same;
  - `unity build: clean`.
- Godot unit: `205 tests, 0 failed assertions`. Net: `78 checks, 0 failed`. Op: `61 checks, 0 failed`.
- Shot-sound probe, 2 s of rifle fire:
  - Abu Dhabi map: `sand: echo=12, case_hit_soft=25`; on a hard surface at (-60, 21, -32): `echo=12, case_hit_hard=25`.
  - The range: `sand: echo=7, case_hit_soft=14`. It has no hard ground near the start.

Not done:
- The Unreal glue is not compiled here; the owner's first 4.27 build is the test.
- The Blueprint pickup has no meshes or pictures per level yet.
- Life-mode kits do not keep armour levels: they read as level 2.

Next:
- The owner's 4.27 build log, when it comes.
- Tracers and muzzle light (round 13, put off).

## 2026-11-01 (round 15) — Tracer rounds and muzzle light at night (test bed)

Completed:
- Tracer rounds, one in four, red-orange with a glow, plainest at night. Ball rounds show a faint streak by day and none at night (DECISIONS).
- Streaks are kept at least about a pixel wide at range.
- The muzzle's light on the ground and the flash grow at night.
- The darkness is set from the time of day when the session starts. Before, it was set only after the world was built, so it was always 0.

Files:
- scenes/range/range_fx.gd and scenes/range/range.gd (shots carry the shooter's id)
- tests/unit/test_audio.gd (test_tracer_rounds)
- tools/tracer_shot.gd (`--wow-tracer-shots=<dir>`; slows the game 20x while it fires, since this machine draws about a frame a second and a tracer crosses the range between two frames)
- autoload/game_state.gd

Results:
- Godot unit: `206 tests, 0 failed assertions`.
- Tracer shot at night: `TRACER darkness 1.00; eye: tracer=3 ball=0 muzzle_light=8; side: tracer=3 ball=0`. The side picture shows two red-orange tracer streaks across the range.
- Net: `78 checks, 0 failed`. Op: `61 checks, 0 failed`.

## 2026-11-01 (round 16) — Rounded gloved hands for the syringe and pills; 4.27 glue read; Unreal HUD energy

Completed:
- **MedView hands:** rounded gloved hands instead of boxes. The fist wraps the auto-injector: the back of the hand, four curled fingers, and the thumb along the top. The left hand lies open with fingers and a thumb. The pills bottle now comes up to the mouth, higher in view.
- **4.27 compile read** of the round-14 glue (WowWeaponComponent, WowCharacter, WowLootSubsystem, WowPickup, WowPlayerController). Nothing found:
  - the C++17 if-initialiser is fine with CppStandard Cpp17;
  - the headers are already included;
  - no switch over Loot::Kind outside the rules (new kinds cannot hit a missing case).
- **Unreal HUD:** the health line now shows the syringes and pills carried and the energy (`hud.energy`, en + ar). make_data.py was run.

Results:
- Godot unit: `206 tests, 0 failed assertions`.
- `--wow-med-shots`:
  - `MED after the syringe: health 100, syringes 1`;
  - `MED after the pills: energy 40, pills 2`;
  - all four med sounds played.
- Net and op suites were not re-run: only first-person presentation, a string and the Unreal HUD changed. Both passed this round's earlier code in round 15.
- Unreal: still not compiled anywhere.

## 2026-11-01 (round 17, morning) — Full check on HEAD before the owner wakes

Everything was run once more on HEAD; all passed and nothing needed fixing:
- Godot unit: `206 tests, 0 failed assertions`.
- Op: `61 checks, 0 failed`.
- Net: `78 checks, 0 failed`.
- `sh unreal/RulesTests/run.sh`: g++, clang++ and ASan+UBSan each `222 tests, 22164 checks, 0 failed`; `unity build: clean`.

Waiting on the owner:
- the first Unreal 4.27.2 build log from his Mac;
- his macOS and Xcode versions.

## 2026-11-01 (morning) — Pictures inside the city's houses for the owner

- New tools/house_loot_shot.gd (`--wow-house-loot-shots=<dir>`, on a city map). It lays a gun, an ammo box and gear in a house's ground-floor room and upstairs by a window, and pictures:
  - the room, with the nearby list showing the things with their pictures;
  - the top of the stairs, looking down the flight;
  - the upper floor (3.5 m up) with the gun and the syringe on the floor.
- Abu Dhabi run, in reach: `room: 2 things, indoors true`; `upstairs: y 3.5, 2 things`. Walking over them, the vest and the helmet were taken up by themselves, as designed.

<!-- Merged from unreal-prep (the owner's Mac, 2026-11-01): -->
### Nov 1 — The phone: 30 physics ticks a second instead of 60 gives nothing (not kept)

- **The idea:** on the phone in a 10-against-10 match, the server tick (bots 3.3-3.5 ms, players, townsfolk, snapshots) ran about 4 times a frame. Half the ticks should halve that.
- **Measured on his phone** (with his OK; the measuring APK, his settings put back the same, the normal APK again after), `perf_off "tick30"` against 60, 2 rounds in turn:

  | Round | 30 ticks: fps, process, physics a frame | 60 ticks: fps, process, physics a frame |
  |---|---|---|
  | 1 | 15.3, 37.9 ms, 14.4 ms | 14.3, 35.2 ms, 10.0 ms |
  | 2 | 15.3, 36.7 ms, 13.8 ms | 17.1, 32.5 ms, 9.0 ms |

- **Nothing gained:** each tick costs more at 30 (bots 5.1-5.5 ms against 3.3-3.5; their work follows the time stepped), and the physics a frame went up, not down. The frame on the phone is not held back by the server's ticks.
- **What is left is likely the drawing:** 1,000-1,300 draw calls and about 2 million primitives a frame. The city's buildings are drawn by the other Claude's code, so this goes into `docs/HANDOFF_GRAPHICS.md`.

## 2026-11-01 (morning, «كمل تطوير في اللعبه») — Falls hurt (test bed)

- Done:
  - BalanceConfig.fall_safe_speed, fall_damage_per_mps, fall_damage();
  - NetPlayer.landed_at;
  - the server's damage and `_rpc_hard_landing` (a thud for everyone, a jolt for the one who fell);
  - WeaponIcon "fall".
- Tests:
  - unit test_rules.test_fall_damage;
  - net `_fall_checks`: a 2 m drop costs nothing; a 10 m drop lands at 14.0 m/s and costs 72.6, past the vest; the player's own client sees it.
- Results: unit `207 tests, 0 failed assertions`; net `81 checks, 0 failed`; op `61 checks, 0 failed`.

## 2026-11-01 (morning) — A hurt leg: limp until a first-aid kit mends it (test bed)

- Done:
  - NetPlayer.leg_wound (snapshot) and limping();
  - BalanceConfig.fall_fracture_speed, limb_from, wound_leg_speed;
  - Loadout.limb_hurt in heal_choice;
  - the server breaks the leg on a hard landing or a hard leg hit, and mends it when a kit is used;
  - the HUD note `hud.leg_wound` (en + ar, already in the strings).
- Tests:
  - unit test_kit_for_a_hurt_leg;
  - net: "landing at 14 m/s breaks the leg", "A knows its leg is hurt".
  - `--wow-med-shots`: med_leg.png shows the note; then `healing with kit` and `after the kit: leg hurt false`.
- Results: unit `208 tests, 0 failed assertions`; net `83 checks, 0 failed`; op `61 checks, 0 failed`.

## 2026-11-01 (morning) — The kit by level on the body (test bed)

- Done:
  - NimrModel.set_kit (helmet, vest);
  - SoldierModel.set_kit (with the backpack's size and visibility);
  - NetPlayer.show_kit, set by the session in combat operations;
  - tools/kit_lineup.gd (four soldiers: none, 1, 2, 3; front and back);
  - tools/nimr_view.gd `hide=`.
- Checked:
  - the lineup picture: none, then 1-3 told apart;
  - unit `208 tests, 0 failed assertions`;
  - op `61 checks, 0 failed`;
  - net `83 checks, 0 failed`. One earlier net run failed the bullet-drop check, because B was already at 0 health from an earlier check (flaky, not this change); the next run passed.

## 2026-11-01 (morning) — Others seen and heard taking a syringe or pills (test bed)

- **What others see:**
  - SoldierModel has two new arm moves:
    - "inject": the weapon down, the left forearm across the chest, the right fist with the syringe pushed in;
    - "pills": the right hand tips the bottle to the mouth.
  - The props are GearModel's syringe and bottle in the fist.
  - NetPlayer._arm_action picks them from the healing's kind.
- **What others hear:** the syringe's or the bottle's sound at the player (NetPlayer.on_sound, set by the session). This runs before the drawn-body check, so a headless test hears it too.
- **Net test fix:** the bullet-drop check now waits for B to be up first. B could still be down from the combat checks, and was then hit only after its respawn, 2 s late. Seen in 2 runs of 6; passes since.
- New net `_pills_checks`:
  - BOOST swallows the pills: energy 40 on the server;
  - B sees A's arms take them and hears the bottle;
  - A's own client holds the energy.
- Pictures: tools/soldier_preview.gd with the `inject` and `pills` actions, front and side.
- Results: unit `208 tests, 0 failed assertions`; net `87 checks, 0 failed`; op `61 checks, 0 failed`.

## 2026-11-01 (morning) — Bleeding until bound (test bed)

- Done:
  - BalanceConfig.bleed_* with bleed_after_hit() and bleed_step();
  - NetPlayer.bleed_rate (snapshot);
  - the server opens the wound in _damage, bleeds it each tick, and stops it on a bandage, kit or syringe;
  - Loadout.bleeding in heal_choice;
  - the HUD note shows bleeding and a hurt leg, one line each;
  - WeaponIcon "bleeding".
- Tests:
  - unit test_bleeding, test_bandage_for_a_bleeding;
  - net `_bleed_checks`: 0.25 a second, 0.50 lost in 2 s, the client knows it, a bandage stops it;
  - `--wow-med-shots`: both notes shown, then `after the kit: leg hurt false, bleeding 0.00`.
- Results: unit `210 tests, 0 failed assertions`; net `91 checks, 0 failed`; op `61 checks, 0 failed`.

## 2026-11-01 (morning) — A hurt arm: shaky aim until a first-aid kit (test bed)

- Done:
  - Hitscan.on_arm, with `arm` in hit_pose's result;
  - WeaponSim.aim_factor and Loadout.aim_factor;
  - NetPlayer.arm_wound (snapshot);
  - the server hurts the arm, a kit mends it;
  - the HUD note `hud.arm_wound`.
- Tests:
  - unit test_arm_hits_and_shaky_aim (the chest is not the arm, the sides are, a side shot hits the arm, the cone is 1.3x, a kit is chosen);
  - net: a 20-point arm hit hurts it, A's client cone is 1.3x.
- Results: unit `211 tests, 0 failed assertions`; net `93 checks, 0 failed`; op `61 checks, 0 failed`.

## 2026-11-01 (morning) — Breath: sprinting tires, hard breathing, shaky aim (test bed)

- Done:
  - BalanceConfig.fight_stamina, fight_stamina_back, fight_stamina_shaky, fight_stamina_aim;
  - NetPlayer.stamina, winded and _step_stamina, with the sprint dropped while winded (snapshot);
  - the Range plays hard breathing;
  - the weapon bar shows the breath line;
  - tools/audio/make_breath_sounds.py (breath_heavy_1, breath_heavy_2).
- Tests: run_movement_tests breath checks: 2 s of sprint leaves 68; run dry gives a jog at 3.8 m/s and an aim x1.15; the snapshot carries it; back after standing; the sprint returns.
- Results:
  - unit `211 tests, 0 failed assertions`;
  - movement `62 checks, 0 failed`;
  - net `93 checks, 0 failed`;
  - op `61 checks, 0 failed`;
  - bot `23 checks, 0 failed`;
  - match `36 checks, 0 failed`.

<!-- Merged from unreal-prep (the owner's Mac, 2026-11-01): -->
### Nov 1 — Unreal Engine 4.27 on this Mac: installed, crashes on start (the owner's choice: the version that suits the Mac)

- **The owner asked for "Unreal Engine 4.27"**, then "the version that suits my Mac" (UE 5.8 refuses this Intel Mac, see DECISIONS).
- **The Epic Games Launcher** (20.3.3, Epic-signed and Apple-notarized) was installed in /Applications. He signed in himself and asked for 4.27.2.
- **The first download failed** with MD-DL-200, and the launcher gives no message for it. Its `HttpTotalTimeout=30` in `Contents/UE/EpicGamesLauncher/Config/DefaultEngine.ini` cut the big manifest download; it was raised to 1800 (the original kept) and the launcher restarted. The download then ran: 33 GB in about 4 hours.
- **First start:** "missing Metal Toolchain". Xcode 26 ships it apart; `xcodebuild -downloadComponent MetalToolchain` fetched it (metal 32023.864).
- **Then three starts, three crashes:**
  1. The normal renderer: it compiled about 2,000 shaders over about 20 min. Then, 2 s after "Engine is initialized", SIGSEGV in `MetalOld.dylib!MTLInputStageReflectionReader::deserialize` on a compute pipeline. MetalOld is OpenCore Legacy Patcher's old Metal stack, which keeps macOS 15 running on this 2015 MacBook Pro (AMD R9 M370X).
  2. `-FeatureLevelES31` (the mobile renderer): the same crash, at the same point.
  3. The Metal shader language lowered (`MaxShaderLanguageVersion` 4 → 2, put back after): earlier still. macOS's own `MTLCompilerService` segfaulted while QuartzCore drew the editor's window.
- **So Unreal does not run on this Mac's patched graphics stack;** an older version (4.26) is being tried at the owner's word. Godot runs on it, and the game goes on there meanwhile.
- **UE 4.26** (30 GB, downloaded in 23 min) crashed twice, 8 s after opening: macOS's own `MTLCompilerService` segfaulted while QuartzCore drew the editor's window, as in 4.27's third try. **No Unreal version runs on this Mac's patched graphics stack.** Unreal waits for newer hardware (an Apple-silicon Mac, an RTX PC, or a cloud PC); the game goes on in Godot.

## 2026-11-01 (morning) — Under fire and bleeding, felt on the screen (test bed)

- **Under fire:** a bullet cracking past the head narrows the view for 1.6 s, with the lens's dark edge drawn in, and flinches it a little (RangeHud.suppressed; Call of Duty's and Arma's suppression). Presentation only.
- **Bleeding:** a faint red pulse at the screen's edges while it lasts, stronger the faster it runs.
- **Checked:** `--wow-med-shots` now also writes med_suppressed.png; the narrowed view shows.
- **Results:** unit `211 tests, 0 failed assertions`; net `93 checks, 0 failed`.
- **News from the owner's Mac (merged from unreal-prep):** Unreal 4.27 and 4.26 both crash on start in OCLP's patched Metal stack on his 2015 MacBook Pro. Unreal waits for newer hardware; the game goes on in Godot.

## 2026-11-01 — Unity: the first round (rules in C#)

- **Completed:** the rules ported to C# for Unity: WowMath, Balance (all ~190 tuning values), Character
  (attributes, skills, items, name and point-buy rules), Progression (training, levels, aging), Needs,
  Vitals, Wounds (bleeding, limp, shaky aim, falls), Terrain and Wind. 25 NUnit tests mirroring
  unreal/RulesTests and the Godot unit tests, plus a wounds test.
- **Files:** `unity/Assets/WorldOfWarriors/Rules/*.cs` + asmdef, `unity/Assets/WorldOfWarriors/Tests/EditMode/`
  (RulesTests.cs + asmdef), `unity/RulesCi/WowRules.Tests.csproj`, `unity/README.md`, `unity/.gitignore`,
  `.github/workflows/unity-rules.yml`, `docs/UNITY_PLAN.md`, DECISIONS entry.
- **Results:** no C# compiler in this sandbox, so GitHub Actions compiles and runs them
  (`.github/workflows/unity-rules.yml`, `dotnet test unity/RulesCi`, results posted as annotations that
  the public API shows): commit 202b66b `Total tests: 25  Passed: 25`.
- **Owner:** open `unity/` in Unity Hub, run Test Runner > EditMode > Run All, send the result and the
  Unity version.
- **Next:** combat rules in C# (Loadout, gear levels, meds, hitscan zones, weapon spread), then the first
  Unity scene.

## 2026-11-01 — Unity: the combat rules in C#

- **Completed:** Combat.cs (input frames and their sanitizing, movement, the four weapons' data, the
  weapon simulation with seeded spread and per-weapon recoil pattern, hitscan capsules for every stance,
  pose history for lag compensation, armour in 3 levels, frag / smoke / stun grenades), Loadout.cs
  (slots, switching, cooking, bandages, kits, syringes, pills and energy, backpacks, weight, kit
  pack / unpack, drop / take), Wounds.ZoneOf; WowMath gained the C++ math (SplitMix64, FNV-1a, yaw
  rotation). 47 more NUnit tests: combat_tests.cpp (42) and wounds_tests.cpp (5) ported. No rule had to
  change to pass.
- **Results:** GitHub Actions, commit d615647: `Total tests: 72  Passed: 72`.
- **Not ported yet:** three save checks of wounds_heal_choice_and_save (they need LifeSave, which needs
  Jobs, Escort and Living in C#).
- **Next:** Loot, Drop, Match, AI rules in C#; then the first Unity scene (needs the owner's Unity).

## 2026-11-01 — Unity: every engine-neutral rule in C#

- **Completed:** the rest of the Unreal rules ported to plain C# with their tests: Loot, Drop, Match,
  Melee, Sound, Ai (and the bots' grenade and objective tests), Economy, Outbox, Shop, Training, Compass,
  Weather (with Ballistics: drop and wind drift), View (night vision), Voice, Jobs, Escort, Hunt, Life,
  Living, Town, Story + StoryDirector, LifeState (LifeSave: the character between servers; the 3 wound
  save checks now run), Fx. Every C++ test in unreal/RulesTests has an NUnit counterpart; no check was
  weakened; failures were fixed on the C# side.
- **Results:** GitHub Actions, commit 89b0cb2: `Total tests: 224  Passed: 224`.
- **Notes:** Voice and Story tests read the repository's fixture files (unreal/RulesTests/data,
  unreal/Content/Data/Story, localization/strings.csv) by the source path, so the Unity project must be
  opened from a clone of the whole repository. Maps the C++ keeps sorted are sorted in C# too;
  LifeSave writes numbers as `%.17g` does.
- **Owner:** the Unity project he opened sits in a temporary folder (/private/tmp/...); clone the repo to
  a permanent folder and open `unity/` from there; send the Unity version and the Test Runner result.
- **Next:** the Unity adapter (first scene: soldier, camera, movement from the rules) once the
  project's ProjectSettings/Packages are in the repo.

<!-- Merged from unreal-prep (the owner's Mac, 2026-11-01): -->
### Nov 1 — Ready for the M5 Pro: the data as plain JSON for any engine, and the plan

- **The owner is buying an M5 Pro MacBook Pro:** "see what we will work with there, and make the work fit it". Unity was removed from this Mac at his word: the editor, the Hub, the CLI and its line in `~/.zshrc`, the caches, all to the Trash.
- **`docs/M5_PRO_PLAN.md`:**
  - Unreal Engine 5.7 there, the other Claude's `unreal/` project, with the Godot game as the playable reference;
  - what to install (Xcode, Git LFS, the Epic launcher and its MD-DL-200 fix, Rider or VS Code, Android Studio with SDK 35 / NDK r27c / Java 17, Godot 4.7.2, Blender, Claude Code);
  - how today's work carries over;
  - the first week.
- **`tools/export_neutral.gd`** writes `data/export/` as plain JSON:
  - weapons (the 4 built-in and the owner's catalog, every field);
  - balance, items, match rules.
  - For Unreal's DataTables, so both engines use the same numbers.
- **New unit test** `test_export.test_exports_up_to_date`: an export behind its .tres fails.
- Unit 190.

## 2026-11-01 — Bots bind wounds and take pills; steps heard through floors; Unreal rules CI

- **Bots** (scenes/range/bot_brain.gd): a bleeding bot, or one with a hurt limb, binds or mends it
  out of sight even at high health (it was only below 60 health); out of sight with pills and the
  energy low, a hurt bot (below 85) or one fighting or searching takes them (BOOST), crouched as
  for a bandage.
- **Steps through floors** (RangeFx.occluded): a house's floor is one face 0.4 m under a step's
  sound, inside the 0.6 m kept for the ground a sound stands on, so steps upstairs were heard plain
  from the room below. Now from below they are muffled; from beside them on the floor, plain.
- **Recoil:** the unit test now checks no settling while the trigger is held (an empty gun too) and
  the e^(-rate t) settling once it is let go.
- **Export:** data/export/balance.json and items.json regenerated (this branch's fall, bleeding and
  wound tuning, the syringe and pills): test_export passes.
- **Unreal C++ rules CI** (.github/workflows/unreal-rules.yml): Linux (g++, clang, ASan + UBSan,
  unity build) passes `222 tests, 22164 checks, 0 failed`. The first Apple-silicon macOS run crashed:
  run from another folder, the voice fixture was missing and voice_decodes_the_backends_lines then
  indexed an empty stream (reproduced here under ASan: SEGV at voice_tests.cpp:48). The test now stops
  after its failed check, and the workflow runs from the repository root.
- **Results:** unit `212 tests, 0 failed assertions`; bot `28 checks, 0 failed`; city `267 checks, 0 failed` (6 cities, the new through-floor check in each); net `93 checks, 0 failed`.

## 2026-11-01 — Merged unreal-start; attachments; roofs face up; the drop steered; over the roof's parapet

- **Merge:** origin/unreal-start (8ecf0a0) into unreal-prep. One add/add conflict (a .uid), the
  rest merged on its own; both DECISIONS.md (root and docs/) kept; the two workflows came in.
- **Story suite after the merge:** "away while they take it, it starts to fall" failed (also on
  unreal-start alone; bisected to 73674c6, falls hurt). The test put the enemies 0.1 m up every step;
  never landing, their speed down grew until a landing killed them (traced: health 100, 47, 0). The
  test now holds them still (velocity zeroed). The other Claude found the same cause and fix.
- **Attachments** (core/net/attachments.gd, WeaponSim.mods): suppressor (heard at 0.4 of the
  reach), compensator (kick ×0.75 up and side), extended magazine (+⅓: 30 → 40), vertical grip (up
  ×0.85); a muzzle replaces the other; the bits ride the weapon's network array (index 10, older
  arrays read as none); data/export/attachments.json. Rules only: no pickup or look yet.
- **Roofs seen through from above** (owner, phone, Deira: "the roof is empty under me"): every roof
  triangle of _extrude faced down (measured on Deira's houses: 0 up, 2 down; after: 2 up, 0 down).
- **The drop's speed steered** (owner: "I cannot control how fast I come down"): falling free the
  stick forward dives as looking down does; under the parachute forward comes down faster
  (CHUTE_FALL_FAST 7) and back slower (CHUTE_FALL_SLOW 2.4). tools/plane_end.gd (town): parachute
  open after 16 s and landing at 36 s with the stick untouched; 7 s and 11 s forward; 15 s and 47 s
  back.
- **Over the roof's parapet** (owner: "I cannot jump off the house"): the 0.7 m parapet was above a
  jump and there was nothing to stand on past it, so no vault. NetPlayer._vault_over: a low wall with
  no top to stand on is vaulted over, set down just beyond it, falling from there. City check (the
  roofer from the roof stairs runs at the parapet and jumps): riyadh 7.2 → 0.0 m, damascus 7.5 →
  -0.3, dubai 7.3 → -0.2; with _vault_over switched off all three stay up (3 failed).
- **Results:** unit `216 tests, 0 failed assertions`; op 61, net 93, match 36, city 270, fire_mode
  11, bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed;
  autoplay touch and keyboard PASS.

## 2026-11-01 — Over a roof's parapet as a real vault; two net checks held still (falls hurt)

- **The vault over a parapet** (owner: "the jump has no realism"): FpsMovement.VAULT_OVER_TIME 0.75 s
  (was VAULT_TIME, 0.42 s; about PUBG's), so the third-person model shows it as a climb (hands on the
  edge); in the eyes the head goes down to the hands and comes up rolled to the side the legs swing
  (NetPlayer.VAULT_HEAD_DOWN 0.14 rad, VAULT_HEAD_ROLL 0.07, by sin of the vault's progress). City
  check: riyadh, damascus, dubai each 0.75 s over the parapet and down to the ground.
- **Net suite**: "aimed above by the drop it hits B" failed 2 runs of 3. Traced: B at another place
  with health 0 when the shot was fired: just respawned and still falling, it was put on the lane
  with its speed down and the landing killed it (falls hurt, 73674c6). The pickup check held A on the
  pickup every step, its speed down growing the same way (failed once). Both now zero the velocity;
  net 93/0 in 3 runs of 3.
- **Hands on the weapons:** measured and handed to the other Claude (he owns viewmodel.gd now):
  ~/Desktop/wow_hands_handover (patch, values, before/after pictures). Not committed here.
- **Results:** unit `216 tests, 0 failed assertions`; op 61, net 93, match 36, city 273, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed;
  autoplay touch and keyboard PASS.

<!-- Merged from unreal-start (the cloud session, 2026-11-01): -->
## 2026-11-01 — Out of breath in the Life world

- **Completed:** the Life world's player (scenes/player/player.gd) gets out of breath as the online
  game's soldier does: under 20% of the stamina it is winded until the stamina is back over 45%;
  meanwhile the player hears their own hard breathing (the range's breath_heavy recordings, one breath
  every 1.35 s) and the HUD's stamina bar turns red (ui/hud.gd).
- **Results:** unit `213 tests, 0 failed assertions` (test_rules.test_out_of_breath_in_the_life_world).
  The windowed autoplay run here fails its "player moved" check (3.0 m; and 1.2 m in a run without
  this change): it renders at 1.2 fps in software here, so physics steps are cut; not from this change.
- **Not pushed at once:** the owner's Mac is merging unreal-start into unreal-prep; this goes on
  unreal-prep after that merge.

## 2026-11-01 — Hands that grip, a reload in steps, smoke on the horizon, bots' care in the Unreal rules

- **Hands (the owner: "the hand more realistic"):** the fingers were curled about the wrong axis
  (their X, which swung them sideways): the hands stayed flat and open, the left one palm up under the
  foregrip, the right under the pistol grip. GripPose now bends each finger joint about the axis across
  the knuckles, towards the palm (-Z right hand, +Z left; found from the arms' bones: hand +Y along
  the fingers, +Z index to little finger, palm towards +X right / -X left). The rifle's hands
  re-aimed: the right palm on the grip's side, fingers round its front (their tips show on the left
  side, as on a real grip); the left fist round the vertical foregrip. Shot
  `docs/shots/hands_grip_before_after.png` (before above-left/below-left, after right).
- **Reload in steps (ReloadAnim, core/net/reload_anim.gd):** tactical (rounds left) and empty (the
  bolt worked after), as Call of Duty's: the weapon cants and comes up to show the magwell, the left
  hand pulls the magazine down and stows it (tactical) or lets the spent one fall (empty), brings a
  full one up from the pouch and seats it, and on an empty one pulls the charging handle back and lets
  it go. The magazine's sounds fall on those steps (range.gd _reload_sounds; they were timers from the
  start, still heard after a reload was cut off). `tools/reload_preview.gd` renders the steps;
  `docs/shots/reload_steps.jpg`. Unit test `test_reload_anim` (phases, smoothness, what each kind
  does, sounds once each in order).
- **Smoke on the horizon (WarDressing):** columns of black smoke from fires round every map, leaning
  down-wind, the fires glowing at night. Client side only.
- **Unreal C++ rules:** `Vitals::WindedAfter`, `Ai::Care::WantsHeal / WantsPills` (bots bind a
  bleeding, mend a limb, take pills), `Sound::Muffled` (steps through a floor), the same numbers as the
  test bed; `care_tests.cpp`.
- **Results:** unit `217 tests, 0 failed assertions`; net `93 checks, 0 failed`; C++ rules (g++ strict)
  `226 tests, 22188 checks, 0 failed`.
- **Known:** the test runner reports a test whose script errors part way as "ok" (seen in
  test_reload_anim before its fix); its checks after the error never ran. To fix in tests/test_case.gd.

## 2026-11-01 — Full gloves (no budget for bought assets: done by hand)

- **The owner:** no money for assets (the budget is the Mac, Claude and the server); everything else is
  made here. So the free FP arms are improved instead of replaced.
- **Finger tips:** the arms' colour map paints the bare finger tips one flat pale colour; next to the
  worn gloves they read as pale sausages. `tools/textures/make_fp_arms_fingertips.py` fills that colour
  with the gloves' own leather (a seamless patch of the glove's back, mirrored, a shade darker): full
  gloves now. Shot `docs/shots/fp_gloves_full_before_after.png` (before left, after right).
- **For Unreal on the new Mac, free:** MetaHuman hands and the engine's first-person template arms
  and animations (and Epic's free Game Animation Sample) instead of bought packs.

## 2026-11-02 — The Arab world map (all 22 countries, 4,167 cities and towns, the main roads)

- The owner: "build the whole Arab world's map, complete, with all its cities" (Arab countries only,
  no download). See docs/WORLD_MAP.md.
- **Pipeline** (out of his 17 Geofabrik extracts):
  - tools/maps/world_extract.py: borders, places, roads with ramps, coastline;
  - world_merge.py: copies of a way from two files put together by point index; rings joined;
    places put in their country;
  - world_raster.py: the land cut back to the coast; neighbours in different colours.
- **Game side:**
  - core/world/arab_world.gd (ArabWorld): the road graph, distance, route_points, travel_minutes
    from 5 to 15;
  - scenes/world/world_map_view.gd (WorldMapView, Node2D layers);
  - tools/world_map_shot.gd.
- **Measured:**
  - Riyadh-Jeddah 921 km through Taif (1,248 km round by Medina before the ramps);
  - Cairo-Alexandria 216, Amman-Damascus 201, Cairo-Khartoum 1,975 km;
  - land areas within a few per cent for most countries (the differences are OSM's own borders,
    listed in WORLD_MAP.md).
- **Pictures:** docs/shots/world_map_{all,gulf,egypt_levant,maghreb}.png.
- **Results:** unit `225 tests, 0 failed assertions` (test_arab_world: 4 tests); op 61, net 93,
  match 36, city 273, fire_mode 11, bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9,
  cp 11, story 24, each 0 failed; autoplay touch and keyboard PASS.

## 2026-11-01 — The weapon walks with the feet (WeaponBob)

- **The owner:** "when the player moves with the weapon in his hands, natural, not like a robot".
  The weapon's bob was a sine on time: the same swing every step, at any pace, off the footsteps.
- **Now (core/net/weapon_bob.gd, Viewmodel):** driven by steps walked, with the footsteps' own stride
  (0.7 + 0.08 m per m/s), so the weapon dips as a foot is heard landing; the dip sharp in and slow out
  (the weight coming down); across the body once per two steps (a figure of eight); each step a little
  different (+-18%, deterministic by its number), the right foot heavier; the swing builds up over the
  first steps and dies away when the body stops; sprinting bigger with the arms' pump; aimed, almost
  none.
- **Results:** unit `224 tests, 0 failed assertions` (test_weapon_bob: on the footsteps, each step its
  own, smooth, still when still, the feet to opposite sides).

## 2026-11-01 — The other weapons' hands (pistol, marksman rifle, shotgun)

- **Pistol:** both hands were fists under the pistol (under the new finger curl, the old hand turns
  pointed the fingers down). Now the right palm is on the grip with the fingers round its front and
  the left hand cups them from the left: a two-handed pistol grip. Shot
  `docs/shots/pistol_hands_before_after.png` (before above, after below).
- **Out of reach:** the left arm is 0.58 m from shoulder to wrist; the marksman rifle's and the
  shotgun's handguards were 0.8 m from the left shoulder, so the hand hung short of them under the
  receiver. `Viewmodel.within_reach` slides the left hand's target back along the barrel until it is
  within LEFT_REACH (0.55 m): the hand is on the gun, further back. (The shotgun's hand then no longer
  rides the pump all the way forward; better long-gun poses to follow.)
- **Results:** unit `224 tests, 0 failed assertions`.

## 2026-11-01 — Long guns: the body leans in, the left hand on the handguard and the pump

- The marksman rifle and the shotgun are held with the shoulders 0.2 m further into the gun
  (LONG_GUN_LEAN, per weapon kit; half of it for the owner's catalog long guns): the left hand now
  reaches the rifle's handguard and the shotgun's pump (it rides the pump again) instead of being
  slid back to the receiver. Shot `docs/shots/long_gun_left_hand_before_after.png` (before above,
  after below).
- **Results:** unit `224 tests, 0 failed assertions`.

## 2026-11-01 — Other soldiers: the rifle rides the body (not nailed in the air)

- **Seen:** `tools/gait_preview.gd` (a soldier running in place at 3.6 m/s, eight moments, the
  rifle's and the chest's heights printed): the chest rose and fell 1.27 to 1.31 m with each step;
  the rifle stayed at 1.169 m every frame. The arms and the rifle floated still in front of a
  bouncing body: the "robot" the owner saw.
- **Now (SoldierModel._body_carry):** the aim pivot follows the chest bone's movement about its own
  average over 0.8 s (90% of it; the average takes in a clip's lean and the crouch, which the pivot
  already has), and the rifle rolls a little with the chest's sway. Measured: the rifle now goes
  1.143 to 1.194 m with the steps. Lying down, none.
- **Results:** unit `224 tests, 0 failed assertions`; net `93 checks, 0 failed`.

## 2026-11-01 — Muzzle flames and barrel smoke in first person

- The flash was one star facing the eye; from behind and beside the barrel a real one is flames
  thrown forward. Two long crossed flame quads along the barrel (ragged, bright at the muzzle,
  breaking up at the tip) now turn with the star each shot; grey smoke is left in the air at the
  muzzle for a moment after shots (it stays where it was made as the weapon moves, rises and
  spreads). Shot `docs/shots/muzzle_flames.png` (tools/hands_preview.gd's new hands_flash.png).
- **Results:** unit `224 tests, 0 failed assertions`.

## 2026-11-01 — The head on the footsteps; crouching eased

- **Camera bob on the steps:** the head's bob ran on its own clock (two steps a second walking,
  three running), off the footsteps and the weapon's new step bob. It now turns half a cycle per
  step of the footsteps' stride (WeaponBob.stride): the head dips as each foot is heard, together
  with the weapon in the hands; the limp's hurt step follows the same steps.
- **Crouch and stand eased:** the eye went down and up at a steady 4 m/s and stopped dead; it now
  eases (quick to start, settling in, 1 - e^(-12 t)). Presentation only: shots and the hitbox use the
  stance's eye height at once, as before.
- **Results:** unit `224 tests, 0 failed assertions`; movement suite passes.

## 2026-11-01 — Turning on the spot: the chest first, the feet after

- Another soldier standing still and looking round spun as one piece, feet and all. Now (TurnTwist,
  a skeleton modifier run first) the chest turns from the hips with the look and the weapon with it,
  the feet stay, and once the twist passes TURN_FEET_AT (0.85 rad, about 50 degrees) the legs step
  round after it; moving, lying, riding or in the air, the legs keep the facing as before.
  Shot `docs/shots/turn_on_the_spot.png` (from behind: straight, then the chest turned 0.7 rad).
  `tools/gait_preview.gd` takes twist=<radians>.
- **Results:** unit `224 tests, 0 failed assertions`; net `93 checks, 0 failed`; the range fight
  showcase with 4 bots ran with no script error.

## 2026-11-01 — The own body's shadow in first person

- Seen from the eyes the own body is not drawn (the camera is inside the head), so the player had no
  shadow at all: a man standing in the sun with none. Now the body is drawn into the shadows only
  (SHADOWS_ONLY on all its meshes, again every half second for a helmet or vest put on) in first
  person, from the medium graphics tier up with shadows on (the lowest tier is spared animating it).
  It walks, crouches and turns with the player. `tools/shadow_shot.gd` (`--wow-shadow-shot=<dir>`):
  the sun behind, looking down, standing then crouched. Shot `docs/shots/own_shadow.png`.
- **Results:** unit `224 tests, 0 failed assertions`; net `93 checks, 0 failed`; movement `62 checks,
  0 failed`.

## 2026-11-01 — Other soldiers sprint with the rifle across the chest

- At a sprint a soldier held the rifle pointed ahead at the low ready, as walking. Now from 4.4 to
  5.4 m/s (not aiming, not crouched or lying) the rifle comes across the chest, muzzle up and to the
  left (port arms; Call of Duty's tactical sprint), eased in and out (SoldierModel PORT_ROT,
  PORT_OFFSET). Shot `docs/shots/sprint_port_arms_before_after.png` (before above, after below; side
  view at 6 m/s).
- **Results:** unit `224 tests, 0 failed assertions`.

## 2026-11-01 — Spent cases shaped as real brass (first person)

- `scenes/range/viewmodel.gd` `_build_cases`: the ejected cases were plain six-sided yellow sticks. Now:
  rifle case bottlenecked (body, shoulder, neck) with a darker extractor rim; pistol case straight with
  its rim; shotgun shell a hull with a brass head. Polished brass (metallic 0.95, roughness 0.22),
  10-segment bodies.
- `tools/hands_preview.gd`: renders `hands_cases.png`, three cases in flight seen from behind the port
  (prints each case's place from the port in weapon space).
- Evidence: unit tests `224 tests, 0 failed assertions`; shot `docs/shots/spent_cases.png`.
- Next: recoil recovery look; third-person rifle raise and upper-body pitch.

## 2026-11-01 — Recoil that builds through a burst and settles after (first person)

- New `core/net/recoil_feel.gd` (RecoilFeel, presentation only): a burst's heat (+1 a shot, fades over
  0.3 s) grows each shot's climb up to +60% (half that aimed) and softens the climb's return spring up to
  45%, so a long burst rides higher and comes down a moment later; the kick itself still snaps back in
  under a quarter second with a small push past home. The springs moved out of `viewmodel.gd` into it.
- `tests/unit/test_recoil_feel.gd` (2 tests). `tools/recoil_trace.gd` writes the weapon's pitch through a
  10-shot burst as CSV (`cold` = the old, heat-free look).
- Evidence: unit tests `226 tests, 0 failed assertions`. Trace peak 6.94° before, 7.87° after; both home
  by ~1.3 s. Chart `docs/shots/recoil_burst_before_after.png`.

## 2026-11-01 — Third person: the body bends with the look

- Another player aiming up or down only swung the arms and rifle; the chest stayed upright like a
  turret. Now the spine takes 40% of the look's pitch (at most 0.45 rad), shared over the three spine
  bones by `TurnTwist` (new `bend`, about the body's right axis, after the clips), and the rifle's pivot
  moves with the shoulder (`SoldierModel.BEND_BELOW`). None lying down or unarmed; less sliding.
- `SoldierModel.look_bend()` + `tests/unit/test_look_bend.gd`. New `tools/aim_pitch_preview.gd`
  (`nobend` for the old look, `low` for the low ready).
- Evidence: unit `227 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Preview prints spine bend ∓0.24 rad at pitch ∓0.6. Shot `docs/shots/aim_pitch_body_before_after.png`.

## 2026-11-01 — First person: the left hand on the edge in a vault

- Vaulting or climbing (not diving through a window), the weapon used to drop out of sight with no
  hands. Now the left hand leaves it, comes down on the edge palm down (fingers flattened to
  `EDGE_CURL`), is pushed down and back as the body rises past it, and returns to the weapon before the
  top; the shoulders lean in over the wall meanwhile (`VAULT_LEAN`). `Viewmodel.vault_hand(t, dive)`.
  Drawn in the eye's space: the view's arms are short, and the real edge at hip height would be out of
  their reach and out of sight. Limitation: the hand sits low in the frame (bottom-left) at a level look.
- `tests/unit/test_vault_hand.gd`; new `tools/vault_preview.gd` (`nohand` for the old look).
- Evidence: unit `228 tests, 0 failed assertions`; movement `62 checks, 0 failed`.
  Shot `docs/shots/vault_hand_before_after.png`.

## 2026-11-01 — First person: the weapon through a jump

- It hung still in the air and only dipped on landing. Now (`viewmodel.gd`): it lags down as the body
  springs up (`TAKEOFF_LAG`), rides low rising and floats up falling (`air_float`, ±2.5 cm at most,
  with a matching pitch), and lands from the float into the dip with a slight roll to the weapon side
  (`LAND_ROLL`). Not during vaults. `jump_feel` turns it off for comparison.
- `tests/unit/test_jump_feel.gd`; new `tools/jump_trace.gd` (CSV through a standing jump; `before`).
- Evidence: unit `229 tests, 0 failed assertions`. Trace: height range before −0.75..0.01 cm, after
  −2.39..+1.29 cm; settles by ~1.0 s in both. Chart `docs/shots/jump_weapon_before_after.png`.

## 2026-11-01 — First person: going prone in two moves

- The eye slid straight down to the ground in about 0.2 s, level, like a lift. New `core/net/prone_drop.gd`
  (ProneDrop, presentation only; the server's stance still changes at once): 0.8 s down (0.7 s up), onto
  the knees first (55% of the drop in the first 45% of the time), then forward onto the chest with the
  eye coming 0.6 m ahead over the hands; the head dips up to 0.2 rad falling onto the front (lifts
  0.08 rad pushing up), rolls a little; the weapon is held out of the way meanwhile.
- `net_player.gd`: `prone_view` (0 upright .. 1 lying) drives the eye height, the eye's reach ahead and the
  camera's pitch and roll; the upright eye (`_eye_up`) eases as before. `viewmodel.gd`: draw from
  `ProneDrop.away`.
- `tests/unit/test_prone_drop.gd` (2 tests).
- Evidence: unit `231 tests, 0 failed assertions`; movement `62 checks, 0 failed`; net `93 checks, 0 failed`.
  Chart `docs/shots/prone_drop_before_after.png` (drawn from the same formulas in Python, not traced from
  a running game).

## 2026-11-01 — Third person: the head follows the aim (cheek on the stock)

- The head stayed upright, eyes level, whatever the aim. Now (`TurnTwist.head_pitch/head_roll`, driven by
  `SoldierModel.head_turn`): the head takes 35% of the look's pitch on top of the spine's 40%, and raised
  to aim the cheek goes down (0.18 rad) and over to the right (0.22 rad) onto the stock. Off lying down
  or unarmed. `tools/aim_pitch_preview.gd` gained `close` (head and shoulders, three-quarters front).
- Found while checking: the third-person rifle is held out in front of the chest, not in the shoulder and
  at the cheek; the head now leans to it but they do not meet. Next round: the aimed rifle in the shoulder.
- Evidence: unit `232 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/cheek_weld_before_after.png`.

## 2026-11-01 — Third person: the aimed rifle in the shoulder

- Measured (`aim_pitch_preview.gd measure`, model space): head bone 1.59 m, right shoulder joint 1.42 m;
  the aimed rifle's top (the sight) at 1.47 m and its bore about 1.36 m, so the sight sat a hand's width
  under the eye. Now raised to aim (`SoldierModel.SHOULDERED`) it comes up 0.11 m, 0.03 m in and back,
  meeting the head's cheek dip; none lying down, less sliding. The low ready is unchanged.
- Evidence: unit `232 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/rifle_shouldered_before_after.png` (side view; both rows have the head turn).

## 2026-11-01 — Third person: another player goes prone in two moves too

- Seen by others, a body going prone fell straight over from standing like a plank in 0.4 s. It now
  follows the same `prone_view` (0.8 s) as the first-person eye: `ProneDrop.kneel` crouches it onto the
  knees on the first move, `ProneDrop.tip` tips it forward onto the chest only on the second, the legs
  straightening as it lies flat. Getting up is the same backwards. `_prone_seen` removed (no other users).
- New `tools/prone_preview.gd` (side view, a frame every 0.12 s). `tests/unit/test_prone_drop.gd` + 1 test.
- Evidence: unit `233 tests, 0 failed assertions`; movement `62 checks, 0 failed`; net `93 checks, 0
  failed`; bots `28 checks, 0 failed`. Shot `docs/shots/prone_body_before_after.png` (before rendered
  from the previous commit with the changes stashed).

## 2026-11-01 — Third person: a bladed stance on the aimed rifle

- Measured (`aim_pitch_preview.gd measure`, which now prints each arm's length and how much of its reach
  the hand target uses): aimed, the left arm used 80% of its 0.557 m reach, stretched straight out to the
  handguard, the right 30%, folded tight; the body stood square to the target.
- Now, raised to aim (`SoldierModel.BLADE` 0.32 rad, through `TurnTwist.twist`): the chest turns to the
  right, the left shoulder forward and the right back, the head turned back to the sight
  (`TurnTwist.head_yaw`); the rifle keeps pointing along the aim. The left hand also slides 5 cm back
  and 4 cm down the handguard (`LEFT_SLIDE`). Worked out from the bone positions, the left arm now uses
  about 61% of its reach and the right about 38% (the printed figures do not include the chest turn,
  which the skeleton modifier applies after they are read).
- Evidence: unit `233 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/bladed_stance_before_after.png` (before rendered from the previous commit, stashed).

## 2026-11-01 — Third person: a hand down on the ground going prone

- Tipping forward from the knees, both hands stayed on the rifle. Now `ProneDrop.brace` puts the left
  hand down on the ground 0.75 m ahead of the feet (`NetPlayer.PRONE_HAND`, `SoldierModel.set_brace`)
  before the chest comes down, taking the weight, and back on the handguard once flat; getting up it
  pushes off the same way.
- Evidence: unit `234 tests, 0 failed assertions`; movement `62 checks, 0 failed`; bots `28 checks,
  0 failed` (the first bot run stopped early and was rerun; the log's only backtrace is the existing
  ENet MTU warning in range.gd _server_tick). Shot `docs/shots/prone_hand_before_after.png`. In the
  frames the hand reaches the ground in one frame and stops a little short of it in the other.

## 2026-11-01 — Third person: walking aimed, the rifle held steady

- Checked the bladed stance in motion (`gait_preview.gd` now takes `raised` and `quarter`): the feet walk
  ahead and the chest turn reads right, but the aimed rifle bobbed with the chest at every step.
  Now, aimed, only `AIM_FOLLOW` (0.3) of the chest's bob reaches the rifle (0.9 at the low ready), and
  the chest is squarer when moving (`BLADE_MOVING` 0.6 of the blade from a walk on).
- Measured at 1.4 m/s over 8 frames: the rifle's height ranged 2.7 cm before (1.428–1.455 m), 0.8 cm
  after (1.437–1.445 m), the chest 2.2 cm.
- Evidence: unit `234 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/aimed_walk_before_after.png` (the difference is in the numbers more than the frames).

## 2026-11-01 — First person: the vault hand higher in the frame

- The hand put down on the edge in a vault sat at the very bottom of the frame. Now it is placed higher
  and further in (`VAULT_PLANT_AT` (-0.17, -0.12, -0.46)), the fingers less steeply down, and the
  shoulders lean in further over the wall (`VAULT_LEAN` z -0.32) so the arm reaches it; the press as the
  body rises is a little deeper. In the preview the hand and forearm show in three of the four frames
  through the vault instead of two, lower in the last.
- Evidence: unit `234 tests, 0 failed assertions`; movement `62 checks, 0 failed`.
  Shot `docs/shots/vault_hand_higher.png` (before rendered from the previous commit, stashed).

## 2026-11-01 — Third person: crouch-walking aimed, back straighter and head up

- Checked aimed movement crouched (`gait_preview.gd` gained `crouch`): the crouch walk's clip hunches the
  back right over, and with the rifle held level the head ended up under it, eyes on the ground. Now,
  aimed and crouch-walking, the spine is straightened by up to 0.4 rad (`CROUCH_UPRIGHT`) and the head
  lifted 0.3 rad (`CROUCH_HEAD_UP`), so he looks along the sight.
- Also checked first-person aimed walking: the weapon keeps 12% of its swing aimed (`WeaponBob.AIM_KEEP`)
  and the camera 15% of its bob; left as is.
- Evidence: unit `234 tests, 0 failed assertions`; bots: the first run had 4 failed checks in the smoke
  grenade test (a hurt bot throwing smoke: distances came out inf/nan), the rerun `28 checks, 0 failed`.
  That test is flaky; it does not touch the soldier model's pose. Shot
  `docs/shots/crouch_walk_aimed_before_after.png`.

## 2026-11-01 — Third person: sidestepping and walking backwards

- There are no sidestep or backpedal clips, only forward walks and runs: another player moving sideways
  walked straight ahead while his body slid sideways under him, and walking backwards stepped forwards.
  New `core/net/strafe_legs.gd` (StrafeLegs, presentation only): the legs and hips turn towards the way
  the body is going, up to 1.3 rad (`LEG_MAX`), the chest turning back to the aim through the existing
  spine twist; more than 1.95 rad off the facing, the legs face ahead and the walk plays backwards
  (`SoldierModel.backward`, a negative rate). `net_player.gd` takes the direction from the body's own
  motion (`_move_seen`), so remote bodies moved by interpolation get it too.
- New `tools/strafe_preview.gd` (right, left, back; four frames each). `tests/unit/test_strafe_legs.gd`.
- Evidence: unit `235 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/strafe_legs_before_after.png`. The backward walk is not in the shot (stills do not
  show the direction a clip plays); seen only as frames in the preview.

## 2026-11-01 — Third person: the pistol aimed square, head up

- Checked the aimed pistol (`aim_pitch_preview.gd` gained `pistol`): it took the rifle's cheek-down,
  rolled head and the bladed chest. Now, with the pistol (slot 1), the head only follows the look's pitch
  (no cheek dip or roll) and the body stays square to the target, the isosceles stance; the pistol still
  comes up to the eye line (`SHOULDERED`, muzzle 1.58 m level).
- Evidence: unit `235 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/pistol_stance_before_after.png`.

## 2026-11-01 — Third person: another player's reload, and checks of running aimed and sidestep at a run

- Checked running aimed (`gait_preview.gd 3.6 raised quarter`): rifle at the face, its height ranging
  2 cm against the chest's 7 cm; sidestep at a run (`strafe_preview.gd 3.6`): legs turned the right way.
  Both left as they are.
- Another player's reload (`action_preview.gd reload`): the rifle stayed up at the shoulder, now that it
  is shouldered when aimed, and the magazine never moved while the left hand went to the pouch and back.
  Now the rifle comes half way down to the chest for it (`RELOAD_LOWER`, `reload_down`), and the
  magazine goes out in the left hand, is stowed, a new one comes up in the hand and goes in
  (`reload_mag`: in → hand → gone → hand → in), then the rifle goes back up.
- Evidence: unit `236 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/tp_reload_before_after.png`.

## 2026-11-02 — Third person: the arms' moves checked; the pistol reload to the grip

- Checked heal, cook, throw and climb with the shouldered rifle (`action_preview.gd` each). Heal and
  climb put the rifle out of the way as before; in the cook and throw frames the right hand behind
  the head is hidden by the head from this camera, its target confirmed at (0.24, 1.72, 0.24) m. No
  change.
- The pistol reload (`action_preview.gd reload pistol`, new `pistol` option): the new magazine was
  taken up to the rifle's magazine well, in the air ahead of the pistol. Now it goes to the foot of the
  pistol's grip, under the right hand (`PISTOL_WELL`).
- Evidence: unit `236 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/tp_pistol_reload_before_after.png` (the difference is in the third frame).

## 2026-11-02 — First person: the pistol's empty reload, racking the slide

- Revisited the pistol reload strip (`reload_preview.gd pistol`): in the empty reload, as the left hand
  went to the slide, it filled the whole view. The pistol is held out at arm's length, the slide was
  out of the left arm's reach, and `within_reach` pulled the hand back towards the eye (to z 0.2 m in
  the view's space). Now the pistol comes down and in a little for the reload (`PISTOL_RELOAD_IN`
  (0.02, -0.09, 0.04) m, in over the first 15% and back over the last), and the hand is seen over the
  slide. Tried first: bringing it 0.15 m in towards the chest, which made it worse (the forearm across
  the view).
- Evidence: unit `236 tests, 0 failed assertions`. Shot `docs/shots/fp_pistol_rack_before_after.png`.

## 2026-11-02 — The shotgun: walnut furniture; its shell reload checked

- `tools/reload_preview.gd` gained `shotgun` (one shell's cycle: the left hand down to the loading port
  and back, the left hand's target going down 0.19 m and back over the cycle; the strip was
  rendered small and not yet examined closely: the next round looks at it).
- The shotgun (our own placeholder made of simple shapes; the Classic Weapons Pack has no shotgun and
  no other licensed one is in the repo) was black all over and read as one dark block in the hands. Its
  pump, pistol grip and stock are now walnut (`ShotgunModel._wood`, a grain made in code: dark lines
  wavering along the wood), the recoil pad black rubber, the pump's grooves dark. Third person uses the
  same model, so other players' shotguns change too.
- Evidence: unit `236 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/shotgun_wood_before_after.png`.

## 2026-11-02 — Checks: the shotgun's shell reload and hip pose, the DMR's hands

- Shotgun shell reload, first person, at full size: the left hand goes from the pump down under the
  receiver with the red shell and back each shell, but mostly below the frame. Tried canting the gun
  over while shells go in (as the magazine reload does) to bring the loading port into view: with the
  long stock it swung the stock across the whole view. Reverted; not changed.
- `tools/reload_preview.gd shotgun` now lets time run for the shotgun (12 frames at 1/60 s a step),
  so anything eased over the shells shows in the strip.
- The shotgun's hip pose against the rifle's in the same preview: both sit low and point up and to the
  left there; not an outlier.
- DMR hands (`hands_preview.gd dmr`): the left arm is at its reach limit (0.55 m of 0.58 m); the hand
  is on the forend under the scope, the right on the wrist of the stock. No change.

## 2026-11-02 — Third person: the shotgun loaded a shell at a time

- Another player's shotgun reload was drawn as a rifle's magazine change, and since the shotgun's reload
  is one cycle per shell (`WeaponSim`: `reload_time` 0.5 s each), the gun went down and back up to the
  shoulder for every shell. Now a weapon that loads a round at a time shows `"reload_shell"`
  (`NetPlayer._arm_action`): the gun comes down and is tipped over once for all the shells
  (`_shell_down`, eased in and out), and for each shell the left hand goes from the loading port under
  the receiver down to the shells on the belt and back up (`_shell_hands`, `SHELL_PORT`, `SHELL_BELT`).
- `action_preview.gd` gained `shotgun` and the `reload_shell` action (a shell every 0.6 s, so the
  frames catch it at different points). `tests/unit/test_look_bend.gd` + 1 test.
- Evidence: unit `237 tests, 0 failed assertions`; bots `28 checks, 0 failed`; net `93 checks, 0 failed`.
  Shot `docs/shots/tp_shotgun_shells_before_after.png` (the "before" row is the rifle move the shotgun
  used, swept once; in play it repeated per shell).

## 2026-11-02 — Third person: the shotgun's pump worked after each shot

- Checked the aimed shotgun (`aim_pitch_preview.gd shotgun`, new option): in the shoulder, sight at the
  eye, as the rifle; fine. But another player's pump never moved: the gun fired again with the pump and
  the left hand still. Now, for a pellet gun, the pump racks back `ShotgunModel.PUMP_TRAVEL` and forward
  over the time between shots (`SoldierModel.pump_stroke`, the first-person view's curve), the left
  hand moving with it (`NetPlayer` sets `pump` from the time since the last shot).
- `aim_pitch_preview.gd` gained `pump` (the pump held back). `tests/unit/test_look_bend.gd` + 1 test.
- Evidence: unit `238 tests, 0 failed assertions`; bots `28 checks, 0 failed`; net `93 checks, 0 failed`.
  Shot `docs/shots/tp_shotgun_pump.png`.

## 2026-11-02 — Third person: a shot's kick seen from outside

- Another player firing showed nothing moving: no kick at all. Now each shot drives the weapon back into
  the shoulder and its muzzle up, the shoulders rocking back with it (`SoldierModel.kick_back`,
  `kick_rot`, `kick_curve`: in over 25 ms, out over about 0.1 s), as hard as the weapon kicks: 0.7 of its
  `kick_back` and 0.6 of its `kick_rot` (`NetPlayer.TP_KICK_BACK`, `TP_KICK_ROT`), so a shotgun or a DMR
  kicks harder than the carbine. At the rifle's peak the muzzle rises 3 cm (1.47 → 1.50 m).
- `aim_pitch_preview.gd` gained `kick`. `tests/unit/test_look_bend.gd` + 1 test.
- Evidence: unit `239 tests, 0 failed assertions`; bots `28 checks, 0 failed`; net `93 checks, 0 failed`.
  Shot `docs/shots/tp_shot_kick.png` (a still; the kick shows as movement in play).

## 2026-11-02 — Third person: a body jerks when hit

- A body that was shot showed nothing until it died (the client already noted the bullet's direction
  and time, `hit_dir`/`hit_at`, but only the ragdoll used them). Now, for 0.04 s in and about 0.25 s
  out (`SoldierModel.flinch_curve`), the chest is knocked back along the bullet (`FLINCH_BEND`), turned
  away from it (`FLINCH_TWIST`), and the head thrown with it (`FLINCH_HEAD`); not lying down.
  Presentation only, from what each client sees.
- `aim_pitch_preview.gd` gained `hit`. `tests/unit/test_look_bend.gd` + 1 test.
- Evidence: unit `240 tests, 0 failed assertions`; bots `28 checks, 0 failed`; net `93 checks, 0 failed`.
  Shot `docs/shots/tp_hit_flinch.png` (the peak of the jerk; in play it lasts a quarter second).

## 2026-11-02 — First person: the view snapped by a hit, harder and away from the shot; checks

- Checked: the aimed sight picture of the carbine, pistol, DMR and shotgun (`viewmodel_preview.gd`
  each): the red dot, the pistol's sights, the scope and the bead are at the centre of the view with
  nothing in front. (In that preview the shotgun's stock shows under the sight because the tool sets
  the pose directly; in play `update_pose` hides it when aimed.) The death fall (`ragdoll_preview.gd`):
  shot from the front, the side and running, the bodies buckle at the knees and settle flat. No change.
- Being hit, the own view gave the same random nudge for a graze as for a rifle round, from any side.
  Now `NetPlayer.hurt_punch`: as hard as the damage (`damage / 25`, 0.4 to 1.6 of `HURT_PUNCH`), the
  head going back and up when shot from in front and turning away when shot from the side (from
  `hit_dir` when it is fresh, under 0.3 s); a fall or a blast keeps the nudge.
- Evidence: unit `241 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-02 — Third person: switching weapons drawn, not popped

- Another player switching weapons: the new one popped into his hands in one frame. Now, over the new
  weapon's `equip_time` (`Loadout.equip_left`, passed as `SoldierModel.draw`), it comes up muzzle down
  from his side (a long gun, `DRAW_FROM`) or from the hip holster (a pistol, `DRAW_FROM_PISTOL`),
  `DRAW_DIP` 1 rad down at the start, the hands with it, eased up to the aim.
- `aim_pitch_preview.gd` gained `draw=<0..1>`.
- Evidence: unit `241 tests, 0 failed assertions`; bots `28 checks, 0 failed`; net `93 checks, 0 failed`.
  Shot `docs/shots/tp_weapon_draw.png` (rifle and pistol at draw 1, 0.6, 0.3, 0).

## 2026-11-02 — First person: a weapon switch checked; the weapon settles at the end of the draw

- New `tools/switch_preview.gd` (a strip through a switch, then the weapon's height for half a second
  after). Through the draw the weapon comes up from below the view, turning level as it rises
  (`EQUIP_OFFSET`/`EQUIP_ROT`, eased): fine. At the top it stopped dead. Now, as the draw ends, it dips
  0.75 cm and settles back over about 0.2 s (`DRAW_SETTLE` into the landing spring), the arms taking
  its weight.
- Evidence: unit `241 tests, 0 failed assertions`. Trace before: 0.00 cm throughout; after: −0.75 cm
  at once, back to 0 by the 13th frame (60 fps). Chart `docs/shots/fp_draw_settle.png`.

## 2026-11-02 — Pavements and kerbs along the city streets

- **What** (CityMap._sidewalks; the owner: "develop the buildings, roads and districts"): pavements
  along the asphalt streets, not motorways or trunk roads.
  - A kerb CURB_H 0.14 m high and a paved walk up to SIDEWALK_W 2 m wide, narrower (1.5, 1 m)
    where a building stands closer.
  - None where another street crosses or a building stands at the kerb.
  - Primary and secondary streets' kerbs are painted black and yellow by the metre, as in Riyadh;
    the others are grey concrete.
  - Walked on over a 0.3 m ramp on each side; the collision is on the server too.
- **Only in the fighting area**, plus 40 m past its barriers, drawn in CHUNK squares. Over the whole
  of Olaya it was 368 thousand triangles; now it is 32 thousand. The kerb material is double-sided
  (its thin faces were culled).
- **City check, each district:** none of its pieces in a building, and a ray onto the middle of the
  first 20 stands at 0.14 m.
  - Pieces: riyadh 610, jeddah 122, dubai 356, abudhabi 2452, riyadh_olaya 2037, jeddah_hamra 2525,
    cairo_downtown 943, amman 341, deira 228.
  - Old Cairo and old Damascus have none: their streets are paved lanes, not asphalt.
- **Walk check** (tools/sidewalk_shot.gd, Olaya): a player walking from the road across the pavement
  rises to 0.14 m and comes down beyond it.
- **Before and after:** docs/shots/sidewalks_before_after.png (the same place with the old builder,
  `--wow-sidewalk-at`): before, the asphalt ran into the sand; after, a painted kerb and a pavement.
- **Results:** unit `245 tests, 0 failed assertions`; op 61, net 93, match 36, city 284, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, kc 9, cp 11, story 24, each 0 failed.
  - dom failed once ("the enemy bots take a flag", on the town map, no pavements there), then
    passed 7/0 in 3 runs of 3.
  - autoplay touch and keyboard PASS.

## 2026-11-02 — Third person: crouched and aimed standing still, back straighter

- Checked the crouched aim standing still (`aim_pitch_preview.gd` gained `crouch`): the crouch idle clip
  hunches the back over as much as the crouch walk does, and the head went down under the rifle, the
  face hidden. The aimed crouch straightening (`CROUCH_UPRIGHT`, `CROUCH_HEAD_UP`) now applies crouched
  whether moving or still (it was only from a walking pace up).
- Evidence: unit `241 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/crouch_aim_still_before_after.png`.

## 2026-11-02 — Third person: a body standing still breathes; crouched reload and heal checked

- Checked crouched reload and heal (`action_preview.gd reload crouch`, `heal crouch`): the hands go to
  the lowered pouch and chest and the rifle down and back. In the crouched heal the stock shows above the
  shoulder at the back; left for now.
- Standing still, the weapon in the hands did not move at all (`gait_preview.gd` at 0 m/s: the rifle's
  height the same to the millimetre in every frame, low or aimed). Now it breathes with the chest
  (`SoldierModel.idle_breath`): ±5 mm up and down and 0.012 rad at the muzzle, 15 breaths a minute, with
  a slower drift across; half that aimed; each body on its own phase; gone as the steps take over.
  Measured in the preview: the rifle's height 1.172–1.177 m over 0.6 s.
- Evidence: unit `246 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Chart `docs/shots/tp_idle_breath.png` (from the formula).

## 2026-11-02 — Third person: the rifle let down for a crouched heal stays in front

- The weapon is let down muzzle first (−1.2 rad) for a heal, a syringe or pills; crouched, the hunched
  back tipped it further, and its stock stood up behind the shoulder. Now crouched it goes down less
  far (`LET_DOWN_CROUCHED` −0.65 rad, by how crouched), in front of the body; standing and the climb
  are unchanged.
- Evidence: unit `246 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/crouch_heal_rifle_before_after.png`.

## 2026-11-02 — Zebra crossings at junctions; the pavement turned to face up

- **Zebra crossings** (CityMap._crossings): where three or more ways meet in the fighting area,
  each asphalt way gets a crossing.
  - It sits back from the junction past the widest street there, CROSSING_DEPTH 3 m deep, with a
    0.5 m bar every metre.
  - None across a building that stands on the street (Dubai's map has one).
  - City check: each crossing is on its street and not in a building. Counts: riyadh 14, jeddah 6,
    dubai 29, abudhabi 123, riyadh_olaya 97, jeddah_hamra 120, cairo_downtown 86, amman 54,
    deira 17.
- **Paving the right way up.** _quad's triangles face where (p1 - p0) x (p3 - p0) points, and
  _quad_facing had turned them the other way. The crossing's bars came out dark, and the pavement's
  paving was culled: what showed was the sand under it. Now the paving shows its tiles.
- **Pictures:** docs/shots/sidewalks_before_after.png (before and after at the kerb, a zebra
  crossing, standing on the pavement).
- **Results:** unit `246 tests, 0 failed assertions`; op 61, net 93, match 36, city 295, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, kc 9, cp 11, story 24, each 0 failed.
  - dom failed in the long run, as in the run before ("the enemy bots take a flag", town map),
    and passed 7/0 run after hp, 2 of 2.
  - autoplay touch and keyboard PASS.

## 2026-11-02 — A door is pushed by hand (first and third person)

- Opening or shutting a door, the hands stayed on the weapon and the door swung by itself. Now the left
  hand goes out flat to it and back to the weapon over 0.55 s (`NetPlayer.door_push`), the weapon drawn
  in a little meanwhile (first person, `DOOR_DRAW`).
- Who pushed it is the nearest body within reach of the door when the server's change arrives
  (`Range._note_door_push`, presentation only, nothing on a bare server). Seen from outside, the hand
  goes toward the door from the left shoulder no further than an arm's length (`NetPlayer.door_reach`):
  aimed at the door itself from a step away, the stretched arm stayed by the body.
- Fixed in the first person: the left hand stayed curled into a fist on the door; it is open now.
- Preview `tools/door_preview.gd`.
- Evidence: unit `247 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/door_push_hand.png` (first person before/during, third person before/during).

## 2026-11-02 — A round through a body: a blood mist out of the far side

- A hit on a body showed a few small hard-edged red squares on the near side only, gone at once
  (`tools/blood_preview.gd`, before). Now (`RangeFx.impact`, `Surface.FLESH`, presentation only):
  a small spray back toward the shooter, a wider spray of droplets out of the far side along the round,
  slowed by the air, and a faint red cloud hanging behind the body for about half a second.
- Every impact puff is now a soft round blot instead of a square (sand, concrete and sparks too; same
  sizes and colours otherwise).
- Found: a particle's scale never reached these billboarded quads on this renderer (every puff drew at
  the quad's 0.08 m whatever its size setting); the blood sizes are set on the quad itself
  (`BLOOD_EXIT_SIZE`, `BLOOD_CLOUD_SIZE`), other surfaces left as they looked.
- Evidence: unit `247 tests, 0 failed assertions`; net `93 checks, 0 failed`.
  Shot `docs/shots/blood_mist_before_after.png` (side view, 0.04 / 0.12 / 0.3 s after the hit).

## 2026-11-02 — Third person: leaning round a corner bends at the waist

- Seen from outside, a lean (Q/E) tipped the whole body 0.21 rad from the feet, stiff like a post,
  the far foot coming off the ground (`tools/lean_preview.gd before`). Now the body tips only
  `NetPlayer.LEAN_TILT` 0.07 rad and the chest bends sideways at the waist `LEAN_BEND` 0.4 rad
  (`TurnTwist.side`, over the three spine bones); the rifle goes over with the chest about the waist and
  cants with it (`SoldierModel.side_bend`, `SIDE_BELOW`). The head comes out about as far as before and
  as the eye does (`FpsMovement.LEAN_OFFSET` 0.35 m; checked by a unit test from the numbers).
  Lying down the roll is as it was.
- The hitbox is unchanged (server side, `Hitscan.hit_pose`); this is presentation only.
- Not done: the first-person lean (the eye moves 0.35 m and rolls) was left as it is.
- Evidence: unit `248 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/tp_lean_before_after.png` (from behind and the front; left, upright, right).

## 2026-11-02 — Shops on modern ground floors; air conditioners on the walls

- **Shopfronts** (CityMap._shopfront, gulf_modern districts: Olaya, Abu Dhabi, Jeddah Al-Hamra;
  blocks of three floors or more, walls on the street).
  - Ground floors get glass fronts in SHOP_BAY 4.2 m bays, the wall between them standing for the
    frames, with a sign band above in the shop's colour (seven colours, by place).
  - The door's bay is left to the door. Before, the ground floor was the same window grid as the
    floors above.
- **Split air conditioners** (CityMap._ac_unit, styles gulf_modern, gulf, cairene): an off-white
  outdoor unit with a darker grille under about one upper-floor window in three.
- **Before and after:** docs/shots/shopfronts_before_after.png (Olaya's two dense street views).
- **dom check:** the player held at the spawn every step now has its velocity zeroed as well (falls
  hurt: the story and net checks needed the same). dom failed in the last three long runs and never
  alone. Alone it passes 7/0, 3 runs of 3; whether this was the cause shows in the next long run.
- **Results:** unit `248 tests, 0 failed assertions`; op 61, net 93, match 36, city 295, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, kc 9, cp 11, story 24, each 0 failed; dom as
  above; autoplay touch and keyboard PASS.

## 2026-11-02 — First person: the weapon lags a lean

- Checked the first-person lean: the eye goes 0.35 m sideways and rolls 0.14 rad in about a fifth of a
  second, and the weapon went with it as if bolted to the eye (`tools/lean_trace.gd before`: no movement
  against the eye at all). Now it trails behind the eye's sideways speed (`Viewmodel.LEAN_LAG`, up to
  1.7 cm) and its roll behind the view's (`LEAN_ROLL_LAG`, up to 3.4 deg of the view's 8), settling within
  about 0.3 s as the lean does, both ways; less of it aimed. The view's own lean is unchanged.
- Evidence: unit `249 tests, 0 failed assertions`; net `93 checks, 0 failed`.
  Chart `docs/shots/fp_lean_lag.png` (from `lean_trace.gd`, before and after).

## 2026-11-02 — Impact puffs at the sizes they were meant to be

- Found in the blood round: every impact puff drew at the same 0.08 m whatever its size, a particle's
  scale not reaching the billboarded quad on this renderer. The size is now the quad's own
  (`RangeFx._setup_puff`: 0.08 m times each hit's size): sand a fuller cloud (x1.6), concrete a little
  bigger (x1.2), metal sparks small bright points instead of blots as big as sand (x0.55; the 0.35 they
  asked for drew them too small to see at 6 m). Blood keeps its own sizes.
- `tools/blood_preview.gd` takes a second argument `sand|concrete|metal`.
- Evidence: unit `249 tests, 0 failed assertions`; net `93 checks, 0 failed`.
  Shot `docs/shots/impact_puff_sizes_before_after.png` (side view, 0.04 and 0.12 s after the hit).

## 2026-11-02 — Checked: the waist lean crouched and with the pistol

- `tools/lean_preview.gd` takes `crouch` and `pistol`. Crouched, the hunched chest bends over to the
  side and the weapon goes with it; with the pistol both hands stay on it and it goes over with the
  head. Nothing changed.
- Shot `docs/shots/tp_lean_crouch_pistol.png` (left: crouched; right: pistol; from behind and the front).

## 2026-11-02 — In-game run (host + client): tonight's changes together

- Ran the range showcase (host and a second client over ENet, software rendering, 7.5 fps here) after
  tonight's changes; all shots taken, no script errors. The blood mist shows on a real player hit by the
  range's bots: the red cloud on the body and droplets past him (`docs/shots/blood_mist_ingame.png`,
  cropped from `player_still`).
- Showcase fixes: the "other player" was the last body in the list, often a dead bot lying on the
  ground; now the other window's player (positive id), alive. A `player_hit` shot (one round into the
  chest at 3 m) when he is still alive by then; in this run the bots had shot him down first.
- Not shown in game: the lean and the door push (the client does not lean or open a door in the run).

## 2026-11-02 — Water tanks and dishes on the roofs

- **What** (CityMap._roof_props): on flat roofs (not the old Najdi and Hijazi mud houses), water
  tanks as on nearly every roof from Riyadh to Cairo, and here and there a satellite dish turned
  south.
  - Tanks: white, black, blue or cream, on a dark stand, up to four by roof size, a quarter of the
    roofs with none. Each has a box collision, so it is cover on a roof.
  - Placed near the fighting area (120 m past it), 1.4 m clear of the parapet. Kept clear of roof
    stair heads, of the bots' roof places and ways, and of footprints that overlap the roof.
- **City check:** each tank is solid to its top. Counts: cairo 538, damascus 803, dubai 506,
  abudhabi 208, riyadh_olaya 231, jeddah_hamra 50, cairo_downtown 248, amman 559, deira 613.
  - The first run failed in 4 districts. Tanks stood under an overlapping building's upper floors,
    or on the bots' roof places (the "outdoors on the roofs" check). Both are now kept clear.
- **Pictures:** docs/shots/roof_tanks_cairo.png (on Cairo downtown's roofs);
  docs/shots/roof_tanks_olaya_air_before_after.png.
- **dom:** the zeroed velocity was not the cause. It still failed in the long run (4 long runs of
  4). Run alone with three processes keeping the CPU busy, it failed 1 run of 2 the same way. It
  depends on load, not on these steps; it is on the town map. To look at: what in the bots or the
  match goes by the wall clock.
- **Results:** unit `249 tests, 0 failed assertions`; op 61, net 93, match 36, city 306, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, kc 9, cp 11, story 24, each 0 failed; dom as
  above; autoplay touch and keyboard PASS.

## 2026-11-02 — Shop sign pictures on the modern shopfronts

- **What** (CityMap._shopfront_signs, gulf_modern districts, the fighting area): SIGN_DIR's Arabic
  shop sign pictures over about half the ground-floor shop bays, on their coloured bands.
  - They are laid out as _shopfront lays the bays, 0.8 m high and narrower than the bay.
  - Grouped into _shop_signs' MultiMeshes, one per picture.
- **Before and after:** docs/shots/shop_signs_before_after.png (Olaya).
- **Results:** unit `249 tests, 0 failed assertions`; op 61, match 36, city 306, fire_mode 11, bot 28,
  movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed; autoplay
  touch and keyboard PASS.
  - net: the two voice checks ("B hears A", "B plays A's voice") failed in the long run and in 1
    run of 2 alone; the other run 93/0. They are among the checks known to fail under load; the
    signs do not touch voice.

## 2026-11-02 — Edge lines and lane lines on the city roads

- **What** (CityMap._lane_lines, the fighting area, drawn only):
  - a solid white edge line EDGE_IN 0.35 m inside each kerb on asphalt streets 7 m wide or more;
  - dashed lane lines halfway out from the middle on streets 14 m or more (the centre's dashes are
    _streets');
  - left out where another street crosses.
- **Before and after:** docs/shots/lane_lines_before_after.png (Olaya: the street by a zebra
  crossing, and by the kerb).
- **Results:** unit `249 tests, 0 failed assertions`; op 61, net 93, match 36, city 306, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed;
  autoplay touch and keyboard PASS. A clean long run: no load failures this time.

## 2026-11-02 — The world map's names kept apart

- **WorldMapView:** names are placed in order, capitals first and then the most populous, and each
  is left out where it would cover one already placed. In the Nile Delta, Cairo, Shubra, Giza and
  Helwan ran into each other; Cairo now reads clearly.
- **Pictures:** docs/shots/world_map_labels_before_after.png; the four world_map_*.png made again.
- **Results:** unit `249 tests, 0 failed assertions`; op 61, net 93, match 36, city 306, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed;
  autoplay touch and keyboard PASS.

## 2026-11-02 — Stop lines before the zebra crossings

- **CityMap._crossings:** a white stop line STOP_LINE 0.4 m wide, STOP_GAP 1 m before each
  crossing. It runs across the lanes coming in (traffic keeps right: the right-hand half), from the
  centre line to 0.4 m short of the kerb.
- **Before and after:** docs/shots/stop_lines_before_after.png (Olaya).
- **Results:** unit `249 tests, 0 failed assertions`; op 61, match 36, city 306, fire_mode 11, bot 28,
  movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed; autoplay
  touch and keyboard PASS.
  - net: the two voice checks failed in the long run (as two runs ago), then 93/0 in 2 runs of 2
    alone.

## 2026-11-02 — The countries named on the world map

- **WorldMapView:** zoomed out (COUNTRY_NAMES_FROM 3 km a pixel or more), each country's Arabic
  name is drawn large and pale in the middle of its biggest piece of land. The names go in before
  the cities' names, which keep clear of them.
- **Pictures:** docs/shots/world_map_all.png and the other three made again.
- **Phone build:** the Android "Android Phone" preset exported with tonight's code (debug-signed,
  573 MB; export_presets.cfg unchanged). Not installed: the phone was not connected.
- **Results:** unit `249 tests, 0 failed assertions`; op 61, net 93, match 36, city 306, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed;
  autoplay touch and keyboard PASS. A clean long run.

## 2026-11-02 — The lean in a game run (host + client)

- The range showcase now leans out to the right after the aimed shots: `lean_fp` aimed through the sight
  (the view rolled), `lean_tp` from the third-person camera (the chest over to the right at the waist,
  the hips upright). Seen in a run of host and client over ENet; all shots taken.
- Shot `docs/shots/lean_ingame.png` (first person; third person cropped to the body).

## 2026-11-02 — Third person: a grenade drawn back and thrown like a throw

- Seen from the side (`tools/action_preview.gd cook|throw side`; it now loads the soldier by path, a
  static reference no longer compiles in a tool script), cooking a grenade put the right arm straight
  up like a signal and throwing put it straight out, the chest square on, and the rifle stayed
  shouldered and aimed level with nothing at its grip.
- Now (`SoldierModel`, presentation only): drawing back, the hand goes behind the head by the ear
  (`ACTION_HANDS["cook"]`) with the chest turned away (`COOK_TURN` −0.4 rad); throwing, the arm comes
  forward and down with the chest round into it (`THROW_TURN` 0.3); meanwhile the rifle is held in the
  left hand let down off the aim (`THROW_LET_DOWN` −0.7 rad) and turns with the chest.
- Evidence: unit `250 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/tp_grenade_throw_before_after.png`.

## 2026-11-02 — Stair rooms on the roofs; the merged build on the owner's phone

- **Stair rooms** (CityMap._stair_room_spot, _stair_room): on blocks of three floors or more,
  the roof's stair room. It is 3.2 x 2.5 m and 2.6 m high, plastered in the building's tint, with a
  wider slab, beside the longest wall and its metal door facing into the roof. Its box collision
  makes it cover; the water tanks keep clear of it and its door.
  - Counts: cairo 332, damascus 45, dubai 67, abudhabi 57, riyadh_olaya 94, jeddah_hamra 21,
    cairo_downtown 93, amman 325, deira 264.
  - City check: each room is solid to its slab, with the roof by its door clear to stand on.
- **Fixed on the way:**
  - A room turned to the wall's other side faced its door into the wall: its `along` is now turned
    with it.
  - The maps have a few buildings twice, corner for corner, one roof over the other. _near's
    records now carry the building itself, and the roof props keep off a footprint another
    building holds (_under_another, by identity).
- **op check:** the reviving helper, held beside the fallen player every step, now has its velocity
  zeroed too (falls hurt). It had died once in the long run ("helper alive false"); since then
  61/0, 3 runs of 3.
- **Phone:** merged with origin/unreal-prep (the other Claude's 5 commits), exported, installed on
  the owner's phone with settings.cfg unchanged (MD5 checked), and opened on his word.
- **Results:** unit `250 tests, 0 failed assertions`; net 93, match 36, city 317, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each 0 failed;
  op as above; autoplay touch and keyboard PASS.

## 2026-11-02 — Third person: the head back for pills; heal, syringe and climb checked from the side

- Checked from the side (`action_preview.gd heal|inject|pills|climb side`): the heal (rifle let down,
  hands winding at the chest), the syringe and the climb (both arms up to the edge) read right; no change.
- Pills: the bottle came up to the mouth with the head level, pushed into the face. Now the head tips back
  to swallow (`SoldierModel.PILLS_HEAD_BACK` 0.45 rad, eased in with the move).
- Evidence: unit `251 tests, 0 failed assertions`; net `93 checks, 0 failed`.
  Shot `docs/shots/tp_pills_head_before_after.png`.

## 2026-11-02 — First person: the grenade in the hand, drawn back and thrown

- Cooking or throwing a grenade, the weapon went down nearly out of view and the grenade was never in
  the hands at all (`tools/grenade_hand_preview.gd before`). Now (`Viewmodel.grenade_hand`, as modern
  shooters show it): the rifle stays low in the right hand (`GRENADE_DRAW` 0.45 instead of 0.8) and the
  left hand comes up to the left with the grenade of the kind held (frag, smoke or flash: the CC0
  models already used), palm and grenade turned to the eye; throwing, the hand draws back toward the
  shoulder, comes forward and opens, palm out after it, and goes back to the weapon over
  `Loadout.THROW_RECOVER`. The grenade leaves the hand when the throw starts (the thrown one is in the
  air from then).
- Evidence: unit `252 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/fp_grenade_hand_before_after.png` (rifle; cooking; 0.1, 0.25, 0.4 s into the throw).

## 2026-11-02 — Real parked cars; balconies

- **Real cars** (owner: "the cars realistic, their graphics a little higher"): the parked rows use
  the real sedan and pickup within CAR_DETAIL (45 m), and the light CarModel shapes beyond.
  - The models are Comrade1280's car pack, CC BY 4.0, about 6 thousand triangles each, brought from
    origin/assets-models; their credit is in CREDITS.md.
  - CarModel._model_mesh makes each one mesh, a surface per material with the four wheels in one.
    The body's texture has a grey copy (*_body_grey.png, paint near white), so each instance's colour
    paints it as before.
  - In CAR_CELL 20 m squares: a visibility range is measured to the square's middle, and in 100 m
    squares a car 5 m off was still drawn as the far shape.
  - Turned to face as the far shape (with PI it faced the other way and would flip at the switch).
- **Balconies** (CityMap._balcony): on upper floors under one window in three in Cairo, Amman and
  Damascus, and one in five in the Gulf towers. Each is a slab 0.9 m out with a low wall round it, in
  sandy tones. Drawn only.
- **Before and after:** docs/shots/cars_before_after.png (the same parked car close, and the street
  from 20 m).
- **Results:** unit `252 tests, 0 failed assertions`; op 61, net 93, match 36, city 317, fire_mode 11,
  bot 28, movement 62, killcam 10, streak 10, hp 8, kc 9, cp 11, story 24, each 0 failed; autoplay
  touch and keyboard PASS. dom failed in the long run, the load failure found before (town map, no
  cars there).

## 2026-11-02 — Tried and backed out: the real arms on the syringe and the pills (first person)

- The syringe and pills in first person (`MedView`) are held by built hands (capsules and cylinders,
  an olive tube for the forearm), unlike the weapon's real gloved, camouflaged arms. Tried driving the
  real arms from MedView's placements (the right fist round the syringe or bottle, the left hand at the
  end of the forearm, the weapon hidden and the arms kept up): the pills' shake read well, but the real
  fist, bigger than the built one, hid the syringe and the left forearm under it, and at the mouth the
  hand filled the view. Backed out (`tools/med_shot.gd`'s live shots, several tries); the built hands stay
  until a quick preview for MedView lets the places be tuned.

## 2026-11-02 — Technicals: four armed pickups every match; the drivable car is the real sedan

- **The owner:** "four four-wheel drives with a machine gun in every game, not fixed, changing every
  game, that we can ride and fight with; one of them with rockets instead of the machine gun".
- **Placed** (Range._technical_spots): four technicals at street points drawn at random every match.
  They stand 35 m apart and 25 m from both teams' starts; on the range they go round its open
  ground. Three have the heavy machine gun, any one of them the rockets.
- **The vehicle** (Vehicle.Kind TECHNICAL_MG / TECHNICAL_ROCKETS):
  - the real pickup in sand, white, olive or rust;
  - four seats: driver, passenger, the gunner standing in the bed behind the gun, one more in the
    bed;
  - a collision only round the cab, the bed open.
  - Its kind rides in its network array (index 5).
  - GunMount builds the gun on a post: a DShK-style machine gun (barrel with fins and flash hider,
    receiver, spade grips, ammunition box) or a 3 x 3 rocket pod. It turns to its gunner's aim on
    every client.
- **The gunner** holds the mounted gun instead of their own (Loadout.mounted: no switching,
  healing or grenades there).
  - NetPlayer.simulate and the server's input step fire it like any weapon; the server judges the
    hits.
  - The camera sits behind the gun along the aim. The body stands in the bed, turned with the aim.
  - data/vehicles/dshk.tres: 42 damage, 600 a minute, a 50-round belt, steady on its mount.
  - data/vehicles/rockets.tres: nine rockets, one every 0.6 s, 7 s to reload. A rocket flies 75 m/s
    with a little drop and bursts as a grenade does (_blast) on a wall, the ground or a body.
- **Measured** (tools/technical_shot.gd, Olaya, an enemy held in place):
  - at the machine gun, 15 rounds in 1.5 s took an enemy 32 m off from 100 to 0 (with the first
    recoil, 1 hit in 15: made steadier);
  - one rocket took an enemy 40 m off from 100 to 0.
- **The drivable car** is now the real sedan (CarModel.build_real) in its paint, the glass clear:
  docs/shots/drivable_car_before_after.png.
- **Pictures:** docs/shots/technicals.png (the machine-gun one, the rocket one, at the gun, a rocket
  fired).
- **Not yet:** the weapon bar still shows the rifle at the gun (hud_weapon_bar.gd is the other
  Claude's); bots do not take the technicals.
- **Results:** unit `255 tests, 0 failed assertions` (test_technicals: 3); op 61, match 36, city 317,
  fire_mode 11, bot 28, movement 62, killcam 10, streak 10, hp 8, dom 7, kc 9, cp 11, story 24, each
  0 failed; autoplay touch and keyboard PASS.
  - net: the two voice checks failed in the long run, then 93/0 alone (its car checks pass).

## 2026-11-02 — First person: the syringe and the pills in the real arms

- Second try (the first is noted above). `MedView` now hands what it holds to the viewmodel's real arms
  (`Viewmodel._med_hands`, `MedView.real_hands`): the built hands (capsules, an olive tube) are hidden,
  the syringe and the bottle are life size, the right fist closes round them (`MedView.fist`), the
  weapon goes out of sight while the arms stay up (`MED_DRAW` 0.1: further down the shoulders sank and
  the hands fell short), and the left hand goes down out of the way.
- The syringe goes into the thigh (an auto-injector's place) instead of across a left forearm: there the
  real right arm, bigger than the built one, hid the forearm. Held up and the cap off, down to the thigh
  at the bottom of the view while it empties, up again empty, away. Pills: held up and shaken, to the
  mouth, kept lower and further than before (the real fist filled the view).
- New offline preview `tools/med_preview.gd` (MedView and the arms without a game; `built` for the old
  hands). Checked in a live game with `--wow-med-shots` (health and energy restored as before, all sounds).
- Evidence: unit `252 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/fp_med_real_arms_before_after.png` (live: cap off, in, emptying, pills shaken, to the mouth).

## 2026-11-02 — First person: a bandage and a kit wound on with the hands

- A bandage or a first-aid kit showed nothing in first person: the weapon went down out of view and the
  screen stayed empty for 4–6 s. Now (`Viewmodel.bandage_hands`, the real arms): the weapon out of sight,
  the left forearm raised in front to the left, the right hand round a roll of gauze winding it round
  the wrist (1.6 turns a second), in over 0.35 s and back to the weapon at the end.
- Tried and left out: the forearm across the bottom of the view (the arms could not reach it) and a
  gauze band growing on the wrist (it did not show where the arm actually was).
- `tools/med_preview.gd` adds bandage frames.
- Evidence: unit `253 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/fp_bandage_before_after.png`.

## 2026-11-02 — The first-aid kit seen in a live game

- `tools/med_shot.gd` now takes `med_kit.png` halfway through the kit (in a live host). In the game's
  view the raised forearm sat in the middle of the view, the fist big and the winding hand behind it;
  moved left and lower (`BANDAGE_LEFT` (−0.2, −0.09, −0.46), `BANDAGE_WRAP` (−0.19, −0.19, −0.45)): the
  raised fist and the roll by its wrist show, the winding hand partly under the HUD's weapon bar. The kit
  still mends the leg and stops the bleeding (`MED after the kit: leg hurt false, bleeding 0.00`).
- Evidence: unit `253 tests, 0 failed assertions`. Shot `docs/shots/fp_kit_ingame.png`.

## 2026-11-02 — First person: crawling pulls with the arms

- Lying and moving, the weapon in first person slid along level as if walking (`tools/crawl_preview.gd`
  before). Now (`Viewmodel`, presentation only): a pull every 0.7 m; the weapon a little down
  (`CRAWL_DRAW` 0.2), rocking with the elbows (`CRAWL_ROLL` 0.12 rad, `CRAWL_SWAY` 2 cm), and the left hand
  out flat on the ground ahead each pull (`crawl_hand`, `CRAWL_PLANT`), back on the weapon between.
- Not done: a melee strike in the online range (none exists there yet; life mode has a training punch
  only). It would need new combat numbers, the owner's call.
- Evidence: unit `254 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/fp_crawl_before_after.png`.

## 2026-11-02 — Knocked down: the weapon put away (first and third person)

- A player knocked down (waiting for a teammate's revive) cannot fire, but went on holding the weapon
  as if fighting: aimed while lying in third person (`tools/prone_preview.gd knocked`), up and ready in
  first person. Now: third person, the weapon put away, the right hand pressed to the wound at the chest
  and the left arm out ahead on the ground to drag the body (`SoldierModel.set_empty_handed(..., wounded)`,
  `WOUND_RIGHT`, `WOUND_LEFT`); first person, the weapon goes down out of sight (`_knocked_seen`) and
  comes back up when revived.
- Note: the Mac's merge added `GunMount`; this checkout needed `--import` to know the class (its
  re-import touched the vehicles' `.import` files, put back as they were, not committed).
- Evidence: unit `257 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`
  (a first run had 1 failure, the flaky one; passed on the rerun).
  Shot `docs/shots/tp_knocked_before_after.png`.

## 2026-11-04 — Reviving a teammate: seen kneeling over them, the weapon down

- Reviving (a teammate holding USE by a knocked one, `Range._tick_knocked`) showed nothing: the reviver
  stood, weapon up, while the bar filled. The server keeps no reviver, so each client works it out
  (`Range._note_revivers`, presentation only): a knocked body whose revive is going up has its nearest
  standing teammate in reach at work on it (`NetPlayer.reviving_spot`/`reviving_at`, held
  `REVIVING_HOLD` 0.35 s past the last rise).
- Third person: down on a knee, the weapon let down, both hands ahead and low on the teammate's chest
  (`SoldierModel.ACTION_HANDS["revive"]`, eased in and out). First person: the weapon goes down out of
  the way meanwhile.
- Evidence: unit `258 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
  Shot `docs/shots/tp_revive.png` (`action_preview.gd revive crouch side`). Not yet seen in a live
  match with a real revive.

## 2026-11-04 — The reviver turns to the teammate

- Seen together (`tools/revive_shot.gd`: two NetPlayers, the real body pipeline), the reviver knelt
  facing wherever the aim was, the hands reaching off into the air beside the teammate. Now while
  reviving the whole body turns to the knocked teammate (`NetPlayer`, `_revive_seen`; the aim itself is
  unchanged) and kneels over them, the hands on their back; the knocked one lies face down, the weapon
  put away, an arm out ahead.
- Evidence: unit `258 tests, 0 failed assertions`; bots `28 checks, 0 failed`; net: the first run had
  1 failure ("the passenger goes where the car goes (0.0 m)", a car test this change does not touch;
  this checkout's vehicle models fail to load since a re-import), the rerun `93 checks, 0 failed`.
  Shot `docs/shots/tp_revive_pair.png`.

## 2026-11-04 — Tried and backed out: the own legs seen looking down (first person)

- Looking down in first person only the body's shadow is there. Tried a second copy of the body drawn
  for real and cut off above the waist (a shader discarding above a height under the eye). It drew right
  on the Rocketbox body offline, but the soldiers wear NIMR (`NimrModel`, posed by `RigCopy`), and in a
  live game the copy of NIMR's body drew black scraps round the camera instead of legs, whatever the cut.
  Backed out; to retry: look at how NIMR's meshes are split (body, clothes, gear) and cut each.
- Second try the same day: NIMR is one skinned mesh of 10 surfaces (head, helmet, plate, gloves,
  pouches, black straps, boots, jacket, trousers, eyes); the "scraps" were the black straps and belt and
  the open trousers seen from straight above. With the body set back behind the eye the legs drew, but
  at the lowest look allowed they fall at the very bottom of the view, under the weapon and the HUD's
  bars: only the belt showed. Not worth its cost as things are (a second animated body); left out.
- Found on the way: this checkout had the car models as Git LFS pointers (`git lfs pull` fixed it; the
  earlier "flaky" car check and the car load errors came from that).

## 2026-11-04 — Third person: a hard landing bends the knees

- Another player dropping from a height landed stiff, straight-legged, from any height. Now
  (`NetPlayer.land_crush`, `land_curve`, presentation only, from the body's own seen motion, so remote
  bodies too): from a fall over 3.5 m/s the knees go down (all the way from 9 m/s), at once, held a
  moment, back up by 0.6 s; a jump's own landing hardly. `tools/land_shot.gd` (a body dropped by hand
  from a height, by real time).
- Evidence: unit `259 tests, 0 failed assertions`; bots `28 checks, 0 failed`. Shot
  `docs/shots/tp_hard_landing.png` (from 3 m, 7.4 m/s: 0.1, 0.25 and 0.5 s after touching down).
- Net: `93 checks, 2 failed`, both car checks ("USE by the car with A driving: B takes the passenger's
  seat" / "driving into B runs B over", and "the passenger goes where the car goes"), and the same two
  fail on the commit before this change. They began here once `git lfs pull` brought the real car
  models (before, this checkout had LFS pointers and the cars failed to load); not looked into yet —
  for whoever owns the cars (the Mac session).

## 2026-11-04 — Third person: the pistol drawn from the hip

- Seen from the side (`tools/aim_pitch_preview.gd low pistol draw=<0..1>`; it now loads the soldier by
  path and types its variables, so it compiles again), the pistol coming out of the draw hung in the air
  by the knee, away from the hand: turned muzzle down about the pivot it is held ahead of. Now it starts
  at the right hip, straight down (`DRAW_FROM_PISTOL` (0.2, −0.1, 0.15), its own `DRAW_DIP_PISTOL` 1.3),
  and comes up into the hands. The rifle's draw was fine (from the side, behind the body).
- Evidence: unit `259 tests, 0 failed assertions`; bots `28 checks, 0 failed`.
  Shot `docs/shots/tp_pistol_draw_before_after.png`.

## 2026-11-04 — Third person: a weapon at a wall goes up, not through it

- Another player standing at a wall had the weapon go through it (only the own first-person view drew
  it back: `Viewmodel._wall_ahead`). Now the body measures it too (`NetPlayer._wall_ahead_body`: a ray from
  the chest along the aim, 1 m, every third frame) and the weapon's muzzle goes up 0.9 rad and comes in to
  the chest as the wall gets close (`SoldierModel.wall_raise`, `WALL_TILT`, `WALL_PULL`); not lying or
  riding. Presentation only. `tools/wall_body_shot.gd`.
- Also checked, no change: the shotgun's draw from the side, a sprint with the pistol (gait_preview's new
  `pistol` option), the first-person switch to the pistol (from the bottom right, the holster's side).
- Evidence: unit `259 tests, 0 failed assertions`; net `93 checks, 0 failed` (the two car checks passed
  this run: they come and go); bots `28 checks, 0 failed`. Shot `docs/shots/tp_wall_raise_before_after.png`.

## 2026-11-04 — The door push seen in a live game (town map)

- `tools/door_live_shot.gd` (`--wow-map=town --wow-door-shots=<dir>`): stands by the first open house's
  door, presses USE, and shoots first person and third person (from behind). The hand goes out flat to
  the door in first person, the arm out to it from behind. (This machine draws the town at over a second a
  frame and the push lasts half of one: the tool holds the push at 0.1, 0.2 and 0.35 s for each picture.
  The server's door comes about 0.8 s after the press here.)
- Shot `docs/shots/door_push_ingame.png` (0.2 s in: first person, then from behind).

## 2026-11-05 — Out of breath: seen in the weapon (first and third person)

- Run low on stamina (under `fight_stamina_shaky`, or winded) the aim already shook (`Loadout.aim_factor`)
  but nothing showed it: the weapon breathed 15 a minute, 7 mm, as at rest. Now it pants: the breath
  `PUFF_RATE` 2.6 times as fast (about 39 a minute) and `PUFF_DEPTH` 3 times as deep, eased in and out over
  two thirds of a second, in first person (`Viewmodel`, the breath's own clock so the speed-up has no
  jump) and from outside (`SoldierModel.puff`, from the stamina in the snapshot), seen walking too.
- `tools/breath_trace.gd`; chart `docs/shots/fp_out_of_breath.png` (the weapon's pitch standing still,
  rested ±0.4°, out of breath about ±1.2°).
- Evidence: unit `260 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots: two runs with
  "a bot with a DMR 60 m off hits the player" failing, then two clean runs `28 checks, 0 failed` (and one
  clean run without the change): a chancy check, not this change.

## 2026-11-05 — A hurt arm: the hands tremble, the weapon sags

- A bullet in the arm made the aim worse (`BalanceConfig.wound_arm_aim`) with nothing to see. Now the
  hands tremble (an uneven shake of about 6 to 11 a second, a few tenths of a degree; `Viewmodel.arm_tremor`,
  a little less aimed) and the weapon sags at the hip (`ARM_SAG`), in first person; from outside the
  weapon sags `ARM_SAG_TP` 0.08 rad and trembles too (`SoldierModel.arm_hurt`, from `arm_wound` in the
  snapshot). Healed (a kit), it goes.
- `tools/aim_pitch_preview.gd` takes `armhurt`. Shot `docs/shots/tp_arm_hurt_sag.png` (left whole, right
  hurt: the sag; the tremble shows only moving).
- Evidence: unit `261 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — Bleeding: the hand pressed to the wound (third person)

- A bleeding body held its weapon as if nothing had happened. Now, bleeding and standing still and not
  aiming, the left hand comes off the weapon and presses to the wound at the left side above the belt
  (`SoldierModel.bleed_press`, `BLEED_PRESS`), the weapon held in the right; back on it moving or aiming,
  or once the bleeding is stopped (a bandage or a kit). Presentation only.
- `tools/aim_pitch_preview.gd` takes `bleed`. Shot `docs/shots/tp_bleed_press.png` (left: as before; right: bleeding).
- Evidence: unit `261 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — Under fire, seen from outside: a quick duck

- A round cracking past a player's head showed nothing on their body (only the own view narrowed and
  flinched). Now each client, from the shots it draws (its own and others'), finds the bodies whose head
  a round passed within `NetPlayer.DUCK_NEAR` 1.2 m of (`Range._note_ducks`) and they duck: `DUCK_DEPTH`
  0.3 of a crouch, at once, back up within half a second (`duck_curve`). Presentation only.
- `tools/duck_shot.gd`; shot `docs/shots/tp_duck_under_fire.png` (standing; 0.1 s after a crack).
- Evidence: unit `262 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots: 4 runs, two clean (`28 checks, 0 failed`), one with the DMR check failing
  and one with the smoke-grenade checks (both known to come and go; the server's bots and hits do not
  read this presentation).

## 2026-11-05 — Taking a thing off the ground: bent for it, the hand down to it

- A weapon, a box of rounds or a med kit taken off the ground just went into the kit, the body still.
  Now (presentation only) the nearest body in reach of a thing as it goes (`Range._note_pick`, from
  `_remove_pickup`) bends for it: from outside down `PICK_BEND` 0.7 of a crouch with the left hand out to
  it (as far as an arm goes, `door_reach`); in first person the weapon dips (`PICK_DRAW`) and the left hand
  goes down ahead (`PICK_HAND_AT`), over `NetPlayer.PICK_TIME` 0.6 s.
- Tools `tools/pick_shot.gd` (from outside), `tools/pick_preview.gd` (first person). Shot
  `docs/shots/pick_up.png`.
- Fixed a chancy bot check, "a bot with a DMR 60 m off hits the player": the player was still bleeding
  from an earlier check, and each tick of the bleeding was noted as the last hurt over the bot's hit
  (`[0, "bleeding", 0.0]`). The check now keeps them from bleeding meanwhile; it passed 3 runs of 3.
- Evidence: unit `263 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`
  twice of three runs, the third the smoke-grenade checks (known to come and go).

## 2026-11-05 — The chancy smoke-grenade bot check made steady

- "A hurt bot in a fight throws a smoke" failed now and then with the bot idle (`state 0`): it was left
  to see the player 24 m off and sometimes stood facing away, so no fight and no smoke. It is now told where
  the player is (`brain.hear_report`, as the DMR check is). Bots: 4 runs of 4 `28 checks, 0 failed`.
- Net, 3 runs: two clean, one with "the passenger goes where the car goes (0.2 m)" failing: B was in the
  seat (the seat check passed) but in that second the car went only 0.2 m, likely stuck after running B
  over (A drives straight on). For the cars' owner: the check could move the car somewhere open, or
  turn it, before B gets in. Left as it is here.

## 2026-11-05 — Into a car's seat (and out), not appearing there

- Getting in or out of a car the body was in the seat (or beside the car) at once, as the server moves it.
  Now, seen from outside, it goes from where it stood to the seat and back over `NetPlayer.RIDE_SHIFT_TIME`
  0.45 s (an offset from the old place, eased away; not for jumps over 4 m). Presentation only.
- `tools/ride_in_shot.gd` (a stand-in seat); shot `docs/shots/tp_get_in_car.png` (standing; 0.1, 0.25, 0.5 s in).
- Evidence: unit `263 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — A pistol's slide cycles, and locks back empty

- The first-person pistol (the pack's 1911) fired with its slide still. Now (presentation only) its `SLIDE`
  bone goes back `PistolModel.SLIDE_TRAVEL` 2.8 cm and home on each shot (`Viewmodel.SLIDE_CYCLE` 0.07 s),
  and stays back on an empty magazine until 85% through the reload (`Viewmodel.slide_back`). The same code
  moves PistolModel's new "Slide" node (its slide, serrations, port and sights grouped) if that model is used.
- Test `test_a_pistol_slide_cycles_and_locks_back_empty`. Tool `tools/slide_preview.gd`; shot
  `docs/shots/fp_pistol_slide.png` (loaded, empty: the barrel out in front of the slide).
- Evidence: unit `264 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — The pistol's slide from outside too

- Seen from outside, the pistol (PistolModel) now does what it does in the hands: its "Slide" goes back on each
  shot and stays back on an empty magazine (`SoldierModel.slide_back`, set by `NetPlayer` from the last shot and
  the weapon's ammo and reload through `Viewmodel.slide_back`). Presentation only. Another player's empty
  magazine shows only where that client knows the ammo (the cycle on each shot shows always).
- `tools/aim_pitch_preview.gd` gained `slideback` and `gun` (close on the weapon); shot
  `docs/shots/tp_pistol_slide.png` (home, back).
- Evidence: unit `264 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — The marksman rifle's bolt cycles, and locks open empty

- The DMR (the pack's M14) now cycles as the pistol does: its `BOLT` and `OPERATING_HANDLE` bones run back
  7.5 cm and home on each shot and stay open on an empty magazine until the reload's end (`Viewmodel.RUNS_BACK`,
  by bone name and travel; only the topmost of a chained pair is moved). The travel is now taken along the
  gun model's own axis (its metres), not the held root's. Presentation only.
- Test `test_the_pack_guns_parts_that_cycle_are_found`. `tools/slide_preview.gd` takes `dmr`; shot
  `docs/shots/fp_dmr_bolt.png` (loaded, empty: the handle back and the receiver open).
- Evidence: unit `265 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — Others see the same pistol you hold

- In the hands the pistol is the pack's 1911 (Viewmodel), but others saw a different, built polymer pistol
  (PistolModel). The body now holds the 1911 too (`SoldierModel`: its magazine well at the hold's grip,
  `PISTOL_GRIP_SHIFT` zero; its muzzle from its FX_FIRE bone), and its slide cycles and locks back through the
  same code as in the hands (`Viewmodel.drive_slide`, `Viewmodel._find_slide`). PistolModel stays for
  `Viewmodel._build_pistol` (unused).
- Shot `docs/shots/tp_pistol_1911.png` (aimed low, level, high; close: slide home and back).
- Tried and backed out in this round: hiding the magazine's top rounds when it is empty (the pack's BULLET
  bones): no frame showed any difference (the port shows nothing of them; the magazine is out of sight in
  the reload), so it was not kept.
- Evidence: unit `265 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
- Next: the same for the marksman rifle (others see the carbine with a scope; the hands hold the M14).

## 2026-11-05 — Others see the same marksman rifle you hold

- In the hands the DMR is the pack's M14 (wood stock, scope on its mount); others saw the carbine with a
  scope. The body now holds the M14 for it (`SoldierModel._dmr`, under `_rifle`, `DMR_LENGTH` 0.84 m as the
  carbine, its trigger where the carbine's is; the scope on its ATTACH_SCOPE), the carbine's parts hidden
  meanwhile. Its magazine is the one the reload moves (`_rifle_mag` swaps to the M14's), its muzzle from FX_FIRE,
  and its bolt cycles and locks open through `Viewmodel.drive_slide`. Presentation only (headless bodies build
  no visual).
- `tools/aim_pitch_preview.gd` takes `dmr`. Shot `docs/shots/tp_dmr_m14.png` (side; close).
- Evidence: unit `265 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots: one run `28 checks, 4 failed`
  (the names were not captured), then two runs `28 checks, 0 failed`. Bots run headless, where no body builds
  its visual, so this change does not reach them; the four are the known chancy ones until shown otherwise.

## 2026-11-05 — Others see the owner's-list long guns as they are drawn in the hands

- A weapon from the owner's list (catalog index 4 on) is drawn in the hands with its pack model (AK47, MP5,
  Mac10, M700, M14; Viewmodel's kits), but others saw the carbine for all of them. The body now holds the same
  model (`SoldierModel.set_model`, called by NetPlayer with the held weapon's `model` and `scope`; built on first
  use and kept, `_long_guns`), at the size it has in the hands (cut to `Viewmodel.LONG_GUN_MAX` 0.9 m, so the
  M14 is now 0.9 m, not 0.84), its trigger where the carbine's is, its muzzle, magazine (the reload moves it)
  and bolt/slide (cycling) its own. The DMR's M14 is now the first entry of the same builder.
- Not done: the list's pistols (Tec9, 1911 at index 4+) are still held as a long gun is by the body (as
  before), and its launcher/LMG/melee entries (no pack model here) still show the carbine.
- `tools/aim_pitch_preview.gd` takes `model=<name>`. Shot `docs/shots/tp_pack_long_guns.png` (M14 with scope,
  AK47, MP5, M700, aimed level). Not yet seen in a live session with a list weapon.
- Evidence: unit `265 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — The list's pistols held as pistols from outside

- A pistol from the owner's list (Tec9, or the 1911 at index 4+) was held by the body as a long gun. Now
  `SoldierModel.set_model(model, scoped, pistol)` puts it in the pistol's hold (`_apply_hold`, the old
  set_weapon body; `_slot` 1 for the pistol or a list pistol) with its own model (`_short_gun`, built on first
  use beside the 1911, its magazine well at the grip as Viewmodel holds pistols), its muzzle and slide the ones
  fired and cycled (`_show_short`). NetPlayer passes the held weapon's category.
- Shot `docs/shots/tp_list_pistol.png`: Tec9 aimed level, close on it; the 1911 and an AK47 unchanged.
  Not yet seen in a live session.
- Evidence: unit `265 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.

## 2026-11-05 — List weapons checked in a live game from outside

- `tools/list_weapon_live_shot.gd` (`--wow-host --wow-bots=0 --wow-list-shots=<dir>`, hooked in game_state.gd):
  the local player in third person takes the first list weapon of each of AK47, MP5, M700, Tec9 and is
  pictured from the right side. Output: `LIST 84 weapons in the loadout`; `AK47: index 4 (ar_01) ... body slot 0,
  long AK47`; `MP5: index 22 (smg_01) ... long MP5`; `M700: index 36 (snp_01, sniper) ... long M700|scope`;
  `Tec9: index 76 (pst_05, pistol) ... body slot 1, list pistol 'Tec9'`.
- Shot `docs/shots/tp_list_weapons_live.png`: each in the hands as drawn in first person (the M700 with its
  scope, the Tec9 in the pistol's hold).

## 2026-11-05 — The killcam shows the killer's real weapon

- The killcam's stand-ins took only the held weapon's index (`set_weapon`), so a list weapon played back as the
  carbine. Each recorded pose now also carries the held weapon's model, scope and whether it is a pistol, and the
  stand-in is given it (`SoldierModel.set_model`), as the live body is.
- Evidence: killcam `10 checks, 0 failed` (`KILLCAM TEST PASS`); unit `265 tests, 0 failed assertions`; net
  `93 checks, 0 failed`; bots `28 checks, 0 failed`. The replay with a list weapon was not pictured.
- After merging the Mac's technicals/bots work (994dd05): unit `265 tests, 0 failed assertions`; net `93 checks,
  0 failed`; bots 3 runs: one clean, two with the smoke-grenade checks failing ("a hurt bot in a fight throws a
  smoke (state 1)" and the three that follow from no smoke: inf/nan distances). The bot is in a fight (state 1)
  but throws no smoke in time: the fix of earlier tonight (a heard report) is not enough. Bot code is the Mac
  session's; left for it, not changed here.

## 2026-11-05 — Open: first-person arms missing in the live game (the owner's report)

- The owner: while running the shoulders and arms vanish and come back when he stops, "as if pasted on".
  Live captures here (`--wow-sprint-shots`, and a run/stop capture): in a sprint the rifle drops almost out of
  the frame (`SPRINT_OFFSET`/`SPRINT_ROT`), in a tactical sprint it stands upright (`TAC_ROT`) with no hands on
  it; and in the live game no arms showed even standing, while the offline previews (`tools/slide_preview.gd`)
  draw them. So the arms are lost in the live game itself, not only in the sprint.
- Tried: never culling the arms (a large `custom_aabb` on their meshes) — no change in the live frames, backed
  out. Not yet known why the live view loses them (camera, layers, visibility or their place); next session
  starts with printing the arms' meshes, layers, the camera's cull mask and the hands' place in eye space in the
  live game, then the sprint poses (keep the rifle and both hands in the lower frame, solid, as Call of Duty).

## 2026-11-05 — Every house open, and things in every one (the owner: "let me go into any house, with resources in all of them")

- Open houses: `CityMap._enterable` takes footprints of 14-1200 m² with up to 14 corners (was 30-250 m², 8):
  39% of the fighting areas' houses could be entered, now 75% (Riyadh 90%, Jeddah 97%, Cairo 87%, Deira 89%,
  Damascus 61%, Amman 51%; `tools/enterable_count.gd` gives the reasons for the rest: too small, too big, too
  many corners, no wall for a door facing open ground). Doorways need DOOR_FRONT (2.2 m) of open ground; big halls
  are furnished; a room's place in an L-shaped house is reached from the doorway without crossing its own wall
  (`_way_inside`), in a narrow wing as deep as it allows; `indoors()` asks the open house first (Godot's upward
  rays in narrow tall houses hit or missed the ceiling with the ray's length).
- Townspeople running for the houses: never more than WALL_SKIN (0.3 m) into a building on the street part of
  their way; a way that cuts a corner is not picked, a shortcut only when clear, and against a wall they slide
  along it, turning as little as keeps them out (`SLIDE_TURNS`; the east-west/north-south slide left one stood at
  a slanting wall for good in Damascus). City suite: `331 checks, 0 failed` (Damascus: 12 of 12 inside, 0 steps
  through a wall, all back out).
- Things in every open house (op mode, `_place_loot`): each open house's room has one, and one more for every
  60 m² of floor up to 4 (`CityMap._loot_places`, a metre off the walls); upstairs by the windows, every other
  roof, and 24 along the streets; at most 480 (was 60 in all, the first houses only). Riyadh: 51 of 51 open houses
  stocked, 200 things. Drawn to 70 m (`PICKUP_SEEN`).
- Speed with hundreds lying about: the auto pick-up asked every thing whether a crate was by it, each asking all
  of them (230 000 a tick at 480): the crates are gathered once a tick; a bot's search for a vest checks the
  distance first, and its search for the nearest guns keeps four as it goes instead of sorting all.
- Fixed on the way: bots going for a vest or helmet were sent to a technical's gun instead (every other bot
  within 90 m of one): now they kit out first (the op suite's vest and bandage checks had failed on the town).
  The bots' smoke check (two failures in three runs on the other machine): the bot was only investigating a
  report, counted itself safe and bandaged first; the check starts it in the fight: 3 runs of 3 clean.
  The op suite on a city: the one pinned inside the circle was hurt by a landing (its speed grew while pinned),
  and 40 s was too short for a bot to land in the next round over a city.
- Evidence: city `331 checks, 0 failed`; op on the town `61 checks, 0 failed`, on Riyadh `62 checks, 0 failed`
  (`things lie in the open houses (51 of 51 with something left, 200 things in all)`); unit `265 tests, 0 failed
  assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed` three times.

## 2026-11-06 — Baghdad: Al-Mutanabbi and Al-Qishla, a twelfth district

- From the owner's Iraq extract, no download (`pbf_extract.py`, a minute): 1,238 buildings, 299 streets, the Tigris.
  `import_city.py` now reads water mapped as a multipolygon, joining banks cut at the box's edge (`chain_pieces`).
- A district may name its fighting area's middle ("focus", `CityMap._focus_square`): Baghdad's is on Al-Mutanabbi
  Street and Al-Qishla (the densest square left both at its edge), clear of the river. Landmark: Al-Qishla
  ("قشلة"/"سراي" count as landmarks). "Baghdadi" style: yellow brick, shanasheel bays, balconies, ACs, palms.
- Fixed for every map: technicals kept 25 m from every team start point (one stood on a Baghdad start point:
  the match suite's "every team spawn point is on open ground" failed); canopies placed after the houses so their
  posts keep out of every doorway (one stood in front of one).
- `tools/op_loot_shot.gd` (`--wow-op-loot-shots=<dir>`): an operation's loot in a big and a small open house.
  Riyadh: the small house's vest shows from its doorway; the big house's four things lie on its floor (printed:
  drawn, y 0.1 on a floor at 0) but its room is too dark to make them out from 7 m. Not yet re-pictured close up
  (the Mac's screen locked: no frames drawn). `tools/district_probe.gd`: a district's area, landmark, water.
- Evidence: city `364 checks, 0 failed` (Baghdad `33 checks, 0 failed`); match on Baghdad `31 checks, 0 failed`;
  unit `265 tests, 0 failed assertions`; bots `28 checks, 0 failed`; match `36 checks, 0 failed`; op `61 checks, 0
  failed`; net `93 checks, 1 failed` once ("the passenger goes where the car goes (0.1 m)"), then twice clean.

## 2026-11-07 — Towards the launch: snapshots, the server's tick, the official servers

The owner: bigger cities, more players, ready for the App Store and Google Play on Wednesday. `docs/LAUNCH.md` is the
list, with what only he can do (accounts, keys, the Play closed-test rule); store drafts in `docs/store/`.

- Snapshots: every client got everyone's whole state (652 bytes each, 5.7 KB thirty times a second with 8 players,
  1.4 Mbit/s, above a packet's 1.4 KB). Now its own whole state and the others' `BriefState` (47 bytes each); players
  over 120 m off in every third, the match table in every fifth; ENet's range coder on. 5,732 -> 1,076 bytes.
  Remote players' vests, helmets, knocked and parachute states now reach clients (only set at spawn before).
- Server tick, dedicated, Baghdad, 48 players (`--wow-cost-probe=1 --wow-cost-after=90`): about 55 ms -> about 13 ms.
  Things on the ground in cells (`_pickups_near`; every player went through all of them every tick, 28 ms), the
  patrol inside the circle worked out once a second, parked cars not stepped, townspeople every other tick.
- `MAX_PLAYERS` 48; on a dedicated server teams of 24 in an operation, 8 in the rest; a device keeps the rules' 4.
- Official servers: Play hosted the match on the phone itself. `data/online/servers.json` lists a host and one
  process per map and mode, each on its port; `OfficialServers.find`; with no host set, or if it does not answer, the
  match runs on the device with bots as before. PROTOCOL raised.
- Technicals on the range: kept apart from the car. Flaky checks explained: "the passenger goes where the car goes"
  (a technical parked in front of the car) and the bots' "shots kill the bot"/DMR/smoke checks (a technical on
  the line of fire: the ray from the player stopped on an AnimatableBody3D at (-50.9, 1.8, 23.2)). The bot suite now
  moves the technicals off its arena.
- Evidence: net `93 checks, 0 failed`; bots `28 checks, 0 failed` three times; before the last two steps op `61
  checks, 0 failed`, op on Riyadh `62 checks, 0 failed`, match `36 checks, 0 failed`, unit `265 tests, 0 failed
  assertions`. Not measured: a phone's frame rate with 48 players (not connected); a client on a real server.

## 2026-11-07 — A combat operation's bigger area, things drawn only near, the server's files

- An operation's fighting area is 640 m a side (`CityMap.OP_HALF`, was 360): open houses in the twelve cities 938 ->
  3,674 (`tools/enterable_count.gd -- op`); Baghdad 589, Riyadh 151, each stocked (op on Baghdad: 589 of 589, 1,796
  things; LOOT_MAX 1,800, 60 on the streets).
- Clients build a thing's model only within 75 m and free it beyond 95 m, six at a time (`_draw_near_pickups`); things
  go out in messages of 48 (`_rpc_pickups_add`, `_rpc_pickups_gone`), not one reliable message each. PROTOCOL 21.
- Deep water: anyone standing in a river is put on the nearest bank (`CityMap.ashore`, every 6 ticks), a parachute
  landing in it too; a street across it is a bridge.
- Fixed: technicals on the range kept off the team start points (one stood on (14, 30)); the op suite's vest check
  staged on two street points in a city (the circle's middle was a roof); the match suite holds its 4 v 4.
- Server: preset "Linux Server" (export_presets.cfg is not in git: its settings are in `docs/SERVER.md`),
  `tools/server/run_servers.sh`, a systemd unit, `docs/SERVER.md`. Not yet run in Linux.
- Not yet: the bigger area takes about 25 s to build in Cairo and Amman on this Mac (server side).
- Evidence: unit `265 tests, 0 failed assertions`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`; match
  `36 checks, 0 failed`; op `61 checks, 0 failed`, on Riyadh `62 checks, 0 failed`, on Baghdad `62 checks, 0 failed`;
  dom 7, kc 9, hp 8, cp 11, story 24 checks, 0 failed; city `364 checks, 0 failed`.

## 2026-11-07 — Loading 4x faster; the circle as long as PUBG Mobile's

- Loading: each open house's way to the streets took 25 s of Cairo's 28 (`tools/enterable_count.gd -- op cairo` now
  prints each build step: `CityMap.build_times`). Its fallback tried every street point within 150 m with a line
  sampled every half metre (22,808 lines for 345 houses); now a 2 m pass through the footprints first and the 60
  nearest only (`WAY_TRIES`). Server build, operation area: Cairo 30.8 -> 7.7 s, Amman 31.4 -> 4.7 s, Damascus 5.0
  -> 2.7 s; house places kept: Cairo 650 of 656, Damascus 512 of 512, Amman 627 of 632.
- The owner: "why is the zone small and fast": after the first circle each waited 15-30 s and closed in 15-30 s
  (about 4 minutes in all, made for 4 v 4), and his phone has the build with the 360 m area. Now six phases,
  about 14 minutes (`ShrinkingZone.PHASES`: 180 s wait and 90 s close first, ... 40 and 30 last), less harm early;
  an operation's round 20 minutes (`OP_TIME`, was the team match's 8).
- The compile test skips folders with `.gdignore` (the Android build template's own test scripts).
- Evidence: city `364 checks, 0 failed`; op on Cairo `62 checks, 0 failed` (473 of 473 houses stocked, 1,262
  things); op `61 checks, 0 failed`; unit `265 tests, 0 failed assertions`.

## 2026-11-07 — 100 players a match (the owner: "as PUBG: 100 players within a minute, the rest bots")

- An operation on a server: 50 a side (`SERVER_TEAM_OP`), `MAX_PLAYERS` 100. The server's first lobby is players
  only for OP_LOBBY (60 s, `--wow-op-lobby`; at once when full); when play starts bots fill the empty places; a later
  round's lobby keeps its bots, each player who joins taking one's place (`TdmMatch.fill_bots`).
- Server tick at 100 (Baghdad, dedicated, `--wow-team-size=50 --wow-op-lobby=3 --wow-cost-probe=1 --wow-cost-after=60`):
  52 ms -> about 20 ms on this 2015 Mac (budget 16.7; a current server CPU about twice as fast: to be measured on it).
  - Auto pick-up each player over their own cells (it went through things x players: 25 ms -> 0.2 ms).
  - An unarmed bot's search for guns every 30 ticks and not from the air (all 1,800 things each tick: 35 ms).
  - Start points dealt out at a round's start (each chosen against everyone over hundreds of points: the server
    stood still 2-6 s every round); one respawn weighs 24 of them (`TEAM_SPAWN_TRIES`).
  - Bots far from every player think every 6 ticks and move every 3 (were 4 and 2); far players go to a client in
    every sixth snapshot.
- Fixed: a round ended as it began (the check for a team with nobody left ran before the bots came in: rounds of
  10 s, and a side with no players would have lost at once). The op and match suites hold their 4 v 4.
- Evidence: unit `265 tests, 0 failed assertions`; net `93 checks, 0 failed`; match `36 checks, 0 failed`; op `61
  checks, 0 failed`; bots `28 checks, 2 failed` once: the smoke checks ("it goes off between them: -2.5 m towards the
  player (of 54.7), 12.0 m off the line"), as once in eight runs before these changes; not yet explained.
- On the phone (TECNO KJ6): this build installed, settings.cfg kept (MD5 124d6ac0... before and after); a 50 v 50
  server on the Mac for it to join, to measure its frame rate.

## 2026-11-08 — The phone in a 100-player match; snapshots split; back to the menu when dropped

- On the owner's phone (TECNO KJ6), an operation on Dubai played on the phone (4 v 4), his settings apart from the
  graphics tier (SurfaceFlinger frame times, 8 s samples): Ultra (3) 27 fps in the air, 14 on the ground; Medium
  (1) 23 / 25; Low (0) 38 / 24; a 1.8 s freeze once on the ground in each run; loading 24-25 s.
- Joined to a 50 v 50 server on the Mac over Wi-Fi ("peer joined (100 players)", Baghdad loaded in 30 s): dropped
  soon after; the phone then held 2.2 GB (PSS) and stood on a grey screen at 4-6 fps, its HUD asking a closed
  connection who it was every frame. The server had sent one snapshot of 5.3 KB (all 99 others).
- Now: far players go a sixth at a time in each snapshot (each still 5 times a second), who is in the match in a
  list of ids every 30th (`ROSTER_EVERY`); a client whose server goes comes back to the menu after 3 s
  (`_on_server_lost`). PROTOCOL 23.
- The online panel's list did not scroll by dragging a finger over its buttons (only its thin bar): the owner
  may not have reached the address box. Its contents now pass a drag on to the list (`_drags_scroll`, a 14 px
  dead zone so a tap still presses): on the phone, three drags over the buttons brought the address box up and
  pressed nothing.
- Evidence: net `93 checks, 0 failed` twice (once `93 checks, 1 failed`: "B moved further than its body width
  within the view delay (0.23 m)", a timing precondition; 0.35 and 0.38 m in the clean runs); match `36 checks, 0
  failed`; bots `28 checks, 0 failed`; op `61 checks, 0 failed`. Two runs were stopped by the system for low memory.

## 2026-11-08 — Where a match's memory goes; vehicles, building models and minimaps compressed

- `tools/mem_probe.gd` (`--wow-host ... --wow-mem-probe=1`): the engine's memory counters and the biggest textures in
  use. Baghdad on this Mac: team match: static 172 MB, textures 613 MB, buffers 107 MB; operation (640 m): static
  216 MB, textures 692 MB, buffers 122 MB, 33,573 multimesh instances (14,148).
- Images imported "lossless" or "lossy" go to the GPU uncompressed. 103 of them (vehicles, the AC units and other
  building models, the minimaps) now VRAM-compressed (ETC2 on phones): textures 694 -> 521 MB. Not yet looked at
  in a picture (the tool's shot came under the loading screen).
- For the other session (their files): the soldier's (`assets/characters/nimr`, 31 images, about 109 MB), the
  weapons' (`assets/weapons/rifle_carbine`, `classic`, about 218 MB) and the gear's textures are uncompressed too.
- The intro loads a frame at a time and lets the last go: not a cause.

## 2026-11-09 — What holds 100 players back on a client: the other players' models

- The owner chose 100 players from day one, launch later if needed (`docs/LAUNCH.md`).
- On a client, other players farther than 90 m from the camera are not animated (`ANIMATE_FAR`: their node's
  processing off; still moved to where they are). `--wow-others-still` / `--wow-others-hidden` for measuring.
- `tools/client_cost_probe.gd` (`--wow-client-cost=1`): a client's own timers (snapshots, interpolation, the
  tick), 20 s once on the ground. Headless at 100 players: interpolation 140 ms a second, the tick 116, snapshots 13.
- A windowed client of a 100-player team match on Baghdad (display kept awake with `caffeinate -d -u`): with the
  others hidden 33 fps, 344 draw calls; with them shown it did not reach its measurement in 220 s. The blocker is
  the soldier model (the other session's): a cheap far model is asked for in `docs/LAUNCH.md`.
- `tools/mem_probe.gd` counts mesh and multimesh nodes by kind: Baghdad's operation 3,112 multimeshes under the
  map (grass, cushions, clutter by 20 m cells), 556 mesh chunks.
- The cost probe waits, on a client, for the city drawn and the player on the ground. Two "switch a group off"
  probes were dropped: `set_process(false)` leaves the engine's own work running, and the match changes under them.
- Evidence: net `93 checks, 0 failed`; match `36 checks, 0 failed`; bots `28 checks, 0 failed`; killcam `10 checks,
  0 failed`.
- Far players (beyond `ANIMATE_FAR`) moved every third frame on a client, a third of them each frame
  (`FAR_MOVE_EVERY`): interpolation 140 -> 86 ms a second at 100 players (headless). Net `93 checks, 0 failed`,
  killcam `10 checks, 0 failed`.

## 2026-11-09 — Far players as one crowd; the bots' smoke check explained

- `FarCrowd` (`scenes/range/far_crowd.gd`): on a client, other players beyond `DETAIL_FAR` (70 m) from the camera
  have their own models hidden and are drawn as plain soldier figures (helmet, vest, arms with a rifle, legs; about
  200 triangles), standing, crouched or lying, in their team's colour, all in one MultiMesh. Hits stay the
  server's. A client of a 100-player team match on Baghdad (this Mac, windowed): 32 fps, 588 draw calls with all
  99 others visible; before, it did not reach its measurement in 220 s. Seen in `docs/shots/far_crowd_preview.png`
  (`tools/far_crowd_preview.gd`: both teams standing, crouched, lying); in a 100-player match on Riyadh the client
  listed 74 far figures. Not yet on the phone (disconnected).
- The bots' smoke check (failing about one run in three with the same numbers, "-2.4 m towards the player (of
  54.8), 12.0 m off the line"): the player, killed in the DMR check, respawned 55 m off in the middle of it. The
  check now keeps the player alive and in place, holds the bot until it throws, and measures its own new smoke and
  cloud: 4 runs of 4 clean (12.2 m along the 24 m line, 0.1 m off it).
- Evidence: net `93 checks, 0 failed`; killcam `10 checks, 0 failed`; match `36 checks, 0 failed`; bots `28
  checks, 0 failed` four times.

## 2026-11-09 — Loading: doorways by cells

- Each of thousands of places by the walls (`_clutter`), every canopy post and every air conditioner asked every
  doorway of the area how far it was. Now the doorways' fronts are kept by 4 m cells (`_door_distance`; the
  distances that matter, 1.3-3 m, all fall in the 3 x 3 cells round a place).
- A first try left every cell empty: `(_door_grid[k] as PackedVector2Array).append(...)` appends to a copy (a
  packed array is a value). The city suite caught it (12 failures: things before doorways, Baghdad 776 things by
  the walls instead of 694); taken out, added to and put back now. No other such append in the code.
- Not timed: the Mac was loaded (load average 9, Chrome), its timings not comparable.
- Evidence: city `364 checks, 0 failed`, Baghdad again "694 things by the walls (347 solid)".
- The parked cars by 8 m cells too (`_in_a_car`, made again when more are parked): every car (up to 474 in
  Al-Hamra) was asked for each of thousands of places tried. City `364 checks, 0 failed`, every count of things by
  the walls and of parked cars as before.
- Grass worked out on a worker thread while the rest of the district is built (`_grass_points`, after the
  buildings; the buildings' index made first on the main thread; the scene touched only on it): a client's build
  of Dubai's operation area 2.5 s on this Mac (4.9 s in the first measure today, under other load). City `364
  checks, 0 failed` (grass in the open in every city).
- Fixed, from the 100-player work: far bots moving every 3 ticks and thinking every 6 left seven of eight still
  coming down after 70 s over Riyadh (op suite, twice). In the air (plane, free fall, parachute) far bots keep 2 and
  4 (`BOT_MOVES_FAR_AIR`, `BOT_THINKS_FAR_AIR`). Op on Riyadh `62 checks, 0 failed`; op `61 checks, 0 failed`; bots
  `28 checks, 0 failed`; match on Baghdad `31 checks, 0 failed`.

## 2026-11-09 — Sharper houses and things on computers (the owner: "the texture of the houses and things is weak")

- Most materials asked for 1k textures though 2k lay beside them; on a computer at High and Ultra they now take 2k
  where the set has it (`MapKit.sharpest`; phones keep 1k, their builds leaving 2k out). The 2k of the eleven sets
  that had only 1k fetched from Poly Haven (CC0, `docs/ASSETS.md`), GPU-compressed (normal maps two-channel).
- Found on the way: this Mac's game ran at Low (graphics 0, automatic lowering on, its frame rate low): drawn at
  75% with 1k textures, which the owner saw. Not changed (his setting).
- Walls (`building.gdshader`): streaks under each floor's ledge where rain washed the dust down, here and there along
  the wall (the seamless noise), and a contact shadow in the last half metre; neither on the inside of open houses.
  Two bugs found by painting the terms red: a smoothstep with its edges reversed (undefined in GLSL: nothing
  drawn), and the streaks' pattern taken from the plaster's own green (below the threshold on brown walls).
  `docs/shots/wall_streaks_before_after.png` (Riyadh at noon, Ultra): subtle at street distance.
- The look tool's before/after at Ultra (`--wow-look-shots`): Riyadh hardly changes with 2k (its plaster was 2k
  already); what shows most is the light, the shade very dark (the other session's: `env/`).
- The phone copy of hessian_230's AO (1k, from the 2k) made, as the mobile test asks of every 2k file. Unit `265 tests, 0 failed assertions`.
- Windows dressed (`_window_dress`): in the old styles two windows of three shut with wooden shutters (two leaves
  of planks, three joins and a rail each; weathered wood, dark green or turquoise, window by window), the rest and
  modern towers' glazed with a cross of mullions; a lit window at night stays glass. Every window had been a
  black hole. `docs/shots/windows_shutters_noon.png`, `docs/shots/riyadh_back_noon_shutters.png`.
- The streaks first read as a bar code (a row of thin, even dashes under each ledge, seen on a shaded wall): now
  each its own length, fewer, three times wider (1.6 m) and lighter (0.3): soft stains.
- Evidence: city `364 checks, 0 failed`.

## 2026-11-10 — A client's network traffic at 100 players

- `tools/client_cost_probe.gd` now reads ENet's own counters. A headless client of an operation on Baghdad:
  16 players: received 9.9 KB/s (45 packets/s, 228 bytes each), sent 4.6 KB/s, about 17 MB for a 20-minute match;
  100 players: received 13.0 KB/s (44 packets/s, 301 bytes each), sent 5.6 KB/s, about 22 MB a match. Mobile
  data is not the limit (BriefState, far players a sixth at a time, the range coder).
- The servers' launcher (`tools/server/run_servers.sh`) needs no Python now (`servers.json` one server a line, read
  with grep and sed). A bug found running it in a Linux container: its loop at the end of a pipe ran in a subshell,
  so its `wait` found nothing and the script (and under systemd, its servers) ended at once; the list goes through
  a file now. Two servers listened; one killed came back 5 s later. (A first try mounted the test files from
  /private/tmp, which colima does not share: the script looked empty.)
- `tools/server/deploy.sh user@host [--dry-run]`: copies the server, makes its user, installs the systemd service, opens the UDP ports (ufw), starts it and shows the servers listening. Dry run checked; no server yet to run it on.
- Tried and reverted: bots' sight lines nearest-first (d847c27, reverted). Quiet-Mac A/B on 100 players (Baghdad op): bot thinking old 7.1 ms vs new 10.1 ms in the first pair (load ~5-6); later runs too noisy (old alone 11.8; load rose to 36). Sorting and the per-bot lists likely cost more than the rays saved; the old loop stays.
- `tools/server/deploy.sh` fixed for re-deploys: files go to /tmp/wow-deploy first, the service stops, then they are copied into /opt/world-of-warriors and it starts again. Checked in a Debian container that overwriting a running program fails on Linux ("Text file busy"), so the old script's second deploy onto running servers would have failed at the copy. Dry run and both shell parts parse; a real run still needs the owner's server.
- docs/LAUNCH.md brought up to date: loading time ticked with the 11-07 numbers (phone loading still to measure), the phone frame-rate item now for 100 players.
- 11-11, deploy preflight: builds/server (exported 11-10 10:06, after 2c92758) is current: since then only docs, tools/server and data/online/servers.json changed, and deploy.sh copies servers.json itself. No new server export needed for today's deploy.
- `tools/server/set_host.sh <ip-or-name>`: writes the servers' address into data/online/servers.json (only the "host" line) and checks it still reads as JSON with its servers; refuses anything but letters, digits, . : -. Tried with 203.0.113.7 (9 servers) and a bad value (exit 2), file restored.
- Tests for which server Play joins (`tests/unit/test_official_servers.gd`): same map and mode, another map in the same mode, no host = on the device, an unknown mode = none, the shipped file reads. `OfficialServers.find` takes an optional list for them (the game's calls unchanged). Unit `270 tests, 0 failed assertions`.

## 2026-11-11 — A server that does not answer; a closed connection's error flood

- A client to a server that never answers waited on ENet for about 34 s with "connecting" on the screen. Now
  `CONNECT_WAIT` (8 s) after connecting starts it is taken as down (`_give_up_connecting`): the same path as a
  failed connection (an official server: the match here with bots), reported once. Run: a headless client to
  10.255.255.1: "connecting" at 25 s (after loading), "failed" at 33 s.
- After a client's server went away, its closed peer still counts as a peer: every car (`vehicle.gd`) and every
  server body (`net_player.gd`) asked it `is_server()` each frame, an engine error each time, 363 in the NET
  suite (and on a phone each frame until it went back to the menu). They check the peer is connected first: 0.
- Walls (`building.gdshader`): the dark rim round the bare-brick patches softened (it read as contour lines);
  unpictured (no game windows on the Mac without the owner's yes).
- Evidence: NET `93 checks, 0 failed`, `NET TEST PASS`, 0 engine errors; unit `270 tests, 0 failed assertions`.

## 2026-11-12 — A client's own prediction: no replay when the server agrees

- A client rewound to every own state from the server and replayed all its pending inputs through the movement
  (`Range._reconcile`), even when the server ended exactly where it had predicted. It keeps its own snapshot()
  after each input now (`_predicted`, by seq); when the server's state for the acked input is the same
  (`NetPlayer.same_state`: every field, numbers within 0.001) nothing is rewound. A hit, a wall, a body it did
  not see: rewound and replayed as before.
- Found on the way: each input is stepped as the server will read it (through to_array/from_array: yaw wrapped,
  pitch clamped). A turned player's yaw 31.96 came back 0.54, the same look, and every state was rewound for it.
- `tools/client_cost_probe.gd --wow-client-walk`: the probe's player walks and turns all through, sprints and
  jumps now and then. Headless client, 100 players, Baghdad operation, A/B on the same build (the skip switched
  off by hand for "old"): replayed inputs 679 -> 139 a second, reconcile 75.5 -> 19.2 ms a second, the whole
  client tick 96.3 -> 41.2 ms a second. (Moving, the client received 33-34 KB/s, against 13 standing on 11-10.)
- Tests: `tests/unit/test_prediction.gd` (same with the ack after it, float noise, moved 5 cm, a hit, a round
  fewer, a vault only on the server, a cut state).
- Evidence: unit `276 tests, 0 failed assertions`; NET `93 checks, 0 failed`, `NET TEST PASS`, 0 engine errors,
  largest prediction correction while moving 0.000 m.

## 2026-11-12 — Snapshots under the 1.4 KB a packet carries at 100 players

- Measured on the client (`--wow-client-cost` keeps the largest snapshot, `var_to_bytes` of its parts) in a
  100-player operation on Baghdad, the plane and the drop in the window: the largest snapshot 10,428 bytes, and
  the server warned "Sending 5351 bytes unreliably which is above the MTU (1392)". Split in four to eight pieces,
  such a snapshot is lost when any one is (on a phone's network, often). Two causes:
  - Everyone aboard the plane is near everyone: all 99 others went in every snapshot at full rate, though no one
    inside the plane is drawn. Those still in the plane go at their far turn only (a sixth at a time).
  - The match's table (each one's team, kills, deaths, points: 100 rows of five Variants) was in every fifth
    snapshot. It goes on its own now, reliably, once a second, at a new match phase (the results show the last
    kills) and when a player joins: `_rpc_board`, a PackedInt32Array of five numbers a row (about 2 KB for 100;
    `pack_board` / `unpack_board`). Its place in the match state is kept, empty. A table that comes before the
    client's match exists is kept for the first match state.
- Same build, same probe (headless client, `--wow-client-walk`), one after the other on the Mac:
  before 38.6 KB/s received, largest snapshot 10,428 bytes; the plane fix 25.2 KB/s, 8,312; both 14.1 KB/s,
  2,996 bytes, the server's one warning now 1,495 bytes (it warns once a run). About 53 -> 24 MB a 20-minute match.
- Left: 1.5 KB still once (likely the moment many jump together near each other, or the roster's 100 ids, once a
  second inline); next, a byte budget for the near players.
- Tests: `tests/unit/test_board.gd` (round trip, an old row gone, a row with no stats, 100 rows under 2.1 KB, an
  empty table).
- Evidence: unit `280 tests, 0 failed assertions`; NET `93 checks, 0 failed`, `NET TEST PASS` (a first run had the
  known flaky "the passenger goes where the car goes (0.0 m)"); match `36 checks, 0 failed`; bots `28 checks,
  0 failed`; operation `61 checks, 0 failed`; killcam `10 checks, 0 failed` twice (a first run had "2 replayed, 3 -> 5
  heard", the shot-timing flake).
- Server build exported again (builds/server, 11-12 10:42, after c47ffa3): the new `_rpc_board` changes the
  messages, so the servers and the phone builds must go out together (an old app on a new server, or the other
  way round, will not understand each other).

## 2026-11-12 — Every snapshot in one packet at 100 players

- Printing each part of the big snapshots on the server (a temporary line) showed the regular snapshot at 100
  players was 1,495 bytes all the time (263 times in 70 s; the engine warns once): one's own state 656 in
  var_to_bytes (a 4-byte header on every number) and 17 brief states of the far turn, 799. Every snapshot went
  in two pieces. Now:
  - `core/net/compact.gd` (Compact): arrays of numbers in fewer bytes: a whole number 0..127 one byte, a float
    five (32-bit), 0.0 one, nested arrays, text, bytes; anything else through var_to_bytes. One's own state
    656 -> 142 bytes, the match state 252 -> about 100. Cut or junk bytes read as nothing.
  - Near players: at most the 10 nearest in each snapshot (`NEAR_MOST`, `nearest`), the other near ones at their
    turn. A crowd (a lobby, a landing) of 100 near made 4.7 KB.
  - The far turn holds at most 11 (`FAR_TURN_MOST`, `far_every`: 100 players go round in ten turns, a team match
    of 16 still in six).
  - Who is in the match (100 ids, 400 bytes) once a second on its own message, in order with the snapshots
    (`_rpc_roster`, unreliable_ordered on their channel, so a list older than a snapshot never takes away someone
    it brought).
  - A client with no body yet gets the others at their turns too (its first snapshot was all 99, 4.7 KB).
- Same probe (headless client walking, 100-player operation on Baghdad): largest snapshot 2,996 -> 1,264 bytes,
  the server's MTU warnings 1 -> 0, received 14.1 -> 9.6 KB/s (about 19 MB a 20-minute match; 53 MB this morning).
- NET A/B under heavy load (the macOS installer and the VM, load 15-65): failures differ run to run and come in
  the old build too (old: 2 failed then 0; new: 0, 2, 0), all timing checks (the car's seat, voice, a switch).
- Tests: `tests/unit/test_compact.gd` (round trip within a thousandth, types kept, under half var_to_bytes, cut or
  junk is null), `test_board.gd` (nearest, the far turns' size, own + a turn + the nearest under 1,392).
- A new class_name needs `godot --headless --path . --import` once before the tests see it.
- Evidence: unit `287 tests, 0 failed assertions`; NET `93 checks, 0 failed`; match `36 checks, 0 failed`; killcam
  `10 checks, 0 failed`; operation `61 checks, 0 failed`; bots `28 checks, 0 failed`; 0 script errors.
- The messages changed again (Compact, `_rpc_roster`): servers and apps go out together.
- Server build exported again (builds/server, 11-12, after 2f67f93).

## 2026-11-12 — The soldier's, the rifle's and the kit's textures compressed on the GPU

- 57 textures loaded from code (NimrModel's `textures/`, the first-person rifle `rifle_carbine/textures`, Gear's
  backpack and knee pads), so the importer never saw them used in 3D and left them lossless (`compress/mode=0`,
  no mipmaps): 210 MB of RGBA in memory, without mipmaps. Now VRAM compressed with mipmaps
  (`compress/mode=2`, `mipmaps/generate=true`), the 17 normal maps as normal maps (`compress/normal_map=1`):
  the imported files are 101 MB for both sets (S3TC/BPTC for computers, ETC2/ASTC for phones), about 50 MB each
  with their mipmaps. On a phone some 160 MB less (it held 2.2 GB in a 100-player match), and far soldiers no
  longer shimmer for want of mipmaps.
- Unpictured (no game windows on the Mac without the owner's yes): the compressed look of the soldier up close is
  to check when he allows a picture.
- Evidence: import clean (`--import`, no errors); unit `287 tests, 0 failed assertions`; match `36 checks, 0
  failed`; bots `28 checks, 0 failed`; 0 engine errors.

## 2026-11-12 — Today's network work in the Unreal rules (WowNet)

- The owner: the new Apple-silicon Mac is coming; build towards Unreal now (DECISIONS 2026-11-12).
- `unreal/Source/WorldOfWarriors/Rules/WowNet.h/.cpp` (`Wow::Net`): Compact's values, `Pack`/`Unpack` with the
  same tags and little-endian bytes as `core/net/compact.gd`; `SameState` (the prediction check); `PackBoard` /
  `UnpackBoard` (five numbers a row); `FarTurns`, `Nearest` and the budget's numbers (FarEvery 6, FarTurnMost 11,
  NearMost 10, BriefSize 47, 1,392 a packet).
- The state used by both sides' tests is in `tests/data/compact_state.gd` (no dependencies); `tools/
  compact_fixture.gd` writes its Compact bytes to `unreal/RulesTests/data/compact_state.bin` (132 bytes), and
  `net_tests.cpp` checks that C++ packs the same state to exactly those bytes and reads them back.
- Evidence: `unreal/RulesTests/run.sh`: g++, clang++, ASan + UBSan each `231 tests, 22213 checks, 0 failed`, unity build clean; Apple clang strict (`-Wconversion -Wsign-conversion -Werror`) the same
  (5 new: net_compact_bytes_match_godot, net_compact_types_and_junk, net_same_state, net_board,
  net_snapshot_budget); Godot unit `287 tests, 0 failed assertions`.

## 2026-11-12 — The weapons' and grenades' textures compressed on the GPU

- The same as the soldier's: 34 textures dressed in code (ClassicGun's seven firearms, `T_*_C/_N/_RMAO`; the light
  machine gun's `lmg_0..2`; GrenadeModel's frag, smoke and flashbang) were lossless without mipmaps: 100 MB of RGBA
  in memory. VRAM compressed with mipmaps, the 10 normal maps as normal maps: 43 MB imported for both sets, about
  21 MB a platform. On a phone some 80 MB less in a match where all the guns are about.
- Nothing for the Unreal rules (texture compression is the engine's own there).
- Left lossless on purpose: the UI's pictures (sharp edges), the HDR skies (loaded one at a time), and the world
  map's picture `assets/world/arab_world.png` (3936 x 2865, 43 MB in memory; only on the map screen: next to
  check whether it stays loaded in a match).
- Unpictured (no game windows without the owner's yes).
- Evidence: import clean; unit `287 tests, 0 failed assertions`; match `36 checks, 0 failed`; operation `61 checks,
  0 failed`; 0 engine errors.

## 2026-11-12 — The Arab world's map in the Unreal rules (WowWorld, WowJson)

- `Wow::Json` (Rules/WowJson.h/.cpp): a small JSON reader in standard C++ (numbers as doubles, UTF-8 text with \u
  escapes and surrogate pairs, objects in order, an error saying the byte where it broke), so the rules read the
  Godot game's data files as they are, without Unreal.
- `Wow::World` (Rules/WowWorld.h/.cpp), core/world/arab_world.gd's ArabWorld: the projection, places by English or
  Arabic name, capitals, the road graph from `data/world/arab_world.json` (the same node key), Distance by road or
  across country, Route, TravelMinutes.
- `tools/world_fixture.gd` writes the Godot game's answers for 18 city pairs (Riyadh-Jeddah 921.4 km by road, 11.1
  minutes; Doha-Manama across the sea, 196.5 km; Cairo-Riyadh not joined by road...) and its counts (23 countries,
  4,167 places, 128,420 roads, 327,279 road nodes) to `unreal/RulesTests/data/world_distances.tsv`;
  `world_tests.cpp` loads the same JSON and checks every count and pair (km within 0.5 km + 0.05 %: Godot keeps the
  nodes in 32-bit floats), by road or not, minutes, and a route where Godot has one. The tests read the 17 MB file
  in about 3 s.
- The packaged Unreal game must stage the JSON as a file (unreal/README.md, "The Arab world's map"); for the new Mac.
- Evidence: `unreal/RulesTests/run.sh`: g++, clang++, ASan + UBSan each `235 tests, 22320 checks, 0 failed`, unity
  build clean; Apple clang strict (`-Wconversion -Wsign-conversion -Werror`) the same (4 new: json_reads_values,
  world_loads_the_godot_file, world_distances_match_godot, world_travel_minutes).

## 2026-11-12 — The servers' choice and the weapon attachments in the Unreal rules

- `Wow::Servers` (Rules/WowServers.h/.cpp), core/net/official_servers.gd: the server Play joins for a map and mode
  from data/online/servers.json (that map and mode, else the mode's first; none with no host or for a mode with no
  server). `servers_tests.cpp`: the Godot test's four cases and the shipped file (every server on its own port).
- `Wow::Attachments` (Rules/WowAttachments.h/.cpp), core/net/attachments.gd: suppressor, compensator, extended
  magazine, vertical grip as bits; Magazine (a third more, rounded up), KickUp, KickSide, HeardShare, Fit (a muzzle
  replaces the other), Id. `attachments_tests.cpp` also checks every number against data/export/attachments.json.
- Evidence: Apple clang strict `243 tests, 22346 checks, 0 failed`; run.sh: clang++, ASan + UBSan `243 tests, 22346
  checks, 0 failed`, unity build clean (its g++ stage ran before the attachments: 239, 0 failed).

## 2026-11-14 — The bots' enemy lists made once a team each tick (the 100-player server)

- `Range._bot_enemies` made each bot's list of enemies as it thought, asking the match of every player: 100 lists
  of 100 questions a tick. The lists are now made once a team each tick (`enemies_by_team`, handed in by
  `_run_bots`); the rule is TdmMatch.enemies' own (both in a team, not the same one). The brain only reads the list.
- Measured, one change, before and after (Baghdad, dedicated, headless, `--wow-team-size=50 --wow-op-lobby=3
  --wow-cost-probe=1 --wow-cost-after=60`, 600 ticks each): "bots: thinking" 7.98 -> 4.41 ms a tick, the bots'
  whole part 14.01 -> 12.78 ms. The machine was loaded (load average 4-9) and the other parts moved by as much
  between the two runs, so only the thinking's fall is taken as the result; the whole tick is still over 16.7 ms
  on this 2015 Mac.
- Nothing for the Unreal rules (the server's bookkeeping, not a rule).
- Evidence: unit `287 tests, 0 failed assertions`; bots `28 checks, 0 failed`; match `36 checks, 0 failed`; op `61
  checks, 0 failed`; net `93 checks, 0 failed`.
- Next: the network under delay, jitter and lost packets (the owner's skills pack, game-networking: "test with
  simulated latency, jitter, and packet loss"), if the net suite does not already cover it.

## 2026-11-14 — The game on a bad line: delay, jitter and lost packets (the owner's skills pack, game-networking)

- The owner gave his skills pack (`~/Downloads/my-claude-skills.zip`, 69 skills and an engineering constitution) to
  work from. Its game-networking: "test with simulated latency, jitter, and packet loss". Nothing here did: every
  network check ran on localhost's perfect line.
- `NetConditions` (core/net/net_conditions.gd): a side's incoming unreliable packets (inputs on the server,
  snapshots on a client) held for a delay with jitter, some lost, seeded; as ENet's unreliable ordered channel a
  packet overtaken by a newer one of the same sender is thrown away. Packets are timed by their own tick of
  sending and the side's physics ticks, not the wall clock (a side that steps several ticks in a frame hands its
  packets over in a bunch). `Range.net_conditions`; in a debug build `--wow-net-delay=` (ms one way),
  `--wow-net-jitter=`, `--wow-net-loss=` (percent), to try the game by hand as a far player has it.
- `tests/run_badline_tests.gd`: a server and two clients over real sockets, each side 100 ms one way, +-20 ms, 5 %
  lost (a round trip of about 200 ms). Three runs: A's own view ends where the server has A (0.000 m) with no
  correction on the way; B sees A where the server has A; A shoots a strafing B where A sees B, 0.66-0.77 m behind
  the server: 3 of 3 hit each run (lag compensation holds at this delay: about 20 ticks of the 30 allowed); of
  some 556 inputs sent 0 to 5 never reached the server (each goes three times).
- Found on the way, in the first version of the tool and not in the game: one order kept for both clients' packets
  on the server threw half of them away as late (3 shots, 1 hit; 165 of 559 inputs gone). Each sender has its own
  order and clock now, with unit tests for it.
- Not covered yet: the reliable channel (kills, pick-ups, grenades) under delay, a line worse than this (300 ms one
  way is past the 30 ticks of rewinding), and a burst of loss (a second with nothing).
- Nothing for the Unreal rules: Unreal has its own (PktLag, PktLagVariance, PktLoss); written in the class's header.
- Evidence: unit `293 tests, 0 failed assertions` (6 new, test_net_conditions); bad line `14 checks, 0 failed`
  three times; net `93 checks, 0 failed`; match `36 checks, 0 failed`; op `61 checks, 0 failed`; bots `28 checks,
  0 failed`.
- Next: a second of nothing on the line (a phone changing cell), and the reliable events under delay.

## 2026-11-15 — A second of nothing on the line; "weak connection" on the HUD

- `NetConditions.blackout(now, ms)`: nothing passes for that long (a phone changing cell). Unit test.
- A client counts the ticks since the server's last snapshot (`Range.line_silent()`); past `WEAK_LINE` (0.5 s) the
  HUD's status line starts with `range.weak_line` ("Weak connection" / "الاتصال ضعيف"). Unpictured (no game windows
  on the Mac without the owner's yes).
- `run_badline_tests.gd`, new part: on the same bad line, a second of nothing on every side while A runs. 0.8 s in
  A's client has heard nothing for 0.68 s (weak); 1.5 s in it hears the server again; nobody is dropped; at the
  end A's view and the server's are 0.000 m apart and B sees A where the server has A. The cost, as it must be: the
  server never got that second's inputs (57-58 of them: only the last three are sent again), so A's view was
  pulled back 3.09 m when the line came back (over the 2 m that is eased: a jump). Left so: the server cannot run
  inputs it never had, and a client that sent a whole second again would be a lag switch's friend.
- Evidence: unit `294 tests, 0 failed assertions`; bad line `19 checks, 0 failed` twice; match `36 checks, 0
  failed`; op `61 checks, 0 failed`.
- NET under the owner's other work (Android Studio and Flutter builds, a VM; load average 120-260, 14 of 15 GB of
  swap used): 4 runs with this step `93 checks`, 2, 3, 6 and 2 failed, different checks each time (the view
  delay, the passenger's seat, the weapon switch, the 10 m drop). The commit before (581a09f, 93/0 on a calm
  machine on Nov 14), run twice in the same hour: 3 failed and 1 failed, of the same checks. Taken as the load,
  not this step (which with no `net_conditions` only counts ticks on a client). To run again on a calm machine.
- Next: the reliable events (kills, pick-ups, grenades) under delay; NET again when the Mac is free.

## 2026-11-15 — The events that must arrive, 100 ms late on the bad line; NET again on a calm Mac

- NET on a calm machine (load average 5-7), this branch as of f9baf72: `93 checks, 0 failed` twice. Yesterday's
  failed runs were the load.
- `tests/support/slow_multiplayer.gd`: the tests' multiplayer (a MultiplayerAPIExtension round SceneMultiplayer,
  as Godot 4.7's reference shows it) holds every call sent for a delay, in order: the reliable events on a far
  line. Inputs and snapshots go at once (NetConditions has them). Tests only; the game's code is untouched.
- `run_badline_tests.gd`, new part, on the same line (100 ms one way, +-20 ms, 5 % lost, after the second of
  nothing): a weapon put down by the server is on both clients' ground 113 ms later; A walks onto it, has it once
  on the server, it is gone from both clients and A's own client holds it; A's grenade flies at once on A
  (predicted), the server's takes its place 0.000 m apart, B sees it, it goes off and is gone everywhere; A's
  headshot on a hurt B is confirmed to A as a kill, B's own client goes down, and B is back after the respawn wait
  with full health. 699 calls went the slow way.
- Nothing found wrong in the game by this part.
- Evidence: bad line `29 checks, 0 failed` twice; net `93 checks, 0 failed` (three runs today); unit `294 tests, 0
  failed assertions`. (Both socket suites end with the engine's "ObjectDB instances leaked at exit": the harness
  quits with its three sides still up; the same before this step.)
- Not covered yet: a line past the 30 ticks of rewinding (300 ms one way), a match's own events (a round's end,
  the circle) on the bad line, and a real phone on mobile data.

## 2026-11-15 — The 100-player server keeps real time on this Mac (measured against the wall's clock)

- The cost probe's "physics" figure (the engine's monitor) read 33-35 ms at 100 players against 13-14 ms for the
  tick's parts added up: it looked as if 20 ms a tick were unaccounted for and the server ran at half speed.
- `tools/cost_probe.gd` now prints the wall's clock: Baghdad, dedicated, 50 against 50, calm machine (load average
  about 5): `10.0 s of game in 10.0 s of the wall's (600 physics steps, 59.9 a second of the wall's; the range's
  own tick 12.99 ms a step)`. The server holds its 60 ticks a second; the whole of the range's tick is 13 ms of the
  16.7 (bots 8.1: thinking 2.8, bodies 1.9, kept steps 1.7; match and history 1.6; townsfolk 1.3; snapshots 0.9;
  pick-ups 0.8). The monitor's figure is not a step's time and is not to be read as one.
- Corrects Nov 14's entry ("the whole tick is still over 16.7 ms"): that was the owner's other work loading the
  machine. With it loaded the server does fall behind: to be remembered when the Mac hosts a match for the phone.
- 3.7 ms of room on a 2015 CPU, with no real client's inputs to run and no packets to send to 100 peers: the bots
  are still the part to bring down (8.1 ms).

## 2026-11-15 — The 100-player server at its worst: players all over the map; the knocked-down pass

- The measure above has no players, so every bot counts as far from one (moved every third tick, thinking every
  sixth): the server's easiest case. New `--wow-bots-near`: every bot as if a player stood by it (players spread
  over the whole map). Baghdad, dedicated, 50 against 50, calm machine: `10.1 s of game in 19.4 s of the wall's`,
  the range's own tick **30.6 ms**: on this 2015 Mac the server runs at half speed in that case.
- The cost probe now also prints: the bodies' steps (`body: simulate`, of it `move_and_slide`), the shots, and the
  match's part split (clock, circle, knocked, red zone, respawns and history).
- Where the 30.6 ms went: the bodies' steps 13.3 (move_and_slide 7.1, the movement's script 6.1), the knocked-down
  pass 4.0, thinking 4.4-4.8, shots 0.6-2.5, the rest of the bots' loop about 4.
- **The knocked-down pass** (`_tick_knocked`): each knocked player went through everyone twice (standing mates,
  then a helper in reach). Who stands is now listed once a tick by team: 4.04 -> 0.62 ms a tick. The whole tick
  30.6 -> 26.2 ms (`10.0 s of game in 16.3 s of the wall's`).
- Still over 16.7 ms on this Mac in that case. What is left is mostly 100 bodies stepped a tick (11-13 ms,
  whoever drives them: a player's body costs what a bot's does) and the thinking. A current server CPU is about
  twice this one a thread: to be measured on the real server before the launch, with `--wow-bots-near`.
- Nothing for the Unreal rules (the server's bookkeeping).
- Evidence: unit `294 tests, 0 failed assertions`; op `61 checks, 0 failed` (knocked down, revived, bled out);
  match `36 checks, 0 failed`; net `93 checks, 0 failed`; bots `28 checks, 0 failed`.
- Next: the movement's script inside a body's step (6 ms a tick at 100), then the bots' loop outside thinking.

## 2026-11-15 — Inside a body's step (measured, nothing changed)

- A body's main step, timed piece by piece over 124,000 steps of the `--wow-bots-near` run (temporary counters,
  taken out again): move_and_slide about 65 microseconds; then the script: the velocity's part 20 (sprint, slope,
  injury, vault and window tries), the weapon's step 18.5, reading the ground 9, the head (healing, breath) 5.4,
  stamina 2.5: 56 in all.
- No single piece to cut: each is a tenth of the step, and server and client must step alike (prediction), so a
  shortcut on one side only is not an option. Left as it is. The lever for 100 spread players is the server's CPU
  (and, in Unreal, the movement in C++): the Unreal rules' port of these same rules is what brings this down.

## 2026-11-15 — Tripoli's old city, a thirteenth district (from the owner's Libya file, no download)

- `tripoli`: the walled medina and the Red Castle, 1,681 buildings, 181 streets, the wall, two gates, the
  castle's lake and the sea (docs/CITIES.md, "Tripoli"). In the menus with the other districts (`CityMap.CITIES`,
  `Range.MAPS`). Chosen by counting the buildings mapped in eleven old cities of the owner's files; Old Sana'a,
  tried first, has 27.
- The importer (`tools/maps/import_city.py`): `sea_polygons` (a coastline closed round the box into water) and
  `clear_lanes` (house corners moved back from a medina's lane lines; only where a district asks).
- A new style, "maghrebi" (`CityMap`): whitewash, small high windows, green and blue shutters. Unpictured.
- Found by the city suite on it, and fixed:
  - the route to an upstairs room ended 12 m short at a house corner drawn across the lane (`clear_lanes`);
  - townspeople hearing a shot first ran five metres the wrong way, to the street point behind them, and three
    of fourteen were not indoors after 25 s: `Townsfolk._take_shelter` goes straight to the way's second point
    when nothing is in between (every district: Baghdad's 12 of 14 indoors as before, the others all).
- Evidence: city `397 checks, 0 failed`; match on Tripoli `31 checks, 0 failed`; unit `294 tests, 0 failed
  assertions`.
- Nothing for the Unreal rules (a district is data; its glTF tiles for Unreal come from
  `tools/maps/export_cities.sh` when wanted).
- Next: Algiers' Casbah the same way (1,320 buildings in the owner's file), and the Arch of Marcus Aurelius' shape.

## 2026-11-15 — The Casbah of Algiers, a fourteenth district (from the owner's Algeria file, no download)

- `algiers`: 1,671 buildings, 1,026 streets, 13 walls, 2 gates; "maghrebi" as Tripoli, two-floor houses with roof
  terraces (docs/CITIES.md, "Algiers"). In the menus with the others.
- The importer: a district's own `qibla`; `clear_lanes` leaves a house as drawn when moving its corners would
  spoil its shape (`simple`). Tripoli imported again with it: 483 corners moved (497 before), 14 shapes kept whole.
- `CityMap._stair_for`: no roof flight from a sharp corner (nobody could step onto it); every district.
- Evidence: city `430 checks, 0 failed` (14 districts); match on Algiers `31 checks, 0 failed`; unit `294 tests, 0
  failed assertions`.
- Next: pictures of both new districts when the owner allows a window; the Arch of Marcus Aurelius' shape; then
  Khartoum (947 buildings mapped) and Beirut (321) the same way.

## 2026-11-15 — Beirut's centre, a fifteenth district (from the owner's Lebanon file, no download)

- `beirut`: 328 buildings, 358 streets, the sea; Nejmeh Square in the middle of the fighting (docs/CITIES.md,
  "Beirut"). In the menus with the others. Drawn in Damascus's stone for now.
- The importer: a tomb or mausoleum is a place of worship (never fought in); a building's height under a floor's
  is one floor's. Algiers imported again with it (four buildings 1.0 -> 3.4 m); Tripoli's file came out the same.
- Evidence: city `459 checks, 0 failed` (15 districts); match on Beirut `31 checks, 0 failed`; unit `294 tests, 0
  failed assertions`.
- Three districts today, none seen yet: all three wait for the owner's yes to a window (or his phone) for their
  pictures. The other mapped candidates are thinner (Doha 275 buildings, Muscat 230, Manama 200, Kuwait 167, Fes
  122, Tunis 53, Old Sana'a 27): each would need a footprint download (15-100 MB, the owner's yes) to be a district.

## 2026-11-15 — The playable districts on the Arab world's map (WorldDistricts; Wow::World::Districts)

- The world's map (4,167 places, the roads) and the 15 playable districts did not know each other: nothing said
  which city a district is in, or how long the travel between two takes. The owner's war mode needs both
  (choosing the region comes later, his word: this is the rule under it, no screen yet).
- `data/world/districts.json` (`tools/maps/districts_index.py`, from the importer's own list): each district's
  key, names and place (the middle of its bounds).
- `WorldDistricts` (core/world/world_districts.gd): each district's city among the map's places (the nearest
  city within 30 km: Tripoli is Libya's, not Lebanon's; Deira is Dubai's), a city's districts (Riyadh, Jeddah,
  Cairo and Dubai have two), and the travel between two (ArabWorld's roads and 5 to 15 minutes; two districts of
  one city, 5). Read-only data, the same on the server and every client.
- The Unreal rules in the same step: `Wow::World::Districts`, `CityNear`, `Between` (Rules/WowWorld.h/.cpp), with
  two tests against the Godot game's answers (`tools/world_fixture.gd` writes `world_districts.tsv`: 15 districts,
  10 travels: Riyadh-Jeddah 921.4 km by road 11.1 minutes, Tripoli-Algiers 1,286 km by road 13.6, Damascus-Beirut
  113 km 5.8, Beirut-Tripoli not by road 15).
- A unit test keeps the index in step with `CityMap.CITIES` (a district added without it fails).
- Evidence: unit `298 tests, 0 failed assertions` (4 new); `unreal/RulesTests/run.sh`: g++, clang++ strict, ASan +
  UBSan each `245 tests, 22423 checks, 0 failed`, unity build clean.
- Next: the districts drawn on the world map's screen (a ring and the district's name by its city), when a
  window is allowed to see it.

## 2026-11-15 — What a client can do to the server besides playing (the owner's skills pack, secure-game-dev)

- A reading of every call a client can make of the server (`@rpc("any_peer")`: hello, inputs, choose, drop, pick
  up, story begin, voice, mute), for "sanity-check every input: rate limits" and "never trust the client". Inputs
  and voice were already checked and limited. Found and closed:
  - **No limit on the other calls.** Each drop and pick-up is told to everyone, so one client could make the
    server send a hundred packets for each of its own. `_call_allowed`: 20 calls a second with a burst of 40
    (`CALLS_A_SECOND`); more are dropped; a client with 400 dropped is disconnected.
  - **A connection that never says hello kept one of the 100 places for ever.** Dropped after `hello_wait` (120 s:
    a client says hello once its map is built, up to a minute on a slow phone), and no more than
    `waiting_per_address` (4) such connections from one address at a time.
  - **The mute list took any number**, and was never cleared: a list a client could grow without end. Only
    someone in the match is kept; a player who leaves is taken off every list, with their own.
  - **`_rpc_story_begin` did not check it was on the server** (with the server passing calls on between clients,
    one client could have sent it to another).
- Not changed, noted: the server passes calls on between clients (the engine's `server_relay`, on by default);
  every other handler refuses a call that is not the server's or not on the server. Turning it off is to be tried
  with the full suites. The connection itself is not encrypted, and a player is not yet signed in (CLAUDE.md
  section 5: identity service): both before a public launch.
- New NET checks (`_abuse_checks`): 100 calls at once, 60 dropped, the player still in, calls taken again two
  seconds later; the mute list holds a player and not a number that is nobody, and forgets one who left; a bare
  connection that never says hello is dropped after the wait; a second waiting connection from one address is
  refused.
- Nothing for the Unreal rules (the engine's own net driver; its server must be given the same limits when its
  calls are written: noted here for that step).
- Evidence: net `101 checks, 0 failed` (8 new); unit `298 tests, 0 failed assertions`; bad line `29 checks, 0
  failed`; op `61 checks, 0 failed`; match `36 checks, 0 failed`; story `24 checks, 0 failed`; bots `28 checks, 0
  failed`.
- Next: the server without `server_relay`; then the save files and the backend's calls read the same way.

## 2026-11-15 — Clients talk to the server only; a peer put out is forgotten at once

- The server no longer tells clients of each other's connections nor passes one's calls on to another
  (`SceneMultiplayer.server_relay` off, in `_start_server`): everything a client knows of the others comes in the
  server's snapshots and events, and none of the game's code listened for the other. One client can no longer
  address another at all.
- `Range._kick`: a peer is put out through the multiplayer itself (and the leaving done there), for the version
  mismatch, the hello wait, the waiting connections of one address and the call limit. Put out at the socket
  only, the peer stayed on the list until the socket closed, and each packet to everyone meanwhile was an engine
  error ("Unable to send packet", 5 a kick in the NET suite). The suite's own bare connections are no longer
  polled once dropped (57 errors of its own making, from the step before).
- Evidence: net `101 checks, 0 failed` with 0 engine errors, four runs of five (one run, with the machine's load
  average at 17: the two voice checks failed, "B hears A ... ([])", the intermittent one logged on Oct 31 and
  Nov 5; the three runs after it clean); unit `298 tests, 0 failed assertions`; bad line `29 checks, 0 failed`; op
  `61 checks, 0 failed`; match `36 checks, 0 failed`; story `24 checks, 0 failed`.
- Next: the voice checks' intermittent failure under load traced (which side loses the packet); the save files
  read for tampering.

## 2026-11-15 — The voice check that failed one run in twenty

- NET's first voice check sent one unreliable packet and waited for it; under load it sometimes never came ("B
  hears A ... ([])", logged Oct 31, Nov 5 and today). It now sends the tone as a voice comes, packet after packet
  (up to 8, a quarter second apart, until one is heard). The game is unchanged: a voice is a stream, and one lost
  packet of it is 20 ms of sound.
- The cause is taken to be ENet dropping an unreliable packet when the line's timing wavers (its throttle); not
  proven here (it would need the socket's own counters under the same load).
- Evidence: net `101 checks, 0 failed` twice after the change.

## 2026-11-15 — What is on the player's device: the settings file's debug switches, the saves, the tools

- Read for "strip debug menus and dev cheats from release builds" and "anything that affects other players must
  be server-verified" (the owner's skills pack, secure-game-dev):
  - **`settings.cfg` [debug] `perf_off`** (what is not drawn, for measuring: grass, haze, clutter, far things...)
    was read by every build. On a computer the file is the player's to edit: grass off is seeing whoever lies in
    it. `Settings.debug_switches`: a development build's only (the owner's measuring APKs are development
    builds); a released game ignores the section. Unit test for both.
  - The chosen primary weapon (`lobby.primary`) is checked by the server against what may be chosen
    (`_rpc_choose`); the story's "done" list only opens missions on the player's own device.
  - The saves (`SaveService`): a checksum against a spoilt file, by design not against the player (CLAUDE.md:
    progress that counts lives on the server, to come with the backend). Nothing online reads them.
  - The developer tools (`--wow-*-shots`, probes, free cameras) are `tools/*`, left out of every export preset: a
    released game cannot load them.
- Evidence: unit `299 tests, 0 failed assertions` (1 new).
- Left for the launch list: the connection is not encrypted and players are not signed in (both with the identity
  service, CLAUDE.md section 5); `--wow-timescale`, `--wow-others-hidden` and `--wow-others-still` are still read
  by a released client (its own drawing and clock only; the server caps what a fast clock sends, NET's flood
  check).

## 2026-11-15 — A released game reads only the start-up switches it needs

- `GameState.released_cli`: outside a development build only `server, host, join, port, map, match, team-size,
  op-lobby, time, lang, save-dir` are read of the `--wow-...` switches (the released server's own, docs/SERVER.md,
  are among them). The developer's (a faster clock, the other players not drawn, the bad line, probes) are
  dropped, closing the three left open in the step above. Unit test.
- Evidence: unit `300 tests, 0 failed assertions` (1 new).
- The released server therefore cannot be measured with `--wow-cost-probe` or `--wow-bots-near` (they are tools
  and a development build's): measure with a development export of the server.

## 2026-11-15 — The bad-line check of a moving target made to mean something; 300 ms one way

- `run_badline_tests.gd`'s moving target strafed along the shooter's line of fire (the two stood 2 m apart after
  the first part): a shot there hits wherever on its way the target is, so "3 of 3 hit" showed nothing about the
  rewinding. B now faces A and strafes across the line, and the check measures how far B is to the side of the
  line A fires along: 0.65-0.70 m at 100 ms one way (a body's radius is 0.27), 3 of 3 hit: the server's rewinding
  is what hits. The thing put down for A is put on A's far side from B (B walked over it first in one run).
- `WOW_BADLINE_DELAY=<ms>` tries another delay. At 300 ms one way (a round trip of 600): movement, prediction,
  the second of nothing and the events all hold; the moving target is 1.27 m off the line and 0 of 3 shots hit,
  as it must be past the 30 ticks (500 ms) the server rewinds: a player on such a line has to lead a moving
  target, and nobody is shot by where they were 0.7 s ago. The "weak connection" notice came at 0.48-0.50 s there
  (the check wants over 0.5): the line's own delay eats into the second of nothing. Not run as part of the
  suite; the suite's own delay stays 100 ms.
- Evidence: bad line `29 checks, 0 failed` three times at 100 ms.

## 2026-11-15 — The playable cities marked on the world map's drawing

- `WorldMapView.districts` (a `WorldDistricts`): each city with a playable district gets a green ring and is
  always named, in green, with how many districts it has when more than one ("الرياض (2)"). `playable_marks()`
  gives the marks (place, its districts, where on the screen), the part that can be checked without a screen;
  `tools/world_map_shot.gd` passes the districts in.
- Unit test: eleven cities marked (Abu Dhabi, Algiers, Amman, Baghdad, Beirut, Cairo, Damascus, Dubai, Jeddah,
  Riyadh, Tripoli), holding all 15 districts, all eleven on the whole map's picture.
- The rings and names themselves are unpictured (no game windows on the Mac without the owner's yes): the
  first thing to look at with `tools/world_map_shot.gd` when he allows one.
- Evidence: unit `301 tests, 0 failed assertions` (1 new).

## 2026-11-15 — A combat operation on each of the three new districts

- `run_op_tests.gd -- <map>` (the plane and the drop, the loot in the houses, the circle, knocked down and
  revived, the red zone, the airdrop) on Tripoli, Algiers and Beirut: `62 checks, 0 failed` each.
- With the city suite (459), the match suite on each (31) and this, the three districts are checked as the
  other twelve are; what they look like is still unseen.

## 2026-11-15 — Khartoum's centre, a sixteenth district (from the owner's Sudan file, no download)

- `khartoum`: 953 buildings, 97 streets, the Arab Souq's grid (docs/CITIES.md, "Khartoum"). In the menus, in
  `data/world/districts.json` (16), and on the world map's marks (twelve cities).
- Evidence: city on it `29 checks, 0 failed`; match on it `31 checks, 0 failed` twice after a first run with one
  failed check (the UAV's report to a bot: once in three runs, to be watched on the other maps); op on it `62
  checks, 0 failed`; unit `301 tests, 0 failed assertions`; `unreal/RulesTests/run.sh`: g++, clang++ strict, ASan +
  UBSan each `245 tests, 22425 checks, 0 failed`, unity build clean (the districts' fixture written again: 16).
- Every district that the owner's files hold enough buildings for is now in (the rest need a footprint
  download: his yes).

## 2026-11-15 — NET's moving-target check also measured across the line of fire

- After the bad-line suite's check turned out to prove nothing (the target strafing along the line of fire), the
  main NET suite's own was measured the same way: B is 0.34 m across A's line of fire when A fires at where it
  sees B (0.36 m behind in all; a body's radius is 0.27), and 3 of 3 hit: that check was sound. The measure is
  now a check of its own.
- The one failed UAV check on Khartoum (match suite, once in three runs) read: the UAV's sweep skips a bot that
  has a target, is dead, or whose nearest enemy is over 100 m off; the check takes a live match's bot and waits
  3 s. With the bots fighting meanwhile, the bot can be dead or busy: the check's own looseness, not the sweep.
  Left as it is, noted.
- Evidence: net `102 checks, 0 failed` (1 new).

## 2026-11-15 — The bots' search for a knocked teammate listed once a tick: gives nothing (not kept)

- Tried: `_knocked_mate_near`, asked by each thinking bot of every player, given the knocked listed once a tick by
  team. The `--wow-bots-near` server (Baghdad, 50 against 50, calm machine), three runs with it: the range's tick
  28.4, 27.1 and 28.1 ms, the bots' part 23.3-24.0, against 26.2 and 22.3 before it. No gain outside the runs' own
  spread of a millisecond or two; taken out again.
- What that spread says: a change worth under 2 ms cannot be shown by one run of this probe; the next ones need
  several runs each way, or a longer window than 10 s.

## 2026-11-15 — A monument mapped as a building is stone, not a house

- `import_city.py` `kind_of`: a building tagged as a monument, ruin, memorial, city gate or archaeological site
  is "public" (the district's stone, never opened as a house). Of the four new districts it changes one building:
  Tripoli's Arch of Marcus Aurelius, which came in as a whitewashed house. The other three files came out the same.
- Evidence: city suite on Tripoli `33 checks, 0 failed`.

## 2026-11-15 — The released Linux server built and started on the new districts; its texture errors

- `--export-release "Linux Server"` (20 s on this Mac): 73 MB program, 564 MB `.pck`. The package holds the four
  new maps and `data/world/districts.json`, and none of `tools/` or `tests/`.
- Started for real, in a throwaway container made from an image already on the Mac (pgvector's, Debian's glibc;
  nothing downloaded, the owner's own containers untouched): `--wow-server --wow-map=tripoli --wow-match=op` and
  the same on Khartoum: `[range:server] listening on port 7899` on both. The build folder has to be under the
  home folder for the container to see it (`builds/server`; the scratch folder under /private/tmp is not shared).
- Found there: the server asked for wall and ground textures, and for 2K ones its own build leaves out: `ERROR: No
  loader found for resource: ...gravelly_sand_diff_2k.jpg` (2 on Tripoli, 4 on Khartoum, each start).
  - `MapKit.bare` (set by `CityMap.build` for a dedicated server while it builds): the wall, ground and plain
    materials are made without their textures.
  - `MobileRes.pick`: the 1K copy when the 2K file is not there, on any platform (it was phones only).
  - After: 0 errors on Tripoli. The memory is the same (213 -> 210 MiB, 40 s after the start, `docker stats`): a
    headless server keeps no pictures on a graphics card; the gain is the clean log only. Said as it is.
- Evidence: unit `301 tests, 0 failed assertions`; city `488 checks, 0 failed` (16 districts, each built as a
  server builds it); match on Riyadh `31 checks, 0 failed`; net `102 checks, 0 failed`.
- Noted, not done: the server's package is the whole game's (564 MB: models, sounds, skies it never uses); a
  server's own export filter would make the deploy's upload a fraction of it. And the town map and the range
  still build their materials whole on a server.

## 2026-11-15 — A client still building its map is not dropped as silent (found with the real server)

- The released Linux server and released clients, each in a throwaway container sharing one network
  (`--wow-join=127.0.0.1`): the first try, two clients, both connected, built Tripoli, said "connected", and were
  not in the match: the server's log had only `peer N left (0 players)` twice, and each client then raised `The
  multiplayer instance isn't currently active` 1,380 times.
- Read as: a client builds its map on its only thread and answers nothing meanwhile; the server gave every peer
  the 15-30 s timeout of play, and dropped one that took longer (two clients and the server sharing the
  container's CPUs). A slow phone is the same case. Then the client, out of its loading screen, said hello on a
  closed connection and called itself connected.
  - `_relax_timeout(id, loading)`: a peer that has not said hello yet is given `hello_wait` (120 s) before it
    counts as silent; the timeout of play once it is in.
  - `_rpc_welcome`: after the map is built, a connection no longer up is a lost server (`_on_server_lost`: said,
    then back to the menu), not a match begun.
- After, same containers: two clients joined in 21 s (`peer N joined (1 players)`, `(2 players)`); one client
  held to a third of a CPU joined after 39 s, past the old 30. The first try's own timing was not taken, so that
  it was the timeout is the reading that fits, shown by the 39 s run, not measured on the old build.
- Evidence: net `102 checks, 0 failed`; bad line `29 checks, 0 failed`. The op suite, started after them, gave no
  result before its time ran out (the owner's other work came back: load average 200-400 the next morning): to
  be run again on a calm machine.
- The scripts for this are the session's own (not in the repository yet): a server check and a join check in
  containers; worth keeping as `tools/server/` checks.

## 2026-11-16 — The owner's verdict on his phone: "still primitive"; pictures from the phone; first changes

- The owner, seeing the game on his phone (TECNO KJ6): the graphics, the movement, the players and the design are
  "still primitive, not professional work at all"; graphics matter most to him. His list: how the weapon is held,
  the reload, the player in first and third person, the writing in the middle of the screen (it should be on the
  right), the jump, the houses, running, crouching, aiming; then: "even the sight is not natural, it feels like
  just a drawing". He chose pictures from his phone over a window on the Mac.
- **Pictures from the phone**: `tools/phone_shots.sh <out> <seconds> -- <start arguments>` builds the "Android
  Shots" export preset (its own package `org.worldofwarriors.shots`, the tools kept, the start arguments in the
  preset's `command_line/extra_args`; `export_presets.cfg` is not in git: the preset is a copy of "Android Phone"
  with those four changes), installs it beside his game, starts it, pulls the tool's pictures with `run-as`, and
  takes the package off again. His game and its settings are not touched. It stops when another app is in front.
  A run is 80-190 s. (His launcher put up an "application error" of its own after the first runs, started through
  the launcher's list; the script now starts the activity by name. The dialog is his to dismiss.)
- **What the first pictures showed** (docs/shots/phone/): Tripoli's "whitewashed" walls dirty dark grey and brown;
  every wall out of the sun black; shadow edges saw-toothed; the game dropping itself to "low" (2-7 frames a
  second while the tools ran, 23-36 standing still); no sea in Tripoli's air view; the sight a flat black shape.
- `tools/feel_review.gd` (`--wow-feel-review=<dir>[,name]`): one picture of each thing on his list, the same every
  time (first person: hold, aim, fire, three moments of the reload, run, crouch; from behind: stand, aim, run,
  jump, crouch, prone, reload).
- **Changed, each seen before and after on the phone:**
  - **The shade** (`TimeOfDay`): on phones the sky's light did not reach the shade at all. A plain fill there
    (`shade_color`: half the haze's colour, half the sky's blue; `SHADE_ENERGY` 0.8). Riyadh's lane: the house in
    shade black before, dark brown with its window and wall showing after (`look_before_lane.png`,
    `look_shade_lane.png`). Still darker than a real street's shade: the walls' own texture and grime are dark.
  - **The sight** (`Viewmodel.build_tube_sight`): it was a metal with nothing to mirror on a phone, so a flat
    black shape. Now a dark anodised grey that takes light and shade, lighter worn rings and caps, two bands, and
    a coated lens' sheen on the front glass (`review_before_fp_hold.png` / `review_after2_fp_hold.png`, and the
    reload's and the aimed ones). A first try was too light (white plastic): darkened.
  - **The writing**: the notices (`RangeHud._center`) end at the minimap's left edge on the right of the screen,
    smaller, instead of across the middle; "reloading" / "low ammo" sit under the crosshair's right, clear of the
    phone's buttons, instead of to its left.
  - **The hold** (`Viewmodel.HIP_OFFSET` (0.12, -0.095, -0.08) -> (0.1, -0.066, -0.12)): at the hip only the top
    rail and the sight showed, the hands and the receiver below the screen's edge. Not pictured yet: the owner's
    other builds loaded the Mac (load average 170) as the run started.
- Honest state: these are corrections, not the leap he asks for. The houses are boxes made by code, the renderer
  is the compatibility one, the phone a low one; a professional look needs authored models (buildings, an optic,
  hands' animations) and the stronger renderer (Unreal on the new Mac). The next steps here: the walls' own
  darkness and Tripoli's plaster, the saw-toothed shadows, the third person's framing, the jump and the crouch
  seen from behind, and an authored optic in place of the built one.
- Evidence: unit `302 tests, 0 failed assertions` (before the hold's change; the run after it did not finish under
  the load).

## 2026-11-16 — The weapon's hold, seen on the phone

- `review_after3_fp_hold.png` against `review_before_fp_hold.png`: at the hip the rifle now shows its rail, its
  receiver and the sight with the glass's sheen, up from the screen's edge; before, the top rail and a black shape.
  The hands are still mostly behind the weapon bar at the bottom middle.
- Seen in the same run and not yet touched: from behind (`review_after3_tp_run.png`) the soldier stands in the
  bottom middle with the weapon bar across the legs, upright while running at that moment; the third person's
  framing (the body higher and to the left of the middle, as PUBG's over the shoulder) and the run's lean are next.

## 2026-11-16 — Third person's framing, the jump's pose, the messages on the right (seen on the phone)

- **Third person** (`NetPlayer.TPP_OFFSET` (0.55, 0.25, 2.5) -> (0.7, 0.35, 3.4)): the soldier filled the bottom
  middle with the legs under the weapon bar; now smaller, left of the middle, shown down to the thighs
  (`review_before_tp_stand.png` / `review_after5_tp_stand.png`).
- **The jump** (`JUMP_TUCK` 0.42 of the crouch while off the ground, not in the drop from the plane): in the air the
  body stood straight as on the ground; now the knees are drawn up under it (`review_after3_tp_jump.png` /
  `review_after5_tp_jump.png`). A pose, not yet a jump's own animation (take-off, reach, landing).
- **The game's messages** (`RangeHud._message`: "the game was slow: graphics lowered...", the streak calls): the
  step before moved the notices but not these, still across the middle in the next picture. Now on the right,
  ending at the minimap's left edge, under the phone's top buttons (`review_after5_tp_stand.png`).
- **Tripoli's and Algiers' walls**: the smooth plaster tinted white in place of the rough white set, whose dark
  flaking made the "whitewash" a dirty grey on the phone. Not pictured yet (the Mac under the owner's builds:
  a phone run took ten minutes).
- Looked at and left: the "saw-toothed" shadow in Riyadh's wall picture is the Najdi parapet's own triangular
  crenels, not the shadow's filter.
- Evidence: unit `302 tests, 0 failed assertions`.

## 2026-11-16 — Tripoli white on a blue sea; water that a phone draws; the phone's own slow-game line

- **Whitewash that is white** (`building.gdshader` `whitewash`, `MapKit.building(..., whitewash)`): the white tint
  alone left Tripoli's walls brown on the phone (the plaster's own colour is beige; `tripoli2/house_inside.png`).
  The shader now takes the plaster's colour out and lifts it to lime white, keeping its relief and the dust at
  the wall's foot; Tripoli and Algiers at 0.9. From the air and in the street the town is white
  (`tripoli/city_air.png` before, `tripoli8/city_air.png` after; `tripoli3/house_inside.png`).
- **Water** did not show at all on the phone: no sea or lake in Tripoli, no Tigris in Baghdad
  (`baghdad/city_air.png`), and nothing in its log. Tried and not it: its height over the ground (lifted with
  distance), the shapes' winding (the lake was drawn facing down: fixed all the same), a colour of its own
  (emission). What showed it: a plain still-water material on phones in place of the rippling shader, a hand
  above the ground (`CityMap._water`). Why the shader draws nothing there is not found; computers keep it, with
  the lift for open water (a street with three or more points over the water counts as a bridge and keeps it flat).
- **The phone's slow-game line** (`AutoQuality.SLOW_PHONE` 24, was the computer's 48): measured on the owner's
  phone with `look_shot`'s new third word (a fixed tier): Riyadh at "low" 26 to 38 frames a second (street 26.7,
  back 31.0, lane 38.0, wall 32.3, door 32.7, cover 26.0). At 48 every phone fell to "low" in its first seconds.
  Tripoli at "medium" ran at 20 and is still lowered. The medium tier's own figures in Riyadh are not taken yet.
- `tools/phone_shots.sh` keeps what the tool printed on the phone (`log_<time>.txt` beside the pictures: the
  frames a second, the automatic lowering, engine errors).
- Evidence: unit `302 tests, 0 failed assertions`; city suite on Tripoli and on Baghdad `33 checks, 0 failed` each.
- Still to do from the owner's list: the houses themselves (boxes), the run's lean and a jump's own animation, the
  reload's hands, an authored optic, the sea beyond the district's edge (it ends at the box), Beirut's and
  Khartoum's own looks.

## 2026-11-16 — Whitewashed lanes: painted skirtings, less dust at the walls' feet (seen on the phone)

- In a whitewashed district (`building.gdshader`, `whitewash`): on some houses the wall's lowest metre is painted
  blue or green (which houses and which paint by the house's own tint, about four in ten), a little worn, its
  top edge not quite straight; and the dust band at the walls' feet is lower and much fainter (at full strength
  on white it read as a flood's line). `tripoli8/street_dense_0.png` before, `tripoli9/street_dense_0.png` after:
  the same lane, cleaner white, one house with its blue skirting.
- No engine error in the phone's log for the changed shader.
- The houses are still boxes: what would change that is their shape (arched doorways, parapet caps, window
  grilles, roof terraces' steps), next.

## 2026-11-16 — Tripoli's doorways: painted frames and an arch (seen on the phone)

- `CityMap._door_frame`: in the Maghrebi districts the doorway's frame and beam are painted green or blue, each
  door its own (the shutters' paints), with a painted arch over the beam round a lime-white field; elsewhere the
  brown wooden frame as before. `tripoli8/house_door.png` (brown beam on white) / `tripoli10/house_door.png`.
- Evidence: unit `302 tests, 0 failed assertions`; city suite on Tripoli `33 checks, 0 failed`.

## 2026-11-16 — Aiming: a sight's window you can see through (seen on the phone)

- Aimed, the red dot's window was 145 pixels across on the phone's 1080 inside a thick dark ring, tinted by the
  lens' coating (`review_before_fp_aim.png`, `review_after5_fp_aim.png`). Now 270 pixels, clear, in a thinner ring
  (`review_after7_fp_aim.png`):
  - the eye nearer the sight (`Viewmodel.SIGHT_DISTANCE` 0.2 -> 0.135);
  - the tube shorter and wider (`TUBE_R` 23 -> 27 mm, `TUBE_LENGTH` 60 -> 36 mm, its wall 3.6 -> 3 mm);
  - the coating's sheen drawn from the front only (from behind it tinted the whole window).
- Evidence: unit `302 tests, 0 failed assertions`.

## 2026-11-16 — The body leans into a sprint

- `NetPlayer.RUN_LEAN` (0.16 rad, about 9 degrees, at a full sprint; eased in and out; not lying, riding or in the
  air): the soldier ran as upright as he stands. From behind, where the review's picture is taken, it shows only
  as the head a little lower and further on (`review_after7_tp_run.png` / `review_after8_tp_run.png`); it is from
  the side, as other players see a runner, that it reads. A side view is to be added to the review.
- Evidence: unit `302 tests, 0 failed assertions`.

## 2026-11-16 — A coping on the whitewashed houses' parapets (not yet seen to matter)

- `CityMap._extrude`: in the Maghrebi districts, within 70 m of the fighting area, a shut house's parapet gets a
  coping (a band 7 cm out and 14 cm deep, its underside darker). In the lane's picture on the phone
  (`tripoli11/street_dense_0.png`) it cannot be told from before at that distance and resolution: kept (no
  error, the city suite on Tripoli `33 checks, 0 failed`), but not counted as an improvement until a picture
  shows it. The open houses' parapets do not have it yet.
- The same picture shows the lane as it now stands: white walls, a blue skirting, a green arched doorway, and at
  the hip the sight with its lens and dot.

## 2026-11-16 — Algiers and Beirut seen on the phone; the picture app stays on the phone

- **Algiers** (`algiers/street_dense_0.png`): a Casbah lane as it should read: white walls close on both sides,
  doorways with green and blue painted frames and arches, shutters, a canopy across. The whitewash and the
  doorways carried over from Tripoli with nothing more to do.
- **Beirut** (`beirut/street_dense_0.png`): beige blocks of four and five floors with balconies and shutters on a
  paved square, people walking. It holds together but is Damascus's look, not Beirut's (no arcades, no red
  roofs); and a dotted line runs across one block's front at a floor's height (a seam: to be found).
- Both ran at 19-20 frames a second at "medium" before the game lowered itself to "low".
- `tools/phone_shots.sh` no longer takes its package off the phone after each run: the owner's launcher put up an
  "application error" of its own every time a package came or went (three dialogs in the day's runs). "WoW Shots"
  stays installed beside his game; `KEEP=0` removes it.

## 2026-11-16 — "The player slides, he does not walk": the feet measured, and put on the ground

- The owner: "اللاعب بيتزحلق مش بيمشي". Side views added to the review (`tools/feel_review.gd`: walk, jog and
  run from 4.5 m to the side, four pictures each) show the legs moving; a still cannot show a slide. So it was
  measured: `tools/foot_slide.gd` (headless) animates the soldier at a speed and reads how fast the planted foot
  goes back under the body (it should be the body's speed).
- **Before** (the blend of two clips by the speed, each at its own rate, the clips' speeds from their root
  travel): the planted foot at 1.38 m/s went 1.50, at 1.60 went 1.99 (+24 %), at 3.27 went 3.89 (+19 %), at 4.82
  went 4.00 (-17 %). Two causes:
  - blended clips whose steps are not in time with each other do not travel at the blend of their speeds;
  - on this body each clip's foot goes faster than the clip's root travel says: walk 1.75 m/s against 1.35, run
    4.24 against 2.88, sprint 6.67 against 5.84 (measured one clip at a time: +30 %, +47 %, +14 %). With the
    root's figures every clip was played too fast for the ground: the body skated.
- **Now** (`SoldierModel.gait`, `SOLDIER_FEET`, `animate`): one clip at a time, sped up or slowed to the body's
  speed by its measured foot speed; the clip changes where the next would be as far off its own pace (walk to run
  at 2.7 m/s, run to sprint at 5.3), eased over a sixth of a second; the men's walk is the brisker clip
  (`m_walk_neutral_02`). The planted foot: 1.38 -> 1.37, 1.60 -> 1.61, 3.27 -> 3.35, 3.80 -> 3.79, 4.82 -> 4.80,
  5.60 -> 5.49 m/s: within 2 %.
- Not covered: women soldiers and the townspeople (their own clips' root speeds, likely off the same way); the
  crouched walk; walking backwards and sideways (the legs' clips are forward ones).
- Also from the phone today (`--wow-hitch`, `--wow-perf-off=`, a Riyadh team match hosted on the phone): about
  18-20 frames a second, 33 ms of each frame in the game's own scripts; with the detailed soldier model off
  (`nimr`) 26-28 and almost no long frames; without bots' thinking or without animations no better. The soldier
  model drawn for every player is what holds a match back on his phone: next.
- Evidence: unit `302 tests, 0 failed assertions` (the gait's tests rewritten for one clip at a time); the phone
  ran the review with it, 0 engine errors.

## 2026-11-16 — A match on the owner's phone: 18 -> 23-24 frames a second (far soldiers posed less)

- The detailed soldier (NIMR) is posed each frame by copying 52 bones from the animated skeleton (`RigCopy`), for
  every soldier in sight; 30 of them are fingers. Now: past 8 m a soldier's fingers keep their last pose; past 22 m
  the body is posed every other frame, each body its own turn (`FINGERS_WITHIN`, `EVERY_OTHER_FROM`; the eye's
  place looked up once a frame for all copies).
- Measured on the phone (`--wow-hitch=40`, a Riyadh team match hosted on it, the whole 40 s):
  before 18.0 and 18.7 frames a second (two runs, with the animations or the bots' thinking switched off, which
  changed nothing); with the detailed soldier off altogether 26.4; **now 24.3 and 23.1** (two runs). Most of what
  the detailed soldier cost is back, with him still drawn.
- Still 31-32 ms of each frame in the game's scripts, and most frames over 40 ms: the next places to look are
  the rest of a soldier's per-frame work (`NetPlayer`'s drawing: the weapon, the kit, the checks every frame) and
  the HUD.
- Evidence: unit `302 tests, 0 failed assertions`; the foot measure unchanged (3.27 -> 3.30 m/s).

## 2026-11-16 — Where a frame goes on the owner's phone (measured part by part)

- `FrameCost` (core/frame_cost.gd): each per-frame script (`_process` of the players, the range, the HUD's parts,
  the townspeople, the effects...), the skeleton modifiers and the bone copy add their time under a name;
  `tools/hitch_log.gd` turns it on and prints it every ten seconds. Off, it is a call and a clock read a node.
- A Riyadh team match hosted on the phone, 25 frames a second, 39.8 ms a frame:
  - the game's scripts, all of them: about 5.5 ms (the players' drawing 3.2 for 8 in sight, the townspeople 0.55,
    the range 0.45, the HUD 0.4, the bone copy 0.3 since the step above, the rest under 0.15 each);
  - the server's own ticks (the phone is the host here): 170 ms a second, about 6.8 ms a frame;
  - drawing, the CPU's side: 9.7 ms;
  - the rest, some 18 ms: not in any script. The engine's own work on the animated skeletons and the graphics
    chip's time are in it and are not told apart by these counters.
- So the scripts are not what holds the phone at 25: the next measurements are the graphics chip's side (the
  same match with the shadows off, at a smaller picture, with fewer soldiers in sight) one at a time.
- Seen in the same report: the townspeople's models move with a sudden longer step in 15.8 % of their walking
  frames (the players' and bots': 0.9 %): they are stepped every other tick and not smoothed on a host. A judder
  in every street scene: to fix.
- Evidence: unit `302 tests, 0 failed assertions`.

## 2026-11-16 — The townspeople no longer jerk along the street

- On a host (a match played on the device) the range steps the townspeople every other tick; `Townsfolk` drew
  each between its last two steps by one tick's share, so a body covered its way in one tick and stood still the
  next. It now measures how many ticks lie between its steps and draws by the share of that (`_tick_gap`).
- Measured on the phone (`--wow-hitch=40`, Riyadh): the townspeople's sudden longer steps 15.8 % of their walking
  frames -> **0.2 %** (the players' and bots' 0.9 %).
- Evidence: unit `302 tests, 0 failed assertions`.

## 2026-11-16 — The graphics chip's side on the owner's phone, one switch at a time (nothing kept)

- The same Riyadh match (`--wow-hitch=40`, the 20-30 s window, one run each: a run's own spread is about 1.5):
  nothing off 25.2 frames a second; the shadows off 26.5; the picture three quarters as wide and high (`scale`,
  44 % fewer pixels) 29.3; grass and street clutter off 23.4.
- So: the shadows and the grass are not what holds it; pixels are a part (+4 for nearly half of them gone, at a
  visibly coarser picture), not the whole. No single switch gives the phone its 30: at "low" it draws what it
  can, 23 to 26 with eight soldiers in sight. Nothing changed for this.
- What is left to try is fewer things drawn (the far houses' detail, the soldiers' kit at a distance) and the
  server's share when the phone hosts (7 ms of each 40): as steps of their own, measured the same way.

## 2026-11-16 — The crouched walk's feet on the ground; the townspeople's measured

- `tools/foot_slide.gd -- crouch`: crouched, the soldier's planted foot went a quarter faster than the body (1.0
  -> 1.25 m/s, 1.5 -> 1.88). `SOLDIER_CROUCH_FEET` (1.25) corrects the crouched walk's pace: 1.0 -> 1.00, 1.5 ->
  1.50, 1.9 -> 1.89 m/s (at 2.2 the clip is at its fastest: 2.06).
- `-- civilian`: a townsman's planted foot at 1.0 m/s goes 0.92, at 1.2 goes 1.14, at 1.4 goes 1.32, fleeing at
  3.4 goes 3.57: within 8 % on their own body (the clips were made for it), left as it is.
- Not measured yet: walking backwards and sideways (the legs play the forward clips), and women soldiers.
- Evidence: unit `302 tests, 0 failed assertions`.

## 2026-11-16 — Today's build on the owner's phone

- `--export-debug "Android Phone"` (1 min 42 s): 577.6 MB. Installed over his game (`adb install -r`, the launcher
  in front, not the game): `lastUpdateTime` Nov 8 -> Nov 16 13:50; his `settings.cfg` the same before and after
  (MD5 124d6ac0...), a copy kept in the session's scratch folder. "WoW Shots", the picture build, is beside it.
- What he can now judge himself, playing: the feet (walk, jog, sprint, crouched), the third person's framing and
  lean, the jump's pose, the sight at the hip and aimed, the writing on the right, the shade, Tripoli and Algiers
  white with their doors and sea, Baghdad's river, the townspeople's walk, and a match's frame rate.

## 2026-11-16 — Tripoli's sea to the horizon (seen on the phone)

- The sea ended at the district's box: a blue corner in a desert. Now each side of the sea's shape that lies
  along the district's edge is carried 2.5 km out, rising to 6 m so the desert drawn round the district does not
  show through it far off (`CityMap._water`, `SEA_OUT`); and the importer carries the coast's two ends straight
  to the nearest edge (`sea_polygons`: closed from the last point inside the box, the sea stopped short of the
  edge and nothing of it lay along it). Tripoli and Beirut imported again: their buildings and streets the same.
- `tripoli8/city_air.png` / `tripoli12/city_air.png`: the white town on a sea that reaches the horizon, the lake
  by the castle. The sea opens out from the corner as a wedge between two straight desert shores: the coast past
  the box is not in the district's data.
- Evidence: city suite on Tripoli `33 checks, 0 failed`, on Beirut `29 checks, 0 failed`.

## 2026-11-16 — A jump with its moments (seen from the side on the phone)

- `NetPlayer.jump_tuck(vy)`: the knees are drawn up most over the top of the jump (`JUMP_TUCK` 0.5 of the crouch)
  and a fifth of that leaving the ground or coming down fast (`JUMP_LONG_AT` 4.5 m/s); the body tips forward
  going up and back coming down (`JUMP_PITCH`). It was one pose for the whole time in the air.
- The review takes five side pictures through a jump from a jog: `review_jump2_side_jump_2.png` (the top, 0.54 m
  up: knees up, the feet clear of the ground and its shadow under them), `..._4.png` (coming down at 2.4 m/s: the
  legs longer, the body tipped back).
- Still a posed jump, not a jump's own clip: no arms' swing, no push-off crouch before leaving the ground.
- Evidence: unit `303 tests, 0 failed assertions` (1 new).

## 2026-11-16 — Arches across the lanes of the Maghrebi towns (not pictured yet)

- `CityMap._alley_arches`: where two houses of two floors or more face each other 1.4 to 4.6 m apart, an arch is
  thrown from wall to wall (a flat-topped slab with a round underside, springing at 2.5 m, 0.55 m thick), no
  nearer than 9 m to the next: the bracing arches of the old towns of Tripoli and Algiers, where the lanes were
  bare gaps between white boxes. Drawn only (it springs above a jumping head; shots pass through it).
- Evidence: city suite on Tripoli `34 checks, 0 failed` (406 arches, each over open ground), on Algiers
  `34 checks, 0 failed` (315) (1 new check each).
- Not seen yet: the owner was using his phone (WhatsApp in front), so no picture was taken. Their number and
  look are to be judged from the first picture.

## 2026-11-16 — The lanes' arches seen on the phone (two faults found on the way)

- The first pictures showed no arch at all. Two causes: (1) the mesh, the whole town's arches in one, had a
  visibility range of 160 m, which is taken from the mesh's middle: hidden everywhere but by the middle of the
  town (removed; 25 thousand triangles); (2) `_quad_facing` makes a face seen from the side away from the one
  asked for: the arches and the parapets' coping (never seen in a picture since it was added) now ask for the
  other side. The coping shows as a band on the wall tops in `tripoli13/arch_2.png`.
- `tools/city_showcase.gd` pictures the three nearest arches from 5 m down their lanes.
  `docs/shots/phone/tripoli13/arch_1.png`: a round arch from wall to wall over a lane a metre and a half wide,
  the sky above it and the lane going on under it.
- To judge next: how many there are (406 in Tripoli), and the same white as the walls (in shade it reads grey).
- Evidence: city suite on Tripoli `34 checks, 0 failed`, on Algiers `34 checks, 0 failed`.

## 2026-11-16 — Horns on the roofs' corners, and the coping seen (phone)

- Maghrebi houses near the fighting: a small horn (0.5 m) on each square outer corner of the roof's wall, as the
  old whitewashed houses have; with the coping (drawn since the step above) the roofs' line against the sky is no
  longer a row of bare box tops. Drawn only, on the wall's top.
- `tools/city_showcase.gd`: a look up at the roofs from each arch's spot.
  `docs/shots/phone/tripoli14/roofline_0.png`: the lighter band of the coping along both roof edges and a horn on
  each corner. Small from the street: a detail, not a new shape for the house.
- Evidence: city suite on Tripoli `34 checks, 0 failed`, on Algiers `34 checks, 0 failed`.

## 2026-11-16 — A black ball at the muzzle after every shot, on the phone (gone); the reload brought into view

- Seen in the review's pictures from the phone: after each shot a black ball stood at the muzzle for a second and
  a half; aimed, it covered the lower half of the sight's picture (`review_reload3_fp_fire.png`). It is the
  first-person muzzle smoke (grey on the Mac): unlit it was black still; with it off on phones the sight is clear
  (`review_nosmoke_fp_fire.png`). Off on phones (`Viewmodel`); why it is black there is not known.
- The reload: the rifle is canted a little more and held higher and further from the eye (`ReloadAnim.TILT`
  -0.55/0.16 -> -0.62/0.18, `TILT_SHIFT` (-0.08, 0.15, -0.04) -> (-0.1, 0.2, -0.1)): on the wide phone screen the
  magwell sat at the bottom edge and the hand's work with the magazine went on under it.
  `review_reload3_fp_reload_1.png`: the left hand below the magwell in view. The right forearm takes more of the
  screen than before (a first try, nearer the eye, had it fill a third): to judge by the owner.
- Evidence: unit `303 tests, 0 failed assertions`.

## 2026-11-16 — Third person: the whole soldier in the picture (phone)

- In the phone's pictures the soldier was cut at the hips, the legs under the screen's edge and the weapon bar
  (its wide screen's view is only some 47 degrees tall; the note on `TPP_OFFSET` claimed the whole body showed).
  `TPP_OFFSET` (0.7, 0.35, 3.4) -> (0.75, 0.28, 4.0), and the view a tenth wider in third person (`TPP_FOV`).
- `review_nosmoke_tp_stand.png` / `review_tpp3_tp_stand.png`: head to boots with the shadow on the ground, left of
  the crosshair. `review_tpp3_tp_crouch.png`: the crouched soldier whole. Crouched, the head is hidden behind the
  pack from behind (the crouch clip's hunch): to look at next.
- Evidence: unit `303 tests, 0 failed assertions`.

## 2026-11-16 — The crouch with the rifle down: the back straighter (side pictures from the phone)

- The crouch clips hunch the back right over; the straightening (`CROUCH_UPRIGHT`, the head up) was given only
  with the rifle raised. It is given with the rifle down too (`CROUCH_UPRIGHT_LOW` 1.0).
- The review takes two side pictures of the crouch: `review_crouch3_side_crouch_still.png` (at 0.75 of it) and
  `review_crouch4_side_crouch_walk.png` (all of it, walking): the back at a lean, the head up, the rifle ahead.
- From behind in third person the head is still hidden by the pack (the camera is only a little above the eyes):
  not changed by this.
- Evidence: unit `303 tests, 0 failed assertions`.

## 2026-11-16 — The muzzle smoke on the phone: a second try, not kept

- Tried: the first-person muzzle smoke unlit and off the weapon's light layer on phones
  (`review_smoke2_fp_fire.png`): a black ball still. Put back as it was: off on phones. Not the lighting and not
  the layer; the particles' own colours (the ramp) are the next thing to look at.

## 2026-11-16 — Whitewashed walls with a surface: coats, worn patches, streaks (phone)

- On the phone Tripoli's walls were one flat white, bare untextured boxes. Two causes: the whitewash kept only a
  faint relief of the plaster; and the wall shader's wear noise (`wear_tex`) was given only to materials with
  bricks under the plaster, so on every other wall it was black: the streaks under the ledges, which read it, had
  never shown in most cities, nor would the new coats.
- `building.gdshader`: the lime wash brushed on in coats (lighter and greyer over a few metres) and worn thin in
  patches where the plaster shows through, warmer. `MapKit.building`: the wear noise on every wall material.
- `tripoli14/street_dense_0.png` before, `tripoli15/street_dense_0.png` after (taken with the patches at 0.6;
  kept at 0.42, a little fainter than pictured): patched, streaked old walls. Riyadh checked after the change
  (`riyadh2/street_dense_0.png`): its mud walls as before, nothing odd from the streaks now showing.
- Not pictured after: the other fourteen districts, where the streaks under ledges now show for the first time.
- Evidence: unit `303 tests, 0 failed assertions`.

## 2026-11-16 — Cairo and Baghdad looked at after the wall change; the phone updated

- `cairo3/street_dense_0.png`, `baghdad3/street_dense_0.png` (phone): Cairo's plaster with its bricks showing,
  Baghdad's yellow brick lane: nothing spoilt by the streaks now showing on every wall. Twelve districts not
  looked at since.

## 2026-11-16 — Baghdad's and Damascus's bays worked (not yet seen face-on)

- `_mashrabiya`: the bay's front was one dark panel on a plain box. Now three shuttered lights between mullions
  with rails, a slatted apron under them, a fascia over them, and two brackets under the bay.
- Evidence: city suite on Baghdad `33 checks, 0 failed`. The phone's pictures of Baghdad (`baghdad4`) look along
  the lanes and show the bays from the side and from under, as before: the new fronts are **not confirmed by a
  picture**. Next: a picture standing across the lane from a bay.

## 2026-11-16 — A bay's new front seen on the phone

- `CityMap.bays` records where the bays stand; `tools/city_showcase.gd` pictures the two nearest from across
  their lanes. `baghdad4/bay_0.png`: a bay from under and in front, in the lane's shade: the slatted apron, the
  lights over it (cut by the picture's top), the brackets under. Drawn as meant; dark in the shade.
- Evidence: city suite on Baghdad `33 checks, 0 failed`.

## 2026-11-17 — The shade's fill on phones a little stronger (not pictured: the phone is unplugged)

- `TimeOfDay.SHADE_ENERGY` 0.8 -> 1.0: in yesterday's phone pictures a brick lane (Baghdad, `baghdad4/bay_0.png`)
  and a mud wall out of the sun (Riyadh, `riyadh2/street_dense_0.png`) were still near black, the bays and doors
  in them lost; the white walls in shade were right.
- Evidence: unit `303 tests, 0 failed assertions`. **Not seen**: the phone was not connected (no device in
  `adb devices`); Baghdad and Tripoli are to be pictured with it as soon as it is, and the value judged then
  (white walls in shade may now be too light).
- The Mac's load average was over 400 for a while this morning (the suites gave no result then); run again calm.

## 2026-11-17 — Stepping backwards: the feet measured

- `tools/foot_slide.gd -- backward` (the legs' clip played backwards, as `NetPlayer` sets it): the planted foot
  travels under the body at 0.99 m/s for 1.0, 1.37 for 1.38, 1.99 for 2.0, 3.10 for 3.0: within 1 % at a walk
  and a jog, 3 % faster. Yesterday this was said from reading the code only; now measured. Nothing changed.
- Sideways the legs turn to the way gone and play the forward clips (measured before); the turn itself is not
  measured.

## 2026-11-17 — Unreal rules: the reload's steps and the jump's tuck (ported with their tests)

- `Wow::Reload` (WowView.h/.cpp): the phases of the tactical and the empty reload, the pose at any moment (the
  cant, where the left hand is, the magazine's drop, the charging handle) and the sounds' moments: the Godot
  game's `ReloadAnim`, with yesterday's cant. `Wow::Jump::TuckAt`: `NetPlayer.jump_tuck`.
- `tools/reload_fixture.gd` writes 82 moments of the two reloads (poses, sounds, the jump's tuck) from the Godot
  game to `unreal/RulesTests/data/reload_poses.tsv`; the Unreal test checks every one against it.
- Evidence: `sh unreal/RulesTests/run.sh`: `247 tests, 22433 checks, 0 failed` three ways (g++, clang++, ASan +
  UBSan) and `unity build: clean` (2 new tests). Not built in Unreal itself (no engine on this Mac).
- The phone is still unplugged: yesterday's shade change and the bays in the sun are not pictured.

## 2026-11-17 — The townspeople's share of a server's tick: 3.4 -> 0.3 ms (measured on the Mac)

- A phone that hosts its match runs the server too (170 ms of ticks a second, measured there yesterday). The
  cost probe on a headless Riyadh team match on the Mac: of the range's tick, the townspeople took 3.41 ms,
  more than the sixteen soldiers' bots (2.43) and bodies (1.35) together.
- Cause: every step each walker asked whether the short way to the point after next was clear of buildings (to
  cut the corner), walking that whole stretch every half metre, wherever on the street they were. The answer is
  used only within 1.6 m of the corner: asked only there now (the same rule, `Townsfolk._walk`).
- After: townspeople 0.27 ms a tick; the range's own tick 3.88 -> 2.04 ms a step (two runs, the machine not
  idle: load about 10).
- Evidence: unit `303 tests, 0 failed assertions`; city suite Riyadh `38 checks, 0 failed`, Damascus
  `34 checks, 0 failed` (where the corner rule came from); net `102 checks, 0 failed`.
- Not measured on the phone (unplugged): what this gives a hosted match's frame rate there.

## 2026-11-17 — A muzzle smoke for phones made another way (written and unit-tested; not seen yet)

- The particles' smoke is black on the owner's phone lit or unlit, on or off the weapon's layer: what is left is
  the particles' own colours. So phones get the smoke without them: one plain puff a shot (four at most), each a
  quad with its own material, its grey and its fade set on the material; it drifts on and up from the muzzle,
  swells and is gone in 0.9 s (`Viewmodel._muzzle_puff`, `puff_look`). `--wow-puffs` tries it on any machine.
- Evidence: unit `304 tests, 0 failed assertions` (1 new: the puff starts unseen, shows, swells, is gone).
  **Not seen on the phone** (unplugged): whether it is grey there, and whether it hides the sight's picture, are
  to be judged from the first pictures; if it is wrong it goes off again before the owner's build.

## 2026-11-17 — Every suite run after two days of look and feel changes

- On a calm machine, at `7b9a8e9`: unit `304 tests, 0 failed assertions`; net `102 checks, 0 failed`; bad line
  `29 checks, 0 failed`; match `36 checks, 0 failed`; operations `61 checks, 0 failed`; bots `28 checks, 0 failed`;
  story `24 checks, 0 failed`; cities, all sixteen `490 checks, 0 failed`; Unreal rules `247 tests, 22433 checks,
  0 failed` (run at `4b2996f`, nothing of theirs changed since).
- The phone has not been on USB since yesterday evening: the puffs, the shade and the hosted match's frame rate
  wait for it.

## 2026-11-21 — Crouched from behind: the head over the pack (measured; not pictured: the phone is unplugged)

- In the phone's third person pictures (Nov 16) the crouched soldier's head was hidden behind the pack. Measured
  headless now (`tools/tpp_crouch_probe.gd`: the head and the pack's triangles after 1.5 s of each pose, and
  whether the lines from the camera to the head's middle and its chin cross the pack). Before:
  - still crouch: back 17 degrees over the hips, crown 1.19 m, the second pack's top 1.17 m: the chin hidden;
  - **crouch walk: back 40 degrees, its upper piece curled 57 degrees, crown 1.10 m under the pack's top at
    1.25 m**: the head hidden from any camera height (even 1.5 m higher), a pack walking on legs.
- `SoldierModel.crouch_walk_upright`: walking crouched the back is straightened 0.5 rad more than the still
  crouch's (`CROUCH_WALK_UPRIGHT`, not in a slide): back 21 degrees (its pieces 26, 0, 28 against 29, 18, 57),
  crown 1.31 m, 0.13 m over the second pack.
- `NetPlayer.tpp_lift`: crouched, the third person camera 0.18 m higher (`TPP_CROUCH_LIFT`; in the wall check
  too). After: with the first and second packs the head and the face seen in every pose (still, walking,
  aimed); with the third, the biggest, the helmet seen and the face just under the pack's top.
- Unreal: `Wow::Crouch::WalkUprightAt`, `TppLiftAt` (WowView) with their test.
- Evidence: unit `305 tests, 0 failed assertions` (1 new); Unreal rules `248 tests, 22439 checks, 0 failed`
  three ways and `unity build: clean`; net `102 checks, 0 failed` twice (two runs before that, the machine
  loaded, failed 1 and 3 timing checks, the passenger and the rewind; the committed code passed then too).
- **Not seen**: the phone is still not connected (`adb devices` empty). To picture: the review's
  `tp_crouch` and a crouched walk from behind; the back's new line from the side.

## 2026-11-21 — Sprinting, the rifle back in view (measured on the phone's screen size; not pictured)

- In the phone's pictures (`review_smoke2_fp_run.png`) a sprint showed only the sight's ring at the bottom
  middle, the rest of the rifle under the screen's edge and the weapon bar: nothing in the hands.
- `tools/feel_review.gd` headless (`--headless --resolution 2460x1080`, the owner's phone's screen; a third
  part `fp` for the first person only) takes no pictures; it prints for each first person moment the share of
  the rifle's points on the screen and above the weapon bar's band (the bottom 13 %), the screen box they take,
  and where the muzzle, the foregrip and the left hand's target fall. It agrees with the phone's picture:
  sprinting **20 to 37 % on the screen, 0 to 1 % above the band** (box from y 0.83 down), at the hip 74 % / 64 %.
- `Viewmodel.SPRINT_OFFSET` (0.05, -0.06, 0.05) -> (0.04, 0.02, 0.0), `SPRINT_ROT` (-0.35, 0.75, 0.35) ->
  (-0.12, 0.85, 0.45): carried across the body, canted and turned in, the muzzle a little down, not dropped
  under the screen. After, at four moments through the sprint's steps: **75 to 78 % on the screen, 58 to 66 %
  above the band** (box from y 0.62).
- Found, not changed: at the hip the left hand's place (the vertical foregrip) is at (0.61, 1.06) of the
  screen, just under its bottom edge, and aimed at (0.38, 1.16): why the hands do not show at the hip on the
  phone (Nov 16: "the hands are still mostly behind the weapon bar"). Raising or pitching the rifle hardly moves
  it (1.10 to 1.08 for three tries). The ways left: the hand forward onto the handguard, or a wider view for
  the weapon (`NetPlayer.VIEWMODEL_FOV` 64), which also changes the sight's picture tuned on Nov 16. **To be
  done with the phone's pictures**, not blind.
- Evidence: unit `305 tests, 0 failed assertions`.
- **Not seen** on the phone (unplugged): the sprint's new pose is measured, not pictured.
- Note: headless the window is square (1280 x 1280) whatever `--resolution` says; the tool now sets the phone's
  screen itself (1639 x 720 seen, the same 2.28 shape). The first person's heights above do not change with
  the shape (the weapon is drawn at a fixed upright view, `viewmodel_squeeze`); measured again at the phone's
  shape: sprinting 76 to 80 % on the screen, 59 to 62 % above the band.
- Third person at the phone's shape (`BODY` lines): standing, head at 0.57 and feet at 0.93 of the screen's
  height (the phone's picture: about the same); running, jumping, crouched, prone and reloading all within the
  screen, the feet in the weapon bar's band standing (as PUBG's weapon slots over the legs). Aimed, the camera
  goes to the eyes (first person), as before.

## 2026-11-21 — The open houses' doors as doors, not sheets (not pictured: the phone is unplugged)

- In the phone's pictures (`riyadh2/house_door.png`, `house_inside.png`) the leaf of every house that can be
  entered was one flat dark face standing in the room, beside a framed doorway; the shut doors on the other
  houses already had planks, battens and a ring.
- `CityMap._door_slab` (used by `_door_leaf` and the forts' gates, `_door_leaf_at`): the leaf 5 cm thick with
  its top and free edge, upright planks with dark seams on both faces, two cross battens on the back, an iron
  ring on the front; and the town's dress on the front, which now faces across the doorway (seen from the
  street): **Najdi** towns two painted bands of diamonds (red, indigo, ochre on white), as the old painted doors
  of Najd; **Maghreb** towns (Tripoli, Algiers) the leaf painted with its frame's colour and studded with iron
  round its edge and across the middle.
- Cost: Tripoli's buildings (208 open houses) 1,435 -> 1,463 thousand triangles, the same 449 surfaces (no
  draw call more): `--wow-scene-cost` headless, before and after.
- Evidence: unit `305 tests, 0 failed assertions`; city suite Riyadh `38 checks, 0 failed`, Tripoli
  `34 checks, 0 failed` (the doorways still clear, a player walks in).
- **Not seen**: to picture `house_door` in Riyadh and Tripoli (`tools/city_showcase.gd`) when the phone is
  back.

## 2026-11-21 — The left hand on the handguard, in sight at the hip (measured; not pictured)

- The owner's first point (Nov 16), "the way the weapon is held": the hands did not show at the hip on the
  phone. Measured (`tools/feel_review.gd` headless, the hand bones read after the arms' IK): the left wrist held
  the vertical foregrip's foot, 18.6 cm under the eye and 38 cm ahead, at 1.12 of the screen's height: always
  under its bottom edge (aimed 1.16).
- `Viewmodel._build_rifle`: the carbine's left hand palm up under the handguard just ahead of the foregrip
  (`FORE_UNDER` 0.1, `FORE_RIGHT` 0.012, `FORE_AHEAD` 0.03 from the barrel's line and the foregrip's front),
  the fingers round its right side (the marksman rifle's hand turn); the shoulders leaned into the gun as the
  long guns' (`CARBINE_LEAN` 0.2 m): with less the arm fell 4 to 8 cm short and the hand was slid back down.
- After, the left wrist on its place (0.000 m) in every pose: held at 0.89 of the screen's height (was 1.12),
  aimed 0.95, sprinting 0.88 to 0.92, the fingers above it; the reload still takes it to the magazine.
- Fingers in the metal checked: of the hand's 21 joints, 15 were inside the handguard's section (6.8 cm across)
  at the first place tried, 2 now (the index finger's tip at the square section's lower right corner, where a
  round handguard's surface is).
- The lean moves the elbows: at the hip and aimed both stay under the screen; in the reload the right elbow
  comes up from 2.36 to 1.35 of the screen's height (still under it; the right wrist on the grip as before).
- Evidence: unit `305 tests, 0 failed assertions`.
- **Not seen**: the phone is at the owner's home (he said to go on without it). To picture first when it is
  back: `fp_hold`, `fp_aim`, `fp_run`, `fp_reload_*`; the hand's look (its turn, the fingers round the side)
  and whether the weapon bar (bottom middle, about x 0.37 to 0.60) hides part of it.

## 2026-11-21 — Mosques' walls with arched windows, a portal and cresting (not pictured)

- In the phone's pictures Riyadh's mosque (`riyadh2/mosque.png`) and Cairo's by al-Hussein
  (`cairo3/street_0_hussein_mosque.png`) were high bare walls with a row of a house's small windows along their
  foot: a mosque's facade was drawn as one floor the whole wall's height.
- `CityMap._mosque_wall` (every mosque but the great ones, which have their own builder): tall pointed-arch
  windows every 3.4 m (1 m wide, the sill at 1.4 m, as tall as the wall allows), each in a recessed arched
  panel with a stone surround, a sill and a grille; on the longest wall a tall arched portal (2.1 m) with a
  double door; a cornice under the top; cresting along it: stepped merlons, or the Najdi triangles in Najdi
  towns. The trim's stone by town (`MOSQUE_TRIM`). The arch is two-centred (`pointed_arch`, apex 1.27 times
  the half span). Drawn only: the walls' collision is as before.
- Cost: Baghdad (15 mosques) 1,341 -> 1,366 thousand triangles, the same 529 surfaces. Cairo built as a client
  headless without an error.
- Evidence: unit `306 tests, 0 failed assertions` (1 new: the arch); city suite Riyadh `38 checks, 0 failed`,
  Cairo `30`, Damascus `34`, Baghdad `33`, all `0 failed` (the suite builds as a server: no facades; the client
  build above draws them).
- **Not seen**: to picture `mosque` and `street_0_*` in Riyadh, Cairo and Damascus when the phone is back
  (Damascus's striped walls now carry the windows over their bands).
- After today's steps (at `978f286`): net `102 checks, 0 failed` twice in a row; a run before them, the
  machine's load at 28, failed 4 timing checks (the rewind, the passenger, getting out), as this morning. The
  net suite's timing checks fail under load: a known weakness of the suite, to be made steadier.

## 2026-11-22 — Every wall lit from the side it is seen from (the town's normals were inside out; not pictured)

- **Found while adding to the minarets.** Godot shows a triangle a, b, c from the side away from
  (b - a) x (c - a): its own PlaneMesh, BoxMesh and CylinderMesh are all wound so (`tools/normals_probe.gd`
  checks them first). `CityMap._quad` and `_tri` set the normal the other way, along the cross product. So
  every wall drawn by `_extrude` (every building), every round wall (minarets, towers), every dome and cone
  was **lit as if it faced inwards**: a wall turned to the sun took no sunlight (only the sky's), a wall turned
  away from it took the sun where it was not in shadow, as on a phone at low quality. The building shader
  uses the normal as given (`building.gdshader`), so this was real. It fits what the phone showed: in
  `cairo3/mosque_0_air.png` every wall is the same flat brown whatever its side, the roofs (whose normals
  were set by hand, up) bright.
- **Fixed** (`scenes/maps/city_map.gd`):
  - `_quad` and `_tri`: the normal on the seen side. `quad_seen` gives a quad's seen side from both of its
    triangles, so a quad with two corners in one (a fan's piece, a cone's tip) has a normal too (it had
    none: zero).
  - `_quad_facing` uses `quad_seen`. Its Nov 16 note (that it makes a face seen from away from `want`) was
    wrong: that day the arches' mesh was also hidden by its visibility range, and the doors' frames asking for
    their own side were seen right. The coping's face, underside and top and the lanes' arches' sides,
    underside and top ask for their own sides again.
  - `_ring_cap(up)` was drawn upside down: a minaret's balcony floor seen from above was its underside a
    quarter metre lower. `_flat(up)` the same: a one-storey open house's roof was seen only from inside it.
  - The roof horns were seen from inside (their note had the rule the other way).
  - `_opening_at` turns itself to face `out` whichever way `dir` runs: the great mosques' transept arch
    (7 m by 13 m) was seen only from inside the transept.
  - **Water**: the triangles were wound to be seen from below, so the rippling shader, drawing one side,
    showed nothing from above. That was the phone's missing sea of Nov 16, put down then to the shader ("why
    the shader draws nothing there is not found"). Phones keep the plain still water for now (it is drawn
    from both sides); the shader can be tried on the phone again. The sea's run-out to the horizon drew each
    triangle both ways round: now once, from above.
  - `_obox` (the Najdi beam ends and rain spouts): five faces, the back against the wall left out. In Riyadh
    that back was 126 thousand triangles never seen: the district's wall-detail mesh 1,529,767 ->
    1,403,483 triangles.
- **Measured** with `tools/normals_probe.gd` on a client build of each district: riyadh, jeddah, cairo,
  damascus, dubai, abudhabi, baghdad, tripoli, algiers, beirut, khartoum and amman: **NORMALS OK** (no
  one-sided triangle with its normal away from its seen side). Before: Riyadh 83,492 wall triangles, 7,572
  level ones and the open houses' 836 floors the other way; Tripoli 3,396 after the first fix.
  Faces by a wall seen from inside the building: Riyadh 126,777 -> 2,435 (566,178 from the street),
  Tripoli 5,464 (752,235). What is left looks like footprints overlapping in the map data; not chased.
- New unit test `test_faces_are_lit_on_the_side_they_are_seen_from`: walls and roof, a narrowing round wall,
  a cone, a dome, discs and floors up and down, an opening either way along its wall, `_quad_facing`, a
  fan's piece. Run against the old `city_map.gd` it fails 11 of them; with the fix all pass.
- Evidence: unit `307 tests, 0 failed assertions`; city suite Riyadh `38 checks, 0 failed`, Cairo `30`,
  Tripoli `34`, Baghdad `33`, Damascus `34`, Algiers `34`, Jeddah `29`, all `0 failed`.
- **Not seen, and the largest change in the look for a while**: walls turned to the sun now take it, walls
  away from it are in shade, domes and minarets are shaded round, sand settles on faces drawn by `_quad` that
  look up (parapet tops). The shade's fill (Nov 17) was tuned while every wall had only the sky's light: to
  judge on the phone whether the sunny walls are now too bright or the contrast right. Also to picture: the
  balconies of minarets, Tripoli's coping and arches, an open house's roof from above, and the sea.

## 2026-11-22 — Each town's minaret in its own tradition (not pictured)

- In the phone's pictures every town's minaret was the same round shaft with one balcony and a cone
  (`baghdad4/mosque.png`, `tripoli15/mosque.png`). `CityMap._minaret` (every mosque but the great ones,
  which have their own) now draws, by `minaret_kind(city, style)`:
  - **najdi** (Riyadh): a square mud-brick tower narrowing from 2.8 m a side to 1.9, slits up it, a row of
    triangles under a band, the toothed top (68 triangles).
  - **mamluk** (Cairo, Khartoum): a square foot with its band, an eight-sided shaft with pointed windows, a
    corbelled balcony, a round shaft, a second balcony, a pavilion of eight posts round a dark core, the
    bulb and finial (588).
  - **levant** (Damascus, Amman, Beirut): a square shaft with pointed slits, a balcony under a wooden hood,
    an eight-sided lantern with pointed openings, a lip and a lead cone (184).
  - **maghrebi** (Algiers): a broad square tower (3.4 m a side) with blind arches and small windows, a band
    of green tiles, stepped merlons, a square lantern with arched openings, a small dome and the three gilt
    balls of the jamour (420).
  - **ottoman** (Tripoli's old town and Jeddah): an eight-sided foot and its chamfer, the slender shaft, two
    balconies and a tall lead cone (296).
  - **baghdadi**: a round brick shaft with two bands of turquoise tiles, a balcony, a tiled upper shaft and a
    tiled bulb (524).
  - **round** (the Gulf's): as before, with its balcony now corbelled out from the shaft (300; the old one
    was 204).
  - The square and eight-sided shafts are turned square to the mosque's walls at their corner
    (`minaret_phase`). Every balcony (`_minaret_balcony`) is corbelled out in two steps where the muqarnas
    are. `_ring_wall` and `_ring_cap` take a turn, a number of sides and a colour.
- New unit test `test_each_towns_minaret`: which town gets which kind, and for each kind rays from all
  round (12 directions, every 2 m up) and from above meet a face turned towards them and lit on that side,
  within 2.7 m of the axis, its top between the shaft's top and 6.5 m over it, under 800 triangles.
- Client builds of Riyadh, Cairo, Damascus, Algiers, Tripoli, Baghdad, Dubai and Jeddah: no error, and
  `tools/normals_probe.gd` NORMALS OK. The mosques' mesh in Riyadh 82,741 -> 82,333 triangles, in Cairo
  91,812 -> 96,648.
- Evidence: unit `308 tests, 0 failed assertions`.
- **Not seen**: to picture the minarets in Riyadh, Cairo, Damascus, Algiers, Tripoli and Baghdad (the
  `mosque` shot and a view from the air).

## 2026-11-22 — Round things lit round; a fort tower's top; the bounce light; the hip tried (not kept)

- **Smooth round surfaces.** With the light now from the right side, a dome or round minaret of 16 flat faces
  would read as 16 boards. `_ring_wall(..., smooth)` gives each corner the normal straight out from the axis,
  tilted with the taper (`ring_profile_normal`, `_ring_wall_n`); `_revolve` (bulbs, the small domes, the
  jamour's balls) averages the two sides meeting at each point of its outline, a point on the axis straight up
  or down; `_dome` is now a `_revolve` of a quarter circle with the sphere's own normals. Smooth: the domes,
  their drums, the round minarets and round balconies, the great mosques' round minaret, the forts' round
  towers. Squares and octagons stay flat. The same triangles as before (Riyadh's mosques 82,333, Cairo's
  96,648: unchanged).
- **A fort's round tower's top** was wound to be seen from below: from a roof or the air the tower was open.
  Now seen from above (collision unchanged, the same faces).
- **The bounce light now does its job.** `TimeOfDay.set_bounce` is a weak warm light from low on the side away
  from the sun, put in for the walls in shade ("nearly black"). With the walls' normals the other way it lit
  the walls towards the sun instead; since this morning's fix it lights the shaded walls, as written.
- **Tried and not kept: the right hand in sight at the hip.** At the hip the grip is about 7 cm in front of the
  eye, so the right hand is drawn far under the screen's bottom (y 2.65 of its height; Call of Duty Mobile and
  PUBG show it at the bottom right). Moved out and turned in (`HIP_OFFSET` z -0.3 and -0.42, `HIP_ROT` y 0.3
  and 0.35), the hand came to y 1.30 and 1.02, but the left hand could no longer reach the handguard and was
  slid 0.17 and 0.33 m back along the rifle, the two hands together. Left as it was (measured with
  `tools/feel_review.gd` headless at 2460x1080). The reload on the same screen: 95 to 97 % of the rifle on the
  screen, 94 to 96 % above the weapon bar's band.
- New unit test `test_round_things_lit_round`: a round wall's corners share one normal straight out from the
  axis, a dome's points are lit from its middle, a round tower's top is seen from above.
- Evidence: unit `309 tests, 0 failed assertions`; `tools/normals_probe.gd` NORMALS OK on riyadh, cairo,
  damascus, algiers, tripoli, baghdad, dubai, jeddah, abudhabi; city suite Riyadh `38 checks, 0 failed`, Cairo
  `30 checks, 0 failed`.

## 2026-11-22 — Seen from above and from outside: the Masmak's walls, the great mosques' spires, windows inside the neighbours

- New `tools/from_above_probe.gd`: rays straight down every 1.5 m over a district's fighting area (240 m
  square); the first face each meets should be seen from above (one seen only from below is a hole from the
  air and the roofs). A slab's top and its underside at one height count as its top.
- First run: Riyadh 92 rays of 25,921 (72 of them a slab's top and underside at one height, the probe's
  own fault, fixed), Damascus 11, Abu Dhabi, Algiers and Khartoum 1 each, the rest 0 (Jeddah, Tripoli, Cairo,
  Dubai, Baghdad, Beirut, Amman, Deira, Riyadh Olaya, Jeddah Hamra, Cairo downtown).
- **The walled fort (Riyadh's Masmak, `_walled_fort`)**: its walls were wound along the footprint, so the
  outer face was seen from inside the fort (from the street the inner face showed, a wall's thickness, 1.6 m,
  further in, and the batter was lost), and the wall's top from below (open from the air and the towers).
  Each face now asks for its side (`_quad_facing`): out from the fort's middle, in, up, the gate's lintel
  down, the gate's cut ends along the wall. Riyadh from above: 20 -> 0; its walls' faces seen from the street
  566,178 -> 566,190 (the 12 outer-face triangles).
- **The great mosques** (Damascus's Umayyad): the square minarets' spires and the round minaret's cone were
  seen from inside (now `_tri_facing` out, and a smooth `_ring_wall` cone); the treasury's drum (2.8 m) was open
  round its narrower dome (2.2 m) from above (now a cap). Damascus from above 11 -> 2.
- `_mashrabiya`'s top and bottom are turned by the side each is seen from, whichever way `dir` runs.
- Left: Damascus 2 rays at one wooden piece 1.5 m by 0.45 m at 4.6 m over a lane (not found which builder),
  and single rays in Abu Dhabi, Algiers and Khartoum (an open house's or fort's floor under its roof's stair
  opening, a prop).
- New unit test `test_a_walled_fort_seen_from_outside_and_above`: 44 rays from outside and above meet faces
  turned to them. Against the previous `city_map.gd` 39 of the 44 met a face turned away.
- **Windows, bays and beam ends inside the house next door.** A wall was left bare only when the point 1.2 m
  out from its middle was in another building, so a wall half against a neighbour had its windows, mashrabiyas
  and Najdi beam ends all along it: inside the neighbour, and a bay standing up through a lower neighbour's
  roof. Now each window or bay is left out where another building stands 0.6 m out from it higher than its
  foot (`beside_height`), each Najdi vent, beam end and spout likewise. Faces by a wall seen from inside
  another building: Cairo 20,275 -> 13,414, Damascus 7,482 -> 6,080, Riyadh 2,423 -> 2,184. Riyadh's
  wall-detail mesh 1,403,483 -> 1,390,798 triangles. What is left is mostly bays over lanes under a metre
  wide, where the probe's step reaches the house across.
- Evidence: unit `310 tests, 0 failed assertions`; city suite (at the fort fix) Riyadh `38 checks, 0 failed`,
  Damascus `34`, Abu Dhabi `31`, all `0 failed`; `tools/normals_probe.gd` NORMALS OK on cairo, damascus,
  tripoli, baghdad, algiers, riyadh, jeddah, abudhabi.

## 2026-11-22 — Riyadh's and old Jeddah's mosques flat-roofed, with square windows (not pictured)

- Every mosque had a dome on a drum over its middle, and since Nov 21 tall pointed-arch windows and an arched
  portal. Najd's mud-brick mosques (Riyadh's) and old Jeddah's are flat-roofed with no dome and no arches:
  their minaret alone stands over the roof. `FLAT_MOSQUES` (najdi, hijazi): no dome; along the walls small
  square windows in wooden frames every 2.6 m, in Najdi towns a row of three triangular vents high over each,
  and a plain wooden double door (1.8 by 2.6 m) for the portal; the cornice and the cresting (Najdi
  triangles) stay. Cairo, Damascus, Baghdad, the Maghreb and the Gulf keep their domes and arches.
- Riyadh's mosques' mesh 82,333 -> 81,625 triangles, its wall-detail mesh 1,390,798 -> 1,379,812.
- New unit test `test_flat_roofed_mosques`: nothing over the middle of a Najdi or Hijazi mosque's roof, a dome
  over Cairo's.
- Evidence: unit `311 tests, 0 failed assertions`; Riyadh and Jeddah client builds: `tools/normals_probe.gd`
  NORMALS OK, `tools/from_above_probe.gd` 0 of 25,921 rays each.

## 2026-11-22 — No one goes into the mosques: put down in the street outside (server rule, ported)

- The owner (Nov 22): "المساجد دي ممنوع الدخول فيها" (no one is allowed into these mosques). Their walls were
  already solid with no gate (the doors and portals are drawn only), but nothing kept anyone off them: the
  roof of the house next door is a jump away (players walk up to roofs and vault parapets: the CITY suite),
  Riyadh's and old Jeddah's mosques are flat-roofed since this morning, and a parachute comes down anywhere,
  a great mosque's open courtyard too.
  Measured (a building touching a mosque in the fighting area with its roof no more than 1 m under the
  mosque's): Riyadh 1 of 1, Deira 1 of 3, Baghdad 1 of 2, Tripoli 1 of 6, Algiers 1 of 2, Beirut 1 of 4.
- `CityMap.out_of_mosque(at)`: someone standing on a mosque (its roof, its dome, a great mosque's courtyard)
  is put down in the street outside its nearest wall, `MOSQUE_OUT` 1.2 m out (or 2.4, 3.6 m: a parked car or
  a lamp by the wall), where a body fits (`_room_for_body`: no building, car, prop), not in the water nor on
  another mosque, inside the fighting area when found inside it; failing all of them the nearest street
  point. `CityMap.mosque_exits` (static) gives the exits nearest first, never inside the footprint nor nearer
  than 1.2 m to any of its walls (an L-shaped mosque's other arm, the wall round its inner corner: found by
  the Unreal test). `in_no_combat` now checks each mosque's bounds first.
- Server (`Range._keep_out`, was `_out_of_the_water`, every 6 ticks): for anyone alive, on the ground and not
  in a car, the water first, then the mosques; the player is told (`mosque_closed`, an RPC to a remote one):
  "المساجد ممنوع الدخول فيها: رجعناك للشارع." under the place title. Bots are moved too, not told.
- Beirut's Zawiya Ibn 'Arraq (a Mamluk zawiya, a small mosque) was in the data as a house: now a mosque
  (`data/maps/beirut.json`, and `tools/maps/import_city.py`'s `KNOWN_MOSQUES`, which `kind_of` now reads
  too, so a new import keeps it).
- Unreal: `Rules/WowMosque.{h,cpp}` (`Wow::Mosque::Exits`, `OutOfMosque` with the level's own "a body fits"
  and street points), `RulesTests/mosque_tests.cpp` (3 tests). String `range.mosque_closed` through
  `unreal/Tools/make_data.py` (which also brought in `range.weak_line`, missing since f9baf72).
- Tests: unit `test_put_down_outside_a_mosque` (the exits of a hall and an L, either winding; a Riyadh
  mosque's roof to the street; each of Riyadh's 3 mosques, the 2 outside the fighting area too, puts one down
  by its own wall). City suite `_off_the_mosques`: a real body on every mosque of the fighting area (a point
  of its footprint inside the area: Riyadh's great mosque stands across its edge) and in each great mosque's
  courtyard there, put down and simulated half a second: on the ground, in no building, mosque or water,
  where it was put. The CP suite (server and client over ENet, Riyadh): the client's player put on a mosque's
  roof 9.3 m up is put down in the street (0.1 m up), the client sees itself there and gets the message.
- Found by the tests on the way: Cairo's great mosque lies outside its fighting area, so every exit was
  refused as outside the area and the fallback street point was 220 m off: the area now binds the exits only
  for someone found inside it (a parachute may come down outside).
- Not done: churches and other places of worship (`worship`, Beirut 11) keep their old rule (closed walls, no
  one put off their roofs); the remains of the al-Sayyida mosque in Algiers (an excavation under a canopy) are
  left as they are.
- Evidence: unit `312 tests, 0 failed assertions`; city suite on all 16 districts `0 failed` (Riyadh 40,
  Jeddah 31, Cairo 30, Damascus 36, Dubai 40, Abu Dhabi 33, Al-Olaya 27, Al-Hamra 17, Downtown Cairo 27, Amman
  33, Deira 29, Baghdad 35, Tripoli 36, Algiers 36, Beirut 31, Khartoum 29 checks; the mosques of 10 of them
  in their fighting areas, every one put down 1.2 m from its wall); CP `15 checks, 0 failed`; net `102`, story
  `24`, operation `61`, match `36`, all `0 failed`; Unreal rules `251 tests, 22467 checks, 0 failed` with g++,
  clang++ and ASan + UBSan, the unity build clean; `make_data.py --check` up to date. Not pictured.

## 2026-11-23 — The real city round each district, from OpenStreetMap (not pictured)

The owner, Nov 22: "كمل تطوير في الجرافك". Every district stood alone in a flat desert to the horizon (his
phone, Riyadh, Nov 17: a lane ending in sand), where the real city goes on for kilometres.
- `tools/maps/skyline.py` (no download: the owner's Geofabrik extracts in `~/Downloads/مجلد بلا عنوان ٢`): for
  each district a 50 m grid 1.5 km out past its edge, each square with the share of its ground under OSM's
  buildings and their mean height (their own `height` or `building:levels`, else the city's `SURROUND_LEVELS`
  floors), and every building of 30 m or more within 12 km (OSM's 3D parts in place of their outline), with
  its names. Where OSM has the land but not its buildings (round old Riyadh and old Jeddah it maps the streets
  and the residential areas, few houses) a square in a residential, commercial, retail or industrial landuse
  area takes that land's usual share (`FILL`, 0.3 to 0.42) and the city's floors: Riyadh 130 squares built
  on before, 1231 now (1101 from landuse), old Jeddah 171 → 1420, Cairo 1117 → 5590, Al-Hamra 491 → 3679.
  Two passes over each file (the nodes near the districts and the ways; then the far nodes of the tall
  buildings and of the landuse areas). Writes `data/maps/<key>_skyline.json` (50 to 570 KB each; sent to
  the phones by the export's `data/maps/*.json`, left out of `export_cities.sh`'s district list).
- `CityMap._skyline` (client only): a block per built square (as much of it as the buildings cover, its middle
  a little off the square's, as tall as they stand there on average, by floors), the tall buildings within
  2.6 km on their own footprints at their own heights (Riyadh-Olaya: Al Faisaliyah, Olaya Towers 1 and 2;
  Amman: the InterContinental; Dubai: Dubai Creek Tower), nothing within 12 m of the district's own buildings.
  Walls tinted by the style's modern-city colours with rows of windows (a 32-pixel window texture, a floor by
  a bay a tile), flat roofs, no shadows, no collision. In 8 meshes by the way they lie from the middle (two or
  three in a view). The ground round the district is asphalt now where a city stands round it.
- Measured (headless client builds): blocks / tall / triangles. Riyadh 1164 / 1 / 11.7 k, Al-Olaya 3595 / 14 /
  36.2 k, Jeddah 1327 / 0 / 13.3 k, Al-Hamra 3578 / 3 / 35.9 k, Cairo 5388 / 24 / 54.4 k, Downtown Cairo 4543 /
  81 / 47.4 k, Khartoum 2502 / 13 / 25.3 k, Tripoli 1677 / 82 / 19.3 k, Algiers 1489 / 34 / 15.4 k, Dubai 3288 /
  242 / 37.5 k, Deira 2496 / 180 / 28.6 k, Abu Dhabi 1219 / 737 / 20.7 k, Baghdad 1711 / 234 / 24.6 k, Amman 4079
  / 4 / 40.9 k, Beirut 2595 / 125 / 28.2 k, Damascus 2705 / 11 / 27.3 k; 7 or 8 meshes each.
- Known, the next step: the camera's view distance is the graphics tier's (`Quality.TIERS` far: 260 m Low, 400 m
  Medium, 600 m High, 700 m Highest), so from the district's middle little of this is in reach: it is seen
  from near the district's edges, out to that distance. The tall buildings past 2.6 km (Burj Khalifa 9 km from
  Deira, Kingdom Centre from Al-Olaya) are in the data, not drawn yet; the fog (a fifth left at 1 km, 4% at 2 km)
  is as thick 300 m up as at the ground, so a tower's top 2 km off is as hidden as its foot.
- Tests: unit `test_the_city_round_the_district` (every district has its file with its credits; Amman's built:
  every face lit on its seen side, none over the district's own buildings, its tall buildings by name, under 60
  thousand triangles in at most 8 meshes; a dedicated server draws none of it). `tools/normals_probe.gd` on
  Amman, Beirut, Damascus, Baghdad, Riyadh, Cairo, Dubai, Al-Hamra: `NORMALS OK`.
- Evidence: unit `313 tests, 0 failed assertions`; city suite Riyadh `40 checks, 0 failed`. Not pictured
  (headless only; no phone).
- Data: OpenStreetMap contributors, ODbL 1.0 (in each file's `credits`, as the districts').

## 2026-11-23 — Seen to the horizon: the district's far side and the city round it past the view distance, towers out of the haze, far towers (not pictured)

The step after the city round each district (06847e9): with the graphics tier's view distance as the camera's far
plane (Low 260 m, Medium 400 m, High 600 m, Highest 700 m) the city round it was out of reach from most of the
district, and from the middle of a 900 m district its own far side was sky.
- A city's camera now sees `CityMap.SKY_SEEN` (3.6 km; `fit_view`, from `Range._apply_graphics` after
  `Quality.apply`), and the tier's distance is how far the district's own buildings are drawn in full: their chunk
  meshes and facades end there (`visibility_range_end`, `set_view`), and past it each building is a **proxy**
  (`_proxies`): its footprint 0.25 m in, its height, its wall texture's mean colour (`WALL_MEANS`, measured from the
  diffuse maps) times its material's tint and its own, the style's windows painted on; a mosque's minaret and dome
  and a great mosque's three minarets as eight-sided prisms. Each proxy is drawn only past the distance to the point
  Godot measures its chunk mesh's range to (the middle of that mesh's bounds, in its UV2 and colour alpha;
  `skyline.gdshader` collapses it nearer), so one ends where the other begins. The flat things on the ground
  (streets, pavements, lines: 300 meshes in Riyadh, with no range of their own) are drawn to twice the distance past
  their edge; the ground round a district with its city round it reaches 4.2 km.
- Shaders (`scenes/maps/skyline.gdshaderinc`, `skyline.gdshader`, `skyline_haze.gdshaderinc`, `skyline_tall.gdshader`,
  `skyline_far.gdshader`) in place of the standard material and window texture: windows by bays and floors, blended to
  their share of the wall where they are finer than a pixel (no shimmer), a quarter of them lit at night
  (`set_night`). The blocks and proxies in the scene's fog (as the district's own buildings: a proxy takes over at the
  same haze). The tall buildings in their own haze, the fog's colour and density with the sun's glow (`set_haze`),
  thinning with height (`sky_thinning`, half by 104 m: 0.91 of it at 30 m up, 0.43 at 300 m, 0.18 at 828 m), so a
  tower's top 2 km off is no longer as hidden as its foot (Godot's fog is as thick 300 m up as at the ground).
- The far towers (past 2.6 km, to the data's 12 km): the 300 standing highest in the view (at least 0.012 rad), drawn
  from the ground, pulled in on the line from the view to 3.35-3.55 km, as much smaller (where they stand and how big
  they look are the same), in their real haze (`skyline_far.gdshader`). Pulled in, they stand metres apart in depth,
  under what the depth buffer tells apart 3 km off (about 15 m with the near plane at 3 cm): drawn with the
  transparent things in the mesh's order, farthest first, tested against all else's depth, writing none.
  Deira: 300, Burj Khalifa (828 m, 9 km) among them.
- The blocks' colours, picked as sRGB, are now made linear and dimmed (`SKY_ALBEDO` 0.8): the standard material had
  read them as linear, paler than the district's own walls (their scanned textures' means 0.17 to 0.49).
- The shader warm-up camera behind the loading screen and the mission brief's camera see as far in a city.
- Measured (headless client builds): proxies / far towers / triangles of all of it (city round, proxies, far) / ms
  to build both. Riyadh 300 / 11 / 18.5 k / 175, Al-Olaya 540 / 28 / 45.7 k / 486, Jeddah 257 / 7 / 17.0 k / 150,
  Al-Hamra 124 / 9 / 39.1 k / 388, Cairo 1557 / 89 / 94.3 k / 655, Downtown Cairo 489 / 48 / 58.6 k / 419, Khartoum
  955 / 14 / 37.5 k / 261, Tripoli 1707 / 12 / 47.6 k / 330, Algiers 1689 / 11 / 53.8 k / 384, Dubai 369 / 300 / 51.1 k
  / 404, Deira 771 / 300 / 48.0 k / 380, Abu Dhabi 259 / 300 / 30.6 k / 527, Baghdad 1249 / 300 / 59.9 k / 455, Amman
  1223 / 15 / 62.2 k / 706, Beirut 339 / 78 / 36.7 k / 321, Damascus 1130 / 26 / 56.8 k / 402 (on the Mac; a phone
  builds slower, behind the loading screen).
- Not measured: the frame cost on a phone (more is drawn past the old far plane: the proxies, the city round, the
  flat things to twice the distance). `Settings.perf_off` "skyline" turns all of it off and gives the camera back
  the tier's distance, to measure it on a device. The shaders are checked by Godot's own compiler headless (their
  uniforms listed; an error fails); how they draw under gl_compatibility on a GPU is not seen. The haze's height
  (`HAZE_HEIGHT` 150 m) is a choice, not measured air.
- Tests: unit `test_the_city_round_the_district` (now over every sky mesh, indexed: no face turned, none over the
  district's own buildings; Deira's far towers: 300, the highest 828 m, the furthest 11.2 km, never culled for their
  real place, in the far shader; the haze's thinning; the three shaders compile) and
  `test_proxies_past_the_detail_distance` (Riyadh: 300 proxies for its 297 buildings and their minarets; each switched
  where its chunk's mesh is measured from, 0 of 1741 corners not; each within its building's bounds; Medium's 400 m:
  the camera sees 3600 m, the district's own buildings and facades end at 400 m, the proxies begin there, its 300 flat
  things to 800 m and more past their edge; with no detail distance all back in full, no proxies).
  `tools/normals_probe.gd` Riyadh, Deira, Cairo, Amman: `NORMALS OK`.
- Evidence: unit `314 tests, 0 failed assertions`; city suite on all 16 districts `0 failed` (Riyadh 40, Jeddah 31,
  Cairo 30, Damascus 36, Dubai 40, Abu Dhabi 33, Al-Olaya 27, Al-Hamra 17, Downtown Cairo 27, Amman 33, Deira 29,
  Baghdad 35, Tripoli 36, Algiers 36, Beirut 31, Khartoum 29 checks); CP `15 checks, 0 failed`; story `24`, operation
  `61`, match `36`, all `0 failed`. NET `102 checks`: 0 failed in 4 of 6 runs, 1 failed in 2 ("a 10 m drop hurts by
  the landing's speed": the same 72.6 lost; the check already seen to fail under load on Nov 14, load average 11-13
  now). NET plays on the range map, which this step does not touch (every change is behind `map is CityMap`). Not
  pictured (headless only; no phone).
- Next: measure it on the owner's phone when he has it (`perf_off` "skyline" against it); the far towers' names
  (Burj Khalifa's parts in OSM carry none: the name is on its outline); build the proxies on worker threads if the
  phone's loading shows it.

## 2026-11-23 — The game speaks Arabic: Arabic first, the story's radio and the soldiers' shouts voiced (no recordings yet)

The owner, Nov 23: "الكلام بقا والصوت يكون عربي".
- **Text:** the game starts in Arabic whatever the device's language (`Settings.starting_language`): before, a first
  run took the device's (an English phone: English) and saved it, and the file kept it. English only when the
  player chooses it in the settings (`language_chosen`, saved); an old file's language not chosen starts in Arabic.
  All 788 strings have their Arabic (counted: none empty, none without Arabic letters; no English typed into a screen
  outside the translation found).
- **Spoken lines** (`core/voice_lines.gd`, `data/voice/voices.json`): every line the game speaks is Arabic whatever
  the text's language: each story mission's radio lines in its speaker's voice (Salem, Rashid, Hana, Yasser), the
  briefings in Captain Salem's, and four shouts in the fight in each of four soldiers' voices (new strings:
  `voice.reloading` أعبّي ذخيرة!, `voice.grenade` قنبلة!, `voice.hit` انصبت!, `voice.kill` طاح واحد!). 48 lines, 1653
  characters. Recordings at `assets/audio/voice/ar/<speaker>/<key>.wav`; a line with none is only written, as before.
  - The story's radio line (`StoryHud`) is said on a new **Radio** bus (`AudioSetup`: 320-3400 Hz, a little grit, into
    Voice), on screen as long as it is said; a new line cuts in on the last, as a radio does.
  - The shouts (`Range.shout`, `RangeFx.play_voice` on four voices of their own, so a burst of fire does not cut them
    off): one's own reload, one's own hit, an enemy down by one's hand, any frag thrown (by its thrower, heard by all
    from where it was thrown, through walls as the other sounds), the others' reloads as their hands show them. Each
    soldier in their own voice by their id, one shout every 3.5 s at most (a predicted throw and the server's copy
    are one shout). Client only, from what the client already sees: nothing new is sent.
  - `tools/audio/bake_voice.py`: the lines from the same files, spoken by the owner's text-to-speech service (the
    backend's: `WOW_TTS_PROVIDER` google or elevenlabs, `WOW_TTS_KEY`, from the environment), 16 kHz WAV, a file
    asked for again only when its text or voice changes (`data/voice/baked.json`). `--list` shows them and their cost
    (at most $0.05 at Google Chirp 3 HD's price, under its free million characters a month).
- **Not made: the recordings.** No voice service key is on this Mac. Looked for one to use without the owner's
  account and found none to ship: macOS's Arabic voice (Majed) is licensed for personal non-commercial use only;
  Piper's Arabic voice (ar_JO kareem) is fine-tuned from its English "lessac" voice, trained on the Blizzard 2013 data,
  licensed for research only with commercial voice products excluded, and its Arabic data's licence is not stated.
  Not checked: whether the owner's opening videos (assets/ui/intro, made by a video generator) have English talk in
  their sound (no speech recognition here; they are not listened to).
- Fixed on the way: the NET suite's 10 m drop check read the landing's speed once a frame, but `landed_at` lasts one
  physics step, so under load it read 0 and failed (2 of 6 runs this morning, also on Nov 14).
  `NetPlayer.last_landing` keeps it now; 3 runs since, 0 failed.
- Unreal: `Rules/WowSpeech.{h,cpp}` (`StartingLanguage`, `SoldierVoice`, `ShoutGap`), `RulesTests/speech_tests.cpp`
  (3 tests); the new strings through `unreal/Tools/make_data.py`.
- Tests: unit `test_arabic_first`; `test_voice_lines.gd` (every spoken line has its Arabic words and an Arabic voice,
  the three missions' lines and every shout in every soldier's voice; with a recording put in, Salem's line is said
  on the Radio bus and stays on screen as long, Rashid's with none only written, a shout heard from where it was
  shouted, one's own too, one with none not); `test_audio_buses` (the Radio bus). NET: with the shouts recorded (a
  silent stand-in), A's grenade is shouted once by A and heard by B in A's voice.
- Evidence: unit `317 tests, 0 failed assertions`; NET `103 checks, 0 failed` three times running; CP `15`, story
  `24`, operation `61`, match `36`, city Riyadh `40` checks, all `0 failed`; Unreal rules `254 tests, 22479 checks,
  0 failed` with g++, clang++ and ASan + UBSan, the unity build clean; `make_data.py --check` up to date. Nothing
  heard: no recording exists yet.
- The owner: a Google Cloud Text-to-Speech API key (or ElevenLabs, with a voice id per speaker in
  `data/voice/voices.json`), then `WOW_TTS_PROVIDER=google WOW_TTS_KEY=... python3 -I tools/audio/bake_voice.py` and
  an import makes every line. Or his own recordings, under the same file names.

## 2026-11-23 — Rain: wet streets, puddles ringed by the drops, lamplight streaks on a wet night (not pictured)

The owner, Nov 23: "كمل في تطوير كل حاجه شوفت جاتا ٦ نزلت عامله ازاي انا عاوز الجرافك زيها بل احسن". What the
coverage of Digital Foundry's review of GTA 6 praises (read, not seen): ray-traced light and reflections, neon and
street lights in wet asphalt and water, glossy car paint, a dense, convincing city with its people, weather and
materials together; on consoles at 1440p and 30 fps. Ray tracing is not in this renderer (gl_compatibility on this
Mac's GPU, and the phones); the Unreal Engine 5 client on the coming Mac is where Lumen's light and reflections
are. Here, the look of its wet city at night, by the means a phone has:
- **Two new times of day**, `rain` and `night_rain` (`TimeOfDay.NAMES`; the server chooses, `--wow-time=rain`, as
  any time, and tells the clients in its welcome: nothing new on the wire). Rain: Poly Haven's Overcast Soil sky
  (CC0), the sun a soft brightness behind the cloud (0.7 against noon's 1.55, its shadows at 30%), a grey haze
  (0.0042), a cool grey grade (`Grade` "rain"). The rainy night: Kloppenheim 07 (CC0, low cloud lit from under
  by a town), the night's lamps and windows lit (`TimeOfDay.is_night`), its shadows at 20%.
- **Wet surfaces** (the shaders' new project-wide globals `wet` and `rain`, `TimeOfDay.apply_weather`, back to
  dry when the range goes): the ground and streets (`ground.gdshader`) darker (0.58 of their colour) and
  smoother (0.38 of their roughness), the sand on them the least; **puddles** in their hollows and broad low
  patches, darker still and mirror-smooth (roughness 0.04, no bumps), with **rings** spreading where the drops
  fall (two layers, a drop in each 0.55 m square at its own time), within 22 m of the eye. The walls outside
  (`building.gdshader`) darker and glossier, their feet and ledges the most; the rooms inside dry. The city round
  the district too (its walls darker, its roofs shinier).
- **The rain falling** (`RainFx`, `rain.gdshader`): thin streaks, 700 to 2600 by the graphics tier, in a 36 x 22
  x 36 m box round the eye, anchored to the world and wrapped round the view, falling at 9.5 m/s, slanted by the
  wind; fewer under a covered street, none inside a room (the ambience's class of the spot). Its sound (a new
  loop, `tools/audio/make_ambience.py rain`: hiss, near drops' ticks, drips from the ledges) on the ambience bus,
  muffled indoors as the rest.
- **The lamps' light on a wet night's streets** (`CityMap.set_wet`, `wet_glow.gdshader`): under each lamp a
  streak on the street from its foot towards the eye, brightest where its reflection is (where the line from the
  eye to the lamp's mirror image meets the ground), wider the longer it is, fading by 95 m: the trick the city
  games use for a light in wet asphalt. Riyadh: 304 lamps. (This renderer reflects the sky only.)
- Not done: the bots do not yet see less in rain (nor at night: the test bed's sight is 75 m at any hour, the
  Unreal rules' `Ai::SightRangeFor` has both); the shop signs and lit windows do not throw streaks; no splashes
  of drops on the ground, no lightning, no wet cars or people.
- Tests: unit `test_rain.gd` (the two presets: raining, wet, a night or not, a weaker sun, faint shadows, a
  thicker grey haze; the globals project-wide; the four shaders compile; the drops by the tier, drawn wherever the
  eye is, their sound looping on the ambience, all in the open, none inside, some under a covered street; Riyadh's
  lamplight: none on a wet day, a streak under each of its lamps on a wet night, gone by day), the rain loop in
  `test_ambience_loops` and `test_loops_cover_the_whole_file`. CP suite (server and client over ENet) now under a
  rainy night: the client is told and has 1300 drops round its view and a streak under each of 304 lamps; the
  server draws none.
- Evidence: unit `320 tests, 0 failed assertions`; CP `16 checks, 0 failed` (under the rainy night); NET `103`,
  story `24`, operation `61`, match `36`, city Riyadh `40`, Cairo `30`, Dubai `40` checks, all `0 failed`; the seven
  changed or new shaders compile in Godot's own compiler (headless). Not pictured, not heard: how the rain, the
  puddles and the streaks look on a GPU and a phone, and what they cost there, is not measured (headless only; the
  phone is away). `--wow-time=rain` or `--wow-time=night_rain` on the server shows them.
- Next: the bots' sight at night and in rain (the Unreal rules' `Ai::SightRangeFor`, ported back); the shop signs'
  and windows' light in the wet streets; then the next of GTA 6's marks: glossy car paint, a living street (people
  and traffic), lit interiors.

## 2026-11-24 — On the owner's phone: today's build installed and opened (his request)

- The owner: "افتح اللعبه علي التلفون". The phone (TECNO KJ6, USB) was on its launcher, not in use. Its settings
  file backed up first (682 bytes, md5 def4ab0d...); the "Android Phone" preset exported (debug, 584 MB, 55 s) and
  installed over the build of Nov 16 (`adb install -r`); the settings file the same after (md5 checked). Opened
  through its launcher activity (`com.godot.game.GodotAppLauncher`: `GodotApp` is not exported, the shell may not
  start it). In front, its main menu in Arabic (a screenshot taken); no error in its log in the first 12 s.
- Found on the way: `data/voice/*.json` was not in the presets' include filter (non-resource files are only
  exported when listed), so `VoiceLines` would have had no speakers on a phone: added to every preset in this
  Mac's `export_presets.cfg` (not in git: it is ignored), and the list written in docs/BUILD_STORES.md.

## 2026-11-24 — "The game's level is still 5%": pictures from his phone, real barriers, no more arriving at a wall

The owner, after opening it on his phone: "مستوى العبه لسه ٥٪ وده اقل من الطبيعي". No screen of the game shows
a percentage (the loading screens' bars have none), so taken as his judgement of how far it is. With the phone
connected, pictures of what he sees instead of guesses (`tools/phone_shots.sh`'s app, "WoW Shots": its own
package and settings, his game untouched; the pictures in `docs/shots/phone/jeddah_nov24*`, not in git).
- First run: the install failed (two adb servers: "could not install *smartsocket* listener"), so the phone ran
  the shots app of Nov 16, set to Baghdad: those pictures are kept as `baghdad_build_nov16`. Each install is now
  checked by its `lastUpdateTime`. The shots app's start is `GodotAppLauncher` (Godot 4.7's template: `GodotApp`
  is not exported and the shell may not start it).
- Jeddah (Al-Balad) on his phone, today's build: loads and is shot in 65 to 80 s (no hang at loading). What looked
  most primitive: a life began facing a wall a metre off (the first thing seen); the cordons across the streets
  were 16-triangle blocks with painted bands; at Highest the game tells him it is slow.
- **Real barriers:** `tools/models/lite_mesh.gd` makes a light copy of a Poly Haven scan with Godot's own
  simplifier (the one behind its import LODs), its unused vertices dropped, LODs made again under it, the scan's
  own textures by their paths: Concrete Road Barrier 02, 23822 -> 1488 triangles; Concrete Road Barrier, 60928 ->
  952. The cordons (`_barriers`) and the squares' cover groups (`jersey`) are the scanned barrier now, laid by
  hand (each a little turned and off the line by its place); its shadow from Medium up.
- **Arriving facing the street:** `Range.open_facing`: after a spawn the view turns towards the map's middle in a
  team match (as before), and in any match in a city away from anything solid within 12 m in front: the open way
  nearest to it of 16 round about (the shooting range keeps its own: its targets stand close in front on purpose).
  `tools/city_showcase.gd` arrives as a player does (the game's own facing).
- Pictured on his phone (Low, as the shots app had dropped itself to): `docs/shots/jeddah_phone_before_after_nov24.png`
  (left before, right after): arriving at a wall -> down the street with its roshans; the painted blocks -> the
  scanned barriers. At Highest (his setting) the barriers' shadows show, and the game's own "slow" hint.
- Tests: unit `test_scanned_props.gd` (the light copies: at most 1500 triangles and under a fifteenth of the
  scan, as big, the scan's textures; Riyadh's cordon is scanned barriers, every street out of the area closed);
  CP: arrived, the view looks down an open way (18 m clear in Riyadh).
- Evidence: unit `322 tests, 0 failed assertions`; CP `17`, story `24`, NET `103`, operation `61`, match `36`, city
  Riyadh `40`, Jeddah `31` checks, all `0 failed`. His game updated on his phone (installed 10:27, his settings
  file the same before and after, md5 checked) and opened.
- Not done, and the honest size of "5%": the buildings are still extruded footprints with textured walls and
  boxed windows; the people, cars and props are few and simple next to GTA 6's; the lighting has no bounce or
  reflections but the sky's. The leap he wants is art (scanned and modelled buildings, streets, people) and the
  Unreal Engine 5 client's light, not more of this renderer's tricks.

## 2026-11-24 — Windows, doors and wooden bays: real wood, worn paint, glass with rooms and curtains (pictured on his phone)

The owner: "كمل تطوير لين توصلها للاحتراف". From the pictures of Jeddah on his phone at Highest (his setting):
the walls read well; the windows, doors, shutters and rawasheen were all one flat brown, the glass black.
- `scenes/maps/openings.gdshader` in place of the openings' flat material. Each part is marked by its vertex
  colour's alpha (`CityMap.PART_*`; the colour stays its stain or paint): **wood** (frames, mullions, doors,
  Najdi beams, Cairo's mashrabiyas, brown shutters and rawasheen) with the grain of Poly Haven's Old Planks 02 laid
  in world space, the grain measured against the planks' own mean (their smallest mipmap: against a fixed mean
  the phone, reading the texture in another colour space, made it bright orange), dulled and greyed as old wood;
  **painted wood** (green, teal, blue rawasheen and shutters, the Maghreb's doors and frames) worn through in
  patches to grey wood; **glass**: smooth (the sky in it), the room behind darker low down, and in ten windows of
  sixteen a curtain drawn to one side, its folds, cream, maroon, olive or grey-blue; anything else as it was
  (AC units, balconies, ledges, signs). Wet in the rain (darker, glossier).
- The glass on meshes of its own (one more per chunk), with UVs whose whole part is the window's number (0..15)
  and fraction the place across it; the rest of the facades without UVs. Measured: the facades are 4 million
  vertices in Jeddah, 13.5 million in Cairo, so UVs on all of them would have been some 100 MB more on a phone;
  the glass is 103 thousand and 239 thousand. (The window's number first rode in its colour's low bits, read
  right on the Mac and wrong on the phone: no curtain showed there.)
- Pictured on his phone (Highest): `docs/shots/jeddah_phone_openings_nov24.png` (left before, right after): the
  door, its frame and shutters planked and weathered, a curtain behind a window, the rawasheen worn wood.
- Found: the facades' size (above) is the next thing for the phones' frame rate and memory: unindexed triangles
  (three vertices each), Najdi beams and bays as boxes; to be cut down with the frame rate measured on his phone.
- Tests: unit `test_openings.gd` (Jeddah's openings in parts: wood, painted, glass; all the glass on meshes of
  its own with UVs and nothing else on them; its windows numbered 0..15).
- Evidence: unit `323 tests, 0 failed assertions`; city Jeddah `31`, Cairo `30`, Damascus `36`, CP `17` checks,
  all `0 failed`; `NORMALS OK` for the three; the shader compiles headless. His game updated on his phone (11:48,
  his settings the same, md5 checked) and opened.

## 2026-11-24 — The soldier moves as a soldier: a tactical walk and jog every way from motion capture, feet that keep to the ground (not pictured: the phone is not connected)

The owner: "كمل انا محتاج جرافك ورحكه خياليه" (I need fantastic graphics and movement). The armed soldier walked
as a townsman (Rocketbox's civilian walk with the rifle held on by IK); backwards, the walk played backwards;
sideways, the legs walked ahead turned to the side. Neither Quaternius library the owner downloaded has a rifle
walk, a sidestep or a backpedal (listed: 46 and 43 clips).
- **Motion capture**: 100STYLE (Ian Mason, CC BY 4.0, Zenodo 8127870; credited in CREDITS.md), its Swat and
  Crouched takes: minutes of one way of moving each, 60 fps. Only the 15 BVH files used and Frame_Cuts.csv were
  fetched out of the 1.5 GB zip (HTTP range requests on the zip's directory).
- `tools/animation/bvh_loops.py` finds in each take one gait cycle going straight the way wanted at an even
  pace whose last frame comes back to its first, turns it so the head looks ahead, takes the travel out of the
  hips and spreads the small mismatch at the seam over the cycle; a sidestep one way is mirrored for the other
  (the better of the take's two). `tools/animation/bake_bvh.gd` builds a skeleton from the take, poses the
  Rocketbox body like it (RigCopy), turns the cycle so its planted feet go straight ahead, back or to a side
  (they went 3 to 13 degrees off), puts the feet on the ground (the body was a metre up), plays each gait's
  clips in the same time (walk 1.1 s, jog 0.8 s) from the left foot's mid-stance, and records on each clip its
  feet's ground velocity and its upper body's turn and height. `tools/animation/style100.sh` runs it all.
- **In the game** (SoldierModel, armed men): a ready stance; a tactical walk and a tactical jog each a 2D
  blend of ahead, back, left and right (all advancing together, so a diagonal steps in step), weighted so the
  blended feet go the way the body goes; then the run and the sprint. `legs_for` (in place of StrafeLegs for
  soldiers): stepping slowly sideways or back, the clip of that way with the legs ahead; faster, the legs turn
  only as far as keeps the clip within 1.6 times its pace; past the jog, the run with the legs turned as
  before. Aiming or firing, the soldier keeps to the tactical jog up to its top pace instead of breaking into
  a run. The clips' upper body squared to the aim (the stance's chest was 38 degrees right of it: 65 % taken
  back, a rifleman's chest bladed over hips turned further; the head all the way), the rifle lowered with the
  shoulders. Lying, the old idle under the crawl.
- Measured (tools/animation/stance_probe.gd, on the soldier's body): the ready stance's knees bent 35 degrees
  (the old idle 12), the pelvis 5 cm lower, the left foot ahead; the tactical walk's knees 40 (36), the jog's
  54.
- **Found and fixed: the feet slid at a run.** tools/foot_slide.gd let the soldier's tree advance itself each
  frame as well as stepping it, so the feet it measured went 40 % faster than the clips played, and the
  soldier's clip paces (SOLDIER_FEET, Nov 16) were set from that: in the game the planted foot went back 29 %
  slower than the body (3.8 m/s run: 2.76). Measured again with the tree stepped only by the tool: walk 1.22,
  run 2.97, sprint 4.69 m/s (were 1.75, 4.24, 6.67), the crouch walk 0.88 of its root travel (1.25): the old
  walks' steps are brisker now, as fast as the ground goes under them.
- Feet now (tools/foot_slide.gd -- way=<deg>, planted foot back vs the body, sideways slip): ahead 0.80 →
  0.79, 1.60 → 1.59, 2.66 → 2.66, 3.80 → 3.76 (was 2.76); back 0.80 → 0.80, 1.60 → 1.59, 3.80 → 3.76; to
  the side 0.80 → 0.78 (slip 0.03), 1.12 → 1.09 (0.05); 45 degrees 2.2 → 2.19 (0.06); 135 1.6 → 1.52 (0.12).
  Still slipping: straight sideways past 2 m/s (the run with the legs turned 74 degrees, as before: 0.55 to
  0.9 m/s sideways), a sidestep clip at that pace would be a shuffle.
- Cost (tools/animation/gait_cost.gd: 20 soldiers walking, jogging and running every way, the trees'
  advance, Mac, nothing else running): all 4 m from the eye, 62.6 us a soldier a frame with the tactical
  clips, 63.5 with the old walks (the same: the lying idle first sat under the stance in a blend that played
  both clips every frame; it is the gait's point -1 now). Far soldiers (past 25 m) now advance their clips
  every other frame by both frames' time (as RigCopy already posed NIMR): spread 4 to 80 m, 37.8 us (the old
  walks with the same 34.6), against 63.5 before for everyone.
- Tests: unit `test_tactical_gait.gd` (each clip's feet go its way, the sets loop and take as long, the blend's
  shares send the feet the way asked at its pace, the legs ahead stepping back or slowly aside and turned when
  fast).
- Evidence (the final code): unit `326 tests, 0 failed assertions`; net `103`, movement `62`, match `36`, story
  `24`, op `61`, CP `17`, city Riyadh `40` checks, all `0 failed`. The crouch walk with the corrected pace:
  1.0 → 1.00, 1.5 → 1.46, past 1.6 held at 1.45 (its rate's limit, 2.2 times; it went 1.12 at the game's 1.6
  before).
- Not pictured: his phone is not connected (adb lists only an emulator on the Mac, not his phone; no windowed runs here). To picture next: a soldier
  stepping sideways and back in third person, and the ready stance, before/after (`tactical_on`).
- Next: pictures from the phone. (The crouched walk each way: 100STYLE's Crouched and OnToesCrouched takes
  were baked and probed, and are a hunched walk with the hips at standing height, 93 cm in the takes, the
  pelvis 0.84 m on the soldier, the knees 43 degrees: not the game's crouch, pelvis 0.42 to 0.49 m, knees
  112 to 129. Taken out again; the crouch keeps Quaternius's crouch walk ahead, the legs turned for the rest.)

## 2026-11-24 — The facades lighter: indexed, levels of detail for the far ones, no shadows from the glass (measured; not pictured)

For the "slow" hint at Highest on his phone. At the Highest tier the district's own buildings are drawn in full to
700 m: every window's frame, reveals, sill, shutters, the bays and the doors, thirty to forty triangles a window,
where a window is less than a pixel. `CityMap._facade_arrays` (worker threads):
- **Indexed**: the facades' quads were two triangles of three vertices each, every corner twice over; now shared
  (a third fewer vertices).
- **Levels of detail**: each chunk's facade mesh (over 512 triangles) gets Godot's own simplified levels
  (ImporterMesh.generate_lods, as an imported model's; faces more than 25 degrees apart keep their own normals),
  picked by the renderer by the tier's mesh_lod_threshold (1 pixel at the Highest). Empty levels left out.
- The glass and the lit windows' glow cast no shadows (flat on the walls, 3 to 5 cm out: every shadow cascade drew
  them again for nothing).
- Measured (`tools/facade_size_probe.gd`, buffers as the renderer keeps them uncompressed: position 12 B, normal 4,
  colour 4, UV 8, indices 2 or 4):

  | district | triangles | vertices before → now | buffers before → now (of them levels of detail) | coarsest levels | made in (Mac) |
  |---|---|---|---|---|---|
  | Jeddah | 1,338,486 | 4,015,458 → 2,634,984 | 76.6 → 66.3 MB (5.4) | 5 % of the triangles | 2.9 → 3.3 s |
  | Cairo | 4,527,312 | 13,581,936 → 8,929,379 | 259.1 → 242.5 MB (25.0) | 8 % | 10.9 → 12.7 s |
  | Damascus | 1,125,558 | 3,376,674 → 2,209,124 | 64.4 → 51.9 MB (2.7) | 9 % | 2.8 → 3.7 s |

  Indexed alone the buffers were 60.9, 217.5 and 49.2 MB; the levels' indices give some of that back for
  drawing far facades at a twentieth to a tenth of their triangles.
- Not known yet: whether the phone's renderer (Compatibility, GLES3) picks the levels (Godot's docs say mesh LOD
  "works with any node that draws 3D meshes" and name no renderer); to be measured on his phone at Highest, with
  the frame rate before and after.
- Tests: `test_openings.gd` reads the glass's triangles by their indices now.
- Evidence: unit `326 tests, 0 failed assertions`; `NORMALS OK` for Jeddah, Cairo and Damascus; city Jeddah `31`,
  Cairo `30`, Damascus `36`, CP `17` checks, all `0 failed`.

## 2026-11-24 — A film of the soldier moving, for his phone (made and run headless; not filmed yet)

`tools/move_showcase.gd` (`--wow-move-shots=<dir>[,old]`, through `tools/phone_shots.sh`): the local player in
third person, driven through standing, walking and aimed jogging ahead and back, then turned across the street
(so the sidesteps go along it, not into a wall: the first run walked left into a building) sidestepping, walking
and aimed jogging to each side, then running and sprinting; a camera of its own off his front-right quarter
follows him; about 12 frames a second at half the screen's size for a film, and per step what was played
(`MOVE` lines, now kept by phone_shots.sh). `,old` gives the walks before the tactical clips
(`SoldierModel.tactical_default`), for the film before and after.
- Run headless in the real game (Riyadh, no bots), the steps as played: walking ahead 1.56 m/s and back 1.49,
  the tactical jog's clips, the legs ahead; aimed ahead 2.40, the tactical jog; **sidestepping** (aimed and
  walking) 1.09 and 1.05 m/s, the sidestep clips, legs ahead; walking sideways (1.5 m/s) the legs turned 71
  and 72 degrees; aimed back at 2.34 m/s and running back the run played backwards (the backpedal clip's
  pace times 1.6 is 1.8 m/s: past it a backpedal would be a scramble); run 3.34, sprint 4.72. With `,old`:
  walking back the walk reversed, sidestepping the legs turned 74 degrees.
- Unit `326 tests, 0 failed assertions`.

## 2026-11-24 — Turning on the spot with steps (not pictured)

Standing, a soldier who turns first twists his chest; past 0.85 radians his legs come round after it
(NetPlayer, TurnTwist). They came round with the feet planted, as on a turntable. Now, with the tactical clips,
the sidestep of the way he turns plays for as long as the legs turn, at the pace the feet go round the body
(0.15 m from its middle, at most 1 m/s), so he steps round. Run in the game headless (`tools/move_showcase.gd`,
its "turn" step: a quarter turn standing): the gait went to the walk's level during the turn (at most 1.00) and
back to the stance, the legs ending 3 degrees off the facing. Also: the film's sidesteps go right first, down
the open street (left first, the soldier sometimes walked into what was behind him: 0.04 m/s).
- Evidence: unit `326 tests, 0 failed assertions`; net `103`, movement `62`, match `36` checks, all `0 failed`.

## 2026-11-24 — Shops shut by metal roller shutters (Poly Haven scans; not pictured)

The modern districts' ground-floor shops (Riyadh's Olaya, Jeddah's Hamra, Abu Dhabi: the gulf_modern style)
were all glass under a coloured band. Now 40 % of their bays in the fighting area are shut by a roller
shutter, as a street in a city at war has them: Poly Haven's Rollershutter Window 01 and Rollershutter Door
(MP, CC0), 552 triangles each with their 1k scanned textures, stretched to the bay (its width, the glass's
height), its slats 6 cm in front of the glass and its box over the bay; one model or the other by the bay.
Each file had a second copy with graffiti in English: that copy, its mesh and its texture were taken out of
the glTF. `tools/models/lite_mesh.gd` keeps a model already under its limit whole (it took the shutters to
half their triangles). Not pictured (no phone).
- Measured: Olaya, 95 shops shut, 107 signs, 15 multimeshes (by 50 m chunk, drawn to 160 m).
- Tests: `test_scanned_props.gd` (the shutters light, as big as `CityMap.SHUTTERS` says, with their clean
  texture; in Olaya more than 20 shut, all drawn).
- Evidence: unit `327 tests, 0 failed assertions`; city Riyadh Olaya `27 checks, 0 failed`.

## 2026-11-24 — A vegetable crate and a rusty bin by the walls; the credits keep their hand-kept parts (not pictured)

Two more of Poly Haven's scans in `CityMap.CLUTTER`: the orange plastic crate of a souq's greengrocer
(plastic_crate_02, Fabi_G) and a rusty metal bin with its lid off on the ground (metal_trash_can, GurJas
Studios; solid). The bin's file has a clean twin half a metre beside the rusty one: the twin is left out
(`CLUTTER_SKIP`) and the one kept centred over its spot (`MapKit.merged_mesh(..., centre)`: it stood 0.5 m off).
Looked at and not taken: Poly Haven's street lamps (a Victorian lantern, not a Gulf or Cairo street's), its gas
bottles (lettering and a logo on them) and its generator (a real maker's model number on it).
- Measured: Riyadh 27 crates and 11 bins; Cairo 76 and 76 (of 456 and 1514 things by the walls).
- `tools/assets/make_credits.py` (it writes CREDITS.md after every download) now has the cars' credit and
  100STYLE's: added to CREDITS.md by hand, both were dropped when the download wrote it again.
- Tests: `test_scanned_props.gd` (the bin one of the two, on the ground over its spot; the crate; both by the
  walls).
- Evidence: unit `328 tests, 0 failed assertions`; city Riyadh `40`, Cairo `30`, CP `17` checks, all `0 failed`.

## 2026-11-27 — The bots see as the Unreal rules say: less at night, crouched or prone, and in rain (headless; not pictured)

The "Next" of Nov 23's rain entry: the bots' sight at night and in rain, the Unreal rules' `Ai::SightRangeFor`
ported back. Until now a bot here saw anyone within 75 m in a 65-degree cone whatever the light, the stance or
the weather, while the Unreal rules (`unreal/Source/WorldOfWarriors/Rules/WowAi`, `WowWeather`) already had
night, stance, Tactical awareness and the air.
- **`core/ai_senses.gd` (`AiSenses`, engine-neutral):** the same numbers and steps as `Wow::Ai::Senses`,
  `Ai::SightRangeFor` and `Ai::CanSee`: 75 m by day; x0.45 at night and the cone x0.8; x0.7 against a crouched
  player, x0.45 against a prone one; the player's Tactical awareness (x1 at 5, down to x0.6); the air's share
  (never above clear air, a value that is no number changes nothing); no sight of the dead or of a player just
  back; the all-round notice within 7 m; someone already being fought kept in view out of the cone within half
  the range; then the line of sight.
- **Rain:** `AiSenses.rain_sight(rain, cfg)` = the rain part of `Weather::SightIn`: 1 dry, down to
  `BalanceConfig.weather_rain_sight` (0.65, the Unreal rules' `WeatherRainSight`) in the hardest rain. New in
  `data/export/balance.json` through `tools/export_neutral.gd`.
- **`BotBrain._perceive`** asks `AiSenses` for each enemy (stance from `NetPlayer.crouching` / `prone`; Tactical
  5, the range's players have no attributes yet). Its `SIGHT_RANGE`, `SIGHT_CONE` and `NOTICE_RANGE` are
  `AiSenses`' now. The server (`Range`, the bots' loop) gives every brain `night` and `sight_scale` each tick from
  its `time_of_day` (`TimeOfDay.is_night`, `rain_of`), so clients cannot change what a bot sees.
- What changes in play: by day a crouched player is seen from 52.5 m and a prone one from 33.75 m (75 m
  before, whatever the stance); at night a standing player from 33.75 m; in rain from 48.75 m; on a rainy night
  from 21.9 m. Hearing is as it was (the Unreal rules' `WeatherRainHearing` is not ported yet).
- Tests: unit `tests/unit/test_ai_senses.gd` (6 tests: the cases of `unreal/RulesTests/ai_tests.cpp`'s
  `ai_sight_ranges` and `ai_sees_only_in_cone_and_line`, the night cone, the rain's share and
  `weather_tests.cpp`'s sight cases, the times of day, BotBrain's constants); bots `tests/run_bot_tests.gd`
  (+2: on a rainy night the server tells the brain it is night and raining, by a dry day that it is neither).
- **Where it was run:** not on the owner's Mac. A Linux cloud workspace (2 CPUs), a clone of `unreal-prep` at
  4640582 with its LFS files, Godot 4.7.2 stable (official Linux build), `--headless --import` (151 s) then the
  suites. Nothing was seen on a screen or a phone.
- Evidence (this workspace): unit `334 tests, 0 failed assertions` (328 before, the same as Nov 24's on the
  Mac); bots `30 checks, 0 failed`; match `36 checks, 0 failed`; CP `17 checks, 0 failed`; operation
  `61 checks, 0 failed`; net `103 checks, 0 failed`.
- Known: story `24 checks, 1 failed` ("the player starts there") in this workspace, and the same on the
  untouched branch here (stashed and run: the same one check), so not from this change; on the Mac it was 24
  and 0 failed on Nov 24. Not yet traced (Linux headless against the Mac). The city, movement, domination,
  hardpoint, kill-confirmed, killcam, streak, fire-mode and bad-line suites were not run here.
- Not committed: the `.gd.uid` files Godot made here for ten older scripts that have none in git (the Mac has
  its own, uncommitted).
- For the owner: nothing to do. To see it: `-- --wow-host --wow-time=night_rain` with bots, crouch at 30 m.
- Next: the rain on the bots' hearing (`Weather::HearingIn`, `WeatherRainHearing` 0.6: shots and steps heard
  less far in rain); the story suite's one failing check on Linux traced; then, as Nov 23's list, the shop
  signs' and windows' light in the wet streets.

## 2026-11-27 — The bots hear footsteps, and rain covers them (the Unreal rules' hearing; headless, not pictured)

The "Next" of the entry above. The Unreal rules' `Weather::HearingIn` scales one thing, the footsteps' range
(`Brain::HearScale`), and the bots here did not hear footsteps at all (only shots within 45 m, a team's
report, and the all-round notice within 7 m with a clear line). So both halves are ported back.
- **`AiSenses.steps_heard_within`** (`Ai::StepsHeardWithin`, the same numbers): a sprint is heard from 15 m,
  a run or a walk from 6, crouched or prone from 2, nothing under 0.3 m/s or from the dead; the player's
  Tactical awareness as for sight. **`AiSenses.rain_hearing`** (`Weather::HearingIn`): 1 dry, down to
  `BalanceConfig.weather_rain_hearing` (0.6, `WeatherRainHearing`) in the hardest rain.
  `AiSenses.hears_steps`: within the range times that share (never above 1; no number: as when dry).
- **`BotBrain._perceive`**, as `Brain::Think`: with no enemy in sight, on patrol or searching, the first enemy
  whose steps are near enough is gone to (`last_known`, INVESTIGATE); behind a wall too. Blinded by a flash a
  bot still hears (before, the whole of perception stopped). The server gives each brain `hear_scale` every
  tick from its time of day, with the night and the air.
- What changes in play: sprinting past a bot within 15 m, out of its sight, now brings it to look (9 m in
  rain); walking within 6 m behind it too (3.6 m in rain); crouched, only within 2 m. Shots are heard as
  before (45 m, rain or not, as in the Unreal rules).
- Tests: unit `test_ai_senses.gd` (+2: the steps' ranges with `ai_tests.cpp`'s cases; the rain's share and
  `weather_tests.cpp`'s runner 12 m behind a wall, heard in the clear and not in rain); bots
  `run_bot_tests.gd` (+7: `hear_scale` from the server; with no line of sight at all, the brain goes to a
  sprinter 12 m off, not in rain, from 8 m in rain, to a walker 5 m off, not to someone crouched 5 m off nor
  to someone standing still 1 m off).
- Where it was run: the same Linux cloud workspace as the entry above (Godot 4.7.2 headless), not the Mac.
- Evidence: unit `336 tests, 0 failed assertions`; bots `37 checks, 0 failed`; match `36`, CP `17`,
  operation `61`, net `103`, domination `7`, hardpoint `8` checks, all `0 failed`.
- Known in this workspace, and the same on the untouched 4640582 here (checked out and run), so not from this
  work: story `24 checks, 1 failed` ("the player starts there"); kill confirmed stops at "the client sees the
  tag" (FAIL) and does not finish (killed after 200 s). Not traced yet. City, movement, killcam, streak,
  fire-mode and bad-line suites not run here.
- For the owner: nothing to do. To feel it: `-- --wow-host` with bots, sprint behind one inside 15 m.
- Next: the two suites that fail on Linux here traced (story's start place, kill confirmed's tag on the
  client): whether the game or the tests assume the Mac; then Nov 23's list (the shop signs' and windows'
  light in the wet streets needs a screen, so first what can be checked headless).

## 2026-11-27 — A story's player dealt a random place at the start of play (fixed); kill confirmed's test no longer needs a slow start (headless)

The two suites that failed in the Linux workspace on the untouched 4640582, traced. Both came from one thing:
there the client is in before play starts (on the Mac, after), so the start of play's dealing of places, and
what stands where in its first second, happen with the player already in.
- **Story, a defect of the game:** at the start of play (`Range`, "a new match and the start of play put
  everyone back at their team's end") every player is dealt one of the map's team points, not asked of
  `_team_spawn`, so `StoryDirector.spawn_for` was passed by: a player who had joined before play started was
  put 190 to 240 m from the mission's start (measured in three runs: 192.55, 237.82, 224.15 m; the test's
  "the player starts there", 7 runs of 7 failed). Now in a story the start of play asks `_team_spawn` (the
  checkpoint for the player's team, the landmark for the other), as joining and coming back already did.
  After: story `24 checks, 0 failed`, 3 runs of 3.
- **Kill confirmed, the test:** at the start of play a team stands at its end, two on one point where it
  has fewer points than members (town: bots -9 and -15 on the same point, a third 2.6 m off), so the foe the
  test fells drops the tag inside a teammate, who takes it back in the next step (`TAG_REACH` 1.4 m): the
  client never has it, and the test then read `server._pickups[tags[0]]`, a script error that left the run
  hanging (killed after 200 s). `tests/run_kc_tests.gd`: the foe is moved apart first (5 m at a time towards
  the player until no one living is within 8 m); a tag gone is a failed check, not a script error; the
  client's scoreboard is waited for by the game's clock (the table goes out every `ROSTER_EVERY` snapshots,
  2 s; the 30 frames waited were 0.2 s at this workspace's 145 frames a second). After: `9 checks, 0 failed`,
  4 runs of 4, in 11 s.
- Seen on the way, not changed: the dealing puts two players on one point when a team has more members than
  points (`pts[next[team] % pts.size()]`), so they start inside each other and a tag dropped there is denied
  at once. Spreading them needs a place known to be clear beside the point.
- Where it was run: the Linux cloud workspace (Godot 4.7.2 headless, 2 CPUs), not the Mac.
- Evidence, all the suites in this workspace now: unit `336 tests, 0 failed assertions`; story `24`, kill
  confirmed `9`, bots `37`, match `36`, CP `17`, operation `61`, net `103`, domination `7`, hardpoint `8`,
  movement `62`, killcam `10`, streak `10`, fire mode `11`, bad line `29`, city (all districts) `510` checks,
  all `0 failed`. (Bots, CP, operation, net, domination and hardpoint were run before this entry's two
  changes, which touch only a story's start of play and the kill confirmed test.)
- For the owner: nothing to do.
- Next: no two players dealt the same point at the start of play (a clear place beside it, with a test); then
  Nov 23's list as far as it can be checked without a screen.

## 2026-11-27 — No two players dealt the same place at the start of play (headless)

The "Next" of the entry above. At the start of play the dealing went round a team's points again when the
team had more members than points (`pts[next[team] % pts.size()]`): in the town (six points a team) with
eight a side, two players of each team started inside each other. Measured on 691e883, kill confirmed in the
town, 16 players, at the start of play: nearest pair `0.0 m` (2 runs of 2).
- **`core/match/spawn_deal.gd` (`SpawnDeal`, engine-neutral, no dice):** the first members get a point each,
  as before; later ones the first place round their point that the map allows and that is 1.6 m (`BESIDE`:
  more than a tag's reach, 1.4 m) from every point and every place dealt, eight directions in two rings
  (1.6 m, 3.2 m), each starting on a different side; with nowhere to stand, the point itself, as before.
- **`Range._deal_start_places`** (the dealing, taken out of the tick as it was, a story still asking
  `_team_spawn`) asks `SpawnDeal.place_for`; **`Range._spawn_room`** is the map's answer: nothing solid
  between the point and the place at chest height (`_clear_way`), and ground under the place within a step.
  Only the members past the points' number cost anything (a ray or two each).
- Tests: unit `tests/unit/test_spawn_deal.gd` (5: a point each while they last; eight and twenty on the
  town's six points with no two within 1.6 m; only places the map allows, and the point when none is; nine
  and thirty on one point; the same deal every time); kill confirmed `run_kc_tests.gd` (+1: dealt again by
  the server, sixteen in the town stand no nearer than a tag's reach: `nearest pair 1.60 m`, 3 runs of 3).
- Where it was run: the Linux cloud workspace (Godot 4.7.2 headless), not the Mac. Not seen on a screen:
  whether the places beside the points look right in each map is not judged, only that they are clear and
  have ground.
- Evidence: unit `341 tests, 0 failed assertions`; kill confirmed `10`, match `36`, domination `7`,
  hardpoint `8`, story `24`, killcam `10`, streak `10`, bots `37`, CP `17`, operation `61` checks, all
  `0 failed`. Net `103 checks, 0 failed` in 3 runs of 4; in one run `1 failed` ("the passenger goes where
  the car goes (0.1 m)"): that suite plays no team match (no `tdm`, so no dealing), so the check is
  intermittent on its own here (a 1 s drive at this workspace's speed); not traced.
- Known: a story still puts everyone of a team on its one place (`StoryDirector.spawn_for`), as before.
- For the owner: nothing to do.
- Next: the owner (Nov 27, 01:22): "the graphics, the movement and the map better than the best games on the
  market (PUBG, Call of Duty, GTA)". Here nothing is seen; first whether this workspace can draw the game at
  all (software OpenGL under a virtual screen) so pictures can be made and judged; else what of movement and
  the map can be measured headless (foot slide, the gaits, the districts' checks).

## 2026-11-27 — The rifle's sight in the hands: the model's own holographic sight, its glass clear (pictured here with software OpenGL)

The owner (Nov 27, after two first-person pictures of Riyadh): "the weapon's look, the sight, the kinds of
weapons, where they are placed: all of it needs changing". The first of them, the sight. Decision and his
priorities: docs/DECISIONS.md, the same date.
- **Seen first** (`tools/viewmodel_preview.gd`, and the game in Riyadh): the carbine is an authored, textured
  model; the sight on it was ours, built by code (`build_tube_sight`: a ring 54 mm across and 36 mm long on a
  post 8 cm over the rail). Beside the rifle it read as a ring on a stick, a fifth of the screen's height at
  the hip. The model's own holographic sight was hidden since Oct 29 because its lens is painted in the same
  texture as its housing (opaque: "the scope shows nothing of what is in front"); the soldiers seen from
  outside and the rifles on the ground still carried it.
- **Now the model's own sight, at the hip and aimed** (`Viewmodel.build_rifle`, shared with the soldiers and the
  ground):
  - its two panes (30 by 22 mm, 22 mm apart) are cut out of its housing by where they are painted in the
    texture (`LENS_UV`, `split_lens`) into a mesh of their own in clear glass (`lens_glass`); the model's own
    reticle plate between them (a red ring on a black square) is left out (`RETICLE_UV`); only the two parts
    that hold them are cut (`LENS_PARTS`: a stray triangle of another part was caught otherwise);
  - in the hands the eye looks through the middle of the window (`"window"` in what `build_rifle` returns), a
    ring with four ticks and a dot where the plate was (`build_reticle`), shown only as the eye comes to the
    window (`reticle_seen`: none at the hip, where a holographic ring is not seen);
  - aimed, the eye is 11 cm from the sight's middle (`HOLO_EYE`; an open sight's 13.5 cm stays for the others,
    and the hip hold is still set from 13.5 cm), no nearer: its back plate is 4 cm behind its middle and a burst
    kicks the rifle back (5.3 cm at the hip, `tools/recoil_strip.gd`; 0.45 of it aimed), the camera's near
    plane at 3 cm; the dip about the sight when aimed is per weapon now (`_ads_eye`);
  - the muzzle flash's glow is not laid over clear parts (the glass, the ring): it is added over a mesh's whole
    face, a sheet of orange across the window at each shot. Read in the code, not seen.
- **The maker's mark** (rule 7): the sight's back plate still showed its maker's name and emblem in the light.
  The colour map had them painted out on Oct 28; the normal map kept the relief.
  `tools/textures/flatten_sight_mark.py` writes the plate's flat normal over it:
  `mean difference in the box 11.01 -> 0.00`. Seen gone in the pictures.
- **The credit** (CC-BY): `CREDITS.md` still named the rifle this one replaced on Oct 28 and not this one's
  author. `assets/sketchfab_credits.json` now holds "Assault rifle M4A1" by bobeer with our changes, and
  `CREDITS.md` is generated again (one row changed).
- **Where the rifle sits at the hip:** the sight where the tube's dot was (0.69 across, 0.73 down a 16:9
  screen, as tuned on the owner's phone on Nov 16 and 21); the window is 25 mm lower on the rifle than the
  tube's dot was, so the rifle itself is 25 mm higher in the view (more of the receiver and the hand shown;
  the front of the handguard at 0.61 down, it was 0.65).
- Files: `scenes/range/viewmodel.gd`; `assets/weapons/rifle_carbine/textures/material_normal.jpg`;
  `tools/textures/flatten_sight_mark.py`, `tools/sight_shot.gd` (new: the weapon as the game draws it on a
  16:9 screen at the hip, half way and aimed, its sight close from three sides, the window's size printed);
  `tests/unit/test_sight.gd` (new, 4 tests); `assets/sketchfab_credits.json`, `CREDITS.md`, `docs/ASSETS.md`,
  `docs/DECISIONS.md`.
- Measured (`tools/sight_shot.gd`, 1280x720): `WINDOW aimed: 194 x 148 px of 1280 x 720: 20.5 % of the height,
  15.2 % of the width; its middle at (0.500, 0.490)` (the rear pane; the clear way through both panes is
  smaller, about 17 % of the height by their sizes and distances; the tube's was about 28 %).
- Pictures (not in the repository; made in the Linux cloud workspace with software OpenGL, llvmpipe, the High
  tier held by `auto_graphics=false` in the settings file; **not seen on the owner's phone or Mac**): the game
  in Riyadh by `tools/scope_shot.gd`, at the hip and aimed, before and after, sent to the owner.
- **Honest state.** At the hip the rifle now looks like one weapon. Aimed, the sight is the real thing but
  takes more of the view than the tube did: its housing is about a third of a 16:9 screen's width (about a
  quarter of the phone's), its window smaller, and the folded rear sight shows under it behind the weapon
  bar. That is the model's own shape (a 30 mm window in a 50 mm housing); a larger window means the eye nearer
  still or another sight for the aim. The ring is drawn on a plane between the panes, not at infinity as a
  real one. `build_tube_sight` and `build_red_dot` are kept, unused.
- Evidence: unit `345 tests, 0 failed assertions` (341 and the 4 new); fire mode `11`, killcam `10`, movement
  `62`, bots `37`, match `36` checks, all `0 failed` (run before the last two small changes, the glow's and the
  glass' own material; after them the unit tests again `345 tests, 0 failed assertions`, and
  `tools/recoil_strip.gd` (the real firing and pose code) and `tools/sight_shot.gd` ran without a script
  error). Not run again: CP, operation, net, domination, hardpoint, story, kill confirmed, streak, bad line,
  city (none touches the weapon in the hands; the soldiers' rifle is built by the same function, covered by
  killcam, bots and match).
- Presentation only: no rule changed, so nothing to port to `unreal/Rules` (2026-11-12).
- Known: other CC-BY works that `docs/ASSETS.md` lists are not in `CREDITS.md` either (the soldier by
  DanlyVostok, the light machine gun by DJMaesen, and others to be checked): a credits audit is due before
  any release. The third person's and the ground's rifles have the clear glass too; not pictured.
- For the owner: look at the picture; say if the aimed view should open up more, or if another kind of sight
  is wanted.
- Next (his order): the weapons' kinds in the hands (pistol, marksman rifle, shotgun: each one's look and
  hold, pictured), the right hand that does not show at the hip, and the weapons carried on the body seen
  from outside; then the walk and the run, the jump and the parachute; then the walls' repeating texture and
  the arrival view.

## 2026-11-27 — The kinds of weapons in the hands, looked at; the light machine gun no longer a black shape (pictured here with software OpenGL)

The owner's "the kinds of weapons ... need changing" (Nov 27). First what each kind looks like in the hands
now, then the poorest of them that can be mended with what is in the repository.
- **Looked at** (`tools/sight_shot.gd`, which now takes a code from the owner's list too: `ar_01`,
  `smg_01`, `smg_02`, `snp_01`, `pst_05`, `lmg_01`, and `pistol`, `dmr`, `shotgun`), at the hip and aimed:
  - the pack's guns (AK, the two submachine guns, the marksman and sniper rifles, the pistol) are authored
    and read as what they are; the pistol sits small and low at the hip;
  - **the light machine gun was a black shape**, at the hip, aimed and close from the side: nothing of
    its cover, its belt or its sights to see;
  - **the shotgun is our placeholder** (boxes and cylinders, `ShotgunModel`): a flat grey receiver and a
    plank of a stock. The poorest model; there is no authored shotgun in the repository;
  - **the machine pistol** (`pst_05`) sits at the screen's lower right corner with neither hand in view.
- **Why the machine gun was black** (measured): its colour map's mean is 0.11 of 1 (the pack's guns' 0.21 to
  0.27, the carbine's 0.39), 0.0145 in light against their 0.07, and its metal map's mean is 0.76 (the
  pack's 0.09 to 0.19). This renderer shows a metal only what it mirrors, and a near black one mirrors
  nothing.
- **Now** (`ClassicGun.GLB["LMG"]`: `"lift": 4.0`, `"metal": 0.3`; `ClassicGun.lit_material`, `lift_color`):
  the model is drawn through a copy of its material with its colour map four times brighter in light (0.058
  mean, a little under the pack's guns: it is a black gun) and its metal held to 0.3 of the map's; the maps
  are the model's own, nothing in the files changed. The same in the hands, on the soldiers and on the
  ground (one loader).
- Files: `scenes/range/classic_gun.gd`, `tools/sight_shot.gd`, `tests/unit/test_gun_look.gd` (new, 3 tests).
- Pictures (not in the repository; the cloud workspace, software OpenGL, the tool's plain scene, no map;
  **not seen on the owner's devices**, and not in a match's light): the machine gun at the hip and close
  from the side, before and after, sent to the owner. After: the feed cover, the receiver's edges, the belt
  and its brass, the rear sight and the handle's grip show.
- Honest state: a correction to one kind of ten. The shotgun still needs a model (or a rebuilt one), the
  machine pistol a hold of its own, the pistol a larger place at the hip; twelve "carbines" of the owner's
  list still share one rifle.
- Evidence: unit `348 tests, 0 failed assertions` (345 and the 3 new); killcam `10`, match `36`, bots `37`
  checks, all `0 failed`.
- Presentation only: nothing to port to `unreal/Rules`.
- Known: the machine gun's author (DJMaesen, CC BY 4.0, `docs/ASSETS.md`) is still not in `CREDITS.md`: its
  page's link, chosen by the owner, is not written down in the repository (a search found his profile, not
  the model's page). Part of the credits audit; the owner can give the link.
- For the owner: the link of the light machine gun's page on Sketchfab, for its credit.
- Next: the shotgun (rebuilt by code with a proper stock, a round receiver and wood from the repository's
  textures, unless a licensed model is given), the machine pistol's hold, the pistol's place at the hip, the
  right hand at the rifle's hip; then the weapons carried on the body; then the walk and the run.

## 2026-11-27 — The shotgun rebuilt: rounded parts, a shaped stock, a pump that stops at the receiver (pictured here with software OpenGL)

The owner's "the weapon's look ... the kinds of weapons ... need changing" (Nov 27). The shotgun was the
poorest model in the hands (the entry before): our placeholder of boxes and cylinders. No authored shotgun
is in the repository, so it is rebuilt by code (docs/DECISIONS.md, the same date).
- **Before** (`ShotgunModel`, 45 meshes, 6624 triangles, 4224 of them in the 7 mm bead): a flat grey block
  of a receiver, a plank of a stock with a box under it, a box of a grip, a cylinder of a pump that stood
  against the receiver and slid 8.5 cm into it at every shot.
- **Now** (`scenes/range/shotgun_model.gd`, 12 meshes, 2968 triangles):
  - the solid parts are **lofted through rounded sections** (`ShotgunModel.loft_mesh`, `section`: rings of
    [z, y, half width, half height, roundness] from flat-sided to an ellipse, smooth normals, closed ends,
    the texture round the part and its grain along it): the receiver (slimmer at the front, lower at the
    back), the pump (fuller in the middle), the pistol grip (oval, a dark cap under it), the stock (a slim
    wrist, the comb falling to the heel, the underside down to the toe) and its recoil pad;
  - the receiver has its ejection port and bolt, a loading port underneath, two pins and the safety's
    button, a trigger plate, a trigger guard (a ring) and a trigger; the barrel a collar at the receiver
    and a ring at the muzzle; the shell tube its cap and the clamp to the barrel;
  - **the pump stands a stroke (`PUMP_TRAVEL`, 8.5 cm) ahead of the receiver** (`RECEIVER_FRONT`,
    `PUMP_HALF`), the tube and its two action bars bare between them, and comes back to the receiver, not
    into it. `"fore"` (the left hand's place) is 4 cm further forward for it;
  - the wood darker and calmer (an oiled walnut, a satin sheen), the steel a neutral dark (a bluish grey
    came out bright blue under the game's sky), the small parts' ends bright;
  - **joined** (`ShotgunModel.join`): one mesh a material in each part that moves as one (the body, the
    pump, the stock, the shell), their places, turns and sizes taken into the mesh (a face's direction by
    the inverse transposed, so the stretched trigger guard is lit right).
  - What `build()` returns is kept (the muzzle, the sight, the grip, the pump's node, the shell, the stock),
    so the hands (`Viewmodel._build_shotgun`), the soldiers (`SoldierModel`) and the ground
    (`range.gd`) take it as before; the muzzle, the sight line and the grip are where they were.
- Tools: `tools/sight_shot.gd` also draws the whole weapon without the hands (from its left, from over its
  right), a pump gun with its pump pulled back (at the hip and whole), and **no longer draws a shotgun's
  stock aimed** (the game does not, `Viewmodel.update_pose`: the tool's aimed picture was wrong before);
  `tools/scope_shot.gd` takes the weapons to picture in the game (`--wow-scope-shots=<dir>,<name>,3` the
  shotgun).
- Files: `scenes/range/shotgun_model.gd`, `tools/sight_shot.gd`, `tools/scope_shot.gd`,
  `tests/unit/test_shotgun_model.gd` (new, 4 tests: the section from a rounded box to an ellipse; the loft
  closed, its faces and normals outwards, its texture along it; the join; what `build()` returns, its
  triangles and meshes, a metre from butt to muzzle), `docs/DECISIONS.md`.
- Pictures (not in the repository; the cloud workspace, software OpenGL; **not seen on the owner's
  devices**): the shotgun at the hip **in the game** (Riyadh's street, the same spot before and after), whole
  from its left and from over its right, sent to the owner. Also looked at here: aimed in the game, the
  pump forward and back, the shell-by-shell reload through `Viewmodel.update_pose`
  (`tools/reload_preview.gd`), a soldier holding it from both sides.
- Honest state:
  - the model is better; **the holds are as they were**. At the hip the whole stock is drawn ahead of the
    eye (the eye is 26 cm behind the receiver, `SHOTGUN_SIGHT_DISTANCE`, and the hip pose is taken from
    the aimed one), a long beam of wood across the lower right of the screen; aimed, the stock is not
    drawn and the receiver's back is a small dark shape with the grip under it. Both belong to the hip
    holds' step;
  - on a soldier (as another player sees him) the left hand is open beside the receiver's front and does
    not hold the pump: so it was before too (pictured both), and the pump is now 4 cm further ahead of it;
  - a code-built gun still: no engraving, no wear, no checkering; beside the pack's authored guns it reads
    as simpler.
- Evidence: unit `352 tests, 0 failed assertions` (348 and the 4 new); killcam `10`, fire mode `11`,
  match `36`, bots `37`, movement `62`, net `103` checks, all `0 failed`.
- Presentation only: nothing to port to `unreal/Rules`.
- Next: the hip holds (the shotgun's: the gun nearer so its stock is under the screen, and its aimed
  view; the machine pistol with neither hand in view; the pistol small and low; the rifle's right hand),
  then the soldier's hands on the shotgun and the weapons carried on the body; then the walk and the run.
