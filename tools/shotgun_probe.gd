extends SceneTree
## The shotgun in the hands firing at a wall 8 m off, as on the range: what one shot costs to draw
## and to hear, and the pattern its pellets leave.
##   xvfb-run -a godot --path . --resolution 1280x720 --rendering-driver opengl3 --script res://tools/shotgun_probe.gd -- <out_dir>
## Prints the draw calls and primitives at rest and at their most in the half second after a shot
## (three shots, the most of them), the sounds the hits started, and writes shot.png (the moment
## after a shot, from the eye; shot_fNN.png NN frames after)  and pattern.png (the wall's face after three shots, from 2 m).

const WALL := 8.0
const SHOTS := 3


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _info() -> Vector2i:
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a9b4bd")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("cfd3d6")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	# The ground and a plastered wall across the line of fire (both solid, for the shells).
	for spec in [[Vector3(40, 0.2, 40), Vector3(0, -1.7, -10), Color("b59f7c")], [Vector3(10, 4, 0.4), Vector3(0, 0.3, -WALL - 0.2), Color("c9c2b4")]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[0]
		shape.shape = box
		body.add_child(shape)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[0]
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[2]
		mi.material_override = mat
		body.add_child(mi)
		body.position = spec[1]
		world.add_child(body)
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 90
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	var fx: RangeFx = load("res://scenes/range/range_fx.gd").new()
	world.add_child(fx)
	await _frames(3)
	vm._use(3)
	vm.position = vm._hip_pose
	vm.rotation = vm._hip_rot
	vm.place_arms()
	await _frames(20)
	var rest := _info()
	var data: WeaponData = load("res://data/weapons/shotgun.tres")
	var w := WeaponSim.new(data)
	# (Before the pellets kept to a pattern RangeFx.shot took five arguments.)
	var takes_pellet := false
	for m in fx.get_script().get_script_method_list():
		if m["name"] == "shot":
			takes_pellet = (m["args"] as Array).size() >= 6
	var peak := Vector2i.ZERO
	var dt := 1.0 / 60.0
	for s in SHOTS:
		var f := NetInput.new()
		f.seq = s * 100
		f.buttons = NetInput.FIRE
		var res := w.step(f, dt, 0.0, true, false, 4.6, 1000 + s)
		var shots: Array = res["shots"]
		for k in shots.size():
			var a: Vector2 = shots[k]
			var dir := Basis.from_euler(Vector3(a.y, a.x, 0.0)) * Vector3.FORWARD
			var end := dir * ((WALL - 0.01) / maxf(-dir.z, 0.01))
			var args := [vm.muzzle_global(), end, RangeFx.Surface.CONCRETE, Vector3.BACK, 1]
			if takes_pellet:
				args.append(k)
			fx.shot.callv(args)
		fx.gunshot(data.sound_kind(), Vector3.ZERO, true, data.sound_pitch)
		vm.fire(data, 0.0)
		for i in 30:
			await process_frame
			peak = Vector2i(maxi(peak.x, _info().x), maxi(peak.y, _info().y))
			if s == 0 and i in [2, 4, 8, 14, 24]:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("shot.png" if i == 4 else "shot_f%02d.png" % i))
		# The pump, and the gap a pump gun needs between shots.
		var idle := NetInput.new()
		for i in 50:
			idle.seq = s * 100 + i + 1
			w.step(idle, dt, 0.0, true, false, 4.6, 0)
		await _frames(20)
	print("shotgun probe: pellets/shot %d, pattern-aware %s" % [data.pellets, takes_pellet])
	print("  at rest:       %d draw calls, %d primitives" % [rest.x, rest.y])
	print("  after a shot:  %d draw calls, %d primitives (most in the 0.5 s after, over %d shots)" % [peak.x, peak.y, SHOTS])
	var heard := 0
	for k: String in fx.played:
		if k.begins_with("impact") or k.begins_with("ricochet"):
			heard += int(fx.played[k])
	print("  hit sounds started over %d shots: %d   streaks: %s" % [SHOTS, heard, {"tracer": fx.played.get("tracer", 0), "ball": fx.played.get("ball", 0)}])
	# The pattern on the wall.
	vm.visible = false
	cam.fov = 60
	cam.position = Vector3(0, 0, -WALL + 2.0)
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("pattern.png"))
	quit()
