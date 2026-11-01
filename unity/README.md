# World of Warriors — Unity client

The production client moves to Unity (Unreal 4.26/4.27 crash on the owner's 2015 MacBook Pro,
see docs/DECISIONS.md). The Godot project at the repo root stays the rules test bed.

## Open it

1. Unity Hub > Projects > **Add > Add project from disk** > choose this `unity/` folder.
2. Pick the installed editor (Unity 6 LTS recommended). Unity creates `ProjectSettings/`,
   `Packages/` and `Library/` on the first open; commit `ProjectSettings/` and `Packages/`,
   never `Library/`.
3. Render pipeline: URP (the owner's GPU is an older AMD on Metal; HDRP is too heavy).

## Run the rules' tests

Window > General > **Test Runner** > EditMode > **Run All**. The tests are in
`Assets/WorldOfWarriors/Tests/EditMode/RulesTests.cs`: the same numbers as
`unreal/RulesTests` and the Godot `tests/unit`.

Outside Unity (any machine with the .NET 8 SDK): `dotnet test unity/RulesCi`. GitHub Actions runs the
same on every push (`.github/workflows/unity-rules.yml`).

## Layout

- `Assets/WorldOfWarriors/Rules/` — plain C#, no UnityEngine (asmdef `noEngineReferences`): the game
  rules, server-ready (a dedicated server and the client share them).
- `Assets/WorldOfWarriors/Tests/EditMode/` — NUnit tests of the rules.
