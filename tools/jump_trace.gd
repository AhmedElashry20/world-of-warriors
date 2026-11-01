extends SceneTree
## The weapon's height and pitch in the hands through a standing jump (jump_velocity up, gravity
## down, landing), as CSV:
##   godot --headless --path . --script res://tools/jump_trace.gd -- <out.csv> [before]
## `before`: without the jump's lag and float (Viewmodel.jump_feel off: the look before).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	var cfg := BalanceConfig.new()
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(91, cfg, load("res://data/weapons/rifle.tres"), false)
	world.add_child(player)
	player.global_position = Vector3(0, -50, 0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	vm.jump_feel = not args.has("before")
	var dt := 1.0 / 120.0
	player.grounded = true
	player.velocity = Vector3.ZERO
	for i in 60:
		vm.update_pose(player, dt)
	var y0: float = vm.position.y
	var p0: float = vm.rotation.x
	var lines := PackedStringArray(["t,height_cm,pitch_deg,roll_deg,airborne"])
	var t := 0.0
	var vy := 0.0
	var h := 0.0
	var jumped := false
	while t < 1.4:
		if not jumped and t >= 0.1:
			jumped = true
			vy = cfg.jump_velocity
			player.grounded = false
		if not player.grounded:
			vy -= 9.8 * dt
			h += vy * dt
			if h <= 0.0:
				h = 0.0
				vy = 0.0
				player.grounded = true
		player.velocity = Vector3(0, vy, 0)
		vm.update_pose(player, dt)
		lines.append("%.4f,%.3f,%.3f,%.3f,%d" % [t, (vm.position.y - y0) * 100.0, rad_to_deg(vm.rotation.x - p0), rad_to_deg(vm.rotation.z), 0 if player.grounded else 1])
		t += dt
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	quit()
