extends SceneTree
## Bot integration test: a server running one bot and one client over real ENet sockets on
## localhost, inside one process (as run_net_tests.gd). The bot must show up on the client, find
## the player by sight, shoot and hurt them; the player shoots back and kills it; it comes back.
##   godot --headless --path . --script res://tests/run_bot_tests.gd
## Exits with code 1 on any failure. Range scripts are only referenced at run time (this script is
## compiled before the autoloads exist).

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0
var _server: Node
var _client: Node
## What the client does each tick: look at this point (Callable -> Vector3) and maybe fire.
var _aim: Callable
var _fire := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, Callable(), 1)
	await _seconds(0.2)
	_client = _make_side("Client", "client", port, func() -> NetInput: return _input(), 0)
	var joined := await _wait_until(func() -> bool:
		return _client.local_player != null and _server.players.size() == 2, 20.0)
	check(joined, "client joined a server with one bot")
	if not joined:
		_finish()
		return
	var seen := await _wait_until(func() -> bool: return _client.players.has(-1), 3.0)
	check(seen, "the client sees the bot (id -1) like any player")

	# Both on open ground in the south-west of the range, away from every prop: the player, and
	# the bot 25 m north of them, looking their way.
	var me: Node3D = _server.players[_client.multiplayer.get_unique_id()]
	var brain: Variant = _server._bots[-1]
	me.global_position = Vector3(-50, RangeMap.height_at(-50, 45) + 0.5, 45)
	brain.body.global_position = Vector3(-50, RangeMap.height_at(-50, 20) + 0.5, 20)
	await _seconds(0.5)
	_aim = func() -> Vector3: return me.global_position + Vector3(0, 0, -50)
	var hurt := await _wait_until(func() -> bool: return me.hp < me.MAX_HP, 10.0)
	# State 2 is BotBrain.State.COMBAT.
	check(brain.state == 2 or not me.alive, "the bot saw the player and fights (state %d)" % brain.state)
	check(hurt, "the bot's shots hurt the player (hp %.0f)" % me.hp)

	# The player fights back at the bot as the client draws it. This checks a kill over the
	# network, not the bot's tactics: its brain stops, so it cannot take cover.
	# It stops standing up (it may have been crouched in cover).
	_server._bots.erase(-1)
	brain.body.crouching = false
	# The bot may have won that exchange: the player respawns at a random point, maybe behind
	# cover. Back on their feet and back in the open before they shoot.
	await _wait_until(func() -> bool: return me.alive, 6.0)
	me.global_position = Vector3(-50, RangeMap.height_at(-50, 45) + 0.5, 45)
	me.hp = me.MAX_HP
	await _seconds(0.3)
	var shown: Node3D = _client.players.get(-1)
	_aim = func() -> Vector3: return shown.global_position + Vector3(0, 1.2, 0)
	_fire = true
	var killed := await _wait_until(func() -> bool: return not brain.body.alive, 10.0)
	_fire = false
	check(killed, "the player's shots kill the bot")
	var back := await _wait_until(func() -> bool: return brain.body.alive, _server.RESPAWN_TIME + 2.0)
	check(killed and back, "the bot comes back after the respawn time")
	_finish()


func _input() -> NetInput:
	var f := NetInput.new()
	var p: Node3D = _client.local_player
	if p and _aim.is_valid():
		var to: Vector3 = _aim.call() - (p.global_position + Vector3(0, p.eye_height(), 0))
		f.yaw = atan2(-to.x, -to.z)
		f.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	if _fire:
		f.buttons = NetInput.FIRE | NetInput.AIM
	return f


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
	print("BOT TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
