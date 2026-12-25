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
| Kill Confirmed | `kc` | first to 25 confirmed kills | Call of Duty |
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
Three flags, A B C: one by each side's start and one at the landmark between them (along the
fighting area where there is none). Stand by one with no enemy there to take it (8 s
alone, 4 s with two; an enemy flag is first pulled to nobody's). Each flag held earns a point
every 3 s; from 100 points on the middle flag pays double, and the last point waits until a side
holds two flags. Level when the time runs out: the first side holding two flags wins. Kills do not
score. A side's bots share the flags out and go back to one of theirs with an enemy at it
(FlagRun). Flags show in the world, on the compass, the minimap and the row
under the score.

## Kill Confirmed
The fallen drop a tag. Walk over an enemy's tag to confirm the kill (a point); walk over a
teammate's to deny it (no point). Kills alone do not score. A new match starts with no tags on the
ground (one dropped in the last seconds of the last match is gone). In the last minute a tag counts
twice; level at the end, the next one wins. One bot of each side runs for every tag (TagRun).

## Hardpoint
One zone (radius 7 m) at a time, moving every 60 s through four places spread over the
fighting area. One team alone in it earns a point a second (and each of its players there 5 points of
their own); with both teams in it, it is contested and nobody earns. Kills do not score. The zone
shows in the world (a ring, a low see-through wall and a light column in the holder's colour), on
the compass, on the minimap (with the next place faintly) and in a line under the score: who holds
it and when it moves. Bots head for it and fight their way there. The next zone is the one nearer the
side behind; from 100 points on a second pays double; level at the end, the next to hold it wins.

## Case Run (الحقيبة)
One case at the landmark. Walk over it to pick it up, carry it to your side's home for a point; first
to 5. The carrier is shown to the other side every 5 s; fallen, the case lies there for anyone and goes
back after 25 s. Each new case waits a little nearer the home of the side behind (15 % of the way for
each case, 45 % at most), and a home with a far longer walk is brought in (CaseRun.fair_homes). When
the time runs out with the side one behind carrying it, play goes on until the case falls or gets home;
level, the next case home wins (120 s, then a draw). Of a side's four bots one lies in wait on the other
side's way home, and half of those after a carrier go to cut them off.

## War (الحرب)
Landmark, five chapters a city, each at another landmark with a rule out of its story (WarRules,
WarFight). The player's side is the Shield Force, the other the Grey Legion.
1. First to 100; in the last stretch a fifth soldier joins ours.
2. Two of the Legion's marksmen on roofs that look down on the landmark; hit, they are back on another
   after 14 s.
3. While we hold the landmark the Legion's fallen wait 9 s; while it does, 2 s.
4. Five of the Legion, back together in a wave every 18 s.
5. First to 200 against five; our fifth joins in the last stretch.

## Story (the end of a mission)
Mission data and rules: `core/story/story_mission.gd`, `scenes/range/story_director.gd`.
- A hold's last 16 s are its last push (`StoryMission.last_push`; a hold shorter than 29 s has none): a wave at once, then
  every 9 s in place of 18, and two more alive at a time. Said large, drums under it.
- The way out is a chase (`"chase": n` on the extract step): what is left of the hold counts towards n, the rest come from
  38 to 70 m behind the player, never within 32 m of the car, half at once and half 12 s on. After a fall half of them give
  up and those by the checkpoint move off, so nobody is killed there again and again.
- The one to keep alive takes half of a hit in a hold, 0.3 in the push and the chase, and mends 7 a second after 4 s out of
  the fire. A bar over their name; under 45% the objective says they are hurt.
- A rescue's guards all come for the player after 35 s; after 65 s those out of sight have fled (three stood shut in by
  walls in Jeddah and the mission could not be finished).
A checkpoint is kept on the character, or in the settings for a player who has none (`core/story/story_keep.gd`).

## Training
`core/match/training_drill.gd` (the rules), `scenes/range/drill_play.gd`, `drill_hud.gd`. A round, on the range only, on the
machine that runs it (nothing is sent; a friend who joins over the local network plays in it but does not see its count).
Quiet until a steel target falls; 40 s of steel (six targets, back in 1.2 s; quick ones are worth more); a breath with health
and ammunition; waves of 1, 2, 3 and 4 with a breath between them; two lives; points, stars and the best so far, kept in the
settings (`training/best`). `--wow-bots=N` gives the old free range.

A player's first time (`ui/first_time_card.gd`, first launch only: train, or skip): the round is two short waves, of one and
two, and 25 of steel, with the lessons in play; its end card leads to the matches.

## The lessons in play
`core/match/lessons.gd` (which, when), `ui/coach_view.gd` (a line over the weapon bar, a ring round the button, an arrow). In
training one after the other, look, move, shoot; in any mode each when it is of use: jump from the plane, find a gun, heal, reload,
the circle, cover. One at a time, gone for good once done, and after three times unheeded (`training/learnt` in the settings).
What wins the match is said big as it starts (`match_hud.gd` `_say_aim`).

## A way back (Domination, Hardpoint, Landmark, Case Run)
A side 20 % of the score to win behind comes back after 2 s, the one as far ahead after 5 s
(TdmMatch.respawn_wait). In Hardpoint, Landmark and Case Run the fallen come back by the start with the
shortest walk to the zone that is clear of enemies, and a side that far behind (or with far longer walks) also on the streets
42 to 75 m round it (ZoneStarts).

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
