# Weapons, effects and sound: audit (phases 5 and 6)

2026-12-14, branch `feature/weapons-audio`. What exists, what it costs on the phone's renderer
(gl_compatibility, measured), what is missing, and the order of the work. No weapon names
anywhere in the game: weapons are shown by icon only.

## What exists

| Part | Where | State |
|---|---|---|
| Weapon numbers in data | `data/weapons/*.tres` (WeaponData: damage, head and leg multipliers, falloff, range, rounds a minute, magazine, reloads, ADS time, sprint-out, equip, spread hip/ADS/move/air/crouch, bloom, recoil up/side/bias/ADS/recovery, kick, camera punch), `data/weapons/catalog.json` (the owner's 100 rows: damage, range, rpm, magazine, reload, handling, level) put on the category's template by `core/weapons/weapon_catalog.gd` | done, no script edit needed to change a weapon |
| Recoil pattern | `WeaponSim.pattern_side` (first rounds straight, then a set sway with jitter), numbers per kind and model in `data/weapons/recoil_patterns.json` | done |
| Shotgun pellets | `WeaponSim.pellet_pattern` (a centre and a ring) | done |
| Semi or automatic | `WeaponData.automatic` | done; modes per kind from `data/weapons/fire_modes.json`, burst and a switch (gap 3, done) |
| ADS, reload, switching | `WeaponSim`, `Loadout` (equip time, reload partial/empty/per round, sprint-out) | done |
| Attachments | `core/net/attachments.gd` (suppressor, compensator, extended magazine, vertical grip as bits) | done; numbers in one Resource file each, `data/weapons/attachments/<id>.tres` (AttachmentData; was attachments.json until part 12), laser added in part 12 |
| Armour | `NetPlayer` vest and helmet, 3 levels each, share taken off and wear per hit | done; armour piercing per kind from `data/weapons/armour_piercing.json` (gap 2, done) |
| Server authority | damage, falloff and armour on the server (`range.gd`), the client predicts | done |
| Bots | the player's exact damage, rate and recoil (touch recoil when a person plays by touch) | done Dec 13 |
| Muzzle flash, light pool | `range_fx.gd` (8 pooled flashes, pooled light) and the viewmodel's own | done |
| Tracers | 24 pooled, every 4th a tracer round | done |
| Impacts | 24 pooled particle puffs by surface (sand, concrete, flesh, metal, water, wood since part 13), wall chips, wood splinters | done |
| Bullet holes | 64 pooled, a material per surface | done |
| Spent cases | viewmodel's pooled cases, sounds by ground (hard or soft) | done |
| Grenades | 3 pooled blast sets of particle layers; flash and ground mark now pooled too | done today |
| Weapon sounds | close and far recordings per family, suppressed, echo by enclosure, the player's own shot with a body layer on a compressed bus | done |
| Footsteps by surface | `RangeFx.STEP_GROUNDS` (stone, road, sand, gravel, grass, rock, water, metal, rug, wood) on 6 own voices, indoors different | done |
| Far fights | past 380 m on 3 voices of their own, out to the weapon's reach (`RangeFx.DISTANT_REACHES`; was cut at 400 m) | done part 13 |
| Indoors and outdoors | `ambience.gd` rays: room reverb on the SFX bus opens indoors, wind and crowd muffled; shots behind a wall through a muffled bus | done |
| Ambience | wind, crowd, traffic | done |

## What it costs (measured)

`tools/fx_cost_probe.gd`, gl_compatibility (the phone's renderer) through Mesa on the build
machine. Draw calls and primitives are the renderer's own count and the same on a phone; times
are this machine's and only show what changes, not a phone's milliseconds. Each scene runs 3 s.

| Scene | Draw calls | Primitives | Particle systems | Particles (at most) | 3D voices |
|---|---|---|---|---|---|
| Quiet street | 11 | 240 | 6 | 90 | 0 |
| Firefight: 4 rifles full auto into concrete, sand, metal, bodies | 67 | 612 | 24 | 257 | 12 of 14 |
| Shotgun blasts | 62 | 402 | 18 | 172 | 5 |
| 3 grenades in a second | 69 | 672 | 13 | 242 | 3 |
| All at once | 97 | 1,114 | 37 | 482 | 14 of 14 |

- **Sound mixing:** with the mix on the main thread (movie mode), a firefight's 12 to 14 voices
  with the room reverb and the weapons' compressor add 0.2 to 0.3 ms a frame on this machine.
  Not measured on a phone yet; expect a few times that.
- **The effects' own script work:** 0.06 to 0.08 ms a frame in a firefight.
- **Sound voices:** 14 world voices (was 12), 6 footsteps, 4 shouts, 8 shared flat voices, the
  player's own shot (4 at once) and its body layer (3), an echo voice, a UI voice.

### Fixed today

1. **Shots and blasts cut each other off.** All world sounds took the 12 voices in turn. In the
   firefight about 80 sounds a second came in, so each voice lived about 0.15 s: 140 of 166
   enemy shots were cut after 6% of their sound, and all 6 grenades after about half of theirs.
   The tail of a shot is what tells you how far off the fight is. Now the sounds have a rank
   (blast, then shot, then the rest, then impacts), impacts never hold more than 4 voices, and
   one place (a shooter) holds at most 2, so a shooter's next shot cuts only their own last one.
   Same firefight after: **0 shots cut by another shooter, 0 grenades cut**; only impacts are cut
   or skipped (122 of 175), which is their job.
2. **The first grenade stuttered.** Each blast built a new ground mark with its own material and
   a new flash; the first one compiled its shader in the frame it went off: **a 48 ms frame
   instead of 21 ms** here (27 ms more, several times that on a phone). Marks (6) and flashes (3)
   are now pooled, share one material each, and are drawn once at spawn. After: **21 ms**, no
   hitch.

## Gaps, in the order I will do them

Gaps 1 to 4 were done on 2026-12-14 (see `docs/IMPLEMENTATION_STATUS.md`), and recoil patterns
and reload sounds moved to data too.

1. Attachment numbers (how much each one cuts the kick, how much it adds to the magazine, how far
   a suppressed shot is heard) are constants in code. Move them to `data/weapons/attachments.json`.
2. Armour is the same against every weapon. Add armour piercing per weapon in the data (a
   sniper's round goes through more of a vest than a pistol's), on the server.
3. No fire-mode switch: a weapon is only automatic or only single. Add the modes a weapon has
   (single, burst, auto) in its data, and a switch.
4. A grenade in the first few seconds after spawn draws its smoke tiny (the warm-up's small
   particles are still alive). Noted in `docs/KNOWN_ISSUES.md`.
5. Phone numbers for the mix and the particles, measured on the owner's phone with the next APK.

## How to measure again

```
xvfb-run -a godot --path . --resolution 1280x720 --rendering-driver opengl3 \
  --script res://tools/fx_cost_probe.gd -- <out_dir>
# Sound mixing cost: run twice in movie mode, with and without sound, and compare frame times.
xvfb-run -a godot --path . --resolution 320x180 --rendering-driver opengl3 \
  --write-movie /tmp/m.avi --fixed-fps 60 --script res://tools/fx_cost_probe.gd -- <out_dir> [nosound]
```
