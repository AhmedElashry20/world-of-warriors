extends SceneTree
## A smoke grenade's cloud (SmokeCloud) in a plain scene, with man-high posts behind it, beside it
## and in it, to see what it hides and what it costs to draw:
##   godot --path . --resolution 1280x720 --script res://tools/smoke_cloud_shot.gd -- <out_dir> [name] [radius=3.2] [spread=2.5] [life=25] [at=x,z] [dark=0..1] [walk] [nonear] [near=<clear>,<thick>] [puffs]
## cloud_<name>_out_<moment>.png from 16 m (moments: 1 s spreading, 5 s standing, life - 2 s
## thinning), cloud_<name>_side_5.png from its other side, cloud_<name>_in_5.png from inside it.
## Prints how many puffs it is and how wide, for each post how much of it still shows through the
## smoke at 5 s (0 hidden .. 1 plain: how far its place in the picture is from the same picture
## taken without the posts, of how far a plain post would be), and what a frame costs from
## outside and from inside (a software renderer's milliseconds here: a measure of the screen
## filled, not of a phone's speed).
## `at`: where on the ground it goes off (its puffs are placed by its place: another place,
## another cloud). `dark`: the scene's darkness given to the cloud (its night tone; the posts'
## measure means little then: this scene stays day, and smoke as dark as the posts hides them by
## its colour).
## `walk`: also the way out of the cloud on foot, from its middle to 4.5 m, in steps of 5 cm,
## looking ahead, once through a low puff's middle and once between two: how much of the view
## the smoke veils at each step (0 clear .. 1 nothing seen: the smoke alone pictured on black and
## on white, the mean over a grid of the screen) and the largest change in one step (a puff gone
## at once as the eye passes it), with pictures at a few steps (cloud_<name>_walk_<cm>.png).
## `nonear`: without the puffs' thinning near the eye; `near=<clear>,<thick>`: with these
## distances for it in place of the cloud's own. `puffs`: with `walk`, also where each puff
## stands on the way and the veil at every step.

const POST := Color("3c4a2f")
const GROUND := Color("b59f78")
const SKY := Color("7f93a8")

