# Known issues

Each team part adds its own section; append, don't rewrite.

## Weapons, effects and sound (feature/weapons-audio), 2026-12-14

- A grenade thrown in the first few seconds after spawning draws its smoke tiny: the warm-up's
  small particles are still alive when it goes off (`RangeFx._restore_blasts` waits for them).
- Sound mixing and particle costs are measured on the build machine, not on a phone yet.
- In a firefight, bullet impacts are cut or skipped on purpose (at most 4 at once) so shots and
  grenades keep their sound.
- Armour takes the same share off every weapon's hit; no armour piercing per weapon yet.
- No fire-mode switch: each weapon is only automatic or only single shot.
