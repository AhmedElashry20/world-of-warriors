# Implementation status

Each team part adds its own section; append, don't rewrite.

## Weapons, effects and sound (feature/weapons-audio), 2026-12-14

Audit and measurements: `docs/WEAPONS_AUDIO_AUDIT.md`.

- **Done:** weapon numbers in data (`data/weapons/*.tres`, the owner's 100-row catalog), recoil
  pattern, pellets, ADS, reload, switching, sprint-out, attachments, armour levels, server-side
  damage, bots with the player's exact damage, rate and recoil; pooled muzzle flashes, tracers,
  impacts by surface, 64 bullet holes, spent cases, grenade blasts; shot sounds close and far,
  suppressed, echoes, the player's own shot on a compressed bus, footsteps by 7 surfaces, indoor
  and outdoor reverb, shots behind walls muffled, ambience.
- **Today:** world sounds ranked so shots and grenades are no longer cut in a firefight (0 cut,
  was 140 of 166 shots and every grenade); grenade marks and flashes pooled and compiled at spawn
  (the first grenade's 27 ms hitch gone); `tools/fx_cost_probe.gd` measures draw calls, particles,
  voices and mixing per scene.
- **Next:** attachment numbers into data, armour piercing per weapon, fire-mode switch (single,
  burst, auto), phone numbers for mixing and particles.
- **Tests:** `tests/unit/test_fx_budget.gd` (9).