var _env: Environment
## The ground and the posts: hidden while the smoke alone is pictured.
var _things: Array[Node3D] = []
var _each_step := false
## [x, z, height, name]: behind the cloud across its width, a crouched one, and one in it.
const POSTS := [[0.0, -2.2, 1.8, "behind the middle"], [-1.6, -2.0, 1.8, "behind, 1.6 m left"], [1.6, -2.0, 1.8, "behind, 1.6 m right"],
	[-2.6, -1.2, 1.8, "behind, 2.6 m left"], [2.6, -1.2, 1.8, "behind, 2.6 m right"], [0.9, -2.2, 1.0, "crouched behind"],
	[-0.7, 0.8, 1.8, "inside"], [-3.4, -1.0, 1.8, "at its edge (3.4 m left)"], [-5.2, -1.0, 1.8, "beside it (5.2 m left, outside)"]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var name := "now"
	var radius := 3.2
	var spread := 2.5
	var life := 25.0
	var at := Vector3.ZERO
	var dark := 0.0
	var walk := false
	var nonear := false
	var near := PackedFloat64Array()
	for a in args.slice(1):
		if a.begins_with("radius="):
			radius = float(a.trim_prefix("radius="))
		elif a.begins_with("spread="):
			spread = float(a.trim_prefix("spread="))
		elif a.begins_with("life="):
			life = float(a.trim_prefix("life="))
		elif a.begins_with("at="):
			var v := a.trim_prefix("at=").split_floats(",")
			at = Vector3(v[0], 0.0, v[1])
		elif a.begins_with("dark="):
			dark = float(a.trim_prefix("dark="))
		elif a == "walk":
			walk = true
		elif a == "nonear":
			nonear = true
		elif a == "puffs":
			_each_step = true
		elif a.begins_with("near="):
			near = a.trim_prefix("near=").split_floats(",")
		else:
			name = a
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = SKY
	_env = env.environment
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = GROUND
	ground.material_override = ground_mat
	world.add_child(ground)
	_things.append(ground)
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = POST
	post_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var posts: Array[MeshInstance3D] = []
	for p: Array in POSTS:
		var post := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.5, p[2], 0.3)
		post.mesh = box
		post.material_override = post_mat
		post.position = at + Vector3(p[0], float(p[2]) * 0.5, p[1])
		world.add_child(post)
		posts.append(post)
		_things.append(post)
	var cam := Camera3D.new()
	cam.fov = 60
	world.add_child(cam)
	cam.current = true
	var outside := func() -> void:
		cam.position = at + Vector3(0, 1.7, 16)
		cam.look_at(at + Vector3(0, 1.6, 0))
	outside.call()
	if walk:
		# The walk takes longer than a cloud lasts: one that stands, and no picture of it thinning.
		life = 600.0
	# (The darkness by name: a cloud script from before it took one can still be pictured.)
	var cloud: Node3D = SmokeCloud.spawn(world, at, radius, spread, life) if dark == 0.0 else (load("res://scenes/range/smoke_cloud.gd") as GDScript).call("spawn", world, at, radius, spread, life, dark)
	var puffs := cloud.find_children("*", "MeshInstance3D", true, false)
	var puff_mat := (puffs[0] as MeshInstance3D).get_active_material(0) as BaseMaterial3D
	if nonear:
		puff_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	elif near.size() == 2:
		puff_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		puff_mat.distance_fade_min_distance = near[0]
		puff_mat.distance_fade_max_distance = near[1]
	# By the clock since the cloud was let out (the side and inside pictures and the frames
	# counted for the cost take seconds of their own).
	var born := Time.get_ticks_msec()
	var moments := [1.0, 5.0] if walk else [1.0, 5.0, life - 2.0]
	for m: float in moments:
		while (Time.get_ticks_msec() - born) / 1000.0 < m:
			await process_frame
		await _shot(out.path_join("cloud_%s_out_%s.png" % [name, String.num(m, 0)]))
		if m != 5.0:
			continue
		# What still shows of each post through the smoke: how far the picture at its place is
		# from the same picture without the posts, of how far a plain post would be from it.
		var img := root.get_texture().get_image()
		for post in posts:
			post.visible = false
		await _settle()
		var bare := root.get_texture().get_image()
		for post in posts:
			post.visible = true
		var scale := Vector2(img.get_size()) / root.get_visible_rect().size
		var line := "CLOUD %s posts:" % name
		for i in posts.size():
			var shown := 0.0
			var n := 0
			# Up the post (its knee, its middle, its chest) and across it.
			for h: float in [0.25, 0.5, 0.8]:
				for side: float in [-0.15, 0.0, 0.15]:
					var p3 := posts[i].position + Vector3(side, (h - 0.5) * float(POSTS[i][2]), 0.0)
					var px := Vector2i((cam.unproject_position(p3) * scale).clamp(Vector2.ZERO, Vector2(img.get_size()) - Vector2.ONE))
					var plain := _apart(POST, bare.get_pixelv(px))
					shown += clampf(_apart(img.get_pixelv(px), bare.get_pixelv(px)) / maxf(plain, 0.001), 0.0, 1.0)
					n += 1
			line += "  %s %.2f" % [POSTS[i][3], shown / n]
		print(line)
		# Its width as drawn: the puffs' places and sizes (their quads' size by their nodes' scale,
		# if their material keeps it; the quad's own size if it does not).
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		var kept := false
		var widest := 0.0
		for mi: MeshInstance3D in puffs:
			var mat := mi.get_active_material(0) as BaseMaterial3D
			kept = mat != null and mat.billboard_keep_scale
			var size := mi.mesh.get_aabb().size.x * (mi.scale.x if kept else 1.0)
			widest = maxf(widest, size)
			lo = lo.min(mi.position - Vector3.ONE * size * 0.5)
			hi = hi.max(mi.position + Vector3.ONE * size * 0.5)
		print("CLOUD %s: %d puffs, size kept %s, the widest %.1f m; drawn from %.1f to %.1f m across, up to %.1f m high (its sight radius %.1f m about 1.2 m up)" % [
			name, puffs.size(), kept, widest, lo.x, hi.x, hi.y, radius])
		print("CLOUD %s cost: %.1f ms a frame from 16 m, the screen filled %.2f times over by its puffs" % [name, await _frame_ms(), _screens_filled(cam, puffs)])
		cam.position = at + Vector3(16, 1.7, 0)
		cam.look_at(at + Vector3(0, 1.6, 0))
		await _shot(out.path_join("cloud_%s_side_5.png" % name))
		cam.position = at + Vector3(0.0, 1.6, 0.6)
		cam.look_at(at + Vector3(0.0, 1.5, -8.0))
		await _shot(out.path_join("cloud_%s_in_5.png" % name))
		print("CLOUD %s cost: %.1f ms a frame from inside it, the screen filled %.2f times over by its puffs" % [name, await _frame_ms(), _screens_filled(cam, puffs)])
		if walk:
			# Out through a low puff's middle (the second puff is one of the low ones), and
			# between it and the next.
			var first := (puffs[1] as MeshInstance3D).position
			var through := Vector3(first.x, 0.0, first.z).normalized() if Vector2(first.x, first.z).length() > 0.1 else Vector3.RIGHT
			await _walk_out(cam, cloud, at, through, out, name, "through a low puff")
			await _walk_out(cam, cloud, at, through.rotated(Vector3.UP, deg_to_rad(36.0)), "", name, "between two")
		outside.call()
	quit()


