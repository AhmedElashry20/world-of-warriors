# Unity plan

Decision (2026-11-01, docs/DECISIONS.md): Unity is the production client; the Godot project stays the
rules test bed. Unity 6 runs on the owner's Mac (macOS 11+, Intel x64, Metal AMD GPU).

## What moves, in order

1. **Rules (done, first round)**: Balance, Character, Progression, Needs, Vitals, Wounds, Terrain, Wind
   ported from `unreal/Source/WorldOfWarriors/Rules` to plain C# (`unity/Assets/WorldOfWarriors/Rules`),
   same numbers, NUnit tests (`Tests/EditMode/RulesTests.cs`). Not yet compiled: needs the owner's
   Unity or the GitHub Actions run.
2. **Combat rules**: Loadout (gear levels 1-3, syringes, pills, boost), Hitscan / zones, WeaponSim
   (spread, recoil, bullet drop), loot tables. Port from core/net and the Unreal rules.
3. **Match rules**: drop, shrinking zone, extraction, squads.
4. **AI rules**: patrol > investigate > combat > retreat > search; sight and hearing.
5. **Data**: `unity/Assets/WorldOfWarriors/Data` generated from the same CSV and balance sources as
   `unreal/Tools/make_data.py` (ScriptableObjects); strings from `localization/strings.csv` through
   Unity Localization (string tables en + ar, RTL shaping).

## Engine choices

- **URP** (not HDRP): the owner's GPU. Target 60 fps at 1280x720.
- **Netcode for GameObjects** with a dedicated server build: server-authoritative, clients send inputs
  (the same model as the Godot NetPlayer / ENet tests). Transport: Unity Transport.
- **Input System** (new), **Cinemachine** for the first/third-person camera (camera never changes hit
  detection: the server resolves).
- Assets: licensed only, provenance in docs/ASSETS.md.

## First playable slice

One desert range scene: a capsule soldier with first-person camera, walk/sprint/crouch/jump driven by
`Vitals`/`Terrain`/`Wind`, needs ticking, one rifle with hitscan resolved on the host, two clients over
Netcode on localhost. Gate: the EditMode rules tests pass, plus a PlayMode test with host + client.

## First-run checklist (the owner)

1. Open `unity/` in Unity Hub (see unity/README.md); say which Unity version.
2. Window > General > Test Runner > EditMode > Run All; send the result (or the Console errors).
3. Commit the `ProjectSettings/` and `Packages/` folders Unity created (or send them to Claude).
