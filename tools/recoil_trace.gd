extends SceneTree
## The weapon's pitch in the hands through a ten-shot burst and after (RecoilFeel), as CSV:
##   godot --headless --path . --script res://tools/recoil_trace.gd -- <out.csv> [cold]
## `cold` keeps the burst's heat at 0 (every shot the same: the look before RecoilFeel).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var cold := args.has("cold")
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
	seed(7)
	var dt := 1.0 / 120.0
	for i in 60:
		vm.update_pose(player, dt)
	var rest: float = vm.rotation.x
	var lines := PackedStringArray(["t,pitch_deg"])
	var t := 0.0
	var next_shot := 0.0
	var shots := 0
	while t < 1.8:
		if shots < 10 and t >= next_shot:
			if cold:
				vm._heat = 0.0
			vm.fire(player.weapon.data, 0.0)
			shots += 1
			next_shot += 0.1
		vm.update_pose(player, dt)
		lines.append("%.4f,%.4f" % [t, rad_to_deg(vm.rotation.x - rest)])
		t += dt
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	quit()
