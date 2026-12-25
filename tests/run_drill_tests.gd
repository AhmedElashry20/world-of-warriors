extends SceneTree
## The training round on the range (DrillPlay): the player alone until a target is shot, the raid
## sent, pointed at them and taken away, a fall counted, the range quiet again at the end.
##   godot --headless --path . --script res://tests/run_drill_tests.gd

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = load(RANGE).instantiate()
	r.mode = "host"
	r.port = 20000 + randi() % 20000
	r.map_name = "range"
	r.match_mode = "ffa"
	r.ui_enabled = false
	r.input_source = func() -> NetInput: return NetInput.new()
	root.add_child(r)
	r.drill = load("res://scenes/range/drill_play.gd").new(r)
	var play = r.drill
	var d: TrainingDrill = play.drill
	var settings: Node = root.get_node_or_null("Settings")
	var kept := int(settings.get("drill_best")) if settings else 0
	await _wait_until(func() -> bool: return r.local_player != null, 20.0)
	var me: Node = r.local_player
	await _seconds(2.0)
	check(r.players.size() == 1 and d.phase == TrainingDrill.Phase.FREE, "the player is alone on the range")
	for at: Vector3 in r.TARGETS:
		check(_seen(r, me, at), "the target at %s is in sight from the start line" % at)
	_shoot_target(r, me, 0)
	check(d.phase == TrainingDrill.Phase.STEEL, "a target down starts the round")
	check(r._targets[0][3] <= TrainingDrill.TARGET_BACK, "it is back soon")
	await _wait_until(func() -> bool: return r._targets[0][2], 3.0)
	check(r._targets[0][2], "and up again")
	me.hp = 40.0
	d.left = 0.0
	await _seconds(0.3)
	check(d.phase == TrainingDrill.Phase.BREATH and me.hp >= 99.0, "the steel over: a breath, health and ammunition")
	for n in TrainingDrill.WAVES.size():
		d.left = 0.0
		await _seconds(0.3)
		check(play.raid.size() == TrainingDrill.WAVES[n], "wave %d: %d soldiers" % [n + 1, play.raid.size()])
		var near := INF
		for id: int in play.raid:
			near = minf(near, (r.players[id] as Node3D).global_position.distance_to(me.global_position))
		check(near > 30.0, "  the nearest %.0f m off" % near)
		check(r.bots_objective.distance_to(me.global_position) < 1.0, "  and after the player")
		if n == 0:
			r._damage(play.raid[0], r.players[play.raid[0]], me, 5000.0, false)
			check(d.lives == 1 and d.phase == TrainingDrill.Phase.WAVE, "  a fall costs a life, the round goes on")
			await _wait_until(func() -> bool: return me.alive, 6.0)
			check(me.alive, "  and the player is back")
		for id: int in play.raid.duplicate():
			r._damage(me.peer_id, me, r.players[id], 5000.0, true)
		await _seconds(0.3)
	check(d.phase == TrainingDrill.Phase.DONE and d.won, "all waves down: the round is won (%d points)" % d.points)
	check(settings == null or int(settings.get("drill_best")) == maxi(kept, d.points), "the best is kept")
	await _seconds(5.0)
	check(r.players.size() == 1, "the fallen are taken away (%d on the range)" % r.players.size())
	d.left = 0.0
	await _seconds(0.3)
	check(d.phase == TrainingDrill.Phase.FREE and r.bots_objective == Vector3.INF, "and the range is quiet again")
	# A round lost: the raid goes home.
	_shoot_target(r, me, 1)
	d.left = 0.0
	await _seconds(0.3)
	d.left = 0.0
	await _seconds(0.3)
	for k in 2:
		await _wait_until(func() -> bool: return me.alive, 6.0)
		r._damage(-999, null, me, 5000.0, false)
	check(d.phase == TrainingDrill.Phase.DONE and not d.won, "two falls end it")
	await _seconds(0.3)
	check(play.raid.is_empty() and r.players.size() == 1, "and the raid goes home")
	if settings:
		settings.set_value("drill_best", kept)
	_finish()


## Nothing of the range between the start line and the target's chest.
func _seen(r: Node, me: Node, at: Vector3) -> bool:
	for x in [-6.0, 0.0, 6.0]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 1.6, 20.0), at + Vector3(0, 1.2, 0), 1)
		if (me as Node3D).get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return true
	return false


func _shoot_target(r: Node, me: Node, i: int) -> void:
	r._apply_bullet(me, me.weapon.data, {"target": i, "head": false, "dist": 10.0}, 10.0, false)
	while r._targets[i][2]:
		r._apply_bullet(me, me.weapon.data, {"target": i, "head": false, "dist": 10.0}, 10.0, false)


func check(cond: bool, msg: String) -> void:
	_checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures.append(msg)


func _wait_until(done: Callable, seconds: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < seconds * 1000.0:
		if done.call():
			return true
		await process_frame
	return done.call()


func _seconds(s: float) -> void:
	await _wait_until(func() -> bool: return false, s)


func _finish() -> void:
	print("%d checks, %d failed" % [_checks, _failures.size()])
	for f in _failures:
		print("  FAILED: ", f)
	quit(1 if not _failures.is_empty() else 0)
