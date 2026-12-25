extends TestCase
## The weapon in the hands and what tells of a shot, a hit and a kill (Dec 25): the open sight, the
## guns' toned metal (WeaponFinish), the mark at the crosshair (HitMark), the phone's motor (Haptics).


func test_the_open_sight_leaves_the_target_in_view() -> void:
	var parent := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(parent)
	var was := Viewmodel.open_sights
	Viewmodel.open_sights = true
	var r := Viewmodel.build_rifle(parent, 0.84)
	var at: Node3D = r["scope_mesh"]
	check_eq(String(at.name), "Scope", "it stands in for the model's own sight")
	var sc: AABB = r["scope"]
	check_near(at.position.y - sc.position.y, Viewmodel.OPEN_RISE, "its window's middle over the rail", 0.0001)
	var solid := 0
	var tris := 0
	for mi: MeshInstance3D in at.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "Glass":
			continue
		solid += 1
		for s in mi.mesh.get_surface_count():
			tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			# Nothing of it stands in its own window.
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var p := parent.global_transform.affine_inverse() * mi.global_transform * v - at.position
				if absf(p.x) < Viewmodel.OPEN_WINDOW.x * 0.4 and absf(p.y) < Viewmodel.OPEN_WINDOW.y * 0.4:
					check(false, "a corner of it in the window at %s" % p)
					break
	check_eq(solid, 1, "one mesh, one draw call")
	check(tris < 5000, "light enough (%d triangles)" % tris)
	# Aimed: the window's share of the screen's height at the phone's field of view (90 degrees across,
	# 0.72 of it aimed), against the 0.16 of the model's own.
	var half := tan(deg_to_rad(65.0) * 0.5) * 1080.0 / 2460.0
	var share := Viewmodel.OPEN_WINDOW.y / Viewmodel.OPEN_EYE / (2.0 * half)
	check(share > 0.3, "aimed, its window is %.2f of the screen's height" % share)
	check(Viewmodel.OPEN_EYE - 0.0245 - 0.025 > 0.04, "its foot stays clear of the near plane in a burst")
	Viewmodel.open_sights = was
	parent.free()


func test_the_metal_is_toned_once_and_the_rest_left() -> void:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	var own := StandardMaterial3D.new()
	own.albedo_texture = GradientTexture2D.new()
	own.metallic = 1.0
	box.material = own
	mi.mesh = box
	root.add_child(mi)
	var glass := MeshInstance3D.new()
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.mesh = BoxMesh.new()
	(glass.mesh as BoxMesh).material = clear
	root.add_child(glass)
	WeaponFinish.apply(root)
	var worn := mi.get_active_material(0) as BaseMaterial3D
	check(worn != own and worn.albedo_texture == own.albedo_texture, "a copy with the same map")
	check(worn.albedo_color.v < 0.7 and worn.metallic < 0.5 and worn.metallic_specular < 0.3, "darker, and less of the sky in it")
	check(glass.get_active_material(0) == clear, "the glass as it is")
	WeaponFinish.apply(root)
	check(mi.get_active_material(0) == worn, "done once, however often it is asked")
	check(own.albedo_color == Color.WHITE and own.metallic == 1.0, "the gun's own material untouched (the soldiers' guns use it)")
	# A paint from the store is laid over the toned metal, and comes off to it.
	GunPaint.apply(root, "g_crimson")
	var painted := mi.get_active_material(0) as BaseMaterial3D
	check(painted != worn, "painted")
	check(painted.albedo_color.r > painted.albedo_color.b, "in its own colour")
	GunPaint.apply(root, "default")
	check(mi.get_active_material(0) == worn, "and back")
	root.free()


func test_a_hit_a_head_and_a_kill_look_different() -> void:
	check_eq(HitMark.kind_of(false, false), HitMark.HIT, "a hit")
	check_eq(HitMark.kind_of(true, false), HitMark.HEAD, "the head")
	check_eq(HitMark.kind_of(true, true), HitMark.KILL, "a kill by the head is a kill")
	for k in [HitMark.HIT, HitMark.HEAD, HitMark.KILL]:
		check(HitMark.size_at(k, 0.0) > 1.4, "it snaps in from outside")
		check_near(HitMark.size_at(k, 0.12), 1.0, "and is home in a tenth of a second", 0.02)
		check_eq(HitMark.alpha_at(k, 0.0), 1.0, "whole from its first frame")
		check_eq(HitMark.alpha_at(k, HitMark.HOLD[k]), 1.0, "for as long as it holds")
		check_near(HitMark.alpha_at(k, HitMark.LIFE[k]), 0.0, "gone at its end", 0.001)
		# Seen at 20 frames a second too: three frames whole at the least.
		check(HitMark.HOLD[k] >= 0.15, "held long enough for a slow phone")
	check(HitMark.LIFE[HitMark.KILL] > HitMark.LIFE[HitMark.HEAD] and HitMark.LIFE[HitMark.HEAD] > HitMark.LIFE[HitMark.HIT], "a kill stays longest")


func test_the_motor() -> void:
	var was := Haptics.level
	var sent := []
	Haptics.listener = func(ms: int, k: float) -> void: sent.append([ms, k])
	Haptics._busy_until = 0
	Haptics.level = Haptics.OFF
	Haptics.play("kill")
	check_eq(sent.size(), 0, "off: nothing")
	Haptics.level = Haptics.FULL
	Haptics.shot("rifle", 0.6)
	check_eq(sent.size(), 1, "a shot: one knock")
	Haptics.play("kill")
	check_eq(sent.size(), 2, "a kill cuts in on a shot")
	Haptics.shot("rifle", 0.6)
	check_eq(sent.size(), 2, "the burst's next shot does not cut the kill short")
	check(not Haptics.allowed("tap", Time.get_ticks_msec()), "nor a button")
	Haptics._busy_until = 0
	var full := Haptics.plan("kill")
	check_eq(full.size(), 2, "a kill is two pulses")
	check(int(full[1][0]) > int(full[0][1]), "a pause between")
	Haptics.level = Haptics.LIGHT
	var light := Haptics.plan("kill")
	check(float(light[0][2]) < float(full[0][2]) and int(light[1][1]) < int(full[1][1]), "light: softer and shorter")
	for kind: String in Haptics.PULSES:
		var total := 0
		for p: Array in Haptics.PULSES[kind][0]:
			check(int(p[0]) >= 5 and float(p[1]) >= 0.0 and float(p[1]) <= 1.0, "%s: a pulse a motor can play" % kind)
			total += int(p[0])
		check(total <= 150, "%s: over in %d ms" % [kind, total])
	# A rifle's 11 shots a second must stay separate knocks, not one long buzz.
	check(int(Haptics.PULSES["shot_rifle"][0][0][0]) < 45, "a burst is felt shot by shot")
	Haptics.listener = Callable()
	Haptics._busy_until = 0
	Haptics.level = was
