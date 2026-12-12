extends TestCase
## Team Deathmatch rules (core/match/tdm_match.gd): teams of four filled with bots, kills score
## only against the other team, no friendly fire, the match ends at the score limit or the time
## and starts again after the results.


func _rules() -> MatchRules:
	var r: MatchRules = load("res://data/modes/tdm.tres")
	return r


func test_teams_fill_with_bots() -> void:
	var m := TdmMatch.new(_rules())
	var a := m.join(11)
	var b := m.join(22)
	check(a != b, "two players go to different teams")
	var change := m.balance_bots(-1)
	check_eq((change["added"] as Array).size(), 6, "six bots make it 4 v 4")
	check_eq(m._count(0), 4, "team 0 has four")
	check_eq(m._count(1), 4, "team 1 has four")
	m.join(33)
	change = m.balance_bots(-100)
	check_eq((change["removed"] as Array).size(), 1, "a third player takes a bot's place")
	check(m._count(0) == 4 and m._count(1) == 4, "still 4 v 4")
	m.leave(11)
	change = m.balance_bots(-200)
	check(m._count(0) == 4 and m._count(1) == 4 and (change["added"] as Array).size() == 1, "a bot fills the place of a player who left")


func test_scoring_and_friendly_fire() -> void:
	var m := TdmMatch.new(_rules())
	var a := m.join(1)
	m.balance_bots(-1)
	var mate := 0
	var foe := 0
	for id in m.teams:
		if id < 0 and m.teams[id] == a and mate == 0:
			mate = id
		if m.teams[id] != a and foe == 0:
			foe = id
	check(not m.can_damage(1, foe), "nobody can be hurt during warm-up")
	m.tick(m.rules.warmup + 0.01)
	check_eq(m.phase, TdmMatch.Phase.PLAYING, "play starts after the warm-up")
	check(m.can_damage(1, foe) and not m.can_damage(1, mate), "enemies can be hurt, teammates cannot")
	m.on_kill(1, foe)
	check_eq(m.scores[a], 1, "a kill scores for the killer's team")
	check_eq(m.stats[1][0], 1, "the killer's kills count")
	check_eq(m.stats[foe][1], 1, "the victim's deaths count")
	m.on_kill(foe, foe)
	check_eq(m.scores[1 - a], 0, "dying by your own hand scores nothing")
	check_eq(m.stats[1][2], TdmMatch.KILL_POINTS, "a kill adds to the killer's own score")
	m.on_kill(1, foe, true)
	check_eq(m.stats[1][2], TdmMatch.KILL_POINTS * 2 + TdmMatch.HEAD_BONUS, "a headshot kill adds the bonus")
	m.on_kill(1, mate)
	check_eq(m.stats[1][2], TdmMatch.KILL_POINTS * 2 + TdmMatch.HEAD_BONUS, "killing a teammate adds nothing")
	m.add_score(1, TdmMatch.TAG_POINTS)
	check_eq(m.stats[1][2], TdmMatch.KILL_POINTS * 2 + TdmMatch.HEAD_BONUS + TdmMatch.TAG_POINTS, "a mode's points add to the score")


func test_match_ends_and_restarts() -> void:
	var r := _rules().duplicate() as MatchRules
	r.score_limit = 3
	var m := TdmMatch.new(r)
	var a := m.join(1)
	m.balance_bots(-1)
	var foe := 0
	for id in m.teams:
		if m.teams[id] != a:
			foe = id
	m.tick(r.warmup + 0.01)
	var ended := false
	for i in 3:
		ended = m.on_kill(1, foe)
	check(ended and m.phase == TdmMatch.Phase.RESULTS and m.winner == a, "the score limit ends the match with a winner")
	check(not m.on_kill(1, foe) and m.scores[a] == 3, "no scoring on the results screen")
	m.tick(r.results + 0.01)
	check(m.phase == TdmMatch.Phase.WARMUP and m.scores[0] == 0 and m.round == 2, "a new match starts after the results")
	m.tick(r.warmup + 0.01)
	m.tick(r.time_limit + 0.01)
	check(m.phase == TdmMatch.Phase.RESULTS and m.winner == TdmMatch.DRAW, "time up with no score is a draw")
	var copy := TdmMatch.new(r)
	copy.from_array(m.to_array())
	check(copy.phase == m.phase and copy.scores == m.scores and copy.round == m.round, "the state survives the trip to clients")


## Each team wears its own camo: desert (warm) for team 0, woodland (green) for team 1, both
## different from the avatar's own grey, for every uniform part.
func test_team_uniforms() -> void:
	var s := SoldierModel.new()
	for part in ["body", "helmet", "equipment"]:
		var tints: Array[Color] = []
		var paths: Array[String] = []
		for t in [-1, 0, 1]:
			s.team = t
			var tex := s._albedo(part)
			paths.append(tex.resource_path)
			var img := tex.get_image()
			if img.is_compressed():
				img.decompress()
			img.resize(16, 16)
			var sum := Color(0, 0, 0)
			for y in 16:
				for x in 16:
					sum += img.get_pixel(x, y)
			tints.append(sum / 256.0)
		check(paths[0] != paths[1] and paths[1] != paths[2], "%s: one texture per team (%s)" % [part, paths])
		check(tints[1].r > tints[1].b + 0.05, "%s: team 0 camo is warm (%s)" % [part, tints[1]])
		check(tints[2].g > tints[2].r and tints[2].g > tints[2].b, "%s: team 1 camo is green (%s)" % [part, tints[2]])
	s.free()


