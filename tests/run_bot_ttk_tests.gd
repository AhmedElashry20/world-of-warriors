extends SceneTree
## How long a bot takes to kill a player who stands still in the open, at 20, 50 and 100 m, for
## each bot difficulty (Settings.bot_difficulty). A server with one bot and one client over real
## ENet sockets (as run_bot_tests.gd). The player is never let die: the test adds up the health the
## bot's shots take and calls it a kill at MAX_HP, so no respawn gets in the way.
##   godot --headless --path . --script res://tests/run_bot_ttk_tests.gd [-- before]
## "before": one row with the bot's skill left as it is (for a before/after table), no checks.
## Exits with code 1 on any failure.

const RANGE := "res://scenes/range/range.tscn"
const DISTANCES := [20.0, 50.0, 100.0]
const TRIALS := 4
## Seconds a trial waits for the kill before it counts as none.
const GIVE_UP := 20.0

var _failures: PackedStringArray = []
var _checks := 0
var _server: Node
var _client: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before := "before" in OS.get_cmdline_user_args()
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, Callable(), 1)
	await _seconds(0.2)
	_client = _make_side("Client", "client", port, func() -> NetInput: return NetInput.new(), 0)
	var joined := await _wait_until(func() -> bool:
		return _client.local_player != null and _server.players.size() == 2, 20.0)
	check(joined, "client joined a server with one bot")
	if not joined:
		_finish()
		return
	var me: Node3D = _server.players[_client.multiplayer.get_unique_id()]
	var brain: Variant = _server._bots[-1]
	# Cars on the range drive into the line of fire: away with them.
	await _wait_until(func() -> bool: return not _server.vehicles.is_empty(), 3.0)
	for car: Node3D in _server.vehicles.values():
		car.global_position += Vector3(400.0, 0.0, 0.0)
	# The longest clear line on the range for the 100 m trial, from the open south-west.
	var line := _clear_line(brain)
	print("  line from %s, heading %s" % [line[0], line[1]])
	# The player never dies: what each shot takes is added up, and the health put back.
	var taken := [0.0]
	var keep := func() -> void:
		if me.hp < me.MAX_HP:
			taken[0] += me.MAX_HP - me.hp
			me.hp = me.MAX_HP
		me.bleed_rate = 0.0
	physics_frame.connect(keep)
	var levels: Array = ["before"] if before else ["easy", "normal", "hard"]
	if OS.has_environment("WOW_TTK_LEVEL"):
		levels = [OS.get_environment("WOW_TTK_LEVEL")]
	var table := {}
	for level: String in levels:
		var dists: Array = DISTANCES
		if OS.has_environment("WOW_TTK_DIST"):
			dists = [float(OS.get_environment("WOW_TTK_DIST"))]
		for dist: float in dists:
			var times: Array[float] = []
			var trials := int(OS.get_environment("WOW_TTK_TRIALS")) if OS.has_environment("WOW_TTK_TRIALS") else TRIALS
			for trial in trials:
				if not before:
					# The bots of a match at this level, from the weakest to the strongest share.
					brain.skill = brain.get_script().skill_for(level, (float(trial) + 0.5) / trials)
				var t := await _trial(brain, me, line, dist, taken)
				times.append(t)
			table["%s %d" % [level, int(dist)]] = times
			print("  %-7s %3d m: %s" % [level, int(dist), _row(times)])
	physics_frame.disconnect(keep)
	print("")
	print("TTK table (seconds to kill a player standing in the open; - no kill in %d s):" % int(GIVE_UP))
	for k: String in table:
		print("  TTK %-12s median %s  (%s)" % [k, _fmt(_median(table[k])), _row(table[k])])
	if not before:
		if not table.has("easy 20") or not table.has("easy 50") or not table.has("hard 20"):
			_finish()
			return
		var e20 := _median(table["easy 20"])
		var h20 := _median(table["hard 20"])
		var e50 := _median(table["easy 50"])
		check(e20 >= 3.0, "an easy bot needs 3 s or more to kill a standing player at 20 m (%s)" % _fmt(e20))
		check(e50 >= 6.0, "and 6 s or more at 50 m (%s)" % _fmt(e50))
		check(h20 <= 4.5, "a hard bot still kills at 20 m within 4.5 s (%s)" % _fmt(h20))
		check(h20 < e20, "hard is faster than easy at 20 m")
		check(_median(table["normal 20"]) <= e20 and _median(table["normal 20"]) >= h20, "normal sits between them at 20 m")
	_finish()


