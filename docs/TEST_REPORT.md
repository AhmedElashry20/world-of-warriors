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

