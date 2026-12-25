class_name TdmMatch
extends RefCounted
## Team Deathmatch state, decided by the server: two teams, who is on which (players and bots),
## the score, the clock and the phase (warm-up, play, results). Pure logic, no nodes, so it is
## tested on its own and sent to clients as a small array (to_array / from_array).

enum Phase { WARMUP, PLAYING, RESULTS }
const TEAMS := 2
## Result of a finished match: winning team, or -1 for a draw.
const DRAW := -1

## A player's own score: a kill, the extra for a headshot, a Domination capture (each player at
## the flag) and a Kill Confirmed tag picked up (confirmed or denied).
const KILL_POINTS := 100
const HEAD_BONUS := 50
const CAPTURE_POINTS := 150
const TAG_POINTS := 50
## Hardpoint: a player's own points for each second the team holds the zone with them in it.
const HOLD_POINTS := 5
## Experience for a match's result, on top of the player's score / 10 (Call of Duty pays a win
## more than a loss, and something for every match played).
const WIN_XP := 50
const DRAW_XP := 25
const LOSS_XP := 15

var rules: MatchRules
var phase := Phase.WARMUP
## Seconds left in the current phase.
var clock := 0.0
var scores := PackedInt32Array([0, 0])
## Player id -> team (0 or 1). Bots have negative ids.
var teams := {}
## Player id -> [kills, deaths, score] (score as Call of Duty counts it: KILL_POINTS a kill,
## HEAD_BONUS more for a headshot, and the modes' own points through add_score).
var stats := {}
var winner := DRAW
## Kills add to the team score (false in Domination, where flags earn the points).
var kills_score := true
## The score that wins (rules.score_limit unless a mode sets its own).
var score_limit := 0
## The last LAST_MINUTE seconds count every kill (and tag) twice, so the side behind can still come
## back (set by the modes that score by kills; false: every point as always).
var double_last := false
const LAST_MINUTE := 60.0
## The last stretch of a match won by holding places: from this share of the score to win on (either
## side's), the middle flag or the zone pays double (0: none).
var stretch_from := 0.0
## Level when the time runs out: play goes on this many seconds more, and the next point wins
## (0: a draw at once). The clock then runs under zero, which is how every side knows (is_overtime);
## still level at its end, it is a draw.
var overtime := 0.0
## Matches played on this server (a new one starts after each results screen).
var round := 1
## How many teams play: TEAMS in the team modes; a combat operation's squads, each a team of
## rules.team_size (one alone, a pair or four, as the player chose), many against each other
## (set_team_count). The last squad with anyone standing wins; the others get their place.
var team_count := TEAMS
## Combat operation: team -> the place it finished (1 the last standing), set as each squad falls.
var places := {}


func _init(match_rules: MatchRules = null) -> void:
	rules = match_rules if match_rules else MatchRules.new()
	clock = rules.warmup


## Puts a player on the team with fewer human players (then fewer members), and returns it.
## A bot then makes room: see balance_bots. `prefer` (a squad's team, see Squads) wins while that
## team has fewer than team_size humans; a full team sends the player to the balance as usual.
func join(id: int, prefer := -1) -> int:
	if teams.has(id):
		return teams[id]
	if team_count > TEAMS:
		return _join_squad(id, prefer)
	var h0 := _count(0, true)
	var h1 := _count(1, true)
	var team := 0 if h0 < h1 or (h0 == h1 and _count(0) <= _count(1)) else 1
	if prefer >= 0 and prefer < TEAMS and _count(prefer, true) < maxi(rules.team_size, 1):
		team = prefer
	teams[id] = team
	stats[id] = [0, 0, 0]
	return team