## One trial: the bot `dist` metres up the line, looking at the player, ready; seconds to the kill.
func _trial(brain: Variant, me: Node3D, line: Array, dist: float, taken: Array) -> float:
	var from: Vector3 = line[0]
	var dir: Vector3 = line[1]
	var bot_at := from + dir * dist
	_server._bots.erase(-1)
	await _wait_until(func() -> bool: return brain.body.alive, 6.0)
	me.global_position = _ground(from)
	me.velocity = Vector3.ZERO
	brain.body.global_position = _ground(bot_at)
	brain.body.velocity = Vector3.ZERO
	brain.body.hp = brain.body.MAX_HP
	brain.body.loadout.refill()
	# Bare guns every trial: an attachment the bot picked up on the range between trials (a laser
	# narrows its hip fire) would make a later level look faster than it is.
	for w: Variant in brain.body.loadout.weapons:
		if w.mods != 0:
			print("    (the bot had picked up attachments %d: taken off)" % w.mods)
			w.mods = 0
	brain.body.loadout.grenades = 0
	brain.body.loadout.flashes = 0
	brain.body.loadout.smokes = 0
	if OS.has_environment("WOW_TTK_DEBUG"):
		print("    bot holds %s (skill %.2f)" % [brain.body.weapon.data.id, brain.skill])
	brain.target = null
	brain._set_state(0)
	brain._cover = Vector3.INF
	brain._yaw = atan2(dir.x, dir.z)
	await _seconds(0.3)
	taken[0] = 0.0
	_server._bots[-1] = brain
	var t := 0.0
	while t < GIVE_UP:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if taken[0] >= me.MAX_HP:
			return t
	if OS.has_environment("WOW_TTK_DEBUG"):
		print("    no kill: skill %.2f careless %s state %d visible %s dist %.1f taken %.0f ammo %d hiding %s cover %s" % [brain.skill, brain.careless, brain.state, brain._visible,
			brain.body.global_position.distance_to(me.global_position), taken[0], brain.body.weapon.ammo, brain._hiding, brain._cover])
	return INF


func _clear_line(brain: Variant) -> Array:
	var best: Array = [Vector3(-50, 0, 45), Vector3(0, 0, -1)]
	for start: Vector3 in [Vector3(-55, 0, -55), Vector3(-55, 0, 55), Vector3(55, 0, 55), Vector3(55, 0, -55), Vector3(-50, 0, 45)]:
		for k in 16:
			var a := k / 16.0 * TAU
			var dir := Vector3(sin(a), 0.0, cos(a))
			var end := start + dir * 100.0
			if absf(end.x) > 62.0 or absf(end.z) > 62.0:
				continue
			var ok := true
			for s in 21:
				var h := RangeMap.height_at(start.x + dir.x * 5.0 * s, start.z + dir.z * 5.0 * s)
				if absf(h - RangeMap.height_at(start.x, start.z)) > 1.0:
					ok = false
			for s in 10:
				var p := start + dir * (10.0 * (s + 1))
				if not ok or not brain._clear.call(_ground(start) + Vector3(0, 1.4, 0), _ground(p) + Vector3(0, 1.4, 0)):
					ok = false
					break
			if ok:
				return [start, dir]
	return best


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, RangeMap.height_at(p.x, p.z) + 0.5, p.z)


func _median(v: Array) -> float:
	var s := v.duplicate()
	s.sort()
	return (s[s.size() / 2 - 1] + s[s.size() / 2]) * 0.5 if s.size() % 2 == 0 else s[s.size() / 2]


func _fmt(t: float) -> String:
	return "-" if not is_finite(t) else "%.1f" % t


func _row(v: Array) -> String:
	var parts := PackedStringArray()
	for t: float in v:
		parts.append(_fmt(t))
	return " ".join(parts)


func _make_side(side_name: String, mode: String, port: int, source: Callable, bots: int) -> Node:
	var vp := SubViewport.new()
	vp.name = side_name
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var r: Node = load(RANGE).instantiate()
	r.mode = mode
	r.port = port
	r.ui_enabled = false
	r.bot_count = bots
	r.input_source = source
	vp.add_child(r)
	return r


func check(cond: bool, msg: String) -> void:
	_checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	print("")
	print("%d checks, %d failed" % [_checks, _failures.size()])
	print("BOT TTK TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
	quit(0 if _failures.is_empty() else 1)


func _seconds(s: float) -> void:
	await create_timer(s).timeout


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return false
