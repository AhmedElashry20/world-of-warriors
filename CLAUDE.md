# World of Warriors — Project Memory for Claude Code

> Put this file at the root of the game repository. Claude Code reads it at the start of every session.
> The project owner writes in Arabic (Egyptian dialect). Reply to him in Arabic, keep code, identifiers, commits and docs in English.

## 0. Current state of this repository

This repository is the **Godot 4 systems test bed**, not the Unreal client. Unreal Engine 5 cannot run on the owner's
current Mac (Metal 2 GPU, no Windows PC), so the decision recorded in `docs/DECISIONS.md` is:

- Build and verify the game **rules** here (`core/` is engine-neutral, headless-tested, server-ready).
- Port the rules, data and tests to the Unreal project: since 2026-11-01 on **Unreal Engine 4.27.2 on the owner's Mac**
  (docs/DECISIONS.md; the code is kept buildable on 5.x for a capable PC later).
- Photoreal art, vehicles and realistic weapons are deferred to Unreal.
- Renderer: `gl_compatibility` only. Forward+ crashes on this GPU (re-tested 2026-10-20 on Godot 4.7.2:
  Vulkan/MoltenVK rejects `metal3.2`; the Metal driver is Apple Silicon only). Target: stable 60 fps.

Run the tests:

```
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_tests.gd
/Applications/Godot.app/Contents/MacOS/Godot --path . --resolution 1280x720 -- --wow-autoplay --wow-save-dir=<dir> --wow-shots=<dir> --wow-lang=ar
```

Network test (server + two clients over real ENet sockets, one process):

```
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/run_net_tests.gd
```

Online range by hand: one window `-- --wow-host`, another `-- --wow-join=127.0.0.1` (or the main menu).
Frame-rate probe: add `--wow-probe=<dir>` to both and `--disable-vsync` to the host.

macOS has no `timeout`; wrap long runs in `perl -e 'alarm 200; exec @ARGV' ...`.

## 1. What we are building

WORLD OF WARRIORS (عالم المحاربين) is a **realistic first-person shooter (Call of Duty-class gunplay) in an online open world**, a photorealistic action game for Windows PC, Android and iOS, built in **Unreal Engine 5 (C++ + Blueprints)**.

- Every player starts as a fictional **18-year-old** with **50% combat proficiency** and lives a whole life journey into a professional warrior.
- Three play styles share one character and one progression:
  1. **Life mode** (GTA / RDR2 feel): persistent world, jobs, economy, homes, vehicles, story and side missions, factions, AI citizens with daily routines, real players in the same world.
  2. **Combat operations** (PUBG / Arma feel): separate matches, squads of 1–4, shrinking zone, loot, extraction.
  3. **Squads and clans**: invite, matchmaking, faction membership, shared missions and storage, group reputation.
- The owner's bar is "it must feel like real life": real bodies and faces, air you can feel (wind, dust, heat), ground you can feel (sand vs road vs rock), hunger, thirst, fatigue, injury, fire, food.

A browser prototype (three.js) already exists and is the **gameplay reference** for systems and numbers: `reference/world-of-warriors-prototype.html`. Port its rules, not its code.

## 2. Non-negotiable rules

1. **Never claim** a build, test, deployment or feature works without real evidence (build output, test output, a run). Say exactly what ran and what did not.
2. **Inspect before you act**: engine version, installed SDKs, existing files. Never overwrite useful work without reading it first.
3. **Online from day one**: every new system (movement, weapons, damage, inventory, needs, AI, saves) is
   designed for multiplayer when it is first written: state owned by the server, clients send inputs, and it
   is tested with a server plus at least one client. No single-player-only shortcuts to retrofit later.
   **Server-authoritative**: the client renders and sends requests. The dedicated server decides movement validation, damage, inventory, loot, rewards, currency, progression, mission state and AI decisions. Never trust client-sent damage, currency or item ownership.
4. **Idempotent economy**: every reward, purchase and loot pickup carries a unique transaction id; no duplicates, no negative currency, no lost items on disconnect.
5. **Data-driven content**: weapons, items, missions, NPC archetypes, surfaces and needs tuning live in Data Assets / Data Tables, not hardcoded.
6. **No hardcoded user-facing strings**: everything through Unreal localization string tables with stable keys. Arabic (RTL, correct shaping) and English from day one.
7. **Licensed assets only**, provenance documented in `docs/ASSETS.md`. No real weapon or vehicle brand names or logos. Reference images from the owner are for art direction only, never copied.
8. **No hidden backdoors**, destructive admin commands or undocumented data wipes. Admin actions need explicit permissions and audit logs.
9. Build the **smallest complete playable slice** first. Do not skip a milestone whose gate has not passed.
10. If a tool, SDK, asset or service is missing, say so plainly, implement the independent parts, and document the blocker.
11. Ask the owner only when a decision truly blocks progress; otherwise pick a sensible default and record it in `docs/DECISIONS.md`.

## 3. Realism stack (Unreal Engine 5)

| Area | Use |
| --- | --- |
| People | MetaHuman (body type, face, hair, skin), age morphs over time |
| Motion | Motion Matching + motion-capture sets: walk in sand, walk into wind, uphill, crouch, swim, melee |
| Light | Lumen GI + physical sky / Sky Atmosphere, real night, fire lighting |
| World | Nanite + Quixel Megascans, World Partition + Data Layers |
| Air | Volumetric Fog / Clouds, Niagara dust, sandstorms, heat haze, smoke |
| Water | Water plugin: sea waves, flowing river, underwater |
| Physics | Chaos: vehicles, destruction, cloth (tents, clothes in wind) |
| Audio | MetaSounds, spatial audio, surface-based footsteps, wind ambience |

