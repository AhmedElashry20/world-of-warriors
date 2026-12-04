# Match modes

All modes are server-authoritative team matches (two teams of four; bots fill empty places) and run
on the town or any of the five city districts. Host from the main menu ("online range"), or from the
command line:

    godot --path . -- --wow-host --wow-map=<town|riyadh|cairo|damascus|dubai|abudhabi> --wow-match=<mode>

Clients join with `--wow-join=<address>` or the menu.

| Mode | `--wow-match=` | Win | From |
|---|---|---|---|
| Team deathmatch | `tdm` | first team to 30 kills (or ahead when the 8 min run out) | Call of Duty |
| Combat operation | `op` | last team standing (rounds) | PUBG |
| Domination | `dom` | first to 150 points from held flags | Call of Duty |
| Kill Confirmed | `kc` | first to 40 confirmed kills | Call of Duty |
| Hardpoint | `hp` | first to 150 points from holding the zone | Call of Duty |
| Free for all (range) | `ffa` | none (practice) | |

## Team deathmatch
Kills score for the team; respawn after 3 s at your team's end, away from enemies.

## Combat operation
- The round starts with everyone 90 m over the fighting area under a parachute, each team over its
  half; steer down with the movement keys (no shooting until landed).
- Everyone starts with the pistol only. Long guns (rifle, marksman rifle, shotgun), armour vests
  (-35% per body hit, wearing out; they do not cover the head), helmets (-30% per
  headshot, four headshots wear one out) and first-aid kits (+60) lie in the houses, fort courtyards and at
  street corners. Once a round, 50 s in, a supply crate comes down under a red parachute (red smoke,
  a red mark on the minimap and compass) with a marksman rifle, a vest and a kit.
- Red zones (as in PUBG): 75 s into play and every 90 s after, a 35 m circle inside the safe one
  turns red on the minimap with a warning; 8 s later 14 shells fall at random in it over 10 s.
  Get under a roof.
- The safe circle closes in five phases; outside it you lose health each second (more in later
  phases); the screen edges go blue and the distance to safety shows.
- One life a round: the first fall knocks you down while a teammate stands (crawl, bleed out in
  25 s); a teammate holding F beside you revives you in 5 s. Fallen for good, you watch a teammate.
- The big numbers are the players still standing on each side.

## Domination
Three flags, A B C, along the fighting area. Stand by one with no enemy there to take it (8 s
alone, 4 s with two; an enemy flag is first pulled to nobody's). Each flag held earns a point
every 3 s. Kills do not score. Flags show in the world, on the compass, the minimap and the row
under the score.

## Kill Confirmed
The fallen drop a tag. Walk over an enemy's tag to confirm the kill (a point); walk over a
teammate's to deny it (no point). Kills alone do not score. A new match starts with no tags on the
ground (one dropped in the last seconds of the last match is gone).

## Hardpoint
One zone (radius 7 m) at a time, moving every 60 s through four places spread over the
fighting area. One team alone in it earns a point a second (and each of its players there 5 points of
their own); with both teams in it, it is contested and nobody earns. Kills do not score. The zone
shows in the world (a ring, a low see-through wall and a light column in the holder's colour), on
the compass, on the minimap (with the next place faintly) and in a line under the score: who holds
it and when it moves. Bots head for it and fight their way there.

## In every team mode
Score popups (+100, +150 headshot), multi-kill and streak calls; three kills in a row without
dying put up a UAV for the team (every enemy on the minimap for 20 s); five call a mortar
barrage (up to three shells on where the enemies stand, warned 3.5 s ahead, red rings on the
minimap; a roof keeps you safe, mosques are never shelled); killed, the view turns to
the killer and a card shows who, with what, from how far and their health left. In the modes with a respawn, a
killcam then plays the last 2.4 s before the kill again from over the killer's shoulder. Bots are labelled
as bots.

## The haboob (every team mode except the story)
Once a match, 180 to 420 s after play starts (nobody knows when), a wall of sand rolls across the
fighting area with the server's wind: seen and heard coming a minute ahead, then about 15 m of
sight and muffled sound (HaboobSim: it crosses the map, stays 60 s, clears over 30 s). A new match starts with clear air.
`MatchRules.haboob` (data/modes/tdm.tres, exported to data/export/match_rules.json) switches it off
for a mode; the story's rules do. Off, nothing else of the mode changes. `--wow-no-haboob` turns it
off everywhere, `--wow-haboob=S` forces S seconds in.

## Experience
Each human player gets score / 10 plus 50 (win), 25 (draw) or 15 (loss) when a match ends, once: the
message carries the transaction id `match:<server run>:<round>` and the character keeps the ids it has
taken (also across saves).
