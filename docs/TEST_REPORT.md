# Test report

Commands (from the repository root; `godot` is `/Applications/Godot.app/Contents/MacOS/Godot`):

```
godot --headless --path . --script res://tests/run_tests.gd       # unit
godot --headless --path . --script res://tests/run_net_tests.gd   # server + 2 clients over ENet
godot --headless --path . --script res://tests/run_bot_tests.gd   # server + bot + client
```

## 2026-12-14 (commit e58251d1, cloud Linux, Godot 4.7.2 headless; NOT a phone)

| Suite | Command | Result |
|---|---|---|
| Unit | `godot --headless --path . -s res://tests/run_tests.gd` | `710 tests, 0 failed assertions` |
| Operation (battle royale) | `godot --headless --path . -s res://tests/run_op_tests.gd` | `70 checks, 0 failed` (new: ramp shut on the way in, no jump before the ramp is down, doors open before the path, run down the hold before leaving, death crates kept) |
| Plane renders | `tools/drop_shot.gd` via `--wow-drop-shots` on the Compatibility renderer, 960x540, low tier, Dubai | aboard 373-410 draw calls, 256-445k primitives; running 147-185 draw calls; free fall ~350-370 draw calls, 508-555k primitives |

Not run this round: the city suite (`run_city_tests.gd`, ~25 min) and anything on Android.

## 2026-10-22 (commit 8b07a55)

| Suite | Result |
|---|---|
| Unit | `67 tests, 0 failed assertions` |
| Network | `27 checks, 0 failed`, `NET TEST PASS` |
| Bots | `6 checks, 0 failed`, `BOT TEST PASS` (6 of 6 runs after the open-ground fix) |

Visual checks run with screenshots: town views (`tools/town_showcase.gd`), range views
(`tools/range_showcase.gd`), a scripted fight (`tools/fight_showcase.gd`), dress
(`tools/dress_preview.gd`), ragdolls (`tools/ragdoll_preview.gd`), touch controls
(`--wow-touch`).

Not verified: anything on a phone (no build yet), two real players on two machines (only two
windows on this Mac), memory use.

## 2026-10-22 (stage 1, branch stage-1-lighting)

| Suite | Result |
|---|---|
| Unit | `70 tests, 0 failed assertions` (new `test_graphics.gd`: every time of day has its sky and a sun above the horizon, presets build from main_env.tres on a copy, tiers only add) |
| Network | `NET TEST PASS` (protocol 4: the welcome carries the time of day) |
| Bots | `BOT TEST PASS` |

Visual: town views at all four times (`tools/town_showcase.gd --wow-time=...`). Known: on exit
after `leave()` the town showcase reports the generated grass texture (128 px, `MapKit._tuft_texture`)
as leaked (87,380 bytes, once or twice); not seen during play; to fix with the exit order.
Not done: tier cost measurement (the Mac was swapping, load average 40–52; postponed).

## 2026-10-22 (stage 2, branch stage-2-materials)

| Suite | Result |
|---|---|
| Unit | `71 tests, 0 failed assertions` (new: materials load all their maps, terrain has rock, new texture sets present) |
| Network | `NET TEST PASS` |
| Bots | `BOT TEST PASS` |

Visual: before/after town views and a new `hills` view (`tools/town_showcase.gd`). Found and
fixed during the stage: walls lit as if facing away (normal z missing from compressed normal maps).

## 2026-10-22 (stage 3, branch stage-3-movement)

| Suite | Result |
|---|---|
| Unit | `71 tests, 0 failed assertions` |
| Network | `NET TEST PASS` (protocol 5) |
| Bots | `BOT TEST PASS` |
| Movement (new) | `14 checks, 0 failed` (`tests/run_movement_tests.gd`: slide speed and end, prone speed/eye/hitbox, snapshot round trip, lean eye/hitbox, no lean while sprinting, vault onto a 1 m crate, no climbing a 2.4 m wall) |

Visual: `tools/stance_preview.gd` (other players standing, crouching, prone, leaning;
`docs/screens/2026-10-22_movement/`).

## 2026-10-22 evening (stage 4 part 1, branch stage-4-weapons, after the Mac restarted)

