extends SceneTree
## A weapon in the hands at candidate hip holds, framed as the game frames it on this window's
## shape (its 90 degree view across, the weapon squeezed to its own 64 degree upright view,
## NetPlayer.viewmodel_squeeze): one picture a candidate, and for each where the weapon's own
## points fall on the screen, whether the left hand reaches its place, and the weapon's footprint
## (as tools/feel_review.gd: the share of its points on the screen and above the weapon bar's
## band, the bottom 13 %). For choosing a hold before it is written into Viewmodel.
##   godot --path . --resolution 1280x720 --script res://tools/hold_shot.gd -- <out_dir> <kit 0..3 or a code of the owner's list> <name>[:x,y,z[:rx,ry,rz[:sx,sy,sz[:wall[,reach]]]]] ...
## (a hold's place, its turn, and the shoulders' place for it, all in the eye's space; an empty
## part keeps the kit's. `wall`: a wall across the view that far from the eye (m), the weapon
## pulled back and turned down for it as Viewmodel.update_pose does (Viewmodel.wall_pull by the
## muzzle's reach in this hold; with `reach`, as it did until Nov 27: slowly at first, from
## `reach` down to 0.3 m; with a third number, in a straight line from `reach` to all of it that
## much nearer): prints WALL, how much of what is seen of the weapon is in the wall.)
## `walls` in place of the candidates: the kit's own hold with a wall every 5 cm from just beyond
## its muzzle down to 0.4 m.
## `<name>` alone: the kit's own hold. The owner's phone's shape: --resolution 1230x540.
## Also prints where the arms' bones fall on the screen (ARM) and what the weapon and the arms
## cover of it (COVER).
## A pump gun's aimed view: ads_<name>:e,h (the eye e behind the back of the receiver's top and h
## above the bead's line there, the nose up about the bead).
## Writes hold_<name>.png.


