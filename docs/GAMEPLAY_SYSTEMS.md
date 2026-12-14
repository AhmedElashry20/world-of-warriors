# Gameplay systems (2026-12-14)

What the code implements, where it lives, and how it is tested. Behaviour is read from code; "tested"
means an automated runner covers it per the last logged results; **play on the phone is NOT VERIFIED
for anything changed after the owner's Dec 13-14 sessions.** `docs/MODES.md` is partly stale (it
still describes the operation with a parachute start and five zone phases).

## 1. Modes (`Range.MATCH_MODES`, `scenes/range/range.gd` `_apply_mode_rules`)

| Mode id | Name | Win rule (constants) | Rules code | Runner |
|---|---|---|---|---|
| `op` | Combat operation / "battle" (battle royale; lobby default since v14) | last squad standing; round time `OP_TIME = 1860 s` | `core/match/shrinking_zone.gd`, `squads.gd`, `range.gd` `_tick_zone`, `_drop_in`, `_tick_plane`, `_place_loot`, `_tick_airdrop`, `_tick_knocked` | `tests/run_op_tests.gd` (61 checks, last logged), `run_squad_tests.gd` |
| `tdm` | Team deathmatch | 30 kills or ahead at 480 s (`data/modes/tdm.tres`) | `core/match/tdm_match.gd`, `match_rules.gd` | `run_match_tests.gd` (45) |
| `dom` | Domination | 150 points (`DOM_LIMIT`) | `core/match/domination.gd`, `_tick_dom` | `run_dom_tests.gd` |
| `kc` | Kill Confirmed | 40 confirmed (`KC_LIMIT`) | `_tick_tags` | `run_kc_tests.gd` |
| `hp` | Hardpoint | 150 points (`HP_LIMIT`) | `core/match/hardpoint.gd`, `_tick_hardpoint` | `run_hp_tests.gd` |
| `cp` | Control point (owner's mode) | 150 points, one zone at the landmark | `_tick_hardpoint` variant | `run_cp_tests.gd` |
| `case` | Case Run | `CaseRun.LIMIT` | `core/match/case_run.gd`, `_tick_case` | `run_case_tests.gd` |
| `story` | Story missions (16 in `data/story/`, order in `order.json`), difficulty levels | mission script | `core/story/*`, `story_director.gd`, `story_hud.gd` | `run_story_tests.gd` |
| `ffa` | Range practice | none | `range_map.gd` targets | `run_net_tests.gd` |

Maps: the Najdi town, the range, and 16 districts (`CityMap.CITIES`: riyadh, jeddah, cairo, damascus,
dubai, abudhabi, riyadh_olaya, jeddah_hamra, cairo_downtown, amman, deira, baghdad, tripoli, algiers,
beirut, khartoum). Official server list (`data/online/servers.json`) maps nine map/mode pairs to ports
7801-7851, but `host` is empty, so play falls back to a match on the device with bots.

Team sizes: team modes 4 per team on a device (bots fill), 8 on a dedicated server (`SERVER_TEAM`);
operation on a device `OP_DEVICE_BODIES = 60` bodies in squads of 1, 2 or 4 (`OP_SQUAD = 4`), on a
server 100 (`SERVER_TEAM_OP = 50` × 2).

## 2. Match flow — combat operation
1. **Warm-up / lobby:** a dedicated server waits `OP_LOBBY = 60 s` (`--wow-op-lobby`); on a device the
   team-match warm-up (`MatchRules.warmup`, 5 s) applies.
2. **Plane:** `_drop_in` puts everyone in the plane (`plane_model.gd`, the hold and ramp in the
   uncommitted `plane_hold.gd`); `_tick_plane`: bots jump at their own point; anyone still aboard is put
   out inside the fighting area (commit `2b2c1593`, Dec 13: up to 170 m before the far edge). Jump
   allowed once the ramp is down (uncommitted HUD change).
3. **Drop:** free fall and parachute (`chute_model.gd`, `prone_drop.gd`, sky audio); hard landings hurt
   (`_rpc_hard_landing`); "every drop different" (Dec 11).
4. **Zone:** `ShrinkingZone.PHASES`, 8 phases: first wait 180 s then close 240 s … last 15 s; damage
   outside 0.4 → 16 HP/s; first wait counts from the last landing. Red zones (`start_red_zone`) and
   haboob sandstorms are scheduled events.
5. **Loot:** `_place_loot` at round start: every open house of the area (`CityMap._loot_places`),
   upstairs and roofs, town courtyards, street corners (600 street places since Dec 13; Dubai
   ~1,450-1,580 things, Riyadh ~1,698, commit messages). Kinds (`KIND_*`): guns with magazines, ammo,
   vest, helmet, backpack (levels 1-3 with wear), medkit, bandage, syringe, pills (energy), frag/smoke/flash,
   compass, attachments (`KIND_ATTACH`: suppressor, compensator, extended magazine, grip). Light ring
   under loot (`loot_ring.gd`), gold minimap dots within 70 m (Dec 13). Airdrop at `AIRDROP_AFTER = 50 s`
   (red smoke).
6. **Pickup:** server-checked reach `PICKUP_REACH = 2 m`, height ±1.5 m (`pickups_in_reach`,
   `_server_pick_up`); use button context (`use_context`: pickup, car, exit, revive, door); nearby list
   and backpack page (`hud_nearby.gd`, `hud_backpack.gd`).
7. **Death crates:** a killed player's things lie round a crate (`KIND_CRATE`, `death_crate_things`,
   `_by_a_crate`, `_clear_empty_crates`), kept outside the `PICKUPS_MAX = 20` cap; taken from the crate
   via use/nearby list, not by walking over. Owner reports the loot button missing at killed players
   (fix in progress, **NOT VERIFIED on the phone**).
