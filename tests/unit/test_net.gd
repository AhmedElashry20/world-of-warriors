extends TestCase
## Input validation and shared movement rules for the online range.


func test_input_round_trip() -> void:
	var f := NetInput.new()
	f.seq = 42
	f.move = Vector2(0.5, -1.0).limit_length(1.0)
	f.yaw = 1.2
	f.pitch = -0.3
	f.buttons = NetInput.SPRINT | NetInput.JUMP
	var g := NetInput.from_array(f.to_array())
	check(g != null, "valid frame accepted")
	check_eq(g.seq, 42, "seq kept")
	check_near(g.yaw, 1.2, "yaw kept")
	check(g.has(NetInput.SPRINT) and g.has(NetInput.JUMP) and not g.has(NetInput.CROUCH), "buttons kept")


func test_input_rejects_malformed() -> void:
	check(NetInput.from_array(null) == null, "null rejected")
	check(NetInput.from_array("x") == null, "string rejected")
	check(NetInput.from_array([1, 0.0, 0.0, 0.0, 0.0, 0]) == null, "short array rejected")
	check(NetInput.from_array([1.5, 0.0, 0.0, 0.0, 0.0, 0, 0.0]) == null, "float seq rejected")
	check(NetInput.from_array([1, "a", 0.0, 0.0, 0.0, 0, 0.0]) == null, "string axis rejected")
	check(NetInput.from_array([1, NAN, 0.0, 0.0, 0.0, 0, 0.0]) == null, "NaN rejected")
	check(NetInput.from_array([1, INF, 0.0, 0.0, 0.0, 0, 0.0]) == null, "infinity rejected")
	check(NetInput.from_array([1, 0.0, 0.0, 0.0, 0.0, 0, NAN]) == null, "NaN view tick rejected")


func test_input_clamps_cheats() -> void:
	var g := NetInput.from_array([7, 1000.0, -1000.0, 50.0, 9.0, 0xFFFFFF, 0.0])
	check_near(g.move.length(), 1.0, "move clamped to unit length")
	check(g.yaw >= -PI and g.yaw <= PI, "yaw wrapped")
	check_near(g.pitch, NetInput.PITCH_LIMIT, "pitch clamped")
	check_eq(g.buttons, NetInput.ALL_BUTTONS, "unknown button bits dropped")


func _frame(move: Vector2, buttons: int = 0) -> NetInput:
	var f := NetInput.new()
	f.move = move
	f.buttons = buttons
	return f


func test_wish_speeds_follow_balance() -> void:
	var c := cfg()
	var fwd := Vector2(0, -1)
	check_near(FpsMovement.wish_speed(_frame(fwd), c), c.run_speed, "run")
	check_near(FpsMovement.wish_speed(_frame(fwd, NetInput.SPRINT), c), c.sprint_speed, "sprint forward")
	check_near(FpsMovement.wish_speed(_frame(Vector2(1, 0), NetInput.SPRINT), c), c.run_speed, "no sprint sideways")
	check_near(FpsMovement.wish_speed(_frame(fwd, NetInput.CROUCH | NetInput.SPRINT), c), c.crouch_speed, "crouch wins")
	check_near(FpsMovement.wish_speed(_frame(fwd, NetInput.WALK), c), c.walk_speed, "walk")
	check_near(FpsMovement.wish_speed(_frame(fwd, NetInput.SPRINT | NetInput.FIRE), c), c.run_speed, "firing stops sprint")
	check_near(FpsMovement.wish_speed(_frame(fwd, NetInput.AIM), c, 0.7), c.run_speed * 0.7, "aiming slows")


func test_velocity_converges_and_jumps() -> void:
	var c := cfg()
	var f := _frame(Vector2(0, -1))
	var v := Vector3.ZERO
	for i in 120:
		v = FpsMovement.step_velocity(v, f, true, 1.0 / 60.0, c, 9.8)
	check_near(Vector2(v.x, v.z).length(), c.run_speed, "reaches run speed in 2 s", 0.01)
	check(v.z < 0.0, "yaw 0 forward is -Z")
	var j := FpsMovement.step_velocity(v, _frame(Vector2.ZERO, NetInput.JUMP), true, 1.0 / 60.0, c, 9.8)
	check_near(j.y, c.jump_velocity, "jump from the floor")
	var air := FpsMovement.step_velocity(Vector3(0, 1, 0), _frame(Vector2.ZERO, NetInput.JUMP), false, 0.5, c, 9.8)
	check_near(air.y, 1.0 - 4.9, "no jump in the air, gravity applies")


func test_movement_is_deterministic() -> void:
	var c := cfg()
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for i in 300:
		var f := _frame(Vector2(sin(i * 0.1), -cos(i * 0.07)).limit_length(1.0), NetInput.SPRINT if i % 50 < 25 else 0)
		f.yaw = i * 0.01
		a = FpsMovement.step_velocity(a, f, i % 90 != 0, 1.0 / 60.0, c, 9.8)
		b = FpsMovement.step_velocity(b, f, i % 90 != 0, 1.0 / 60.0, c, 9.8)
	check(a == b, "same inputs give identical velocity")
