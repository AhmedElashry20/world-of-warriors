# Architecture

| Folder | Contents | Depends on scenes? |
|---|---|---|
| `core/` | Game rules as plain classes: `CharacterData`, `Progression`, `Vitals`, `GameCalendar`, `NameRules`, `AttributeRules`, `SaveService`, `BalanceConfig`, `InputSetup`, `Loc` | No. Testable headless, reusable on a future authoritative server |
| `data/balance.tres` | Every tunable number (start age, proficiency, XP curve, aging, stamina, speeds, time scale) | — |
| `autoload/` | `GameState` (session, clock, save/load, training entry point), `Settings` (language, controls, graphics) | Thin |
| `scenes/` | Main menu, character creation, test world, player, training dummy, bench | Yes |
| `ui/` | Theme, HUD, pause menu, character sheet, settings panel | Yes |
| `localization/strings.csv` | All player-facing text, English and Arabic, by key | — |
| `tests/` | Headless unit tests + script compile check | — |
| `tools/autoplay.gd` | End-to-end smoke run with screenshots | — |

## Rules worth knowing

The numbers come from `PROJECT_NOTES.md` section 4 and the browser prototype; all of them are in `data/balance.tres`.

- **Attributes** (Strength, Endurance, Agility, Reflexes, Stamina, Tactical) start at 5, plus 6 creation
  points (max 9 each at creation, 20 overall). Each level gives one point to spend on the character sheet.
- **Skills** Melee, Marksmanship, Tactics, Fitness start at 50 and grow only from their own activity:
  gain = base × (1 − skill/100)^1.3, reduced further when one activity is repeated on the same day.
- **Combat proficiency** = 0.35 Melee + 0.40 Marksmanship + 0.25 Tactics. It describes training, not a
  chance to win.
- **Body**: max health 80 + 4·Endurance; max stamina (70 + 6·Stamina) × age × fatigue × food; carry
  20 + 1.5·Strength kg (over it: −35% speed, no sprint); below 30% health the character is injured
  (−25% speed, natural healing stops at 30%).
- **Aging** never edits attributes: the body factor is 1.0 until 28, then −1%/year (floor 0.8);
  tactical wisdom (+0.8%/year, max 15%) boosts Tactics gains.
- **Needs**: food −1.6/h, water −3.2/h (−4.4/h at midday, −2/h at night), ×1.8 sprinting; below 25
  food costs 20% max stamina and water costs 40% regen; below 5 health drains every second.
- **Ground and wind**: surface speed/stamina table, slopes −(grade×1.8) up to −65% and downhill up to
  +12%; wind 3–17 m/s, headwind up to −32%, tailwind up to +6%.
- **Saves**: 3 slots, atomic write, previous save kept as `.bak`, SHA-256 checksum, schema version
  with step-by-step migrations (v3). Loaded values are type-checked and clamped.
- **Server readiness**: scenes never change character data directly; they call `GameState`
  (`train`, `eat`, `drink_flask`, `sleep_until_morning`). In Milestone C those become server requests.

## Roadmap

- **A — Environment and architecture** ✅
- **B — Playable character** ✅ creation, FP/TP camera, movement, stamina/fatigue, training, HUD, save/load, Arabic/English
- **Realism systems (in progress)** ✅ wind (`core/wind.gd`: wandering direction + gusts; headwind slows,
  costs effort and builds fatigue; palms, flag and dust follow it) ✅ ground (`core/terrain.gd`: soft sand,
  gravel, grass, paved road, rock, shallow water; uphill slower and costlier than downhill) ✅ hunger,
  thirst, food, water, campfire cooking, sleep ✅ rules aligned with PROJECT_NOTES.md section 4.
  Next: rivers/sea and swimming, medkit, licensed art (docs/ASSETS.md)

This Godot build is the systems test bed. The final photoreal client is planned for Unreal Engine 5
(MetaHuman, Lumen, Nanite/Megascans, Chaos Vehicles); rules here are kept engine-neutral so they
can be ported and checked against the same tests.
- **C — Multiplayer**: Godot dedicated server, two clients, server-authoritative damage
- **D — Persistent gameplay**: inventory, weapons, loot, missions, backend
- **E/F/G** — world vertical slice, mobile builds, scale and release
