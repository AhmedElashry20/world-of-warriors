# Known issues

Each team part adds its own section; append, don't rewrite.

## Weapons, effects and sound (feature/weapons-audio), 2026-12-14

- A grenade thrown in the first few seconds after spawning draws its smoke tiny: the warm-up's
  small particles are still alive when it goes off (`RangeFx._restore_blasts` waits for them).
- Sound mixing and particle costs are measured on the build machine, not on a phone yet.
- In a firefight, bullet impacts are cut or skipped on purpose (at most 4 at once) so shots and
  grenades keep their sound.
- The fire-mode switch works from the keyboard (L) and the network; the touch button and the HUD
  icon that shows the mode (icon only, no names) are not drawn yet.
- Bots fire in their weapon's first mode; they do not switch modes.
