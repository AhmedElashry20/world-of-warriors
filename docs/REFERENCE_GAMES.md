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

## Seen in a Call of Duty Mobile match (Frontline, 10 players, 3 minutes recorded)

Played through adb at the owner's request (he accepted the risk to the account). The play was
blind, so mostly walls were seen, but the whole HUD was readable.

- **Top left**
  - Team emblem and the score as two bars, blue ours and red theirs, with numbers (4 / 1).
  - The match clock (09:36) and "points to win: 40".
- **Top right**
  - A square minimap, north up: teammates blue, objective drops yellow.
  - The place name under it ("special forces base", "weaver's shop"); it changes as you move.
  - Ping (41 ms) in green; settings gear; team voice speaker and mic buttons.
- **Right side**
  - The operator-skill wheel: a ring that fills with time and kills (12%, then 37% ...).
  - A tip "press to use the skill" when it is full.
  - Fire, aim, crouch and prone, reload, sprint, chat and ping-marker buttons.
- **Bottom centre, left to right**
  - Three scorestreak slots (greyed until earned).
  - The weapon slot (`40/160`, framed yellow) and the knife (`-/-`).
  - A round grenade button with its count.
  - Under them the health bar labelled "health", and the score (400) at its left end.
- **Left**: the kill feed, killer and victim names with the weapon picture between, in team colours.
- **Messages in the middle, coloured**
  - "low ammo" (yellow) and "reloading" (green).
  - The weapon icon turns orange when low and red when the magazine is empty.
- **Hits**
  - Bullets striking walls throw big white dust puffs.
  - Taking fire blurs the edges of the screen.
  - Aiming shows the sight's frame big in the middle, and the aim button becomes a red X.
- **Pace**: the match started at once with no waiting room, and the score went 4-1 to 12-12 in 3 minutes.

## Seen in Call of Duty Mobile's battle royale (the owner playing, 3 minutes recorded)

- **The start**
  - Inside the plane: the squad walks about the cabin.
  - Then the plane over the map with the other planes and helicopters.
  - The jump: a free fall with the map's place names written over the ground ("stadium", "plant" ...).
  - A marked landing spot (a star with the distance), and an altitude line at the right.
  - The parachute opens low; you land on a roof.
- **Looting**
  - Crates glow when opened.
  - Walking over things picks them up, each shown as a line at the left ("light ammo x20", "picked up AK117").
  - Cash shows as "C 800" floating where it was taken.
  - A "nearby" panel at the right lists what is around: weapons and perks, each with its icon and a short description.
- **HUD**
  - Health "100/100" and armour top left; a compass strip with the bearing in numbers top middle.
  - Minimap top right, with the circle timer and the distance to the safe zone under it.
  - A big round heal button (red cross) at the right.
  - Weapon slots bottom middle, now three: a primary, a secondary and the knife or launcher, each with ammo.
  - Health and armour bars under them; the money and the kill count at the left of them.
- **Zone**
  - "Enter the safe zone within 30 s" as a banner.
  - A red damage tint when outside, and a warning icon with the timer.
- **Others**: the kill feed at the left lists every kill in the match; red marks show where shots come from.
- **Later in the match** (a second 3 minutes)
  - Open country: tall grass and pines everywhere, a river with a steel bridge, a harbour with cranes and containers.
  - Inventory panel at the right: the weapon with its attachment slots, and the backpack in a grid.
  - Pick-up list grouped by kind (ammo, grenades, gear), each with a line of description.
  - A buy station crate: weapons, gear and streaks priced in the match's cash (C 2100 ... C 49000).
  - A big map that opens over the left half: the circle, the next circle and the path to it.
  - An airstrike called with a tablet held in the hands; a red banner warns "airstrike incoming".
  - "Players left" and kills top left; a red bar at the top of the screen marks where shots come from.

## Done here so far, in that spirit

- **Controls:**
  - A touch stick that rests in place, fire on both sides, prone, and a layout editor.
  - Size, opacity and aim-sensitivity settings.
  - Turning by swipe speed, and its own sensitivity while firing (Oct 25).
  - Fire modes: the fire button, simple (fires when the crosshair is on an enemy, judged by the server like any shot), and ADS fire (Oct 25).
- **Views:**
  - Third person, with the camera kept out of walls (Oct 26).
  - The whole map on the right half of the screen.
  - A grenade you aim before throwing.
- **HUD:**
  - Weapon slots at the bottom centre with ammo and silhouettes; low-ammo colours and words.
  - Score bars at the top left, and the squad list with health bars.
  - Kill feed with weapon pictures.
  - Scorestreak slots.
  - The place name on the minimap.
  - Gunfire marked on the compass.
  - A clear end of match with your stats and a back-to-menu button (Oct 25-26).
- **Graphics page:** frame-rate cap, shadows on/off, explosion shake on/off. A hint when the game is slow on a tier chosen by hand (Oct 26).
- **World:**
  - Grass on open ground, natural palms, parked cars, furnished houses.
  - Feet that keep to the ground.
  - Soldiers carrying the rifle at the low ready.
  - Townspeople running into houses at gunfire.
  - Audible footsteps.

## Next, from this list

1. Sensitivity presets (low / medium / high) and gyroscope aiming (needs the phone to check).
2. After match: a rank card and the team on a stage, as PUBG's.
3. Combat operations: an inventory panel (the weapon's attachment slots, a backpack grid) and a buy station.
4. The owner's own idea (see the GDD in his downloads): control points at a city's landmarks, starting with Riyadh.