| Suite | Result |
|---|---|
| Unit | `73 tests, 0 failed assertions` (new `test_audio.gd`: recorded gunshots and footsteps load as an exported game lists them, every chosen shot/step sound exists, synthesised shots and steps are gone) |
| Network | `NET TEST PASS` |
| Bots | `BOT TEST PASS` |
| Movement | `MOVEMENT TEST PASS` |

Later the same evening (stage 7, team deathmatch): unit `76 tests, 0 failed assertions`
(new `test_tdm.gd`), network, bots and movement PASS, new `tests/run_match_tests.gd`
`18 checks, 0 failed`. The windowed match in the town (`--wow-match-shots`) played by bots
counted rifle_close 107, rifle_far 106, crack 28 and 493 footsteps.

Not verified this time: the windowed fight with sound counters and the `wall_close` view did not
finish (the Mac had just restarted: load average 115–270, swap 8 of 9 GB in use); the wall fix
(rifle pulled back near walls) is untested by eye. Listening checks need a person.

## 2026-12-14 war mode (WarCampaign)

- Unit: `godot --headless --path . -s res://tests/run_tests.gd` → 736 tests, 0 failed (includes `test_war_campaign`).
- Op: `run_op_tests.gd` → 70 checks, 0 failed.
- CP, war chapter 2 on Riyadh: `godot --headless --path . --script res://tests/run_cp_tests.gd -- riyadh 2` → 17 checks, 0 failed. Zone at Imam Muhammad bin Saud Square, 462 m from chapter 1 (Masmak); bots reach it (nearest 7 m).
- Chapter places per district: `tools/war_landmarks_probe.gd` → 13 of 16 districts have 5 distinct places; Dubai (Al Fahidi), Riyadh Al-Olaya, Jeddah Al-Hamra 3; Deira 4 (later chapters repeat the last place). NOT VERIFIED on phone.
- Render: `--wow-menu-war` → menu_war.png (war tab: chapter title, story, city cards with district and chapter).

## 2026-12-14 ground on paved districts (city_map.gd)

Change: open cobbles toned (COBBLE_TINT 0.8/0.77/0.72, sand 0.18) when the style gives no tint;
on paved ground (cobblestone_square, concrete_wall_008) grass tufts only within 2.2 m of a wall or
in a mapped park. Measured on the cloud (gl_compatibility, xvfb, Damascus, 1280x720), NOT VERIFIED on a phone.

| view (gfx 2) | draw calls before | after | primitives before | after |
|---|---|---|---|---|
| midhat | 255 | 245 | 1,015,675 | 1,006,537 |
| asronieh | 201 | 191 | 839,397 | 829,851 |
| bein_assourain | 409 | 405 | 1,166,999 | 1,158,085 |
| qurawi | 201 | 197 | 321,284 | 314,162 |
| via_recta | 209 | 209 | 854,458 | 854,458 |

Unit tests: 761, 0 failed. City tests: 549 checks, 0 failed. Renders: renders/2026-12-14-night/ground/.


## 2026-12-14 boarding scene and ambientCG paving

**Boarding scene** (scenes/range/boarding_scene.gd, BoardingScene): the squad (1 to 4) walks up the
transport's ramp on an airfield apron at dawn, 6 s, skippable, `finished` once. The plane's rear
opening is now clipped exactly on its edges (PlaneModel._clip_opening): the shell's long triangles
across the edge used to be kept or cut whole and stood round the opening as teeth.

| Moment | Draw calls | Primitives |
|---|---|---|
| 0.6 s | 493 | 780,309 |
| 2.0 s | 490 | 748,185 |
| 3.4 s | 486 | 632,504 |
| 4.6 s | 481 | 588,467 |
| 5.7 s | 479 | 557,630 |

Measured with `--wow-boarding-shots` over the boot's menu (its lobby stage is drawn underneath and is
in these counts): NOT VERIFIED alone, and not on a phone. Frame time on the cloud's software GL is not a
phone number. Unit test: tests/unit/test_boarding_scene.gd (the way up the ramp, a full squad of 4 inside the hold
before the end, the file, one end). The walk was shortened (start 3 m behind the ramp, pace 2.6 m/s,
0.45 s apart) after the first run left the squad still on the apron at the end.

