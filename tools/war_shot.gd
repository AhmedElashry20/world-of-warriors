extends SceneTree
## The war's dressing (WarDressing: the columns of smoke over the horizon and the fires at their
## feet) alone in a plain scene, to see a column whole and to count what the columns fill:
##   godot --path . --resolution 1280x720 --disable-vsync --script res://tools/war_shot.gd -- <out_dir> <name> [reach=120] [wind=x,z] [night] [dark=0..1] [view=<name>:ex,ey,ez:lx,ly,lz[:fov]] ...
## Builds the columns as the range does (round the middle, past `reach`, leaning with `wind`) and
## pictures the first of them from 150 m (war_<name>_far.png), from 30 m of its foot looking up it
## (war_<name>_foot.png) and from 400 m with the others in view (war_<name>_all.png), and from
## every `view` given (its eye, the way it looks, its field of view: as tools/war_game_shot.gd
## prints them, so that a place in the game is counted here). For each it prints how many times
## over the columns' sheets fill the screen and the deepest pile of them on one point (every
## sheet drawn alone on black as one faint layer added to the last; the count stops at some sixty
## on one point).
## `night`: built as by night (the fires' glow) under a dark sky; `dark`: the scene's darkness
## given to the columns where they take one (night alone gives 1).

const GROUND := Color("b59f78")
const HOUSE := Color("a08462")
const SKY := Color("7f93a8")
const NIGHT_SKY := Color("0b0f1a")
const LAYER := 0.039

var _env: Environment
var _things: Array[Node3D] = []
var _dressing: WarDressing
var _step := 0.0
var _sky := SKY


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var name := args[1]
	var reach := 120.0
	var wind := Vector2(3.0, 1.5)
	var night := false
	var dark := -1.0
	var views := []
	for a in args.slice(2):
		if a.begins_with("reach="):
			reach = float(a.trim_prefix("reach="))
		elif a.begins_with("wind="):
			var v := a.trim_prefix("wind=").split_floats(",")
			wind = Vector2(v[0], v[1])
		elif a == "night":
			night = true
		elif a.begins_with("dark="):
			dark = float(a.trim_prefix("dark="))
		elif a.begins_with("view="):
			var parts := a.trim_prefix("view=").split(":")
			var e := parts[1].split_floats(",")
			var l := parts[2].split_floats(",")
			views.append([parts[0], Vector3(e[0], e[1], e[2]), Vector3(l[0], l[1], l[2]), float(parts[3]) if parts.size() > 3 else 75.0])
	if dark < 0.0:
		dark = 1.0 if night else 0.0
	_sky = NIGHT_SKY if night else SKY
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = _sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2") if not night else Color("28324a")
	env.environment.ambient_light_energy = 0.6
	_env = env.environment
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	sun.light_energy = 1.0 if not night else 0.08
	world.add_child(sun)
	_box(world, Vector3(1600, 0.2, 1600), Vector3(0, -0.1, 0), GROUND)
	var cam := Camera3D.new()
	cam.far = 2000.0
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.6, 0)
	await _measure_step(world, cam)
	_dressing = WarDressing.new()
	world.add_child(_dressing)
	# (The darkness by name: a script from before it took one can still be pictured.)
	if _dressing.get_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "build" and (m["args"] as Array).size() >= 5):
		_dressing.call("build", Vector3.ZERO, reach, wind, night, dark)
	else:
		_dressing.build(Vector3.ZERO, reach, wind, night)
	var foot := _dressing.plumes[0].global_position
	var inward := -Vector3(foot.x, 0.0, foot.z).normalized()
	# Houses of three floors by the first column's foot, for its size.
	for k in 5:
		_box(world, Vector3(9, 10, 8), foot + inward * (14.0 + k * 3.0) + inward.cross(Vector3.UP) * (k * 13.0 - 26.0) + Vector3(0, 5, 0), HOUSE)
	for i in 3:
		await process_frame
	await create_timer(1.5).timeout
	views.push_front(["all", foot + inward * 400.0 + Vector3.UP * 1.6, (foot + Vector3.UP * 50.0) - (foot + inward * 400.0 + Vector3.UP * 1.6), 75.0])
	views.push_front(["foot", foot + inward * 30.0 + Vector3.UP * 1.6, (foot + Vector3.UP * 22.0) - (foot + inward * 30.0 + Vector3.UP * 1.6), 75.0])
	views.push_front(["far", foot + inward * 150.0 + Vector3.UP * 1.6, (foot + Vector3.UP * 35.0) - (foot + inward * 150.0 + Vector3.UP * 1.6), 75.0])
	var line := ""
	for p in _dressing.plumes:
		line += "  (%.0f, %.0f)" % [p.global_position.x, p.global_position.z]
	print("WARPLAIN %s: columns at%s" % [name, line])
	for v: Array in views:
		cam.fov = v[3]
		cam.position = v[1]
		cam.look_at(cam.position + (v[2] as Vector3).normalized())
		for i in 2:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("war_%s_%s.png" % [name, v[0]]))
		var fill := await _count()
		print("WARPLAIN %s %s: the screen filled %.2f times over, %d deep at the most" % [name, v[0], fill.x, roundi(fill.y)])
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
	one.disable_fog = true
	if like:
		one.billboard_mode = (like as BaseMaterial3D).billboard_mode if like is BaseMaterial3D else BaseMaterial3D.BILLBOARD_PARTICLES
		one.billboard_keep_scale = (like as BaseMaterial3D).billboard_keep_scale if like is BaseMaterial3D else true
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
	_env.background_color = _sky
	for thing in _things:
		thing.visible = true
	sheet.queue_free()
	print("WARPLAIN one sheet adds %.4f to the count's picture (%.1f levels of 255)" % [_step, _step * 255.0])


## How many times over the columns' sheets fill the screen (x) and how deep they lie at the most
## (y): every particle system drawn alone on black, each sheet one faint layer added to the last.
func _count() -> Vector2:
	var swapped := []
	var seen := {}
	var lights: Array[Light3D] = []
	for c: Node in _dressing.find_children("*", "", true, false):
		if c is CPUParticles3D:
			var p := c as CPUParticles3D
			# A sheet's material is on its mesh or over it.
			var over := p.material_override
			var quad := p.mesh as QuadMesh
			var was: Material = over if over else quad.material
			if over:
				p.material_override = _count_material(was)
				swapped.append([p, was, true])
			elif not quad in seen:
				seen[quad] = true
				quad.material = _count_material(was)
				swapped.append([quad, was, false])
		elif c is Light3D and (c as Light3D).visible:
			(c as Light3D).visible = false
			lights.append(c)
	for thing in _things:
		thing.visible = false
	_env.background_color = Color.BLACK
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_env.background_color = _sky
	for thing in _things:
		thing.visible = true
	for l in lights:
		l.visible = true
	for s: Array in swapped:
		if s[2]:
			(s[0] as CPUParticles3D).material_override = s[1]
		else:
			(s[0] as QuadMesh).material = s[1]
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
