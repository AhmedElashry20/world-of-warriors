extends SceneTree
## The weapon in the hands through a lean out to the right and back (first person), as CSV:
## its sideways place against the eye (cm) and its roll against the view (degrees).
##   godot --headless --path . --script res://tools/lean_trace.gd -- <out.csv> [before]
## `before`: Viewmodel.lean_feel off (the weapon bolted to the eye).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(91, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(player)
	player.global_position = Vector3(0, -50, 0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	vm.lean_feel = not args.has("before")
	var dt := 1.0 / 120.0
	player.grounded = true
	player.velocity = Vector3.ZERO
	for i in 60:
		vm.update_pose(player, dt)
	var x0: float = vm.position.x
	var r0: float = vm.rotation.z
	var lines := PackedStringArray(["t,lean,side_cm,roll_deg"])
	var t := 0.0
	var lean := 0.0
	var seen := 0.0
	while t < 1.2:
		var want := 1.0 if t >= 0.1 and t < 0.6 else 0.0
		lean = move_toward(lean, want, FpsMovement.LEAN_RATE * dt)
		seen = lerpf(seen, lean, 1.0 - exp(-14.0 * dt))
		player._lean_seen = seen
		vm.update_pose(player, dt)
		lines.append("%.3f,%.3f,%.2f,%.2f" % [t, seen, (vm.position.x - x0) * 100.0, rad_to_deg(vm.rotation.z - r0)])
		t += dt
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	quit()
