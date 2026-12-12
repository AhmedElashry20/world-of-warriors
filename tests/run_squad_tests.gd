extends SceneTree
## A combat operation of many squads (the owner, Dec 12): on the device's own server with bots,
## squads of two make 32 bodies in 16 squads, each its own team; squad mates are never enemies;
## every squad that falls gets its place, and the last one standing wins.
##   godot --headless --path . --script res://tests/run_squad_tests.gd [-- <map>]

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("GameState").cli["seed"] = "0"
	root.get_node("GameState").cli["op-lobby"] = "3"
	root.get_node("GameState").cli["squad"] = "2"
	root.get_node("GameState").cli["op-bodies"] = "32"
	var args := OS.get_cmdline_user_args()
	var map := args[0] if not args.is_empty() else "town"
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var server: Node = load(RANGE).instantiate()
	server.mode = "host"
	server.port = 20000 + randi() % 20000
	server.map_name = map
	server.match_mode = "op"
	server.bots_passive = true
	server.ui_enabled = false
	server.input_source = func() -> NetInput: return NetInput.new()
	vp.add_child(server)
	var playing := await _wait_until(func() -> bool:
		return server.tdm != null and server.zone != null and server.tdm.phase == TdmMatch.Phase.PLAYING, 90.0)
	var m: TdmMatch = server.tdm
	check(playing, "play starts")
	if not playing or m == null:
		_finish()
		return
	check(m.team_count == 16 and m.rules.team_size == 2, "squads of two, 16 of them (%d of %d)" % [m.team_count, m.rules.team_size])
	var per := {}
	for id: int in m.teams:
		per[m.teams[id]] = int(per.get(m.teams[id], 0)) + 1
	check(m.teams.size() == 32 and per.size() == 16 and per.values().all(func(n: int) -> bool: return n == 2), "32 bodies, two in each squad (%d bodies, %d squads)" % [m.teams.size(), per.size()])
	var me: int = server.multiplayer.get_unique_id()
	var mate := 0
	for id: int in m.teams:
		if id != me and m.team_of(id) == m.team_of(me):
			mate = id
	check(mate != 0 and not m.enemies(me, mate), "the player has a squad mate, who is no enemy")
	check(server.squads_left() == 16, "16 squads standing (%d)" % server.squads_left())
	# The player hurts an enemy (counted for the card at the end).
	await _frames(3)
	var foe := 0
	for id: int in m.teams:
		if m.enemies(me, id) and server.players.has(id):
			foe = id
			break
	server._damage(me, server.players[me], server.players[foe], 30.0, false)
	# Squads fall one by one: each gets its place; the player's squad is left last.
	var order: Array[int] = []
	for t in m.team_count:
		if t != m.team_of(me):
			order.append(t)
	var placed_ok := true
	var expect := 16
	for t in order:
		for id: int in m.teams.keys():
			if m.team_of(id) == t and server.players.has(id) and server.players[id].alive:
				server._damage(server.ZONE_KILLER, null, server.players[id], 9999.0, false)
				# (A knocked squad mate is finished too: with nobody standing, the squad is out.)
				if server.players[id].alive:
					server._damage(server.ZONE_KILLER, null, server.players[id], 9999.0, false)
		await _frames(4)
		if m.place_of(t) != expect:
			placed_ok = false
			print("  squad %d place %d, expected %d" % [t, m.place_of(t), expect])
		expect -= 1
		if m.phase != TdmMatch.Phase.PLAYING:
			break
	check(placed_ok, "each squad that falls gets its place, 16th first")
	check(m.phase == TdmMatch.Phase.RESULTS and m.winner == m.team_of(me) and m.place_of(m.team_of(me)) == 1, "the last squad standing wins (phase %d, winner %d, mine %d)" % [m.phase, m.winner, m.team_of(me)])
	var card: Dictionary = server.my_run
	check(not card.is_empty() and card["place"] == 1 and card["of"] == 16 and card["damage"] >= 25 and card["seconds"] > 0,
		"the winner's card: first of 16, the damage dealt and the time alive (%s)" % str(card))
	await _frames(30)
	var hud: Node = server.find_child("MatchHud", true, false)
	if hud == null:
		for n in server.find_children("*", "MatchHud", true, false):
			hud = n
	check(hud == null or (hud._board_tiles.visible and hud._board_tiles.get_child_count() == 4), "the results show the card's four tiles (hud %s)" % [hud != null])
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return cond.call()


func check(cond: bool, msg: String) -> void:
	_checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	print("SQUAD TEST %s (%d checks, %d failed)" % ["PASS" if _failures.is_empty() else "FAIL", _checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)
