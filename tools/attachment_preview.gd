extends SceneTree
## Renders weapons with their attachments fitted (AttachmentModel): first person at the hip and
## aimed, and a side view of the gun, bare and with each set, and prints the draw calls they add.
##   xvfb-run godot --path . --resolution 1280x720 --script res://tools/attachment_preview.gd -- <out_dir> [codes ...]
## Codes from the owner's list (ar_01 ...); with none, a rifle, a carbine, a sub-machine gun, a
## marksman rifle and a pistol.

const SETS := {
	"bare": 0,
	"can_grip_mag": Attachments.SUPPRESSOR | Attachments.GRIP | Attachments.EXTENDED,
	"brake_grip": Attachments.COMPENSATOR | Attachments.GRIP,
	"laser_can_grip_mag": Attachments.LASER | Attachments.SUPPRESSOR | Attachments.GRIP | Attachments.EXTENDED,
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var codes := args.slice(1)
	if codes.is_empty():
		codes = ["ar_01", "ar_02", "smg_01", "dmr_01", "pst_02"]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9aa3ad")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 90
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	for code: String in codes:
		var data: WeaponData = null
		for d: WeaponData in WeaponCatalog.weapons():
			if d.id == code:
				data = d
		if data == null:
			print("no weapon ", code)
			continue
		var vm: Viewmodel = load("res://scenes/range/viewmodel.gd").new()
		cam.add_child(vm)
		await process_frame
		vm._use(vm._kit_index(100, data))
		var bare_calls := _draw_calls(vm._root)
		for set_name: String in SETS:
			var mods: int = SETS[set_name]
			vm.fit_attachments(mods)
			print("%s %-14s meshes on the gun %d (+%d)" % [code, set_name, _draw_calls(vm._root), _draw_calls(vm._root) - bare_calls])
			for pose: String in ["hip", "ads"]:
				var a := 1.0 if pose == "ads" else 0.0
				for i in 4:
					vm.position = vm._hip_pose.lerp(vm._ads_pose, a)
					vm.show_sight(a)
					vm.rotation = vm._hip_rot * (1.0 - a)
					vm.place_arms()
					vm._left_target.position = vm.within_reach(vm._fore)
					await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("%s_%s_%s.png" % [code, set_name, pose]))
		# The side of the gun, with everything fitted, from its right.
		vm.fit_attachments(SETS["can_grip_mag"])
		vm.position = Vector3.ZERO
		vm.rotation = Vector3.ZERO
		var box := AttachmentModel.local_bounds(vm._root)
		var side := Camera3D.new()
		side.projection = Camera3D.PROJECTION_ORTHOGONAL
		side.size = box.get_longest_axis_size() * 1.25
		vm.add_child(side)
		side.position = box.get_center() + Vector3(1.5, 0, 0)
		side.look_at_from_position(side.global_position, vm._root.global_transform * box.get_center(), Vector3.UP)
		side.current = true
		var arms: Array[Node] = []
		for n: Node in vm.get_children():
			if n is Node3D and n != vm._root and n != side and (n as Node3D).visible:
				(n as Node3D).visible = false
				arms.append(n)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_side.png" % code))
		cam.current = true
		vm.queue_free()
		await process_frame
	quit()


static func _draw_calls(n: Node) -> int:
	var c := 0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.is_visible_in_tree() and mi.mesh:
			c += mi.mesh.get_surface_count()
	return c
