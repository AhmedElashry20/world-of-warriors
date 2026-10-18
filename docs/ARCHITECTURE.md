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

- **Combat proficiency** = weighted mean of combat skills (melee 40%, ranged 30%, defence 30%).
  It starts at 50 and describes training level, not a chance to win.
- **Training** gains shrink as a value approaches its cap, and repeating one activity on the same
  in-game day gives less each time (daily soft limit). Gains also give XP.
- **Aging**: physical attributes mature until 27, hold, then decline from 33; a year of regular
  training cancels most of the decline. Tactical sense grows every year.
- **Saves**: 3 slots, atomic write, previous save kept as `.bak`, SHA-256 checksum, schema
  version with migration hook. Loaded values are type-checked and clamped.
- **Server readiness**: scenes never change character data directly; they call
  `GameState.train(...)`. In Milestone C that call becomes a request to the dedicated server.

## Roadmap

- **A — Environment and architecture** ✅
- **B — Playable character** ✅ creation, FP/TP camera, movement, stamina/fatigue, training, HUD, save/load, Arabic/English
- **Realism systems (in progress)** ✅ wind (`core/wind.gd`: wandering direction + gusts; headwind slows,
  costs effort and builds fatigue; palms, flag and dust follow it) ✅ ground (`core/terrain.gd`: soft sand,
  packed earth, paved road, rock; uphill slower and costlier than downhill). Next: hunger/thirst,
  food and water, fire, rivers/sea, forests, licensed art (docs/ASSETS.md)

This Godot build is the systems test bed. The final photoreal client is planned for Unreal Engine 5
(MetaHuman, Lumen, Nanite/Megascans, Chaos Vehicles); rules here are kept engine-neutral so they
can be ported and checked against the same tests.
- **C — Multiplayer**: Godot dedicated server, two clients, server-authoritative damage
- **D — Persistent gameplay**: inventory, weapons, loot, missions, backend
- **E/F/G** — world vertical slice, mobile builds, scale and release