**ambientCG paving** (owner's resource list): 23 sets downloaded once the owner allowed the download
host; compared side by side with ours. PavingStones150 (setts laid in fans) tried on Damascus's old
streets at gfx 2 at two sizes against cobblestone_square:

| View | Draw calls | Primitives |
|---|---|---|
| midhat | 242 → 242 | 821,487 → 821,487 |
| asronieh | 167 → 167 | 595,893 → 595,893 |
| via_recta | 191 → 191 | 589,416 → 589,416 |
| qeimarieh | 169 → 169 | 587,337 → 587,337 |

No cost, but no clear gain either: in the covered souq the fans read well near the camera; in the
open lanes they wash out to a smooth light floor. Cobbles kept; the set is in the repo to try
(`WOW_SPOT_PAVING=PavingStones150`). Renders: renders/2026-12-14-day/paving/.

## 2026-12-14 the city from the air (Range._clear_air)

From the plane and in the drop the whole city was one cream tone: the shade's fill (strong for the
lanes) lifted every shadow to the roofs' level and the frame was near white. Up high now the fill is
AIR_SHADE 0.45 of the ground's, the exposure AIR_EXPOSURE 0.88 of it, the haze AIR_CLEAR 0.3 (was
0.4), easing back from 160 m to 25 m over the ground as before. Measured on the Riyadh drop
(`--wow-drop-shots`, gfx 2), luminance in the middle of the frame:

| Shot | Before: mean / spread / darkest 5% | After |
|---|---|---|
| out of the door | 205 / 22.7 / 165 | 176 / 41.7 / 83 |
| falling free | 203 / 22.3 / 163 | 166 / 47.1 / 71 |
| under the canopy (48 m) | 207 / 22.4 / 177 | 196 / 36.2 / 120 |

Draw calls and primitives unchanged (lighting values only). Pictures before/after in
renders/2026-12-14-day/air/. NOT VERIFIED on a phone.


## 2026-12-14 ground in full sun (scenes/maps/ground.gdshader)

Why: the Levant agents reported the ground blown out to near-white at noon. Measured first: Damascus and Riyadh
streets were already within reason; Beirut's open square on Syria Street was not (31% of the ground near-white).
The ground's own colours are not bright (cobble texels about 0.16-0.2 linear); the glare is noon sun plus the
phone's flat shade fill. Change: above KNEE (0.3 linear luminance) the ground's colour rises at half rate.
Tried 0.13 and 0.2 first: both fixed the square but darkened shaded streets too much (Beirut Foch ground 75 to 49 and 56).

Method: spot shots, gl_compatibility under xvfb, `--wow-gfx=2`, 1280x720; the bottom third of the frame
(the ground), mean grey (0-255) and share of pixels over 215. Draw calls unchanged (shader only).

| View | Mean before → after | Over 215 before → after |
|---|---|---|
| Beirut syria (open square) | 208 → 199 | 31.3% → 0.8% |
| Beirut capucins | 152 → 152 | 7.6% → 6.0% (road paint) |
| Beirut foch (shade) | 75 → 66 | 0.1% → 0% |
| Beirut abu_nasr (shade) | 96 → 83 | 0% → 0% |
| Riyadh batha_m | 158 → 156 | 7.5% → 0% |
| Riyadh soweilem | 155 → 143 | 8.0% → 1.1% |
| Riyadh thahira | 176 → 163 | 2.4% → 0% |
| Riyadh turki | 161 → 161 | 3.0% → 1.6% |
| Damascus asronieh | 141 → 130 | 2.5% → 0% |
| Damascus midhat | 150 → 138 | 0.1% → 0% |
| Damascus qeimarieh (square) | 184 → 173 | 6.5% → 0% |
| Damascus qurawi | 163 → 163 | 1.5% → 1.4% |
| Damascus via_recta | 70 → 69 | 1.4% → 1.4% |

Pictures: /mnt/project-files/world-of-warriors-renders/2026-12-14-day/ground/. On a phone screen: NOT VERIFIED.


## 2026-12-14 stutter: the first point light on the city (Range._warm_materials)

Why: the hijazi agent found first-sight hitches of 0.6-1.3 s on a cold run in Jeddah that the pre-match
warm-up did not cover. Cause found: the phone's renderer (gl_compatibility) builds each material's shader
again the first time an omni light falls on it. The only point lights in a match are the burning wrecks'
glow (WarDressing, 30 m, on by day too); the warm-up had no light, so the first frame a wreck's glow
reached the city froze. Fix: a faint omni light (8 m, energy 0.05, no shadow) over the warm-up's looks.

