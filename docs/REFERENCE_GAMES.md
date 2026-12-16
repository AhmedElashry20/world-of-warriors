# What we take from PUBG Mobile and Call of Duty Mobile

The owner (2026-10-25): until the basics are done, the game should play like these two; his own
idea comes after. We take **mechanics and layout ideas only**. No art, names, logos, sounds or
screens from them go into the repo (PROJECT_NOTES.md rule 7). The owner's phone was watched over adb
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

## Seen in a whole PUBG Mobile classic round (the owner playing, 9 minutes recorded, Oct 26)

From the lobby to the late game; a frame every 5 s looked at. The recording stays out of the repo.

- **The start:**
  - The lobby; then an island where everyone waits with weapons before the round.
  - The plane: its path is shown on the map; you jump when you choose.
  - The fall is steered. A bar gives the height (1397 m ... 105 m) and the distance to the marked spot; the parachute opens by itself low down.
  - "Follow" a teammate's jump.
- **Looting:**
  - Every house can be entered; items lie on floors and furniture.
  - Standing over items opens a **"nearby" list** at the right, one row per item; a tap takes it, ammo and attachments go up by themselves.
  - A killed player leaves a **crate**: a grid of everything they had, what you can use framed in yellow.
  - Backpack and helmet levels show on the character (helmet on the head, pack on the back).
- **Moving:**
  - **Vehicles:** a motorbike and a monster truck, with gas/brake arrows, boost, horn, "get off" and a seat switch; 100 km/h on the roads.
  - **Climbing onto containers and over walls** (a vault button shows by an obstacle).
  - Doors open with a button ("open" / "close").
- **The circle:**
  - A banner counts down to the next closing ("the play area shrinks in 1:5").
  - A clock under the minimap; the minimap edge red when outside.
  - Smoke grenades used as cover in the open (green smoke).
- **HUD:** players left (97 → 67) and own kills at the top left all the time; the kill feed with weapon icons; the team's names on the right of the screen.

## Seen opening Call of Duty Mobile and PUBG Mobile, from launch to the lobby (Oct 26)

- **Call of Duty Mobile:**
  1. The studio's logo on dark (about 10 s).
  2. The title screen: full-screen key art, the game's logo top left, sign-in buttons along the bottom (guest, its own account, Facebook, Google), the terms' links under them.
  3. Loading: a thin progress bar with the % over the same art.
  4. A daily-reward window over the lobby (closed with its X, nothing claimed).
  5. **The lobby:**
     - one large 3D soldier standing in the middle of a dark, lit street;
     - the player's badge, name and level bar top left, the currencies beside;
     - small icons top right (events, mail, friends, settings, menu);
     - picture cards down the left (an event, the season pass, offers, the shop);
     - the modes down the right, each with an icon and its level;
     - the loadout button and the chat along the bottom.
- **PUBG Mobile:**
  1. The publishers' logos with "Starting…" and the copyright lines.
  2. "Checking for updates", then resources loading with a tip line, over key art.
  3. The season's art with a % bar.
  4. Two or three pages about the new season (a map, pictures), "Next" / "Go".
  5. An age question (left for the owner).
  6. **The lobby:**
     - the player's soldier standing in a 3D place in the middle;
     - a big yellow "Go" bottom left with the mode/map chosen just above it;
     - the profile top left; events and the shop down the right.
- **Ours today:** the title and five buttons over a drawn desert at sunset. No studio logo, no loading screen with art and a bar, no soldier, no profile/level, no picture cards, no single big "Go".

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

Done since the list was made: sensitivity presets and gyroscope aiming (the gyroscope's directions still to be checked on the phone); the landmark mode, a first piece of the owner's idea (Riyadh: before Masmak's gate).

From the whole PUBG round (most needed first, by what our combat operation lacks). Done on Oct 26:
players left and your kills, the circle's banner; the nearby list; the death crate; smoke grenades;
the plane at the start. Climbing over a wall or onto a container was there already (jump at it).

1. The plane's path on the map; a steered free fall before the parachute; following a teammate's jump.
2. Ammo picked up by walking over it.
3. Vehicles: a car to drive on the city's roads (enter, gas, brake, get off), several seats.
4. Backpack and helmet levels, seen on the soldier (the helmet tried: the avatar's goggles are part of its head).
5. After the match: a rank card and the team on a stage.
6. Combat operations: an inventory panel (attachment slots, a backpack grid) and a buy station.
7. The owner's idea, further: several control points at a city's landmarks, then the war mode in his GDD.
