# World of Warriors — Unreal Engine 5 client

Started 2026-10-30 (the owner: "the same performance as the video, graphics and movement";
the reference is S.T.A.L.K.E.R. 2). The Godot project at the repository root stays the systems
test bed; this folder is the final client (CLAUDE.md, docs/DECISIONS.md).

**Nothing here has been opened in Unreal yet.** No machine in hand runs Unreal 5: the owner's
Mac is an Intel Mac (Unreal refuses it) and the cloud session has no GPU. What runs needs a
Windows PC with an RTX-class GPU or a cloud GPU machine: `docs/UNREAL_SETUP.md`.

## What is here

| Path | What | Checked |
|---|---|---|
| `Source/WorldOfWarriors/Rules/` | The game rules in standard C++ (no Unreal types): character creation, names (Arabic and Latin), progression and aging, needs, stamina and fatigue, injury, carry load, surfaces and slopes, wind. Ported from the Godot `core/` with CLAUDE.md section 4's numbers. The server and the client call the same functions. | Yes: `RulesTests/`, built with g++ 13 and clang with `-Wall -Wextra -Wshadow -Wconversion -Wsign-conversion -Werror`, and under AddressSanitizer + UBSan. |
| `RulesTests/` | The Godot unit tests for those rules (test_progression, test_rules, test_needs, test_environment), check for check. | Runs anywhere: see below. |
| `Source/WorldOfWarriors/Tests/` | Unreal Automation tests of the headline numbers. | Not compiled yet (needs Unreal). |
| `WorldOfWarriors.uproject`, `Source/*.Target.cs`, `*.Build.cs` | The project, the game module, game / editor / dedicated server targets. Engine 5.7. | Not compiled yet. |
| `Config/DefaultEngine.ini` | The look: Lumen GI and reflections (hardware ray tracing where the GPU has it), Nanite, virtual shadow maps, TSR, DirectX 12 SM6; the mobile renderer for phones; Android SDK 26-35, arm64, Vulkan. | Not opened yet. |
| `Config/DefaultGame.ini`, `DefaultInput.ini` | Project name, Arabic and English cultures, Enhanced Input. | Not opened yet. |

## Run the rules' tests (any machine with a C++17 compiler and CMake)

```
cmake -S unreal/RulesTests -B build/rules
cmake --build build/rules
build/rules/wow_rules_tests
```

## Next

1. On the Windows machine: open the `.uproject`, let it build, run
   `Automation RunTests WorldOfWarriors.Rules`; fix anything Unreal's compiler finds.
2. Unreal adapters: a `UWowBalance` data asset that fills `Wow::Balance` (CLAUDE.md rule 5),
   item and surface data tables, the character component on the server calling the rules.
3. The first playable slice: a first-person character with Enhanced Input, server-authoritative
   movement with client prediction (Character Movement Component), one weapon, a test map lit
   with Lumen; frame rate measured on the target GPU before any art goes in.
4. Art direction after the frame-rate budget: Megascans ground and walls, real trees, MetaHuman.