Mobile gets its own scalability profile (no Lumen/Nanite assumptions); test on real devices.

## 4. Game rules to port from the prototype (starting values, tune later)

**Character**
- Attributes: Strength, Agility, Endurance, Reflexes, Stamina, Tactical awareness. Start 5 each, +6 points at creation, max 9 at creation, max 20 total.
- Skills 0–100: Melee, Marksmanship, Tactics, Fitness. All start at 50. Gain = base × (1 − skill/100)^1.3 (diminishing returns), only from the relevant activity.
- Combat proficiency = 0.35 × Melee + 0.40 × Marksmanship + 0.25 × Tactics. It is **not** a win chance.
- XP to next level = round(100 × level^1.5); each level gives 1 attribute point.
- Max HP = 80 + 4 × Endurance. Max stamina = (70 + 6 × Stamina) × agePhysical × (1 − fatigue × 0.004) × (food < 25 ? 0.8 : 1).
- Carry capacity = 20 + 1.5 × Strength kg; over capacity = −35% speed.
- Name: 2–16 chars, letters/digits/spaces; no real identity data. Age 18 is a fictional attribute.

**Aging** — in-game calendar with configurable time acceleration. Physical factor = 1 until 28, then −1%/year, floor 0.8. Tactical wisdom bonus = min(15%, (age − 18) × 0.8%). Aging is a shift in play style, never a punishment.

**Needs (0–100)**
- Food −1.6 per in-game hour; Water −3.2/h (−4.4/h between 10:00–17:00, −2/h at night); ×1.8 sprinting, ×1.5 swimming.
- Below 25: food → max stamina −20%; water → stamina regen −40%. Below 5: HP drains (water 0.6/s, food 0.35/s).
- Food items: dates, bread, canned, water bottle, raw meat (must be cooked at a fire; eating raw adds fatigue), grilled meat. Wells and rivers refill water; sea water is undrinkable.

**Injury** — below 30% HP the player is Injured: −25% speed, no natural regen above 30% until a medkit. Unreal version: per-limb injuries, bleeding, fractures, limp animation.

**Wind** — direction drifts slowly, gusts 3–17 m/s. Moving into the wind: up to −32% speed and extra stamina/fatigue; with the wind: up to +6%. Drives dust, foliage, cloth, flags, ambience. Unreal adds sandstorms and long-range bullet drift.

**Surfaces** (speed / stamina multiplier): road 1.00/1.00, mountain gravel 0.95/1.05, grass 0.95/1.00, rock 0.90/1.15, sand 0.86/1.25, shallow water 0.70/1.30. Slope: uphill −(grade × 1.8) up to −65%, downhill up to +12%. Footstep audio and VFX per surface.

**Swimming** — when water depth > 1.2 m: 42% speed, no weapons, stamina drain; at 0 stamina the player starts drowning.

**Combat** — headshot ×2. Spread grows with movement, sprint, fatigue; shrinks with crouch, Marksmanship, Reflexes. Melee damage scales with Strength, Melee skill and age factor. Armor vest −35% damage and loses condition per hit. Camera mode (1st/3rd person) never changes hit detection: always resolve from the server.

**Enemy AI** — patrol → investigate (sound) → combat → retreat by morale → search. Sight cone and range shrink at night, when the player crouches, and with the player's Tactical awareness. No knowledge of the player without sight, sound or a teammate's report.

**Death** — evacuation to base, −20% money, gear kept (Life mode). Combat operations: loot drops for the killer.

## 5. Architecture

```
Source/WorldOfWarriors/
  Core/  Characters/  Combat/  Inventory/  Progression/  Survival/  Environment/
  Missions/  AI/  Vehicles/  Networking/  Persistence/  UI/  Localization/  Tests/
```
Adapt to Unreal module conventions. Clear interfaces, minimal coupling, no circular deps.

- **Client**: rendering, input (Enhanced Input), camera, UI (UMG / Common UI), prediction.
- **Dedicated server** (needs a source-built engine): authoritative gameplay, 16–32 players per instance at first, raised only after load tests.
- **Backend**: versioned HTTPS API (FastAPI candidate) + PostgreSQL (+ Redis only if needed): accounts, characters, inventory, missions, economy, audit log. Migrations for every schema change; daily backups.
- **Identity / sessions**: Epic Online Services or equivalent, verified for the chosen engine version before relying on it.
- **Anti-cheat**: Easy Anti-Cheat candidate + server validation + rate limits.
- Secrets only in environment / secret manager, never in the packaged client or the repo.

## 6. How to work in this repo

1. Start every session by reading this file, `docs/DECISIONS.md` and the last entry of `docs/PROGRESS.md`.
2. Work milestone by milestone (A → G, see `docs/MILESTONES.md`). Do not start the next one until the current gate passes.
3. Small focused changes, review your diffs, don't rewrite stable systems for a small fix.
4. Build and run the tests that exist; add Unreal Automation tests for game rules (numbers in section 4).
5. Git + Git LFS for binaries. Commit in small logical steps with clear messages.
6. End every session by appending to `docs/PROGRESS.md`:
   - completed features
   - files created or changed
   - real build and test results (copy the relevant output)
   - known defects and blockers
   - manual steps the owner must do
   - next prioritized task