8. **Knock-down and revive:** first fall knocks a player with standing mates (`BLEED_HP = 100`,
   `BLEED_RATE = 4 HP/s`), crawl only; a mate revives in `REVIVE_TIME = 5 s` within `REVIVE_REACH = 1.6 m`
   to `REVIVED_HP = 25`. Then spectate a mate (`spectate_cam.gd`) or killer card; killcam
   (`killcam.gd`).
9. **End:** last squad standing; run card (`_send_runs`, `_rpc_run_card`); XP with a transaction id
   (`_award_on_results`, `_rpc_match_xp`).

## 3. Squads and social
- Squad codes (`core/match/squads.gd`, 6 chars, no ambiguous letters): same code → same team while it
  has room. Squad markers, squad voice channel (Dec 11), PUBG-style squad screen (Dec 14).
- Voice chat: team / all / squad, push to talk, server-routed, mute (`voice.gd`, `voice_mic.gd`,
  `core/net/voice_codec.gd`).
- Outfits/wardrobe (protocol 33), challenges (daily/weekly, `core/challenges.gd`, `data/challenges.json`,
  27 entries; stored on the device).

## 4. Bots (`scenes/range/bot_brain.gd`, 1,068 lines; `core/ai_senses.gd`)
- Same input path as players (one `NetInput` per tick through the same simulation).
- States: patrol → investigate → combat → search; sight cone + line, hearing, reaction time, aim error
  that settles, bursts, recoil control, cover with peek, grenades at hidden players, door pushing,
  technical driving (`_bot_technical`).
- Difficulty (`Settings.bot_difficulty`) changes reaction/aim/awareness only; damage parity with the
  player's best gun (`parity_factor`, v14). Throttled by distance (`BOT_THINKS_*`, `BOT_MOVES_*`).
- No navigation mesh: street routes (`CityMap.route`) and straight lines (`docs/GAMEPLAY_AUDIT.md`).
- Tests: `run_bot_tests.gd`, `run_bot_ttk_tests.gd`, `tests/unit/test_bot_brain.gd`, `test_bot_parity.gd`.

