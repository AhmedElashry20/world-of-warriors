# The new MacBook Pro (M5 Pro): what runs there, and how today's work carries over

> For the owner and both Claudes. Written 2026-11-01, when the owner said he is buying an M5 Pro.
> On the old Mac (a 2015 Intel MacBook Pro on macOS 15 through OpenCore), every Metal path crashes:
> Unreal 4.26, 4.27 and 5.8, Unity 6, and Godot's Forward+ (DECISIONS.md, 2026-11-01). Only
> OpenGL runs, which is why the game is in Godot's Compatibility renderer. An Apple-silicon Mac
> runs all of them natively on Metal.

## The engine there: Unreal Engine 5, with the Godot game kept as the playable reference

- **Unreal Engine 5** is what the owner asked for ("STALKER 2's graphics and movement", "CoD
  console clips as the bar"): Lumen light, Nanite detail, virtual shadow maps, MetaHuman-grade
  characters. Its Mac editor needs Apple silicon, which the M5 Pro is.
- The other Claude's UE5 project is already in the repo (`unreal/` on the branch `unreal-start`),
  set for UE 5.7. It opens there as it is.
- The Godot game stays the reference while Unreal catches up:
  - its rules have tests (unit 190 and the suites), and the Unreal version must give the same
    numbers;
  - it stays the version people can play until then.
- Godot's own Forward+ renderer also runs on the M5 Pro (Metal), so Godot gains its high-end
  look there too if Unreal is ever set aside.

## To install on the M5 Pro (the owner signs in and pays where needed; never the Claudes)

1. **Xcode** (latest, from the App Store) and its command-line tools; Metal is built in.
2. **Git and Git LFS** (`brew install git-lfs`), then clone `AhmedElashry20/world-of-warriors`.
   The textures, models and sounds come through LFS.
3. **Epic Games Launcher**, signed in with his Epic account, then **Unreal Engine 5.7** (the
   project's version; a later 5.x can open it after an upgrade) with the Android and iOS
   target platforms ticked. About 60 GB.
   - If the first download stops with MD-DL-200: in the launcher's
     `Contents/UE/EpicGamesLauncher/Config/DefaultEngine.ini`, raise `HttpTotalTimeout` from 30
     (it cut the big manifest on 2026-11-01).
4. **An editor for C++:** JetBrains Rider (free for non-commercial use) or Visual Studio Code with
   the C++ extensions; Xcode works too.
5. **Android Studio**, then from its SDK Manager the versions Epic names for UE 5.7: Android SDK
   Platform 35, Build-tools 35.0.1, NDK r27c (27.2.12479018), and Java 17 (the engine's
   `SetupAndroid.command` is the final word).
6. **Godot 4.7.2** (the version this repo uses), to run the reference game and its tests.
7. **Blender** (free), for the models: FBX/glTF in and out between the two engines.
8. **Claude Code**, so this side can work on it directly (`npm install -g @anthropic-ai/claude-code`
   or the Mac app).

## What is done now so the work moves over, not redone

- **Data as plain JSON** that any engine reads:
  - `data/maps/*.json`: the cities from OpenStreetMap;
  - `data/story/*.json`: the missions;
  - `data/export/*.json`: weapons, balance, items, match rules, written by
    `tools/export_neutral.gd`. `tests/unit/test_export.gd` fails if they fall behind the .tres
    files.
  - Unreal reads these into DataTables, so the numbers are the same in both.
- **Models and textures in neutral formats:**
  - FBX/glTF models (NIMR, weapons, props);
  - Poly Haven and ambientCG textures at 2K, with 4K kept where downloaded;
  - HDR skies.
  - Nothing that matters is only in a Godot format.
- **Rules in tests:** the movement, damage falloff, armour, healing, the circle, the plane and the
  parachute each have checks with numbers. The Unreal version is right when it gives the same
  numbers.
- **The map builder's lessons** (DECISIONS.md and PROGRESS.md):
  - walls wound outwards;
  - windows merged into each building's mesh;
  - the camera kept out of walls;
  - nobody put out of the plane past the map's ground.

## The first week on the M5 Pro

1. Clone, pull LFS, open the Godot game. Check that the tests pass and the look on Forward+.
2. Open `unreal/` in UE 5.7. Build, and run the other Claude's first map.
3. Unreal reads `data/maps/riyadh.json` and `data/export/*.json`. Riyadh's street is compared
   side by side with Godot's (as was done in Unity on 2026-11-01, `docs/shots/godot_vs_unity_*`
   on the branch `unity-start`).
4. Then the systems in the order the game needs them: movement, weapons, damage, bots,
   multiplayer, the phone build.
