class_name MatchRules
extends Resource
## Numbers for a team match, kept as data (data/modes/*.tres) so a mode is tuned without code.

## Players per team; empty places are filled with bots.
@export var team_size := 4
## Kills that win the match.
@export var score_limit := 30
## Seconds the match lasts; the team ahead then wins (a draw if level).
@export var time_limit := 480.0
## Seconds before play starts, and the results screen after it ends.
@export var warmup := 5.0
## (The last kill's film and the word of the result take six of them: at 10 the table, and who did
## what on it, was there for four.)
@export var results := 14.0
@export var respawn_time := 3.0
## False: bullets do not hurt teammates.
@export var friendly_fire := false
## False: no haboob (docs/IDEAS.md 2) comes in this mode. On, one comes once each match.
@export var haboob := true
## False: the city's lamps cannot be shot out nor its quarters put in the dark (docs/IDEAS.md 8).
@export var lights := true
## False: no house takes a wounded player in (Havens; docs/IDEAS.md 9).
@export var havens := true
## False: no one leaves prints in the sand (Trail; docs/IDEAS.md 10).
@export var trails := true
## False: no pigeons feed in the streets (Flocks; docs/IDEAS.md 11).
@export var flocks := true
## False: a match that begins at sunset stays at sunset (Nightfall; docs/IDEAS.md 12).
@export var nightfall := true
