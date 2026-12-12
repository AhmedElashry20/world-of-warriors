extends TestCase
## Squads (core/match/squads.gd) and TdmMatch.join's `prefer`: codes are made from the safe
## alphabet and cleaned from anything a client sends; friends with one code land on one team while
## it has room for another human; a full team sends the next one to the usual balance; leaving the
## squad (no code) plays as before.


func _rules() -> MatchRules:
	var r: MatchRules = load("res://data/modes/tdm.tres")
	return r


func test_codes_are_made_and_cleaned() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 20:
		var c := Squads.make_code(rng)
		check_eq(c.length(), Squads.LENGTH, "a code has six characters")
		check_eq(Squads.clean(c), c, "a made code is already clean")
	check_eq(Squads.clean("ab3-k7m"), "AB3K7M", "case, spaces and dashes are forgiven")
	check_eq(Squads.clean(" xy z9 qp "), "XYZ9QP", "spaces anywhere")
	check_eq(Squads.clean("ABC10O"), "", "0, 1 and O are not in the alphabet")
	check_eq(Squads.clean("ABCDE"), "", "too short")
	check_eq(Squads.clean("ABCDEFG"), "", "too long")
	check_eq(Squads.clean(12345), "", "not text")
	check_eq(Squads.clean(null), "", "nothing")
	check_eq(Squads.clean("ABCDÉF"), "", "a letter from outside the alphabet")


func test_team_for_follows_the_mates() -> void:
	var codes := {1: "AAAAAA", 2: "AAAAAA", 3: "BBBBBB", 4: "AAAAAA"}
	var teams := {1: 1, 3: 0}
	check_eq(Squads.team_for("AAAAAA", 2, codes, teams), 1, "a mate on team 1 brings me there")
	check_eq(Squads.team_for("BBBBBB", 9, codes, teams), 0, "another squad's own team")
	check_eq(Squads.team_for("CCCCCC", 9, codes, teams), -1, "no mate in yet")
	check_eq(Squads.team_for("", 9, codes, teams), -1, "no code")
	check_eq(Squads.team_for("AAAAAA", 1, {1: "AAAAAA"}, {1: 1}), -1, "I am not my own mate")
	teams = {1: 1, 2: 0, 5: 0}
	codes[5] = "AAAAAA"
	check_eq(Squads.team_for("AAAAAA", 4, codes, teams), 0, "split: the team with more of them")
	check_eq(Squads.mates(1, codes), [2, 4, 5] as Array[int], "the mates, sorted")
	check_eq(Squads.mates(3, codes), [] as Array[int], "alone in a squad")


func test_friends_land_on_one_team() -> void:
	var m := TdmMatch.new(_rules())
	var codes := {}
	# Four friends and one stranger come in, the stranger between them.
	var order := [[11, "QWERTY"], [12, "QWERTY"], [99, ""], [13, "QWERTY"], [14, "QWERTY"]]
	for pair: Array in order:
		var id: int = pair[0]
		if pair[1] != "":
			codes[id] = pair[1]
		m.join(id, Squads.team_for(codes.get(id, ""), id, codes, m.teams))
	var t := m.team_of(11)
	for id in [12, 13, 14]:
		check_eq(m.team_of(id), t, "friend %d with the first" % id)
	check(m.team_of(99) != t, "the stranger on the other team")
	# A fifth friend: the team has its four humans, so the balance decides.
	codes[15] = "QWERTY"
	m.join(15, Squads.team_for("QWERTY", 15, codes, m.teams))
	check(m.team_of(15) != t, "a full team sends the fifth to the other")
	var change := m.balance_bots(-1)
	check(m._count(0) == m.rules.team_size and m._count(1) == m.rules.team_size, "bots still fill both teams")
	check_eq((change["added"] as Array).size(), 2 * m.rules.team_size - 6, "bots only where humans are missing")


func test_no_code_plays_as_before() -> void:
	var m := TdmMatch.new(_rules())
	var a := m.join(11, -1)
	var b := m.join(22, -1)
	check(a != b, "two players without a squad go to different teams")
	check_eq(m.join(11, 1 - a), a, "a player already in keeps the team")
	var n := TdmMatch.new(_rules())
	n.join(1, 7)
	n.join(2, -3)
	check(n.team_of(1) in [0, 1] and n.team_of(2) in [0, 1], "a team out of range is ignored")


## The squad on the end card: yours first then by number, and the star on the most kills (nobody's
## when nobody killed).
func test_end_card_squad() -> void:
	var m := TdmMatch.new(_rules())
	m.rules = m.rules.duplicate()
	m.rules.team_size = 4
	for pair: Array in [[5, 2], [-3, 2], [-1, 2], [-2, 4]]:
		m.teams[pair[0]] = pair[1]
		m.stats[pair[0]] = [0, 0, 0]
	var ids := MatchHud.squad_order(m, 5)
	check_eq(ids, [5, -1, -3], "you first, then your squad by number")
	check_eq(MatchHud.squad_best(m, ids), 0, "no kills: no star")
	m.stats[-3][0] = 4
	m.stats[5][0] = 2
	check_eq(MatchHud.squad_best(m, ids), -3, "the star on the most kills")
	m.stats[5][0] = 4
	check_eq(MatchHud.squad_best(m, ids), 5, "a tie: the first in squad order")
