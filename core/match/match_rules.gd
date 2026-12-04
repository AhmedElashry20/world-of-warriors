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
@export var results := 10.0
@export var respawn_time := 3.0
## False: bullets do not hurt teammates.
@export var friendly_fire := false
## False: no haboob (docs/IDEAS.md 2) comes in this mode. On, one comes once each match.
@export var haboob := true
