extends Node
## The same views every time, for the owner's before/after pictures of the look:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-look-shots=<dir>[,name]
## look_<name>_street.png down the open street where a Riyadh match first puts you (towards the
## old town's walls and the sky), look_<name>_back.png the other way, look_<name>_lane.png into a
## lane, look_<name>_wall.png 6 m from a house's door wall (windows and door close up),
## look_<name>_door.png 5 m from a shut house's door, look_<name>_cover.png 5 m from the nearest cover group, look_<name>_map.png the whole map open.

const VIEWS := {"riyadh": [["street", Vector3(-178.9, 0.0, -166.6), -133.0], ["back", Vector3(-178.9, 0.0, -166.6), 47.0],
	["lane", Vector3(-132.4, 0.1, -351.4), 0.0]],
	# Bur Dubai: down Ali bin Abi Talib Street by the fighting area, and along Al Fahidi Street.
	"dubai": [["street", Vector3(-48.5, 0.1, 67.8), 98.6], ["lane", Vector3(-18.7, 0.1, 73.2), -79.7]],
	# Deira's souqs: Old Baladiya Street, and Sikkat Al Khail Road.
	"deira": [["street", Vector3(-334.8, 0.1, 294.1), 42.3], ["lane", Vector3(-332.8, 0.1, 320.4), -29.8]]}

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("look-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	# A third word fixes the graphics tier for the run (0 low .. 3 ultra) and keeps the game from
	# lowering it by itself: for the frames a second each tier gives on a device.
	if arg.size() > 2:
		Settings.auto_graphics = false
		Settings.graphics = clampi(int(arg[2]), 0, 3)
		Settings.changed.emit()
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	# The facades are drawn on worker threads after the match starts.
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	var yaw := [0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw[0]
		return f
	var views: Array = VIEWS.get(r.map_name, []).duplicate()
	# `probe`: also 16 m south of the house whose wall the street view sees through (Riyadh's
	# building 269, its south wall), facing it.
	if GameState.cli.get("look-shots", "").split(",").size() > 3 and r.map_name == "riyadh":
		views.append(["w269", Vector3(-138.0, 0.1, -152.0), 180.0])
		# And inside it, facing its south wall and its north wall.
		views.append(["in269s", Vector3(-140.0, 0.1, -124.0), 180.0])
		views.append(["in269n", Vector3(-140.0, 0.1, -130.0), 0.0])
	# Close up: 6 m in front of the second open house's door wall (windows, the door), facing it.
	var city := r.map as CityMap
	if city and city.entered.size() > 1:
		var poly: PackedVector2Array = city.entered[1]
		var i: int = city.entered_doors[1]
		var wa := poly[i]
		var wb := poly[(i + 1) % poly.size()]
		var wd := (wb - wa).normalized()
		var at := (wa + wb) * 0.5 + Vector2(wd.y, -wd.x) * 6.0
		var to := (wa + wb) * 0.5 - at
		views.append(["wall", Vector3(at.x, 0.1, at.y), rad_to_deg(atan2(-to.x, -to.y))])
	# A shut house's door (on its longest wall, see CityMap._facade), 5 m out: the first one in
	# the fighting area whose door wall is free.
	if city:
		for b: Dictionary in city.data["buildings"]:
			if b["kind"] != "house" or float(b["height"]) < 4.0:
				continue
			var poly := CityMap._poly(b["poly"])
			if poly.size() != 4:
				continue
			var c := (poly[0] + poly[2]) * 0.5
			if city.entered.any(func(e: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(c, e)):
				continue
			var best := 0
			for i in 4:
				if poly[i].distance_to(poly[(i + 1) % 4]) > poly[best].distance_to(poly[(best + 1) % 4]):
					best = i
			var wa := poly[best]
			var wb := poly[(best + 1) % 4]
			if Geometry2D.is_polygon_clockwise(poly):
				var t := wa
				wa = wb
				wb = t
			var wd := (wb - wa).normalized()
			var mid := (wa + wb) * 0.5
			var at := mid + Vector2(wd.y, -wd.x) * 5.0
			if city._in_building(at) or city._in_building(mid + Vector2(wd.y, -wd.x) * 1.2) \
					or at.distance_to(Vector2(-178.9, -166.6)) > 150.0:
				continue
			var to := mid - at
			views.append(["door", Vector3(at.x, 0.1, at.y), rad_to_deg(atan2(-to.x, -to.y))])
			break
	# The cover group nearest the street view, 5 m off it from the street view's side.
	if city and not city.cover_spots.is_empty():
		var from := Vector2(-178.9, -166.6)
		var near: Vector2 = city.cover_spots[0]
		for q: Vector2 in city.cover_spots:
			if q.distance_to(from) < near.distance_to(from):
				near = q
		var at := near + (from - near).normalized() * 5.0
		var to := near - at
		views.append(["cover", Vector3(at.x, 0.1, at.y), rad_to_deg(atan2(-to.x, -to.y))])
	# Water: the bank nearest the fighting area's middle seen from 5 m inland ("shore"), and from 7 m
	# out in the water, swimming ("swim"), facing the same way.
	if city and not city._deep_water.is_empty():
		var c := city.play_centre()
		var best := Vector2.INF
		var best_in := Vector2.ZERO
		for e: Array in city._deep_water:
			var ring: PackedVector2Array = e[1]
			for i in ring.size():
				var q := Geometry2D.get_closest_point_to_segment(c, ring[i], ring[(i + 1) % ring.size()])
				if best != Vector2.INF and q.distance_to(c) >= best.distance_to(c):
					continue
				var n := (ring[(i + 1) % ring.size()] - ring[i]).normalized().orthogonal()
				if not Geometry2D.is_point_in_polygon(q + n * 2.0, ring):
					n = -n
				if Geometry2D.is_point_in_polygon(q + n * 2.0, ring) and not city._on_street(q + n * 2.0) and not city._in_building(q - n * 5.0):
					best = q
					best_in = n
		if best != Vector2.INF:
			var yaw_w := rad_to_deg(atan2(-best_in.x, -best_in.y))
			var land := best - best_in * 5.0
			var wet := best + best_in * 7.0
			views.append(["shore", Vector3(land.x, 0.1, land.y), yaw_w])
			views.append(["swim", Vector3(wet.x, 0.1, wet.y), yaw_w])
			# The same place with the eye 40 cm lower, under the surface (the water's tint).
			views.append(["under", Vector3(wet.x, -0.3, wet.y), yaw_w])
			print("LOOK water bank at %s, inland %s" % [best.snapped(Vector2.ONE * 0.1), best_in.snapped(Vector2.ONE * 0.01)])
	# `--wow-look-only=wall,cover`: only these views (a run takes minutes in software GL).
	var only := String(GameState.cli.get("look-only", ""))
	if only != "":
		views = views.filter(func(v: Array) -> bool: return v[0] in only.split(","))
	for v: Array in views:
		me.global_position = v[1]
		yaw[0] = deg_to_rad(v[2])
		# Frames drawn over 3 s standing there (vsync off for a true count: --disable-vsync).
		for i in 30:
			await get_tree().process_frame
		var f0 := Engine.get_frames_drawn()
		# (The scripts' time a frame over the same 3 s: process and physics, as the engine counts them.)
		var spent := [0.0, 0.0, 0]
		var count := func() -> void:
			spent[0] += Performance.get_monitor(Performance.TIME_PROCESS)
			spent[1] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			spent[2] += 1
		get_tree().process_frame.connect(count)
		# ("under": held 30 cm below the bed each frame, the eye then under the raised surface.)
		var hold := func() -> void:
			if v[0] == "under":
				me.global_position.y = -0.3
		if v[0] == "under":
			get_tree().physics_frame.connect(hold)
			get_tree().process_frame.connect(hold)
		await get_tree().create_timer(3.0).timeout
		if v[0] == "under":
			get_tree().physics_frame.disconnect(hold)
			get_tree().process_frame.disconnect(hold)
		get_tree().process_frame.disconnect(count)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join("look_%s_%s.png" % [_name, v[0]]))
		print("LOOK %s %s: %.1f fps, graphics tier %d, %d draw calls, %d k triangles, the middle of the view %s" % [_name, v[0], (Engine.get_frames_drawn() - f0) / 3.0, Settings.graphics,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, _middle(img)])
		print("LOOK %s %s: %d objects drawn, process %.2f ms, physics %.2f ms a frame, %d nodes" % [_name, v[0],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			spent[0] / maxi(spent[2], 1) * 1000.0, spent[1] / maxi(spent[2], 1) * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		if v[0] in ["shore", "swim", "under"]:
			var cam0 := get_viewport().get_camera_3d()
			print("LOOK %s %s: camera y %.2f, body y %.2f, swimming %s, prone %s" % [_name, v[0], cam0.global_position.y, me.global_position.y, me.swimming, me.prone])
		# `probe`: on the street view, what the rays through a few pixels meet (the floating parapet).
		if v[0] == "street" and GameState.cli.get("look-shots", "").split(",").size() > 3:
			var cam := get_viewport().get_camera_3d()
			var space := cam.get_world_3d().direct_space_state
			for px: Vector2 in [Vector2(660, 240), Vector2(660, 262), Vector2(660, 285), Vector2(600, 285), Vector2(720, 285), Vector2(660, 330)]:
				var from := cam.project_ray_origin(px)
				var to := from + cam.project_ray_normal(px) * 400.0
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
				print("PICK %s: %s" % [px, ("%s at %s, %.1f m" % [str((hit["collider"] as Node).get_path()).right(60), (hit["position"] as Vector3).snapped(Vector3.ONE * 0.1), from.distance_to(hit["position"])]) if not hit.is_empty() else "nothing"])
			print("PICK camera at %s yaw %.2f" % [cam.global_position.snapped(Vector3.ONE * 0.1), cam.global_rotation.y])
		# `probe` (a fourth word): what lights the door view, and the same view lit otherwise.
		if v[0] == "door" and GameState.cli.get("look-shots", "").split(",").size() > 3:
			var sun: DirectionalLight3D = r._sun
			var bounce := r.get_node_or_null("Bounce") as DirectionalLight3D
			var env: Environment = r._env
			print("PROBE preset %s; sun %.2f towards %s; bounce %s %.2f travelling %s; ambient source %d energy %.2f sky contribution %.2f; exposure %.2f" % [r.sky_preset(),
				sun.light_energy, (-sun.global_basis.z).snapped(Vector3.ONE * 0.01), bounce != null and bounce.visible, bounce.light_energy if bounce else 0.0,
				(-bounce.global_basis.z).snapped(Vector3.ONE * 0.01) if bounce else Vector3.ZERO, env.ambient_light_source, env.ambient_light_energy, env.ambient_light_sky_contribution, env.tonemap_exposure])
			# Trials: [name, bounce x, ambient x, bounce colour, ambient colour, chroma] (a null colour keeps the preset's).
			var amb0 := env.ambient_light_color
			var bc0 := bounce.light_color if bounce else Color.WHITE
			var mats: Array[ShaderMaterial] = []
			for m in MapKit._material_cache.values():
				if m is ShaderMaterial and (m as ShaderMaterial).shader and (m as ShaderMaterial).shader.resource_path.ends_with("building.gdshader"):
					mats.append(m)
			var trials: Array = [["no_bounce", 0.0, 1.0, null, null, 1.0], ["bounce_x3", 3.0, 1.0, null, null, 1.0], ["ambient_x3", 1.0, 3.0, null, null, 1.0]]
			for spec in String(GameState.cli.get("look-trials", "")).split(";", false):
				var q := spec.split(",")
				trials.append([q[0], float(q[1]), float(q[2]), Color(float(q[3]), float(q[4]), float(q[5])), Color(float(q[6]), float(q[7]), float(q[8])), float(q[9])])
			if GameState.cli.get("look-trials", "") != "":
				trials = trials.slice(3)
			for trial: Array in trials:
				if bounce:
					bounce.light_energy = float(TimeOfDay.PRESETS[r.sky_preset()].get("bounce", 0.3)) * float(trial[1])
					bounce.visible = bounce.light_energy > 0.0
					if trial[3] != null:
						bounce.light_color = trial[3]
				var amb := env.ambient_light_energy
				env.ambient_light_energy = amb * float(trial[2])
				if trial[4] != null:
					env.ambient_light_color = trial[4]
				for m in mats:
					m.set_shader_parameter("chroma", float(trial[5]))
				for i in 10:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var timg := get_viewport().get_texture().get_image()
				timg.save_png(_dir.path_join("look_%s_door_%s.png" % [_name, trial[0]]))
				print("PROBE %s: the middle of the view %s" % [trial[0], _middle(timg)])
				env.ambient_light_energy = amb
				env.ambient_light_color = amb0
				if bounce:
					bounce.light_color = bc0
			for m in mats:
				m.set_shader_parameter("chroma", 1.0)
			if bounce:
				bounce.light_energy = float(TimeOfDay.PRESETS[r.sky_preset()].get("bounce", 0.3))
				bounce.visible = true
	# The whole map open (M), from the street view.
	var mini: HudMinimap = r._hud._minimap if r.get("_hud") and r._hud.get("_minimap") else null
	if mini and not views.is_empty() and only == "":
		me.global_position = views[0][1]
		yaw[0] = deg_to_rad(views[0][2])
		mini.full = true
		for i in 30:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("look_%s_map.png" % _name))
		mini.full = false
	print("LOOK %s done" % _name)
	get_tree().quit()


## The mean colour (0..255) of the middle of a picture (the wall in front, under the HUD's top).
func _middle(img: Image) -> Vector3i:
	var sum := Vector3.ZERO
	var n := 0
	var w := img.get_width()
	var h := img.get_height()
	for y in range(int(h * 0.17), int(h * 0.72), 6):
		for x in range(int(w * 0.08), int(w * 0.48), 6):
			var c := img.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b)
			n += 1
	sum /= maxf(n, 1)
	return Vector3i(roundi(sum.x * 255.0), roundi(sum.y * 255.0), roundi(sum.z * 255.0))
