extends SceneTree
## The syringe and the pills in first person (MedView with the viewmodel's real arms), offline:
##   godot --path . --resolution 960x540 --script res://tools/med_preview.gd -- <out_dir> [built]
## Writes med_syringe_<i>.png at 0.3, 0.8, 1.2, 4.6 s, med_pills_<i>.png at 0.4, 1.2 s and
## med_bandage_<i>.png at 0.2, 1.0, 1.15, 1.3 s (a turn of the winding).
## `built`: MedView's built hands (the look before).

const SYRINGE := [0.3, 0.8, 1.2, 4.6]
const PILLS := [0.4, 1.2]
const BANDAGE := [0.2, 1.0, 1.15, 1.3]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88e")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bc")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.6, 0)
	var holder := Node3D.new()
	cam.add_child(holder)
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(91, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(player)
	player.global_position = Vector3(0, -50, 0)
	# (Its own frame would hand MedView nothing: it is not the player looking.)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	holder.add_child(vm)
	var mv: Node3D = load("res://scenes/range/med_view.gd").new()
	holder.add_child(mv)
	if not args.has("built"):
		player.med_view = mv
	await process_frame
	for kind in ["syringe", "pills", "bandage"]:
		var times: Array = SYRINGE if kind == "syringe" else (PILLS if kind == "pills" else BANDAGE)
		var total := Loadout.use_time(kind)
		for i in times.size():
			player.loadout.heal_kind = kind
			var t: float = times[i]
			for f in 30:
				var tt := maxf(t - (29 - f) / 60.0, 0.0)
				player.loadout.heal_left = total - tt
				mv.update_med(kind, total - tt)
				vm.update_pose(player, 1.0 / 60.0)
				await process_frame
			if OS.get_environment("MEDDBG") != "":
				print("DBG ", kind, " t=", t, " hand(cam)=", cam.to_local(mv._hand.global_position), " vis=", mv._hand.visible, " syr=", mv._syringe.visible, " rt(cam)=", cam.to_local(vm._right_target.global_position), " lt(cam)=", cam.to_local(vm._left_target.global_position), " real=", mv.real_hands)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("med_%s_%d.png" % [kind, i]))
	quit()
