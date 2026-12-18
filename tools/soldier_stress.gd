extends Node
## (Run as a scene, not with --script: the soldier's scripts need the Settings autoload.)
## The soldier body under load (the owner's test, 2026-12-16): scenes of 1, 10 and 30 soldiers in a
## street's depth (4 m to about 40 m from the camera, so their levels of detail are taken as in a
## match), half running, half standing. Prints each scene's mean FPS, frame time, draw calls and
## triangles (Performance monitors), on the graphics tier given (0 = low, the phone's):
##   godot --path . --resolution 1280x720 --disable-vsync --max-fps 0 res://tools/soldier_stress.tscn -- [--gfx=0] [--counts=1,10,30] [--frames=240] [--shot=<dir>]
## --old-body: the body as its eight materials, before the atlas.
## --bound: the hidden Rocketbox body's meshes kept bound to its skeleton, as before Dec 18.
## --shot: also a picture of each scene, and the near soldier running and standing up close (side
## and front), to check the body for stretching and broken textures in motion.

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var gfx := 0
	var counts := [1, 10, 30]
	var frames := 240
	var shot := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--gfx="):
			gfx = int(a.get_slice("=", 1))
		elif a.begins_with("--counts="):
			counts = Array(a.get_slice("=", 1).split(",")).map(func(x): return int(x))
		elif a.begins_with("--frames="):
			frames = int(a.get_slice("=", 1))
		elif a.begins_with("--shot="):
			shot = a.get_slice("=", 1)
		elif a == "--bound":
			SoldierModel.keep_hidden_skins = true
		elif a == "--old-body":
			# The body as its eight materials (before the atlas), to measure against.
			NimrModel.use_atlas = false
	Settings.graphics = gfx
	var world := Node3D.new()
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color("b9a88c")
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(1, 1, 1)
	we.environment.ambient_light_energy = 0.5
	world.add_child(we)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	world.add_child(ground)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 1.7, 0)
	cam.look_at(Vector3(0, 1.2, -20))
	cam.current = true
	# (--fov=<degrees>: a narrower view, to see far soldiers up close.)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--fov="):
			cam.fov = float(a.get_slice("=", 1))
	# The tier's own shadows (two splits, 40 m on low), level-of-detail threshold and scale, as in a match.
	Quality.apply(gfx, get_viewport(), sun, we.environment, null, cam)
	for count: int in counts:
		var models: Array[SoldierModel] = []
		for i in count:
			var m := SoldierModel.new()
			world.add_child(m)
			# Rows of five across the street, 4 m and then every ~3 m deeper.
			var row := i / 5
			m.position = Vector3(((i % 5) - 2) * 1.6, 0.0, -_first_row() - row * (36.0 / maxf(1.0, ceilf(count / 5.0))))
			# (--face: towards the camera, to see their front and the gun in their hands.)
			m.rotation.y = PI if "--face" in OS.get_cmdline_user_args() else 0.0
			models.append(m)
		# (--crowd: beside each soldier, 0.8 m to his left, the far crowd's figure that stands in
		# for him past Quality.crowd_from, to see the swap.)
		var crowd: FarCrowd = null
		if "--crowd" in OS.get_cmdline_user_args():
			crowd = FarCrowd.new()
			world.add_child(crowd)
		for f in 60:
			_step(models)
			if crowd:
				crowd.show_bodies(models.map(func(m: SoldierModel) -> Array:
					return [m.global_position + Vector3(0.8, 0.0, 0.0), m.rotation.y, 0, 0]))
			await get_tree().process_frame
		var draws := 0.0
		var prims := 0.0
		var t0 := Time.get_ticks_usec()
		for f in frames:
			_step(models)
			await get_tree().process_frame
			draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
		if "--census" in OS.get_cmdline_user_args() and count == 1:
			for g: GeometryInstance3D in models[0].find_children("*", "GeometryInstance3D", true, false):
				if g.is_visible_in_tree():
					var n := (g as MeshInstance3D).mesh.get_surface_count() if g is MeshInstance3D and (g as MeshInstance3D).mesh else -1
					print("CENSUS %s %s surfaces=%d shadow=%d" % [g.name, g.get_class(), n, g.cast_shadow])
		print("STRESS gfx=%d soldiers=%d fps=%.1f frame_ms=%.2f draw_calls=%.0f triangles=%.0f renderer=%s" % [
			gfx, count, 1000.0 / ms, ms, draws / frames, prims / frames, RenderingServer.get_current_rendering_method()])
		if shot != "":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/stress_%d.png" % [shot, count])
		for m in models:
			m.queue_free()
		if crowd:
			crowd.queue_free()
		await get_tree().process_frame
	if shot != "":
		await _close_ups(world, cam, shot)
	get_tree().quit()


## How far the first row stands (m): 4, or --at=<m> (to look at one distance's level of detail).
func _first_row() -> float:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			return float(a.get_slice("=", 1))
	return 4.0


## Even soldiers run (5 m/s), odd ones stand. Their shadows end at the tier's distance, as a match's
## players do (NetPlayer gives each body its distance from the camera every frame).
func _step(models: Array[SoldierModel]) -> void:
	var eye := get_viewport().get_camera_3d().global_position
	for i in models.size():
		models[i].animate(5.0 if i % 2 == 0 else 0.0, 0.0, 0.0, 0.0, 0.0)
		models[i]._far_shadows(models[i].global_position.distance_squared_to(eye))


## The near soldier running and standing, side and front, a few moments of each.
func _close_ups(world: Node3D, cam: Camera3D, out: String) -> void:
	var m := SoldierModel.new()
	world.add_child(m)
	m.position = Vector3(0, 0, -3)
	for gait: float in [0.0, 5.0]:
		for view in 2:
			cam.position = m.position + (Vector3(2.4, 1.1, 0) if view == 0 else Vector3(0, 1.1, 2.4))
			cam.look_at(m.position + Vector3(0, 1.0, 0))
			for k in 3:
				for f in 7 + k * 5:
					m.animate(gait, 0.0, 0.0, 0.0, 0.0)
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%s_%d.png" % [out,
					"run" if gait > 0 else "idle", "side" if view == 0 else "front", k])
	m.queue_free()