## Bots far from every player are simulated at half rate: "far" is beyond FAR_BOT of all of them,
## and with no players at all.
func test_far_bots() -> void:
	var range_script: GDScript = load("res://scenes/range/range.gd")
	var players := PackedVector3Array([Vector3(0, 0, 0), Vector3(100, 0, 0)])
	var far: float = range_script.FAR_BOT
	check(not range_script._far_from(Vector3(far - 1.0, 0, 0), players), "a bot just inside FAR_BOT of a player is near")
	check(range_script._far_from(Vector3(50, 0, far), players), "a bot beyond FAR_BOT of both players is far")
	check(range_script._far_from(Vector3.ZERO, PackedVector3Array()), "with no players every bot is far")


func test_board_order() -> void:
	check(MatchHud._ahead([1, 5, 300], [4, 0, 250]), "a higher score comes first, even with fewer kills")
	check(MatchHud._ahead([3, 2, 300], [2, 0, 300]), "the same score: more kills first")
	check(MatchHud._ahead([3, 1, 300], [3, 2, 300]), "the same score and kills: fewer deaths first")
	check(not MatchHud._ahead([3, 1, 300], [3, 1, 300]), "equal rows: neither comes first")


func test_match_xp() -> void:
	check_eq(TdmMatch.match_xp(450, 0, 0), 45 + TdmMatch.WIN_XP, "a win: score / 10 and the win bonus")
	check_eq(TdmMatch.match_xp(450, 1, 0), 45 + TdmMatch.LOSS_XP, "a loss: the smaller bonus")
	check_eq(TdmMatch.match_xp(0, TdmMatch.DRAW, 1), TdmMatch.DRAW_XP, "a draw with no score: the draw bonus")
	check_eq(TdmMatch.match_xp(-50, 1, 1), TdmMatch.WIN_XP, "never less than the bonus")


func test_match_xp_is_paid_once_per_match() -> void:
	var c := cfg()
	var a := TdmMatch.match_txn("5f3a0001", 1)
	check(a != TdmMatch.match_txn("5f3a0001", 2) and a != TdmMatch.match_txn("5f3a0002", 1), "another round or another server run: another id")
	check(a.length() <= 80 and a == TdmMatch.match_txn("5f3a0001", 1), "the same match always has the same id, short enough to keep")
	var ch := CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)
	check(ch.take_match_xp(a, 65.0, c) >= 0 and ch.xp + (ch.level - 1) > 0.0, "the first message pays")
	var xp := ch.xp
	var lv := ch.level
	check(ch.take_match_xp(a, 65.0, c) == -1 and ch.xp == xp and ch.level == lv, "the same message again: nothing")
	var back := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())), c)
	check(back.take_match_xp(a, 65.0, c) == -1, "nor after a save and a load")
	check(back.take_match_xp(TdmMatch.match_txn("5f3a0001", 2), 65.0, c) >= 0, "the next round pays")
	check(back.take_match_xp("", 65.0, c) == -1, "no id, no payment")


## A combat operation of many squads (the owner, Dec 12): each squad its own team, squad mates
## together, every other squad an enemy, and each squad's place as it falls.
func test_many_squads() -> void:
	var r := MatchRules.new()
	r.team_size = 2
	var m := TdmMatch.new(r)
	m.set_team_count(6)
	check_eq(m.scores.size(), 6, "a score for each squad")
	var a := m.join(1)
	var b := m.join(2)
	check_eq(a, b, "a second player fills the first player's pair")
	var c := m.join(3)
	check(c != a, "a third goes to another squad: the pair is full")
	var added: Array = m.balance_bots(-1)["added"]
	check_eq(added.size(), 12 - 3, "bots make up every squad (6 pairs, 3 players)")
	var per := {}
	for id: int in m.teams:
		per[m.teams[id]] = int(per.get(m.teams[id], 0)) + 1
	check(per.size() == 6 and per.values().all(func(n: int) -> bool: return n == 2), "six squads of two")
	check(m.enemies(1, 3) and not m.enemies(1, 2), "another squad is an enemy, a squad mate is not")
	m.team_out(c, 4)
	check_eq(m.place_of(c), 5, "a squad that falls with four still in finishes fifth")
	m.team_out(c, 1)
	check_eq(m.place_of(c), 5, "its place is kept")
	m.phase = TdmMatch.Phase.PLAYING
	m.end_round(a)
	check(m.winner == a and m.place_of(a) == 1, "the last squad standing wins, first")
	var solo := TdmMatch.new()
	check_eq(solo.team_count, TdmMatch.TEAMS, "the team modes keep two teams")