## How far apart two colours are (0 the same .. about 1.7 black from white).
func _apart(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _settle() -> void:
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw


## The way out of the cloud on foot along `way`, the eye 1.6 m up looking ahead: at each step of
## 5 cm how much the smoke veils the view (0 clear .. 1 nothing seen), printed every 25 cm, and
## the largest change in one step. Pictures at a few steps if `out` is given.
func _walk_out(cam: Camera3D, cloud: Node3D, at: Vector3, way: Vector3, out: String, name: String, what: String) -> void:
	var veil: Array[float] = []
	if _each_step:
		# Where each puff's sheet stands on this way: how far along it, how far aside, how high.
		var line := ""
		for mi: MeshInstance3D in cloud.get_children():
			line += "  %.2f/%.2f/%.1f(%.1f)" % [mi.position.dot(way), mi.position.dot(way.cross(Vector3.UP)), mi.position.y, mi.scale.x]
		print("CLOUD %s walk out %s: puffs along/aside/high(size):%s" % [name, what, line])
	for step in 91:
		var d := step * 0.05
		cam.position = at + way * d + Vector3.UP * 1.6
		cam.look_at(cam.position + way)
		if out != "" and step in [0, 20, 40, 44, 48, 52, 60]:
			await _settle()
			root.get_texture().get_image().save_png(out.path_join("cloud_%s_walk_%03d.png" % [name, roundi(d * 100.0)]))
		# The smoke alone, on black and on white: where the two pictures are alike it lets
		# nothing through.
		for thing in _things:
			thing.visible = false
		_env.background_color = Color.BLACK
		await process_frame
		await RenderingServer.frame_post_draw
		var on_black := root.get_texture().get_image()
		_env.background_color = Color.WHITE
		await process_frame
		await RenderingServer.frame_post_draw
		var on_white := root.get_texture().get_image()
		_env.background_color = SKY
		for thing in _things:
			thing.visible = true
		var sum := 0.0
		for gy in 5:
			for gx in 9:
				var px := Vector2i(int((gx + 0.5) * on_black.get_width() / 9.0), int((gy + 0.5) * on_black.get_height() / 5.0))
				sum += 1.0 - clampf(on_white.get_pixelv(px).r - on_black.get_pixelv(px).r, 0.0, 1.0)
		veil.append(sum / 45.0)
	var jump := 0.0
	var jump_at := 0.0
	var line := ""
	for step in veil.size():
		if step % 5 == 0:
			line += " %.2f" % veil[step]
		if step > 0 and absf(veil[step] - veil[step - 1]) > jump:
			jump = absf(veil[step] - veil[step - 1])
			jump_at = step * 0.05
	print("CLOUD %s walk out %s: the veil every 25 cm from the middle to 4.5 m:%s" % [name, what, line])
	print("CLOUD %s walk out %s: the largest change in one step of 5 cm: %.2f, at %.2f m" % [name, what, jump, jump_at])
	if _each_step:
		var all := ""
		for step in veil.size():
			all += " %.2f" % veil[step]
		print("CLOUD %s walk out %s: every step:%s" % [name, what, all])


func _shot(path: String) -> void:
	await _settle()
	root.get_texture().get_image().save_png(path)


## The mean of 30 frames' time (ms), after a few to settle.
func _frame_ms() -> float:
	for i in 4:
		await process_frame
	var from := Time.get_ticks_usec()
	for i in 30:
		await process_frame
	return (Time.get_ticks_usec() - from) / 30000.0


## How many times over the puffs' sheets cover the screen from `cam` (each one's square on the
## screen, cut to the screen, summed: what a graphics card fills and blends each frame).
func _screens_filled(cam: Camera3D, puffs: Array) -> float:
	var screen := root.get_visible_rect().size
	var total := 0.0
	for mi: MeshInstance3D in puffs:
		var mat := mi.get_active_material(0) as BaseMaterial3D
		var size := mi.mesh.get_aabb().size.x * (mi.global_basis.get_scale().x if mat != null and mat.billboard_keep_scale else 1.0)
		var c := mi.global_position
		var depth := -(cam.global_transform.affine_inverse() * c).z
		if depth < cam.near + 0.05:
			# Behind the eye, or at it: a sheet turned to the eye is drawn only ahead of it.
			continue
		var half := cam.global_basis.x * size * 0.5
		var up := cam.global_basis.y * size * 0.5
		var lo := Vector2(INF, INF)
		var hi := -lo
		for corner: Vector3 in [c - half - up, c + half - up, c - half + up, c + half + up]:
			var p := cam.unproject_position(corner)
			lo = lo.min(p)
			hi = hi.max(p)
		var cut := Rect2(lo, hi - lo).intersection(Rect2(Vector2.ZERO, screen))
		total += cut.get_area() / (screen.x * screen.y)
	return total
