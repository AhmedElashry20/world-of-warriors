# Gameplay audit (2026-10-22)

## Movement (`core/net/fps_movement.gd`, `scenes/range/net_player.gd`)

Server-simulated from input frames, predicted on the owning client. States: walk, run,
sprint, crouch, jump, with acceleration and air control; wind and surface rules exist in the
older single-player test world (`scenes/player/player.gd`) but not yet in the online player.

| Missing | Severity | Note |
|---|---|---|
| Slide (sprint then crouch) | High | needs a state with its own friction and a lower capsule |
| Lean / peek (Q/E) | High | camera and hitbox offset, server-validated |
| Prone | Medium | capsule, speed, spread, animation |
| Vault / mantle | Medium | ledge test (height, depth) on the server |
| Tactical sprint | Low | short faster burst |
| Third-person camera | Medium | collision-aware spring arm; hits stay server-side |
| Surface speed rules (sand slower) | Medium | PROJECT_NOTES.md section 4 numbers, already in core for the old world |

Checked against the directive's list: start/stop is not instant (acceleration in
`fps_movement.gd`); foot sliding is limited by matching the walk/run clip rate to ground speed
(`soldier_model.gd` `animate`, `_strip_root_motion`), but third-person strafing uses forward
clips only (no directional blend), so sideways movement slides. No duplicated fire events or
wrong ammo counts: covered by `test_weapon.gd` (fire rate, tapping, magazine, reload) and the
network test (server and client ammo agree).

## Weapons (`core/net/weapon_sim.gd`, `weapon_data.gd`, `data/weapons/rifle.tres`)

One automatic rifle. Deterministic shared simulation, recoil as an aim offset (server and
client agree), spread by movement, ADS, reload tactical/empty, fire-rate tests including
tapping. Hitscan with lag compensation (`range.gd` `_server_shot`).

| Missing | Severity |
|---|---|
| Weapon switching (primary, secondary, equip time) | High |
| Classes: pistol, SMG, shotgun (pellets), LMG, DMR, sniper (projectile drop, scope) | High |
| Grenades (frag, smoke) | Medium |
| Limb damage multipliers (only head/body) | Low |
| Attachments | Low |

## Combat feel and feedback

Done: hit markers, kill notice, red vignette, hit direction arc, camera punch and flinch,
near-miss cracks, footsteps, ragdolls, bots with cover. Missing: kill feed, score, a goal.

## AI (`scenes/range/bot_brain.gd`)

Done: sight cone and line, hearing, reaction time, settling aim error, bursts, recoil control,
strafing, cover with hide/peek, search, spawn grace. Missing: navigation mesh (they walk straight
or along town streets), retreat by morale, teamwork, difficulty setting.

## Modes

Free-for-all practice only (range: bots and targets; town: life-mode townspeople). Missing:
team deathmatch with score, battle royale (zone, loot, inventory), vehicles.
