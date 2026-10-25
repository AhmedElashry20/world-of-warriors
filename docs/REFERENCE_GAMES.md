# What we take from PUBG Mobile and Call of Duty Mobile

The owner (2026-10-25): until the basics are done, the game should play like these two; his own
idea comes after. We take **mechanics and layout ideas only**. No art, names, logos, sounds or
screens from them go into the repo (CLAUDE.md rule 7). The owner's phone was watched over adb
(screen recording and screenshots, kept outside the repo). Nobody played a match through adb:
that would risk a ban on his account.

## Seen in PUBG Mobile (a classic match, 3 minutes recorded, and the after-match screens)

- **HUD**
  - Team list top left: number, name and a health bar for each player.
  - Players left and kills top left; compass strip along the top.
  - Minimap top right, with the zone timer under it.
  - Weapon slots bottom centre (ammo `40/180` per slot, the selected one framed).
  - Health bar under the slots; heal and throwable slots either side.
  - Kill feed on the left with weapon icons.
- **Buttons**
  - Plain white silhouettes on dark round glass: bullet (fire), crosshair (aim), crouching and lying figures, a jumping figure, knife.
  - Fire on both sides; a "first person / third person" toggle beside the left thumb.
  - Map and settings small at the top right.
- **World**
  - Tall grass and bushes everywhere on the ground, many trees.
  - Distant red-roofed houses; vehicles in the fields.
- **After death**
  - Rank card (`#48/99`) with "continue" and "watch replay".
  - Then the team on a stage with their results.
  - Then rewards, then the level-up screens, then the lobby.

## Seen in Call of Duty Mobile (lobby and settings, nothing changed)

- **Lobby**
  - Modes listed on the right: ranked, team modes, battle royale, extraction, events.
  - Loadout button bottom right; store and events on the left.
- **Settings tabs**
  - Favourites, Basic, Controls, Audio & Graphics, Sensitivity, User settings.
  - Separate pages per mode (multiplayer / battle royale / zombies ...).
- **Fire mode** (picture cards)
  - *simple*: fires by itself when the crosshair is on an enemy.
  - *ADS fire*: fires when aiming.
  - *advanced*: a fire button.
  - *custom*: per weapon type.
- **Aiming**: "tap to aim" or "hold to aim"; zoom field of view synced to the scope (on/off).
- **Turning**
  - Rotation mode "acceleration": the faster the swipe, the further it turns; value 140.
  - Sensitivity presets (low / medium / high).
  - Separate camera, firing (while shooting) and gyroscope sensitivities.
- **Graphics**
  - Quality preset and frame-rate preset.
  - Toggles: anti-aliasing, real-time shadows, bloom, ragdoll, depth of field.
  - Screen fit (auto / custom).
  - Shader preload.
  - Explosion screen shake on/off.
  - Colour customisation.
- **Custom layout**: "start" opens an in-game button editor; "default" and "copy" layouts.

## Seen in Call of Duty Mobile's training range (40 s recorded, targets only)

- **Weapon and crosshair**
  - Hip view: the rifle big, low on the right.
  - Crosshair: four short ticks round a dot.
  - Aiming (ADS) brings the red-dot sight to the middle, and the aim button turns into a red X to leave it.
- **Bottom centre**: two weapon slots.
  - The rifle shows `29/∞`, the knife `-/-`; the one in hand is framed yellow.
  - A thin health bar runs under them.
  - Switching to the knife plays the hands swapping (about a second).
- **Stick**
  - A ring with a resting thumb disc and small arrows round it.
  - Pushed past the top, a running figure and double chevrons light above it (sprint).
- **Right side**
  - Big fire button (bullet in a crosshair ring).
  - Crouch and prone figures, reload (three rounds with an arrow), aim button, sprint figure.
  - Another fire button on the left.
- **Top left**: match clock and counters (targets hit).
- **Inactivity**: it warns after a while without input ("kicked in 30 s") and then sends you to the lobby.
  The touches sent over adb did not keep it from kicking us, so we play no further through adb.
  The owner plays and the screen is recorded instead.

## Done here so far, in that spirit

- Touch controls with a resting stick and fire on both sides.
- Prone, aim sensitivity, size and opacity settings, and a layout editor.
- Third-person view, the whole map on the right half, and a grenade you aim before throwing.
- Townspeople run into houses at gunfire (PROGRESS, 2026-10-25).

## Next, from this list

1. Fire modes, simple and ADS fire (an assist that fires when the crosshair is on an enemy: server-checked like any shot).
2. Turning by swipe speed (acceleration), with presets, and a sensitivity while firing.
3. Graphics presets on the phone with frame-rate choice and separate toggles (shadows, bloom, ragdoll, shake).
4. HUD as listed above:
   - weapon slots bottom centre with ammo;
   - team list with health bars;
   - kill feed with weapon pictures.
5. Grass on open ground.
6. After-match flow: rank card, team on a stage, XP, back to the menu.
