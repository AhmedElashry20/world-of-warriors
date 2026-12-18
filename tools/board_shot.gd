extends Node
## Four soldiers walking up a transport's rear ramp (SoldierModel.board_walk, dress_squad), for the
## lead's boarding scene:
##   godot --path . --resolution 1280x720 -- --wow-board-shots=<dir>[,<map>]
## board_<n>.png from behind and from the side; prints the draw calls and primitives.

const SLOPE := 12.0
const SPEED := 1.2

var _dir := ""
var _view: SubViewport
var _cam: Camera3D
var _squad: Array = []
var _along := [0.4, 1.5, 2.7, 3.8]
var _x := [-0.35, 0.4, -0.3, 0.35]


func _ready() -> void:
	var arg := String(GameState.cli.get("board-shots", "")).split(",")
	_dir = arg[0]
	Outfits.city = arg[1] if arg.size() > 1 else "riyadh"
	DirAccess.make_dir_recursive_absolute(_dir)
	_view = SubViewport.new()
	_view.size = Vector2i(1280, 720)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("aab8c8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("9a9da3")
	env.environment.ambient_light_energy = 0.8
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(35), 0)
	sun.light_color = Color("fff0dc")
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	_view.add_child(sun)
	_box(Vector3(80, 0.2, 80), Transform3D(Basis(), Vector3(0, -0.1, 0)), Color("8a8174"))
	# The ramp: 2.6 m wide, 6 m long, rising along -Z from the ground at z 0.
	var a := deg_to_rad(SLOPE)
	var ramp_basis := Basis(Vector3.RIGHT, a)
	_box(Vector3(2.6, 0.12, 6.0), Transform3D(ramp_basis, Vector3(0, 3.0 * sin(a) - 0.06, -3.0 * cos(a))), Color("5d6151"))
	# The hold's floor at its top.
	_box(Vector3(3.6, 0.12, 8.0), Transform3D(Basis(), Vector3(0, 6.0 * sin(a) - 0.06, -6.0 * cos(a) - 4.0)), Color("4e5245"))
	_cam = Camera3D.new()
	_cam.fov = 50.0
	_view.add_child(_cam)
	_run.call_deferred()


func _box(size: Vector3, at: Transform3D, c: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	mi.material_override = m
	mi.transform = at
	_view.add_child(mi)


func _place(i: int) -> void:
	var a := deg_to_rad(SLOPE)
	var d: float = _along[i]
	(_squad[i] as Node3D).position = Vector3(_x[i], d * sin(a), -d * cos(a))


func _run() -> void:
	var squad := []
	for i in 4:
		squad.append(load("res://scenes/range/soldier_model.gd").new())
	SoldierModel.dress_squad(squad, Settings.outfit)
	# (In one by one, a moment apart: their steps out of time with each other.)
	for i in 4:
		_squad.append(squad[i])
		_view.add_child(squad[i])
		_place(i)
		for f in 11:
			await get_tree().process_frame
			_walk(1.0 / 60.0)
	# Wall time stays meaningful with --fixed-fps (used for identical poses in comparisons).
	var started := Time.get_ticks_usec()
	for f in 90:
		await get_tree().process_frame
		_walk(get_process_delta_time())
	var elapsed := Time.get_ticks_usec() - started
	print("BOARD wall fps=%.2f ms=%.2f frames=90" % [90000000.0 / maxf(1, elapsed), elapsed / 90000.0])
	for shot: String in ["behind", "side"]:
		if shot == "behind":
			_cam.position = Vector3(0.9, 1.9, 4.2)
			_cam.look_at(Vector3(0, 1.2, -1.8))
		else:
			_cam.position = Vector3(4.6, 1.8, -1.2)
			_cam.look_at(Vector3(0, 0.9, -1.6))
		for f in 4:
			await get_tree().process_frame
			_walk(get_process_delta_time())
		await RenderingServer.frame_post_draw
		_view.get_texture().get_image().save_png(_dir.path_join("board_%s.png" % shot))
	var rs := RenderingServer
	print("BOARD draws %d prims %d" % [rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	_report("all")
	_census(_squad[0])
	for q in _squad:
		(q as Node3D).visible = false
	for f in 3:
		await RenderingServer.frame_post_draw
	_report("no soldiers")
	print("BOARD DONE")
	get_tree().quit()


func _walk(dt: float) -> void:
	# (Kept on the ramp: walked a little way up, then back, so the shots stay on it.)
	for i in _squad.size():
		_along[i] = wrapf(float(_along[i]) + SPEED * dt * 0.15, 0.3, 4.6)
		_place(i)
		(_squad[i] as Node3D).board_walk(SPEED, deg_to_rad(SLOPE))


## This viewport's draws: seen (the camera's pass) and the sun's shadow pass.
func _report(what: String) -> void:
	var v := Viewport.RENDER_INFO_TYPE_VISIBLE
	var sh := Viewport.RENDER_INFO_TYPE_SHADOW
	print("BOARD %s: draws %d (+%d shadow) objects %d prims %d" % [what,
		_view.get_render_info(v, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_view.get_render_info(sh, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		_view.get_render_info(v, Viewport.RENDER_INFO_OBJECTS_IN_FRAME),
		_view.get_render_info(v, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)])


## One soldier's meshes: each visible mesh's surfaces and triangles, the biggest first.
func _census(root: Node) -> void:
	var rows := []
	var stack := [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var tris := 0
		for i in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(i)
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			tris += idx.size() / 3 if idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		rows.append([mi.mesh.get_surface_count(), tris, String(mi.name), mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF])
	rows.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] > y[1]))
	var surf := 0
	var tri := 0
	for r in rows:
		surf += r[0]
		tri += r[1]
		print("BOARD mesh %-32s surfaces %2d tris %6d shadow %s" % [r[2], r[0], r[1], r[3]])
	print("BOARD one soldier: %d meshes, %d surfaces, %d tris" % [rows.size(), surf, tri])
