extends SceneTree
## The range's bursts (RangeFx: a grenade's blast, a bullet's hit on each surface, the dust of a
## foot) alone in a plain scene, before a light wall and beside man-high posts, to see what each
## looks like moment by moment and what it costs to draw:
##   godot --path . --resolution 1280x720 --disable-vsync --script res://tools/blast_shot.gd -- <out_dir> <name> <what> [dark=0..1] [nowarm] [near] [wind=x,z] [moments=a,b,..] [counts]
## what: blast | hit_sand | hit_concrete | hit_flesh | hit_metal | dust | signal | signal_old
## (signal: an airdrop's marker smoke, RangeFx.signal_smoke, from 14 m, at 1 and 5 s by the clock;
## signal_old: the same as it was made until 2026-11-27, kept here to be counted beside it)
## Writes <what>_<name>_<ms>.png at each moment (seconds after it goes off, of the burst's own
## time: it is run ten times slower than the clock, a frame here taking tenths of a second) and
## prints for each how many times over the burst's sheets fill the screen
## (every sheet drawn as one faint layer on black, alone: what a graphics card fills and blends,
## whatever shows of it) and the deepest pile of them on one point.
## `nowarm`: without RangeFx's warm-up, as a burst drawn for the first time. `near`: the blast
## from 4 m in place of 12. `dark`: the scene's darkness given to RangeFx (night 1). `counts`:
## the count's own pictures saved too (count_<what>_<name>_<ms>.png). The count stops at some
## sixty sheets on one point, and is a frame later than its picture: with the machine loaded a
## frame is long, and a short burst may be over by then.

const POST := Color("3c4a2f")
const GROUND := Color("b59f78")
const WALL := Color("d9cfbb")
const SKY := Color("7f93a8")
## The colour of one sheet in the count's picture: faint, so that some sixty can lie on one
## point before it is white. What it comes to on the screen is measured (_step): this renderer
## turns dark colours darker still (a thirty-second part comes out as a hundred-and-seventieth).
const LAYER := 0.039

var _env: Environment
var _things: Array[Node3D] = []
var _fx: RangeFx
## What one sheet adds to a point of the count's picture (0..1), measured at the start.
var _step := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var name := args[1]
	var what := args[2]
	var dark := 0.0
	var warm := true
	var near := false
	var wind := Vector3.ZERO
	var moments := PackedFloat64Array()
	for a in args.slice(3):
		if a.begins_with("dark="):
			dark = float(a.trim_prefix("dark="))
		elif a == "nowarm":
			warm = false
		elif a == "near":
			near = true
		elif a.begins_with("wind="):
			var v := a.trim_prefix("wind=").split_floats(",")
			wind = Vector3(v[0], 0.0, v[1])
		elif a.begins_with("moments="):
			moments = a.trim_prefix("moments=").split_floats(",")
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = SKY
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.6
	_env = env.environment
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	world.add_child(sun)
	_box(world, Vector3(80, 0.2, 80), Vector3(0, -0.1, 0), GROUND)
	# A light wall behind (dark smoke and black discs show against it), posts for the size.
	_box(world, Vector3(18, 5, 0.3), Vector3(0, 2.5, -7), WALL)
	var hit := what.begins_with("hit_")
	if not hit:
		_box(world, Vector3(0.5, 1.8, 0.3), Vector3(-3.5, 0.9, 0), POST)
		_box(world, Vector3(0.5, 1.8, 0.3), Vector3(3.5, 0.9, -2.0), POST)
	var cam := Camera3D.new()
	cam.fov = 60
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.7, 4.0 if near else 12.0)
	cam.look_at(Vector3(0, 1.4, 0))
	var at := Vector3.ZERO
	var normal := Vector3.UP
	if what == "dust":
		cam.position = Vector3(0, 1.5, 4.0)
		cam.look_at(Vector3(0, 0.4, 0))
	elif what == "hit_sand":
		cam.position = Vector3(0.4, 1.6, 3.0)
		cam.look_at(Vector3(0, 0.2, 0))
	elif hit:
		# A block to hit, seen from a little to the side (a body's hit throws both ways).
		_box(world, Vector3(0.5, 1.8, 0.3), Vector3(0, 0.9, 0), Color("8f8672") if what != "hit_flesh" else POST)
		at = Vector3(0, 1.3, 0.15)
		normal = Vector3.BACK
		cam.position = Vector3(2.4, 1.5, 1.6)
		cam.look_at(Vector3(0, 1.2, 0))
	await _measure_step(world, cam)
	_fx = RangeFx.new()
	world.add_child(_fx)
	_fx.darkness = dark
	_fx.wind = wind
	for i in 3:
		await process_frame
	if warm:
		await _fx.warm_up(cam)
		# Until its warm-up particles have died and their sizes are given back.
		await create_timer(5.5).timeout
	if moments.is_empty():
		moments = PackedFloat64Array([0.03, 0.1, 0.3, 0.8, 1.5, 3.0] if what == "blast" else ([0.05, 0.3, 0.8, 1.3] if what == "dust" else [0.03, 0.1, 0.25, 0.5]))
	if what.begins_with("signal"):
		moments = PackedFloat64Array([1.0, 5.0])
		cam.position = Vector3(0, 1.7, 14.0)
		cam.look_at(Vector3(0, 5.5, 0))
	# Ten times slower than the clock from here: a frame of this renderer is then a hundredth of
	# a second of the burst, not a tenth.
	Engine.time_scale = 0.1
	var age := 0.0
	match what:
		"blast":
			_fx.explosion(at)
		"dust":
			_fx.dust(at, 0.75, Vector3(3.0, 0.0, 0.0), 1.0 - 0.7 * dark)
		"hit_sand":
			for k in 3:
				_fx.impact(at + Vector3(k * 0.5 - 0.5, 0.0, k * 0.2 - 0.2), normal, RangeFx.Surface.SAND)
		"hit_concrete":
			_fx.impact(at, normal, RangeFx.Surface.CONCRETE)
		"hit_flesh":
			_fx.impact(at, normal, RangeFx.Surface.FLESH)
		"hit_metal":
			_fx.impact(at, normal, RangeFx.Surface.METAL)
		"signal":
			# (Standing smoke: by the clock.)
			Engine.time_scale = 1.0
			var smoke := RangeFx.signal_smoke(Color(0.85, 0.15, 0.1, 0.8), Vector2(wind.x, wind.z), dark)
			_fx.add_child(smoke)
			smoke.global_position = Vector3(0, 0.3, 0)
		"signal_old":
			Engine.time_scale = 1.0
			var smoke := CPUParticles3D.new()
			smoke.amount = 40
			smoke.lifetime = 6.0
			smoke.direction = Vector3.UP
			smoke.spread = 12.0
			smoke.initial_velocity_min = 1.5
			smoke.initial_velocity_max = 3.0
			smoke.gravity = Vector3(0.4, 0.3, 0)
			smoke.preprocess = 6.0
			smoke.local_coords = true
			smoke.scale_amount_min = 1.5
			smoke.scale_amount_max = 3.0
			var puff := QuadMesh.new()
			puff.size = Vector2(1.2, 1.2)
			var pm := StandardMaterial3D.new()
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			pm.albedo_color = Color(0.85, 0.15, 0.1, 0.35)
			puff.material = pm
			smoke.mesh = puff
			_fx.add_child(smoke)
			smoke.global_position = Vector3(0, 0.3, 0)
	for m: float in moments:
		while age < m:
			await process_frame
			age += root.get_process_delta_time()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s_%04d.png" % [what, name, roundi(m * 1000.0)]))
		var taken := age
		var fill := await _count(out.path_join("count_%s_%s_%04d.png" % [what, name, roundi(m * 1000.0)]) if args.has("counts") else "")
		age += root.get_process_delta_time()
		print("BURST %s %s at %.2f s (asked %.2f): the screen filled %.2f times over, %d deep at the most" % [what, name, taken, m, fill.x, roundi(fill.y)])
	quit()