## Many squads: a squad mate's squad while it has room, else the first squad that already has
## humans and room (as a game fills a squad with strangers), else the emptiest squad.
func _join_squad(id: int, prefer: int) -> int:
	var size := maxi(rules.team_size, 1)
	var team := -1
	if prefer >= 0 and prefer < team_count and _count(prefer, true) < size:
		team = prefer
	if team < 0:
		for t in team_count:
			var h := _count(t, true)
			if h > 0 and h < size:
				team = t
				break
	if team < 0:
		for t in team_count:
			if team < 0 or _count(t, true) < _count(team, true):
				team = t
	teams[id] = team
	stats[id] = [0, 0, 0]
	return team


## Plays with `n` teams (at least TEAMS): a combat operation's squads.
func set_team_count(n: int) -> void:
	team_count = maxi(n, TEAMS)
	scores.resize(team_count)
	scores.fill(0)


## Combat operation: `team` has nobody standing and `left` teams still have someone: its place.
func team_out(team: int, left: int) -> void:
	if team >= 0 and not places.has(team):
		places[team] = left + 1


## The place `team` finished, 0 while it is still in.
func place_of(team: int) -> int:
	return int(places.get(team, 0))


func leave(id: int) -> void:
	teams.erase(id)
	stats.erase(id)


## Whether bots make up the teams now (off in a combat operation's lobby: players only, as PUBG's,
## the bots come in when it ends).
var fill_bots := true


## Bots a side has on top of the rules' team size (the war's chapters, WarRules).
var extra: Array[int] = [0, 0]


## Bots to add (as team numbers) and bot ids to remove, so each team has team_size members
## (with fill_bots off: no bots at all). Humans always keep their place; bots make up the difference.
func balance_bots(next_bot_id: int) -> Dictionary:
	var add: Array[int] = []
	var remove: Array[int] = []
	for team in team_count:
		var size := rules.team_size + (extra[team] if team < extra.size() else 0) if fill_bots else 0
		var have := _count(team)
		while have > size:
			var bot := _a_bot(team, remove)
			if bot == 0:
				break
			remove.append(bot)
			have -= 1
		while have < size:
			add.append(team)
			have += 1
	var ids: Array[int] = []
	var id := next_bot_id
	for team in add:
		while teams.has(id):
			id -= 1
		teams[id] = team
		stats[id] = [0, 0, 0]
		ids.append(id)
		id -= 1
	for bot in remove:
		leave(bot)
	return {"added": ids, "removed": remove}


func team_of(id: int) -> int:
	return teams.get(id, -1)


func enemies(a: int, b: int) -> bool:
	return team_of(a) != team_of(b) and team_of(a) >= 0 and team_of(b) >= 0


## Whether a hit from `shooter` on `victim` does damage.
func can_damage(shooter: int, victim: int) -> bool:
	return phase == Phase.PLAYING and (rules.friendly_fire or enemies(shooter, victim) or shooter == victim)


## Experience for a match: the player's own score / 10 and the bonus for the result.
static func match_xp(score: int, winner: int, team: int) -> int:
	var bonus := DRAW_XP if winner == DRAW else (WIN_XP if winner == team else LOSS_XP)
	return maxi(score, 0) / 10 + bonus


## The transaction id of a match's experience: one per server run (`session`, picked when the
## server starts) and round, so a repeated message, or a round number that comes round again after
## a restart, never pays twice.
static func match_txn(session: String, round_no: int) -> String:
	return "match:%s:%d" % [session, round_no]


## Points to player `id`'s own score during play (not the team's).
func add_score(id: int, points: int) -> void:
	if phase == Phase.PLAYING and stats.has(id):
		stats[id][2] += points


## A kill during play scores for the killer's team. Returns true when it ends the match.
func on_kill(killer: int, victim: int, head := false) -> bool:
	if phase != Phase.PLAYING:
		return false
	if stats.has(victim):
		stats[victim][1] += 1
	if enemies(killer, victim):
		stats[killer][0] += 1
		add_score(killer, KILL_POINTS + (HEAD_BONUS if head else 0))
		if not kills_score:
			return false
		scores[team_of(killer)] += worth()
		if scores[team_of(killer)] >= limit() or is_overtime():
			_finish()
			return true
	return false


