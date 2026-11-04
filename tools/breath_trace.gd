extends SceneTree
## The weapon in the hands standing still for 6 s, rested and then out of breath (stamina run low), as
## CSV: its height (cm) and pitch (deg) against the eye (the breath turns it):
##   godot --headless --path . --script res://tools/breath_trace.gd -- <out.csv>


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
	var dt := 1.0 / 60.0
	player.grounded = true
	player.velocity = Vector3.ZERO
	var lines := PackedStringArray(["t,state,height_cm,pitch_deg"])
	for state in ["rested", "winded"]:
		player.stamina = 100.0 if state == "rested" else 5.0
		player.winded = state == "winded"
		for i in 120:
			vm.update_pose(player, dt)
		var y0: float = vm.position.y
		var p0: float = vm.rotation.x
		var t := 0.0
		while t < 6.0:
			vm.update_pose(player, dt)
			lines.append("%.3f,%s,%.3f,%.3f" % [t, state, (vm.position.y - y0) * 100.0, rad_to_deg(vm.rotation.x - p0)])
			t += dt
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	quit()
