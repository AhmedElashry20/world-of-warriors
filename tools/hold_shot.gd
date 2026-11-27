extends SceneTree
## A weapon in the hands at candidate hip holds, framed as the game frames it on this window's
## shape (its 90 degree view across, the weapon squeezed to its own 64 degree upright view,
## NetPlayer.viewmodel_squeeze): one picture a candidate, and for each where the weapon's own
## points fall on the screen, whether the left hand reaches its place, and the weapon's footprint
## (as tools/feel_review.gd: the share of its points on the screen and above the weapon bar's
## band, the bottom 13 %). For choosing a hold before it is written into Viewmodel.
##   godot --path . --resolution 1280x720 --script res://tools/hold_shot.gd -- <out_dir> <kit 0..3 or a code of the owner's list> <name>[:x,y,z[:rx,ry,rz]] ...
## `<name>` alone: the kit's own hold. The owner's phone's shape: --resolution 1230x540.
## A pump gun's aimed view: ads_<name>:e,h (the eye e behind the back of the receiver's top and h
## above the bead's line there, the nose up about the bead).
## Writes hold_<name>.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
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
	for i in 9:
		var band := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(60.0, 1.5, 0.2)
		band.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("b9a57e") if i % 2 == 0 else Color("7d6a4c")
		band.material_override = mat
		band.position = Vector3(0.0, -6.0 + 1.5 * i, -30.0)
		world.add_child(band)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.5, 1.8, 0.3)
	post.mesh = pm
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color("3c4a2f")
	post.material_override = post_mat
	post.position = Vector3(0.0, 0.0, -25.0)
	world.add_child(post)
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 90
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var screen := Vector2(root.size)
	# Points on the screen are told in the stretched canvas' units (the project's 720 high canvas).
	var canvas := root.get_visible_rect().size
	var k := (tan(deg_to_rad(cam.fov) * 0.5) / (screen.x / screen.y)) / tan(deg_to_rad(64.0) * 0.5)
	var holder := Node3D.new()
	cam.add_child(holder)
	holder.scale = Vector3(k, k, 1.0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	holder.add_child(vm)
	await process_frame
	var slot := 0
	if args[1].is_valid_int():
		slot = int(args[1])
	else:
		for d: WeaponData in WeaponCatalog.weapons():
			if args[1] == d.id:
				slot = vm._kit_index(100, d)
	vm._use(slot)
	print("HOLD kit %s: hip %s rot %s ads %s eye %.3f grip %s fore %s" % [args[1], vm._hip_pose, vm._hip_rot, vm._ads_pose, vm._ads_eye, vm._grip, vm._fore])
	for c in range(2, args.size()):
		var parts := args[c].split(":")
		var hip: Vector3 = vm._hip_pose
		var rot: Vector3 = vm._hip_rot
		var aimed := parts[0].begins_with("ads")
		if aimed:
			# The nose up about the bead, so the bead stays on the line of sight.
			var eh := parts[1].split_floats(",") if parts.size() > 1 else PackedFloat64Array([0.26, 0.0])
			var bead := ShotgunModel.BEAD_TOP
			var along := ShotgunModel.SIGHT.z - bead.z
			var to_bead: float = eh[0] + along
			var tilt: float = -eh[1] / along
			var ads_pose := Vector3(0.0, 0.0, -to_bead) - bead
			hip = ads_pose + (bead - Basis(Vector3.RIGHT, -tilt) * bead)
			rot = Vector3(-tilt, 0.0, 0.0)
			parts = PackedStringArray([parts[0]])
		if vm._stock:
			vm._stock.visible = not aimed
		if parts.size() > 1:
			var v := parts[1].split_floats(",")
			hip = Vector3(v[0], v[1], v[2])
		if parts.size() > 2:
			var r := parts[2].split_floats(",")
			rot = Vector3(r[0], r[1], r[2])
		for i in 5:
			vm.position = hip
			vm.rotation = rot
			vm.show_sight(1.0 if aimed else 0.0)
			vm.place_arms()
			vm._left_target.position = vm.within_reach(vm._fore)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("hold_%s.png" % parts[0]))
		# Where the weapon's own points fall on the screen (shares of its width and height).
		var marks := {"origin": Vector3.ZERO, "muzzle": vm._muzzle, "grip": vm._grip, "fore": vm._fore}
		var line := "HOLD %s:" % parts[0]
		for m: String in marks:
			var p := cam.unproject_position(vm._root.global_transform * (marks[m] as Vector3))
			line += "  %s (%.2f, %.2f)" % [m, p.x / canvas.x, p.y / canvas.y]
		print(line, "  left hand reach asked %s got %s" % [vm._fore, vm._left_target.position])
		# As tools/feel_review.gd _footprint: the weapon's points on the screen and above the bar's band.
		var seen := 0
		var above := 0
		var all := 0
		var box := Rect2()
		for mi: MeshInstance3D in vm.find_children("*", "MeshInstance3D", true, false):
			if not mi.is_visible_in_tree() or mi.mesh == null or mi.skin != null:
				continue
			for surf in mi.mesh.get_surface_count():
				var v: PackedVector3Array = mi.mesh.surface_get_arrays(surf)[Mesh.ARRAY_VERTEX]
				for i in range(0, v.size(), 8):
					all += 1
					var p3 := mi.global_transform * v[i]
					if cam.is_position_behind(p3):
						continue
					var sp := cam.unproject_position(p3) / canvas
					if sp.x < 0.0 or sp.x > 1.0 or sp.y < 0.0 or sp.y > 1.0:
						continue
					box = Rect2(sp, Vector2.ZERO) if seen == 0 else box.expand(sp)
					seen += 1
					if sp.y < 0.87:
						above += 1
		print("FOOT %s: on screen %.0f %%, above the bar %.0f %% of %d points; box x %.2f..%.2f y %.2f..%.2f" % [parts[0], 100.0 * seen / maxi(all, 1), 100.0 * above / maxi(all, 1), all, box.position.x, box.end.x, box.position.y, box.end.y])
	quit()