## 5. Weapons and damage model
- Built-ins `data/weapons/{rifle,pistol,dmr,shotgun}.tres` (indices 0-3) + catalog firearms with a
  model (`WeaponCatalog.playable()`): 100 rows in `data/weapons/catalog.json` (assault rifle 18, SMG 14,
  sniper 10, DMR 8, shotgun 10, LMG 8, pistol 12, launcher 4, melee 8, throwable 8), drawn with 10
  models; level unlocks (`level`).
- `WeaponData` fields: damage, headshot ×2 / legs ×0.75 (defaults), falloff start/end and min factor,
  max range, bullet speed (0 = hitscan; else simulated with drop, `bullet_path`, `_step_bullets`),
  pellets and spread, rpm, magazine/reserve, reload times (per-round option), ADS time, spread
  (hip/ADS/move/air/crouch/bloom), recoil, equip time, sounds.
- Fire modes and "simple fire" (auto-trigger on enemy under crosshair, `auto_trigger`,
  `run_fire_mode_tests.gd`); aim assist on touch (`core/weapons/aim_assist.gd`).
- Armour: vest/helmet levels 1-3 with shares and wear (`NetPlayer.VEST_SHARES`), backpack capacity
  (`Loadout.max_of`).
- Wounds: arm hit raises kick and spread; leg wounds; stamina shakes aim (`net_player.gd`).
- Explosives: frag/smoke/flash (`grenade_sim.gd`, `_server_flash`, `_blast` with roof cover), rockets
  from technicals, mortar streak (`MORTAR_STREAK = 5`), UAV streak (`UAV_STREAK = 3`).
- Melee: fists (`_server_punch`); catalog melee rows not playable.
- Hit tests: analytic, lag-compensated (see ARCHITECTURE.md §4). No wall penetration.

## 6. Inventory (`core/net/loadout.gd`, `hud_backpack.gd`)
Slots: primary, pistol, second primary from the ground; holster (fists, `HOLSTER_SPEED = 1.06`);
throwables by count; bandages/kits/syringe/pills (PUBG-style timings, `HEAL_CAP`); attachments
fitted to carried long guns; backpack level limits counts. Drop and take via `_rpc_drop`, `_rpc_pick`.
Backpack page: three columns (ground, bag with counts/max, gear with level badges). Life-mode items
are separate (`core/item_catalog.gd`, `data/items.tres`).

## 7. Vehicles (`scenes/range/vehicle.gd`, 370 lines)
Kinds `CAR`, `TECHNICAL_MG`, `TECHNICAL_ROCKETS`; server-driven (`_tick_vehicles`, `_server_enter_vehicle`,
seats, `_run_over`), sent unreliable-ordered (`_rpc_vehicles`); models `car_model.gd` (Sketchfab sedan
and pickup, CC-BY), parked cars (`parked_car.gdshader`), technicals' gun mounts (`gun_mount.gd`);
engine and door sounds. Placement near team starts (`_place_vehicles`). The vehicle is an
`AnimatableBody3D` (`class Vehicle`) moved by the server's own model (`sync_to_physics = false`, layer 1,
mask 0, eased to the server's transform on clients), not `VehicleBody3D` (details NOT VERIFIED).

## 8. Signature systems (beyond PUBG/CoD parity)
Falcon (scout bird, `core/net/falcon_sim.gd`), haboob sandstorm (`haboob_sim.gd`), caravan escort/raid
(`caravan_sim.gd`), the town that remembers (`core/district_memory.gd`), navigation by stars and found
compasses, bounty hunt (`core/match/bounty.gd`), heirlooms; described in `docs/IDEAS.md` and DECISIONS
(2026-11-27 entries).

## 9. Test coverage snapshot (last logged numbers, not re-run for this audit)
Unit `run_tests.gd` 610 tests, city 517, movement 95 (`PROGRESS.md` 2026-12-12 night); op 61, net 146,
match 45 (same week). In the cloud checkout three unit tests fail on missing audio imports
(`reports/gulf_modern-part12.md`, Dec 13/14); city runner 549 ok on the gulf_modern branch (same report).