func _box(world: Node3D, size: Vector3, at: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mi.material_override = mat
	mi.position = at
	world.add_child(mi)
	_things.append(mi)


func _count_material(like: Material) -> StandardMaterial3D:
	var one := StandardMaterial3D.new()
	one.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	one.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	one.albedo_color = Color(LAYER, LAYER, LAYER)
	if like is BaseMaterial3D:
		one.billboard_mode = (like as BaseMaterial3D).billboard_mode
		one.billboard_keep_scale = (like as BaseMaterial3D).billboard_keep_scale
	elif like is ShaderMaterial:
		one.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		one.billboard_keep_scale = true
	return one


## One sheet alone before the eye on black, in the count's colour: what it adds to the picture.
func _measure_step(world: Node3D, cam: Camera3D) -> void:
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	sheet.mesh = quad
	sheet.material_override = _count_material(null)
	world.add_child(sheet)
	sheet.global_transform = Transform3D(cam.global_basis, cam.global_transform * Vector3(0, 0, -1.0))
	for thing in _things:
		thing.visible = false
	_env.background_color = Color.BLACK
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_step = img.get_pixel(img.get_width() / 2, img.get_height() / 2).r
	_env.background_color = SKY
	for thing in _things:
		thing.visible = true
	sheet.queue_free()
	print("BURST one sheet adds %.4f to the count's picture (%.1f levels of 255)" % [_step, _step * 255.0])


## How many times over the bursts' sheets fill the screen now (x) and how deep they lie at the
## most (y): every living particle system drawn alone on black, each sheet one faint layer added
## to the last (a sheet's corners and its faded-out end count: they are filled and blended too).
func _count(save := "") -> Vector2:
	var swapped := []
	var seen := {}
	var hidden: Array[Node3D] = []
	for c: Node in _fx.get_children():
		if c is CPUParticles3D and (c as CPUParticles3D).visible:
			# (A sheet may be shared by several systems: turned once, turned back once.)
			var quad := (c as CPUParticles3D).mesh
			if not quad in seen:
				seen[quad] = true
				var was := quad.surface_get_material(0)
				quad.surface_set_material(0, _count_material(was))
				swapped.append([quad, was])
		elif c is Node3D and (c as Node3D).visible:
			(c as Node3D).visible = false
			hidden.append(c)
	for thing in _things:
		thing.visible = false
	_env.background_color = Color.BLACK
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if save != "":
		img.save_png(save)
	_env.background_color = SKY
	for thing in _things:
		thing.visible = true
	for c in hidden:
		if is_instance_valid(c):
			c.visible = true
	for s: Array in swapped:
		(s[0] as Mesh).surface_set_material(0, s[1])
	var sum := 0.0
	var deepest := 0.0
	var n := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var v := img.get_pixel(x, y).r / _step
			sum += v
			deepest = maxf(deepest, v)
			n += 1
	return Vector2(sum / n, deepest)
