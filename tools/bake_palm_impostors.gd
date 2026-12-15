extends SceneTree
## Bakes the far palms' pictures (PalmImpostor): each street date palm (date_palm_01, _02) drawn
## from FRAMES sides round it, a quarter turn of the eye's height off level, and once from straight
## above, into one atlas (FRAMES + 1 columns, one row a model), lit only by an even white light so
## the game lights it as it does the palm. The empty pixels round each frond take the colour of the
## nearest leaf, so its far, smaller copies (mipmaps) keep no dark rim. Writes PalmImpostor.ATLAS and
## prints each model's frame size (PalmImpostor.SIZES). Needs a screen to draw on:
##   xvfb-run -a godot --path . -s res://tools/bake_palm_impostors.gd
## (The owner's video, Dec 15: a far tree as its picture, GTA 6's way.)

const FRAMES := 8
const PX := 256
const MODELS := ["date_palm_01", "date_palm_02"]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(PX, PX)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var atlas := Image.create(PX * (FRAMES + 1), PX * MODELS.size(), false, Image.FORMAT_RGBA8)
	var sizes: Array = []
	for row in MODELS.size():
		var mesh: Mesh = MapKit.mesh(MODELS[row])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		vp.add_child(mi)
		var ab := mesh.get_aabb()
		var reach := 0.0
		for c in 8:
			var p := ab.get_endpoint(c)
			reach = maxf(reach, Vector2(p.x, p.z).length())
		var side := maxf(ab.end.y, reach * 2.0) * 1.02
		sizes.append([snappedf(side, 0.01), snappedf(reach * 2.04, 0.01), snappedf(ab.end.y, 0.01)])
		for f in FRAMES + 1:
			if f < FRAMES:
				var yaw := TAU * f / FRAMES
				var dir := Vector3(sin(yaw), 0.0, cos(yaw))
				cam.size = side
				cam.position = Vector3(0.0, side * 0.5, 0.0) + dir * 40.0
				cam.look_at(Vector3(0.0, side * 0.5, 0.0))
			else:
				cam.size = reach * 2.04
				cam.position = Vector3(0.0, ab.end.y + 40.0, 0.0)
				cam.look_at(Vector3(0.0, 0.0, 0.0), Vector3.FORWARD)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			atlas.blit_rect(img, Rect2i(0, 0, PX, PX), Vector2i(f * PX, row * PX))
		mi.queue_free()
	_bleed(atlas, 8)
	atlas.save_png(ProjectSettings.globalize_path(PalmImpostor.ATLAS))
	print("PALM IMPOSTORS ", PalmImpostor.ATLAS, " sizes [side, top across, height] ", sizes)
	quit()


## Each see-through pixel takes the mean colour of its seen neighbours, `passes` pixels out
## (its alpha stays 0).
static func _bleed(img: Image, passes: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var seen := PackedByteArray()
	seen.resize(w * h)
	for y in h:
		for x in w:
			seen[y * w + x] = 1 if img.get_pixel(x, y).a > 0.3 else 0
	for p in passes:
		var add: Array = []
		for y in h:
			for x in w:
				if seen[y * w + x] == 1:
					continue
				var sum := Color(0, 0, 0, 0)
				var n := 0
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and seen[q.y * w + q.x] == 1:
						sum += img.get_pixel(q.x, q.y)
						n += 1
				if n > 0:
					add.append([x, y, Color(sum.r / n, sum.g / n, sum.b / n, 0.0)])
		for a: Array in add:
			img.set_pixel(a[0], a[1], a[2])
			seen[int(a[1]) * w + int(a[0])] = 1