## Points a kill or a tag is worth now.
func worth() -> int:
	return 2 if double_last and phase == Phase.PLAYING and clock <= LAST_MINUTE and clock > 0.0 else 1


## Either side within the last stretch of the score to win.
func in_stretch() -> bool:
	return stretch_from > 0.0 and phase == Phase.PLAYING and maxi(scores[0], scores[1]) >= roundi(limit() * stretch_from)


## Seconds a fallen member of `team` waits: rules.respawn_time; in a match won by holding places,
## less for a side well behind and more for the one well in front (`BEHIND` of the score to win),
## so a side that lost the place has a way back to it.
const BEHIND := 0.2
const RESPAWN_BEHIND := 2.0
const RESPAWN_AHEAD := 5.0
func respawn_wait(team: int) -> float:
	if stretch_from <= 0.0 or team < 0 or team > 1:
		return rules.respawn_time
	var gap := scores[team] - scores[1 - team]
	if gap <= -limit() * BEHIND:
		return minf(RESPAWN_BEHIND, rules.respawn_time)
	return maxf(RESPAWN_AHEAD, rules.respawn_time) if gap >= limit() * BEHIND else rules.respawn_time


## Case Run: the side a case behind has it on the way home as the time runs out: play goes on until
## it is stopped or home (set by the server each tick).
var last_run := false


## Play past the end of the time, the sides level: the next point wins.
func is_overtime() -> bool:
	return phase == Phase.PLAYING and clock < 0.0


## Advances the clock. Returns the phase that just started, or -1 if none did.
func tick(dt: float) -> int:
	clock -= dt
	if clock > 0.0:
		return -1
	match phase:
		Phase.WARMUP:
			phase = Phase.PLAYING
			clock = rules.time_limit
		Phase.PLAYING:
			if (scores[0] == scores[1] or last_run) and clock > -overtime:
				# (Never exactly zero: under it is what overtime is.)
				clock = minf(clock, -0.001)
				return -1
			_finish()
		Phase.RESULTS:
			_restart()
	return phase


## Ends the match now with `team` the winner (DRAW: nobody), as when a combat operation has one
## team left standing.
func end_round(team: int) -> void:
	if phase != Phase.PLAYING:
		return
	phase = Phase.RESULTS
	clock = rules.results
	winner = team
	if team >= 0:
		places[team] = 1


func limit() -> int:
	return score_limit if score_limit > 0 else rules.score_limit


## Points earned some other way (Domination's flags); returns true when it ends the match.
func add_points(earned: PackedInt32Array) -> bool:
	if phase != Phase.PLAYING:
		return false
	for t in mini(team_count, earned.size()):
		scores[t] += earned[t]
	if scores[0] >= limit() or scores[1] >= limit() or (is_overtime() and scores[0] != scores[1]):
		_finish()
		return true
	return false


func to_array() -> Array:
	return [phase, clock, scores[0], scores[1], winner, round]


func from_array(a: Array) -> void:
	if a.size() != 6:
		return
	phase = a[0]
	clock = a[1]
	scores[0] = a[2]
	scores[1] = a[3]
	winner = a[4]
	round = a[5]


func _finish() -> void:
	phase = Phase.RESULTS
	clock = rules.results
	winner = DRAW if scores[0] == scores[1] else (0 if scores[0] > scores[1] else 1)


func _restart() -> void:
	phase = Phase.WARMUP
	clock = rules.warmup
	scores = PackedInt32Array([0, 0])
	scores.resize(team_count)
	winner = DRAW
	places = {}
	round += 1
	for id in stats:
		stats[id] = [0, 0, 0]


func _count(team: int, humans_only := false) -> int:
	var n := 0
	for id in teams:
		if teams[id] == team and (not humans_only or id > 0):
			n += 1
	return n


func _a_bot(team: int, skip: Array[int]) -> int:
	for id in teams:
		if id < 0 and teams[id] == team and not id in skip:
			return id
	return 0