const ARM_BONES: Array[String] = ["hand.R_024", "elbow.R_022", "arm.R_021", "hand.L_04", "elbow.L_02"]
## Where the arms' bones are (world) as the skeleton last finished posing them.
var _posed := {}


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
	var sk: Skeleton3D = vm._skel
	sk.skeleton_updated.connect(func() -> void:
		for bone: String in ARM_BONES:
			_posed[bone] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin)
	var kit_shoulders: Vector3 = vm._shoulders
	var kit_lean: Vector3 = vm._hip_lean
	print("HOLD kit %s: hip %s rot %s ads %s eye %.3f grip %s fore %s shoulders %s (at the hip %s more) muzzle %s" % [args[1], vm._hip_pose, vm._hip_rot, vm._ads_pose, vm._ads_eye, vm._grip, vm._fore, vm._shoulders, vm._hip_lean, vm._muzzle])
	# The weapon's own box (its frame: the muzzle along -Z, so its end on +Z is the butt) and its
	# charging handle or bolt, for the tests' numbers.
	var own := AABB()
	var first := true
	for mi: MeshInstance3D in (vm._root as Node3D).find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.skin != null or not mi.is_visible_in_tree():
			continue
		var b: AABB = (vm._root as Node3D).global_transform.affine_inverse() * mi.global_transform * mi.mesh.get_aabb()
		own = b if first else own.merge(b)
		first = false
	print("BOX kit %s: from %s to %s (the butt's end z %.3f); handle %s" % [args[1], own.position, own.end, own.end.z, vm._handle])
	# A wall across the view (moved to each candidate's distance; hidden for one without).
	var wall := MeshInstance3D.new()
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(8.0, 6.0, 0.2)
	wall.mesh = wall_mesh
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("c9b38f")
	wall.material_override = wall_mat
	wall.visible = false
	world.add_child(wall)
	var reach_now: float = vm.muzzle_reach(vm._hip_pose, vm._hip_rot, vm._muzzle)
	print("REACH kit %s: its muzzle %.3f m ahead of the eye at the hip, %.3f m aimed" % [args[1], reach_now, vm.muzzle_reach(vm._ads_pose, Vector3.ZERO, vm._muzzle)])
	var todo: Array[String] = []
	for c in range(2, args.size()):
		if args[c] == "walls":
			var d := snappedf(reach_now + 0.1, 0.05)
			while d > 0.39:
				todo.append("wall%d::::%.2f" % [roundi(d * 100.0), d])
				d -= 0.05
		else:
			todo.append(args[c])
	for candidate: String in todo:
		var parts := candidate.split(":")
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
		if parts.size() > 1 and parts[1] != "":
			var v := parts[1].split_floats(",")
			hip = Vector3(v[0], v[1], v[2])
		if parts.size() > 2 and parts[2] != "":
			var r := parts[2].split_floats(",")
			rot = Vector3(r[0], r[1], r[2])
		# The shoulders for this candidate (eye space), in place of the kit's own (and of its lean
		# at the hip).
		if parts.size() > 3 and parts[3] != "":
			var sh := parts[3].split_floats(",")
			vm._shoulders = Vector3(sh[0], sh[1], sh[2])
			vm._hip_lean = Vector3.ZERO
		else:
			vm._shoulders = kit_shoulders
			vm._hip_lean = kit_lean
		# A wall that far ahead: the weapon comes back and turns down for it (Viewmodel.update_pose).
		var wall_at := 0.0
		var wall_w := 0.0
		if parts.size() > 4 and parts[4] != "":
			var wv := parts[4].split_floats(",")
			wall_at = wv[0]
			if wv.size() == 1:
				# As Viewmodel._wall_ahead finds a wall: along the weapon's own line as it is drawn
				# (the holder squeezes it), from the eye's plane to where that line meets the wall.
				var line: Array[Vector3] = vm.barrel_line(hip, rot, vm._muzzle)
				var from: Vector3 = holder.global_transform * line[0]
				var tip: Vector3 = holder.global_transform * line[1]
				var from_depth := -(cam.global_transform.affine_inverse() * from).z
				var tip_depth := -(cam.global_transform.affine_inverse() * tip).z
				var length := from.distance_to(tip)
				wall_w = vm.wall_pull(length * (wall_at - from_depth) / maxf(tip_depth - from_depth, 0.001), length)
			elif wv.size() == 2:
				wall_w = ease(clampf(1.0 - (wall_at - 0.3) / (wv[1] - 0.3), 0.0, 1.0), -1.5)
			else:
				wall_w = clampf((wv[1] - wall_at) / wv[2], 0.0, 1.0)
			hip += (vm.WALL_OFFSET as Vector3) * wall_w
			rot += (vm.WALL_ROT as Vector3) * wall_w
		wall.visible = wall_at > 0.0
		wall.position = Vector3(0.0, 0.0, -(wall_at + 0.1))
		for i in 5:
			vm.position = hip
			vm.rotation = rot
			vm.show_sight(1.0 if aimed else 0.0)
			# (The shoulders lean further into a long gun at the hip than aimed.)
			vm._aim_seen = 1.0 if aimed else 0.0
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
		# (How far the left hand's place is from its shoulder, against what the arm reaches.)
		var l_shoulder: Vector3 = (vm as Node3D).global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_rest(sk.find_bone("arm.L_01")).origin)
		print(line, "  left hand reach asked %s got %s (%.3f m from its shoulder, the arm reaches %.2f)" % [vm._fore, vm._left_target.position, ((vm._fore as Vector3) - l_shoulder).length(), float(vm.LEFT_REACH)])
		# The arms as posed (read as the skeleton finishes its hands' reach: afterwards it tells its
		# bones as they were before): where each hand, elbow and shoulder falls on the screen
		# (shares of its width and height: under 1 down the screen's height is in view, over 0.87
		# is the weapon bar's band), and how far each is before the eye (m; behind it: under 0).
		var arm := "ARM %s:" % parts[0]
		for bone: String in ARM_BONES:
			var at: Vector3 = _posed.get(bone, Vector3.ZERO)
			var sp := cam.unproject_position(at) / canvas
			arm += "  %s (%.2f, %.2f) %.2f m" % [bone.get_slice(".", 0) + "." + bone.get_slice(".", 1).left(1), sp.x, sp.y, -(cam.global_transform.affine_inverse() * at).z]
		print(arm)
		# What the weapon and the arms cover of the screen: the picture against the same one
		# without them, all of it and above the weapon bar's band.
		var with := root.get_texture().get_image()
		vm.visible = false
		for i in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		var bare := root.get_texture().get_image()
		vm.visible = true
		var covered := 0
		var covered_above := 0
		var count := 0
		var count_above := 0
		for y in range(0, with.get_height(), 2):
			for x in range(0, with.get_width(), 2):
				var differs := absf(with.get_pixel(x, y).r - bare.get_pixel(x, y).r) + absf(with.get_pixel(x, y).g - bare.get_pixel(x, y).g) + absf(with.get_pixel(x, y).b - bare.get_pixel(x, y).b) > 0.04
				count += 1
				covered += 1 if differs else 0
				if y < with.get_height() * 0.87:
					count_above += 1
					covered_above += 1 if differs else 0
		print("COVER %s: %.1f %% of the screen, %.1f %% of it above the bar's band" % [parts[0], 100.0 * covered / count, 100.0 * covered_above / count_above])
		# As tools/feel_review.gd _footprint: the weapon's points on the screen and above the bar's band.
		var seen := 0
		var above := 0
		var all := 0
		var in_wall := 0
		var deepest := 0.0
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
					# Beyond the wall's face: hidden by it in the game (cut off where it goes in).
					var depth := -(cam.global_transform.affine_inverse() * p3).z
					if wall_at > 0.0 and depth > wall_at:
						in_wall += 1
						deepest = maxf(deepest, depth - wall_at)
		print("FOOT %s: on screen %.0f %%, above the bar %.0f %% of %d points; box x %.2f..%.2f y %.2f..%.2f" % [parts[0], 100.0 * seen / maxi(all, 1), 100.0 * above / maxi(all, 1), all, box.position.x, box.end.x, box.position.y, box.end.y])
		if wall_at > 0.0:
			print("WALL %s: a wall %.2f m ahead, the weapon pulled %.2f of the way: %d of its %d points on the screen are in the wall (%.0f %%), the deepest %.1f cm" % [parts[0], wall_at, wall_w, in_wall, seen, 100.0 * in_wall / maxi(seen, 1), deepest * 100.0])
	quit()