Tool: `tools/light_probe.gd` (`--wow-light-probe`), Jeddah, `--wow-gfx=2`, gl_compatibility under xvfb,
shader cache cleared before each run (a phone's first match). At each spot, four ways round: the longest
of 6 frames with no light, then of the first 4 frames with a wreck's light over the camera.

| Spot (x, z) | Before: plain / lit ms | After: plain / lit ms |
|---|---|---|
| 19, 84 | 486 / **1153** | 346 / 352 |
| 76, -52 | 479 / 372 | 378 / 377 |
| 75, -67 | 362 / 366 | 345 / 325 |
| -29, -107 | 329 / 308 | 316 / 298 |
| 0, 0 | 340 / 389 | 323 / 364 |
| -60, 40 | 387 / 420 | 349 / 361 |

Only the first lit spot froze: after it the shaders were built. Warm-up time behind the loading screen:
2106 → 2817 ms (96-100 looks). One run each way, cloud software renderer: on a phone NOT VERIFIED.


## 2026-12-14 the hitch log on this machine (tools/hitch_log.gd)

The engine's frame delta is capped (frames never read over 150 ms), so `--wow-hitch` could not see a freeze,
and its fps lines ("7.5 fps") come from the capped delta. Added `WOW_HITCH_WALL=<ms>`: frames timed by the
wall clock, with what came into the scene the frame before.

Cairo, 6 bots, `--wow-hitch-walk`, `--wow-gfx=2`, shader cache cleared: after the first 1.5 s every frame
took 1.7-3.2 s by the clock (median 2,145 ms, 90th percentile 2,683 ms, worst 3,196 ms, 120 frames), and
none of the slowest had anything new the frame before. The cloud renderer is far too slow to show a
0.5-1 s shader build in a moving match; targeted probes (as tools/light_probe.gd, a fixed camera at about
350 ms a frame) are what work here. Earlier fps figures from this tool on this server are not frame rates.
Phone numbers still needed.

## 2026-12-14 colour space: do the cloud pictures match the phone? (lead)

Question (maghrebi M14, via the coordinator): do the cloud renders show stone and paving about 2.5x
brighter than the phone? Measured in a separate empty Godot 4.7.2 project, gl_compatibility (the
renderer the phone uses: project.godot `rendering_method.mobile="gl_compatibility"`), llvmpipe,
an unshaded quad per material, the viewport's own picture read back:

| Material | Texture | Pixel out |
|---|---|---|
| StandardMaterial3D, albedo texture | grey 128, VRAM compressed (S3TC) | 126 |
| StandardMaterial3D, albedo texture | grey 128, lossless | 128 |
| StandardMaterial3D, albedo_color | Color8(128,128,128) | 128 |
| shader `ALBEDO = texture(t, UV).rgb` (`source_color`) | grey 64, VRAM compressed | 60 |
| same | grey 64, lossless | 64 |
| shader `ALBEDO = vec3(texture(t, UV).r * 10.0)` | grey 64, compressed and lossless | 255 and 255 (a linear 0.051 would give 190) |
| shader `ALBEDO = vec3(0.5)` | none | 128 (a linear pipeline would give 188) |

Findings:
- A texture comes out at its own brightness, compressed or not. The pictures are not 2.5x too bright.
- Inside a shader, on this renderer, `texture()` returns the stored (sRGB-coded) value for
  compressed and lossless textures alike, and the shader's numbers go to the screen as they are.
  This is how Godot's Compatibility renderer works, not a gap in the cloud's software GL: Mesa
  llvmpipe decodes sRGB textures when it is asked to, and here nothing is decoded.
- So a shader that compares a texture with a mean computed in linear light (maghrebi M14) sees the
  texture 2-4x its "mean" everywhere, on the phone as in the cloud. The fix is to take the mean
  in the same coding as the texture (the 1x1 mip, as maghrebi part 11 does), not to brighten or
  darken for the phone.
- Colours tuned against the cloud renders hold for the phone's renderer. What the cloud cannot
  show: the phone screen's own brightness and gamma, and a GPU driver's rounding. NOT VERIFIED on
  the owner's phone; a phone screenshot of a fixed spot would settle it.
