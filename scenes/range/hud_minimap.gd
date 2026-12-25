class_name HudMinimap
extends Control
## A square map in the corner, turned so the view points up. The map image is made from the
## world itself, by rays straight down over the map (rows nearest the player first, a few
## milliseconds' worth a frame, so it costs no hitch), or, for a map that can give its heights
## from its data (a city district: minimap_heights), on a worker thread: open ground, low things,
## and roofs lighter by height, with dark outlines where heights jump (walls). On it: the player's arrow in the middle, teammates (blue), enemies who just fired
## (red, for a moment, as gunfire gives a position away), and live grenades.

const SIZE := 190.0
## Metres from the middle to the edge of the square.
const RANGE := 55.0
## Metres per image pixel, and the half-size of the area imaged.
const PX := 0.6
const EXTENT := 135.0
## The area imaged (its north-west corner) and the pixel size (metres), set when the map is first
## seen.
var _corner := Vector2(-EXTENT, -EXTENT)
var _px := PX
## Time spent imaging per frame (msec), and how often the texture is refreshed meanwhile.
const BUDGET_MS := 3
const REFRESH_MS := 250
## Gunfire shows an enemy on the map this long (msec).
const SHOT_SHOWN := 2500
## How long a falcon's report shows an enemy (msec; range.gd keeps the same).
const FALCON_SHOWN := 1600
const FRIEND := Color("5aa0d8")
const ENEMY := Color("d0614b")
## Squad mates (Squads), apart from the rest of the team.
const SQUAD := Color("e8b84a")

var session: Node
## How lost the player is (SkyNav.lost, set by the HUD). Lost, the map keeps the streets round the
## last place he was sure of, north up, with no arrow: his place and his heading are his to find.
var lost := 0.0
var _fix := Vector3.INF
var _img: Image
var _tex: ImageTexture
var _heights := PackedFloat32Array()
## Rows still to image, nearest the player first; which rows are done.
var _todo := PackedInt32Array()
var _done := PackedByteArray()
var _refreshed := 0
## The worker-thread task making a district's image (-1: none), and the image it made.
var _task := -1
var _made: Image
var _side := 0
var _for_map: Node
## The image is the owner's match map (OpenStreetMap): its credit is shown on the whole map.
var _osm := false
## The credit its licence asks for, as the owner's README gives it (not translated).
const OSM_CREDIT := "Map data © OpenStreetMap contributors"
## The whole map, big on the right half of the screen, north up (the map button, or M): where the
## player and the teammates are, gunfire heard, the circle, the flags.
var full := false
## The whole map's zoom (1: all of it in the square, up to MAP_ZOOM_MAX) and how far it is moved
## (in the map image's pixels from its middle): pinched and dragged on the phone, the wheel and a
## drag on a computer. Back to 1 each time it is opened.
const MAP_ZOOM_MAX := 5.0
var map_zoom := 1.0
var map_pan := Vector2.ZERO
## The whole map's last drawing transform (image pixels to this control), for a tap's world point.
var _full_xf := Transform2D.IDENTITY
## The map as seen from straight above (the owner, Dec 12: "شكل الخريطه تكون نفس الواقع"): once the
## district is built, an orthographic camera high over it renders the real streets, roofs, palms
## and cars into the image (0: to do, 1: rendering, 2: done), then the buildings' shadows are laid
## over it from their heights on a worker.
var _aerial := 0
var _shaded := false
## The district's map data comes from OpenStreetMap (its credit stays on the whole map).
var _credit := false
## The streets (CityMap.minimap_roads) in image pixels: [points, width in metres].
var _roads: Array = []
const WAYPOINT := Color(0.36, 0.9, 0.56)
## Mouse: where the left button went down on the open map, and whether it has dragged since.
var _mouse_down := Vector2.INF
var _mouse_moved := false


## Loot drawn on the map round the player in a battle: within this many metres, in this colour.
const LOOT_SHOWN := 70.0
const LOOT_DOT := Color(1.0, 0.82, 0.35, 0.95)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	position = Vector2(20, 46)
	size = Vector2(SIZE, SIZE)


## Image pixel for a world point (x east, y south: north is up), for an image whose north-west
## corner is at `corner`.
static func to_pixel(world: Vector3, corner := Vector2(-EXTENT, -EXTENT), px := PX) -> Vector2:
	return Vector2((world.x - corner.x) / px, (world.z - corner.y) / px)


## Colour of the map at a spot whose highest surface is `h` metres up (or none: -INF).
## Zooms the whole map by `ratio` about `at` (a point in this control), the point under it kept in
## place; then keeps the map covering the square.
func zoom_map(ratio: float, at: Vector2) -> void:
	if _tex == null:
		return
	var tex_size := Vector2(_tex.get_width(), _tex.get_height())
	var before := size.x / tex_size.x * map_zoom
	var under := tex_size * 0.5 + map_pan + (at - size * 0.5) / before
	map_zoom = clampf(map_zoom * ratio, 1.0, MAP_ZOOM_MAX)
	var after := size.x / tex_size.x * map_zoom
	map_pan = under - tex_size * 0.5 - (at - size * 0.5) / after
	_keep_map_in()


## Moves the whole map by `relative` screen pixels (a finger dragging it).
func drag_map(relative: Vector2) -> void:
	if _tex == null:
		return
	map_pan -= relative / (size.x / float(_tex.get_width()) * map_zoom)
	_keep_map_in()


func _keep_map_in() -> void:
	var tex_size := Vector2(_tex.get_width(), _tex.get_height())
	var room := tex_size * 0.5 * (1.0 - 1.0 / map_zoom)
	map_pan = map_pan.clamp(-room, room)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not full or not visible:
		return
	# (A computer's mouse only: on the phone the touch controls pass the taps, drags and pinches
	# on, and the made-up mouse click set a marker and took it off again in the same tap.)
	if HudMapFrame.is_touch_mouse(event, session):
		return
	# A computer: the wheel zooms where the pointer is, the left button drags.
	if event is InputEventMouseButton and event.pressed and get_global_rect().has_point(event.position):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_map(1.15, event.position - global_position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_map(1.0 / 1.15, event.position - global_position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = event.position
			_mouse_moved = false
	elif event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _mouse_down != Vector2.INF:
		if not _mouse_moved:
			tap_map(event.position - global_position)
		_mouse_down = Vector2.INF
	elif event is InputEventMouseMotion and _mouse_down != Vector2.INF and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if _mouse_moved or event.position.distance_to(_mouse_down) > 8.0:
			_mouse_moved = true
			drag_map(event.relative)


## A tap on the open map at `at` (a point in this control): the marker set there, or taken off
## when the tap lands on it.
func tap_map(at: Vector2) -> void:
	if not full or _tex == null or session == null or not Rect2(Vector2.ZERO, size).has_point(at):
		return
	var now: Vector3 = session.get("waypoint") if session.get("waypoint") != null else Vector3.INF
	if now != Vector3.INF and (_full_xf * to_pixel(now, _corner, _px)).distance_to(at) < 26.0:
		session.set("waypoint", Vector3.INF)
	else:
		var px := _full_xf.affine_inverse() * at
		session.set("waypoint", Vector3(_corner.x + px.x * _px, 0.0, _corner.y + px.y * _px))
	var gs := get_tree().root.get_node_or_null("GameState")
	if gs and gs.has_method("ui_sound"):
		gs.ui_sound("click")
	queue_redraw()


## A map pin: a disc on a point, its tip at `tip`.
## The whole map's grid (as PUBG's): a faint line every 100 m (200 m when it is far out), lettered
## along the top and numbered down the side, and a scale bar at the foot.
func _draw_grid(xf: Transform2D, per_m: float) -> void:
	var step := 100.0 if per_m * 100.0 >= 70.0 else 200.0
	var inv := xf.affine_inverse()
	var tl := _world_of(inv * Vector2.ZERO)
	var br := _world_of(inv * size)
	var font := UITheme.font(true)
	# (Dark lines: the map from above is pale sand and roofs.)
	var line := Color(0.12, 0.1, 0.08, 0.3)
	var ink := Color(1, 1, 1, 0.92)
	var halo := Color(0, 0, 0, 0.75)
	var k0 := floori(minf(tl.x, br.x) / step)
	var k1 := ceili(maxf(tl.x, br.x) / step)
	for k in range(k0, k1 + 1):
		var x := (xf * to_pixel(Vector3(k * step, 0, 0), _corner, _px)).x
		if x > 0.0 and x < size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), line, 1.0)
		var lx := (xf * to_pixel(Vector3((k + 0.5) * step, 0, 0), _corner, _px)).x
		if lx > 10.0 and lx < size.x - 10.0:
			var letter := String.chr(65 + posmod(k - floori(_corner.x / step), 26))
			draw_string_outline(font, Vector2(lx - 4.0, 18.0), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, halo)
			draw_string(font, Vector2(lx - 4.0, 18.0), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	k0 = floori(minf(tl.y, br.y) / step)
	k1 = ceili(maxf(tl.y, br.y) / step)
	for k in range(k0, k1 + 1):
		var y := (xf * to_pixel(Vector3(0, 0, k * step), _corner, _px)).y
		if y > 0.0 and y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), line, 1.0)
		var ly := (xf * to_pixel(Vector3(0, 0, (k + 0.5) * step), _corner, _px)).y
		if ly > 24.0 and ly < size.y - 10.0:
			var row_n := str(posmod(k - floori(_corner.y / step), 99) + 1)
			draw_string_outline(font, Vector2(6.0, ly + 5.0), row_n, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, halo)
			draw_string(font, Vector2(6.0, ly + 5.0), row_n, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
	# The scale: one grid step long, at the bottom right.
	var bar := step * per_m
	var b0 := Vector2(size.x - 14.0 - bar, size.y - 14.0)
	draw_line(b0, b0 + Vector2(bar, 0), Color(0, 0, 0, 0.6), 4.0)
	draw_line(b0, b0 + Vector2(bar, 0), Color(1, 1, 1, 0.9), 2.0)
	for e: float in [0.0, bar]:
		draw_line(b0 + Vector2(e, -5), b0 + Vector2(e, 0), Color(1, 1, 1, 0.9), 2.0)
	var txt := tr("hud.metres").replace("%d", Loc.num(roundi(step)))
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string_outline(font, b0 + Vector2(bar * 0.5 - tw * 0.5, -9.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, halo)
	draw_string(font, b0 + Vector2(bar * 0.5 - tw * 0.5, -9.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ink)


## The world point (x, z in metres) under an image pixel.
func _world_of(px: Vector2) -> Vector2:
	return _corner + px * _px


## The pin's picture (part 58): white body, dark rim and hole, its tip at PIN_TIP in a picture
## drawn for PIN_R; tinted, it is the polygon, outline and dot below in one sheet picture.
const PIN_FILE := "res://assets/ui/icons/map_pin.png"
const PIN_TIP := Vector2(23, 61)
const PIN_R := 20.0


## Where the pin's picture goes for a pin of radius `r` with its tip at `tip`.
static func pin_rect(tex: Texture2D, tip: Vector2, r: float) -> Rect2:
	var k := r / PIN_R
	return Rect2(tip - PIN_TIP * k, Vector2(tex.get_width(), tex.get_height()) * k)


static func draw_pin(ci: CanvasItem, tip: Vector2, r: float, col: Color) -> void:
	# (From the HUD's sheet, part 58: the polygon, its outline and the dot were three draw calls.)
	var pic := IconAtlas.icon(PIN_FILE)
	if pic:
		ci.draw_texture_rect(pic, pin_rect(pic, tip, r), false, col)
		return
	var c := tip - Vector2(0, r * 1.9)
	var body := PackedVector2Array([tip])
	for k in 25:
		var a := deg_to_rad(30.0 - k * 10.0)
		body.append(c + Vector2(cos(a), sin(a)) * r)
	var outline := body.duplicate()
	outline.append(tip)
	ci.draw_colored_polygon(body, col)
	ci.draw_polyline(outline, Color(0, 0, 0, 0.75), 1.6, true)
	ci.draw_circle(c, r * 0.38, Color(0.05, 0.08, 0.06, 0.9))


static func shade(h: float) -> Color:
	if h < 0.45:
		return Color(0.6, 0.5, 0.37)
	if h < 2.6:
		return Color(0.47, 0.39, 0.3)
	return Color(0.78, 0.68, 0.52).lerp(Color(0.92, 0.84, 0.7), clampf((h - 3.0) / 4.0, 0.0, 1.0))


func _process(_dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(_dt)
	FrameCost.add("minimap", frame_t0)


func _process_timed(_dt: float) -> void:
	var p: Node = session.local_player if session else null
	visible = p != null and p.alive
	if full:
		# The right half of the screen (as the owner asked for on the phone), so the stick on the
		# left still works with the map open.
		# (Under the bar of HudMapFrame: the quarter, the circle, close.)
		var area := get_parent_area_size()
		var top := HudMapFrame.BAR_H + HudMapFrame.GAP + 10.0
		var side := minf(area.y - top - 12.0, area.x * 0.5 - 16.0)
		size = Vector2(side, side)
		position = Vector2(area.x - side - 16.0, top + (area.y - top - 12.0 - side) * 0.5)
	else:
		size = Vector2(SIZE, SIZE)
		position.y = 46.0
		# On the start side of the screen (under the status line), across from the kill feed.
		position.x = get_parent_area_size().x - SIZE - 20.0 if is_layout_rtl() else 20.0
	var map: Node = session.get("map") if session else null
	if map and map != _for_map and p:
		_for_map = map
		_aerial = 0
		_shaded = false
		_credit = false
		_roads = []
		# A big map (a city district) gives the area a player can see from inside its fighting
		# area, imaged with coarser pixels, about 900 a side at most.
		var area := Rect2(-EXTENT, -EXTENT, EXTENT * 2.0, EXTENT * 2.0)
		if map.has_method("minimap_area"):
			area = map.call("minimap_area")
			# (A battle's first circle reaches past the fighting area's corners: whoever landed out
			# there, on open ground inside the circle, walked on a black map with no arrow on it.)
			if session.get("match_mode") == "op" and session.has_method("fight_area"):
				var fight: Rect2 = session.call("fight_area")
				var out := fight.size.length() * 0.5 + 20.0
				area = area.merge(Rect2(fight.get_center() - Vector2(out, out), Vector2(out, out) * 2.0))
		_corner = area.position
		_px = maxf(PX, area.size.x / 900.0)
		_side = int(area.size.x / _px)
		_img = Image.create(_side, _side, false, Image.FORMAT_RGB8)
		_img.fill(Color(0.6, 0.5, 0.37))
		_heights.resize(_side * _side)
		_heights.fill(-10.0)
		_done.resize(_side)
		_done.fill(0)
		# The player's row, then outwards both ways.
		var mine := clampi(int(to_pixel(p.global_position, _corner, _px).y), 0, _side - 1)
		_todo.clear()
		for i in range(_side * 2, -1, -1):
			var y := mine + (i + 1) / 2 * (1 if i % 2 == 1 else -1)
			if y >= 0 and y < _side:
				_todo.append(y)
		_tex = ImageTexture.create_from_image(_img)
		# A district images itself from its data off the main thread (by rays, a 600-pixel square
		# took about 45 s at 3 ms a frame, 10-15% of a frame all that time).
		if map.has_method("minimap_heights"):
			_todo.clear()
			# The owner's match map of the district, when there is one (its picture read here, on
			# the main thread; cut and scaled on the worker), else the heights.
			var mm: Array = map.call("match_map") if map.has_method("match_map") else []
			_osm = not mm.is_empty()
			_credit = true
			if mm.is_empty():
				_task = WorkerThreadPool.add_task(_make_from_data.bind(map, _corner, _px, _side), false, "minimap")
			else:
				_task = WorkerThreadPool.add_task(_make_from_picture.bind(mm, _corner, _px, _side), false, "minimap")
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		if _made:
			_img = _made
			_tex = ImageTexture.create_from_image(_img)
	if _img and not _todo.is_empty():
		_build_rows()
	if map and _aerial == 0 and _task < 0 and map.get("facades_pending") != true:
		_take_aerial(map)
	# The buildings' shadows over the picture from above: a district's heights from its data, the
	# town's from the rays once they are all cast.
	if _aerial == 2 and not _shaded and _task < 0 and (map.has_method("minimap_heights") or _todo.is_empty()):
		_shaded = true
		var hs := PackedFloat32Array() if map.has_method("minimap_heights") else _heights.duplicate()
		_task = WorkerThreadPool.add_task(_shade.bind(_img.duplicate(), hs, map if hs.is_empty() else null, _corner, _px, _side, _sun_step(map)), false, "minimap shadows")
	queue_redraw()


## Renders the map from straight above (see _aerial) into the image, then the streets' lines.
func _take_aerial(map: Node) -> void:
	_aerial = 1
	await get_tree().create_timer(1.0).timeout
	if map != _for_map or not is_instance_valid(map) or not session:
		_aerial = 0
		return
	var res := clampi(_side, 256, 1024)
	var vp := SubViewport.new()
	vp.size = Vector2i(res, res)
	vp.world_3d = (session as Node3D).get_world_3d()
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.size = _side * _px
	var mid := _corner + Vector2.ONE * (_side * _px * 0.5)
	# High over the tallest tower, looking straight down: north (-z) up, east (+x) right.
	cam.position = Vector3(mid.x, 420.0, mid.y)
	cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	cam.near = 1.0
	cam.far = 520.0
	# The world's light and colour without the haze (from 420 m up it would cover everything).
	var env_src: Environment = vp.world_3d.environment if vp.world_3d.environment else vp.world_3d.fallback_environment
	if env_src:
		var env: Environment = env_src.duplicate()
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.ssr_enabled = false
		env.glow_enabled = false
		if map.get("night") == true:
			env.tonemap_exposure *= 2.4
		cam.environment = env
	vp.add_child(cam)
	add_child(vp)
	cam.make_current()
	# Every building in full (no far proxies) for this one picture.
	var was := -1.0
	if map.has_method("set_view") and map.get("detail_distance") != null:
		was = float(map.get("detail_distance"))
		map.call("set_view", 0.0, true)
	# Smoke, dust and sparks are left out (from above a fire's column lies across whole streets).
	var hid: Array[Node3D] = []
	for n in (session as Node).find_children("*", "GeometryInstance3D", true, false):
		if (n is GPUParticles3D or n is CPUParticles3D) and (n as Node3D).visible:
			(n as Node3D).visible = false
			hid.append(n)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for n in hid:
		if is_instance_valid(n):
			n.visible = true
	var img := vp.get_texture().get_image()
	if was >= 0.0 and is_instance_valid(map):
		map.call("set_view", was)
	vp.queue_free()
	if map != _for_map or img == null or img.is_empty():
		_aerial = 0
		return
	img.convert(Image.FORMAT_RGB8)
	if img.get_width() != _side:
		img.resize(_side, _side, Image.INTERPOLATE_CUBIC)
	# A touch of contrast and warmth: a photo from a plane, not a flat render.
	img.adjust_bcs(0.98, 1.14, 1.06)
	_img = img
	_tex = ImageTexture.create_from_image(_img)
	# The names on the owner's match map are gone: the minimap turns with the view again.
	_osm = false
	_aerial = 2
	if map.has_method("minimap_roads"):
		_roads = []
		for r: Array in map.call("minimap_roads"):
			var pts := PackedVector2Array()
			var box := Rect2((r[0][0] - _corner) / _px, Vector2.ZERO)
			for q: Vector2 in r[0]:
				pts.append((q - _corner) / _px)
				box = box.expand(pts[pts.size() - 1])
			_roads.append([pts, float(r[1]), box.grow(float(r[1]) / _px + 2.0)])


## The step (image pixels, one of 8 ways) the buildings' shadows fall along, and how far the light
## drops for each step (metres): from the scene's sun, else the afternoon's.
func _sun_step(map: Node) -> Array:
	var dir := Vector3(-0.5, -0.7, -0.5)
	for n in (session as Node).find_children("*", "DirectionalLight3D", true, false):
		if (n as DirectionalLight3D).visible:
			dir = -(n as DirectionalLight3D).global_basis.z
			break
	var flat := Vector2(dir.x, dir.z)
	if flat.length() < 0.05:
		return [Vector2i(1, 1), 100.0]
	var step := Vector2i(roundi(flat.normalized().x), roundi(flat.normalized().y))
	var metres := Vector2(step).length() * _px
	var elev := atan2(-dir.y, flat.length())
	return [step, metres * tan(clampf(elev, 0.35, 1.3))]


## Worker thread: shadows laid over `img` from the heights `hs` (or the district `map`'s, read
## here): a pixel is in shadow when something on its sun side stands higher than the light reaching
## it. The shadow-casting height is carried along the sun's way, one pass.
func _shade(img: Image, hs: PackedFloat32Array, map: Node, corner: Vector2, px: float, side: int, sun: Array) -> void:
	if map != null:
		hs = map.call("minimap_heights", corner, px, side)
	if hs.size() != side * side:
		_made = null
		return
	var step: Vector2i = sun[0]
	var drop: float = sun[1]
	var reach := PackedFloat32Array()
	reach.resize(side * side)
	var data := img.get_data()
	var ys := range(side) if step.y >= 0 else range(side - 1, -1, -1)
	var xs := range(side) if step.x >= 0 else range(side - 1, -1, -1)
	for y: int in ys:
		for x: int in xs:
			var k := y * side + x
			var h := maxf(hs[k], 0.0)
			var sx := x - step.x
			var sy := y - step.y
			var lit := -1000.0
			if sx >= 0 and sx < side and sy >= 0 and sy < side:
				lit = reach[sy * side + sx] - drop
			reach[k] = maxf(h, lit)
			if lit > h + 0.3:
				data[k * 3] = int(data[k * 3] * 0.6)
				data[k * 3 + 1] = int(data[k * 3 + 1] * 0.62)
				data[k * 3 + 2] = int(data[k * 3 + 2] * 0.7)
	_made = Image.create_from_data(side, side, false, Image.FORMAT_RGB8, data)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Worker thread: the image of a district from its heights, with the wall outlines.
func _make_from_data(map: Node, corner: Vector2, px: float, side: int) -> void:
	var hs: PackedFloat32Array = map.call("minimap_heights", corner, px, side)
	var bytes := PackedByteArray()
	bytes.resize(side * side * 3)
	var dark := Color(0.24, 0.19, 0.14)
	for y in side:
		for x in side:
			var k := y * side + x
			var h := hs[k]
			var col := shade(h)
			if h > 1.0 and x < side - 1 and y < side - 1:
				var jump := maxf(absf(h - hs[k + 1]), absf(h - hs[k + side]))
				if jump > 1.0:
					col = dark
			bytes[k * 3] = col.r8
			bytes[k * 3 + 1] = col.g8
			bytes[k * 3 + 2] = col.b8
	_made = Image.create_from_data(side, side, false, Image.FORMAT_RGB8, bytes)


## Worker thread: the image of a district from the owner's match map (`mm`: CityMap.match_map),
## the part over the imaged area cut out and scaled to it; the ground colour where the picture does
## not reach.
func _make_from_picture(mm: Array, corner: Vector2, px: float, side: int) -> void:
	var pic: Image = mm[0]
	var in_pic: Rect2 = mm[1]
	var in_world: Rect2 = mm[2]
	var out := Image.create(side, side, false, Image.FORMAT_RGB8)
	out.fill(Color(0.6, 0.5, 0.37))
	# The imaged area in the picture's pixels, and the part of it the map covers.
	var scale := in_pic.size / in_world.size
	var want := Rect2(in_pic.position + (corner - in_world.position) * scale, Vector2(side, side) * px * scale)
	var have := want.intersection(in_pic)
	if have.size.x >= 1.0 and have.size.y >= 1.0:
		var part := pic.get_region(Rect2i(have.position.floor(), have.size.ceil()))
		part.convert(Image.FORMAT_RGB8)
		var to_size := (have.size / want.size * side).round()
		part.resize(maxi(int(to_size.x), 1), maxi(int(to_size.y), 1), Image.INTERPOLATE_CUBIC)
		var at := ((have.position - want.position) / want.size * side).round()
		out.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(at))
	_made = out


func _build_rows() -> void:
	var space: PhysicsDirectSpaceState3D = (session as Node3D).get_world_3d().direct_space_state
	var start := Time.get_ticks_msec()
	var q := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
	while not _todo.is_empty() and Time.get_ticks_msec() - start < BUDGET_MS:
		var y := _todo[_todo.size() - 1]
		_todo.resize(_todo.size() - 1)
		var wz := _corner.y + (y + 0.5) * _px
		for x in _side:
			var wx := _corner.x + (x + 0.5) * _px
			q.from = Vector3(wx, 400.0, wz)
			q.to = Vector3(wx, -10.0, wz)
			var hit := space.intersect_ray(q)
			var h: float = (hit["position"] as Vector3).y if not hit.is_empty() else -10.0
			_heights[y * _side + x] = h
			if _aerial < 2:
				_img.set_pixel(x, y, shade(h))
		_done[y] = 1
		if _aerial < 2:
			_outline_row(y)
			if y > 0:
				_outline_row(y - 1)
	var now := Time.get_ticks_msec()
	if _aerial < 2 and (_todo.is_empty() or now - _refreshed > REFRESH_MS):
		_refreshed = now
		_tex.update(_img)


## Dark lines where the height jumps by more than a metre: walls seen from above. Row `y` against
## its east neighbours, and against the row south of it once that is done too.
func _outline_row(y: int) -> void:
	if not _done[y]:
		return
	var below := y + 1 < _side and _done[y + 1]
	for x in range(0, _side - 1):
		var h := _heights[y * _side + x]
		if h <= 1.0:
			continue
		var jump := absf(h - _heights[y * _side + x + 1])
		if below:
			jump = maxf(jump, absf(h - _heights[(y + 1) * _side + x]))
		if jump > 1.0:
			_img.set_pixel(x, y, Color(0.24, 0.19, 0.14))


var _icons := {}


func _map_icon(name: String) -> Texture2D:
	if not _icons.has(name):
		var path := "res://assets/ui/icons/%s.png" % name
		# (On the HUD's shared sheet, part 52: the map's icons and the weapon bar's batch together.)
		_icons[name] = IconAtlas.icon(path) if ResourceLoader.exists(path) else null
	return _icons[name]


func _draw() -> void:
	var p: Node3D = session.local_player
	if p == null or _tex == null or p.camera == null:
		return
	var h := deg_to_rad(HudCompass.heading(p.camera.global_basis))
	var scale_px := SIZE / (RANGE * 2.0) * _px
	var centre := Vector2(SIZE, SIZE) * 0.5
	var lost_now := lost >= 0.5
	if not lost_now or _fix == Vector3.INF:
		_fix = p.global_position
	var where := _fix if lost_now else p.global_position
	if lost_now:
		h = 0.0
	# North up (the arrow turns instead) when the image is the owner's match map: its names are
	# written on it and must stay upright, as on PUBG's map. Else the map turns with the view.
	var upright := full or _osm or lost_now
	var xf := Transform2D(0.0 if _osm or lost_now else -h, Vector2.ONE * scale_px, 0.0, centre) * Transform2D(0.0, -to_pixel(where, _corner, _px))
	if full:
		# The whole imaged area fills the square, north up; zoomed and moved by the player.
		var tex_size := Vector2(_tex.get_width(), _tex.get_height())
		scale_px = size.x / tex_size.x * map_zoom
		var focus := tex_size * 0.5 + map_pan
		xf = Transform2D(0.0, Vector2.ONE * scale_px, 0.0, size * 0.5 - focus * scale_px)
		centre = xf * to_pixel(where, _corner, _px)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.09, 0.08, 0.85))
	draw_set_transform_matrix(xf)
	draw_texture(_tex, Vector2.ZERO, Color(1, 1, 1, 0.97 if _aerial == 2 else 0.9))
	# The streets drawn over it (the owner: "تحديد الطرق"): a pale line along each, thicker for
	# the wide ones, the same width on screen whatever the zoom.
	# (On the whole map only: the minimap is redrawn every frame on the phone, and the picture from
	# above already shows the streets at that size.)
	if full and not _roads.is_empty():
		var seen := xf.affine_inverse() * Rect2(Vector2.ZERO, size)
		# Each street at its own width (as a map app over a photo), never thinner than 2.5 screen
		# pixels; the wide ones edged and with a gold middle line.
		var per_px := xf.get_scale().x
		for r: Array in _roads:
			if not (r[2] as Rect2).intersects(seen):
				continue
			var wide := float(r[1]) >= 10.0
			var w := maxf(float(r[1]) / _px * 0.8, 2.5 / per_px)
			if wide:
				draw_polyline(r[0], Color(0.12, 0.1, 0.08, 0.45), w + 2.0 / per_px, true)
			draw_polyline(r[0], Color(0.97, 0.94, 0.86, 0.62 if wide else 0.5), w, true)
			if wide:
				draw_polyline(r[0], Color(0.98, 0.78, 0.36, 0.8), 1.5 / per_px, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if full:
		_full_xf = xf
		_draw_grid(xf, scale_px / _px)
	if full and _credit:
		var font := UITheme.font()
		var fs := int(maxf(11.0, size.y / 60.0))
		var credit := tr("credit.osm_short")
		var at := Vector2(8.0, size.y - 8.0)
		draw_string(font, at + Vector2(1, 1), credit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.7))
		draw_string(font, at, credit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85))
	# The marks over the map wait in four lists and go down a kind at a time (part 52: a disc, a
	# picture and a word taking turns broke the batch for every player on the map): the discs, the
	# lines, the pictures, the words. `flush` draws them, at each layer that must cover them.
	var dots: Array[Callable] = []
	# A disc from the shared sheet, tinted (a picture, so all of them go in one draw call).
	var disc := IconAtlas.disc()
	var dot := func(at: Vector2, r: float, col: Color) -> Callable:
		if disc == null:
			return draw_circle.bind(at, r, col)
		return draw_texture_rect.bind(disc, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, col)
	var lines: Array[Callable] = []
	var pics: Array[Callable] = []
	var words: Array[Callable] = []
	var flush := func() -> void:
		for list: Array[Callable] in [dots, lines, pics, words]:
			for d: Callable in list:
				d.call()
			list.clear()
	# The owner's map icons (white on clear, tinted): `angle` turns one from pointing up.
	var icon := func(name: String, world: Vector3, px: float, col: Color, angle := 0.0) -> bool:
		var tex := _map_icon(name)
		var sp := xf * to_pixel(world, _corner, _px)
		if tex == null or not Rect2(Vector2.ZERO, size).grow(-3.0).has_point(sp):
			return tex != null
		if angle == 0.0:
			# (Upright: straight onto the screen, no turn that would break the batch.)
			pics.append(draw_texture_rect.bind(tex, Rect2(sp - Vector2(px, px) * 0.5 + Vector2(1, 1), Vector2(px, px)), false, Color(0, 0, 0, 0.55)))
			pics.append(draw_texture_rect.bind(tex, Rect2(sp - Vector2(px, px) * 0.5, Vector2(px, px)), false, col))
			return true
		var turned := func() -> void:
			draw_set_transform(sp, angle, Vector2.ONE)
			draw_texture_rect(tex, Rect2(Vector2(-px, -px) * 0.5 + Vector2(1, 1), Vector2(px, px)), false, Color(0, 0, 0, 0.55))
			draw_texture_rect(tex, Rect2(Vector2(-px, -px) * 0.5, Vector2(px, px)), false, col)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		pics.append(turned)
		return true
	var mark := func(world: Vector3, col: Color, r: float) -> void:
		var sp := xf * to_pixel(world, _corner, _px)
		if Rect2(Vector2.ZERO, size).grow(-3.0).has_point(sp):
			dots.append(dot.call(sp, r + 1.5, Color(0, 0, 0, 0.6)))
			dots.append(dot.call(sp, r, col))
	# A battle's loot near us: small gold dots (the owner, Dec 13, found no loot on his phone; on
	# landing the nearest things were often out of sight round a corner or in a house).
	if session.get("match_mode") == "op" and not p.get("in_plane") and session.has_method("loot_near"):
		var lr := 3.0 if full else 2.2
		for lp: Vector3 in session.loot_near(p.global_position, LOOT_SHOWN):
			var lsp := xf * to_pixel(lp, _corner, _px)
			if Rect2(Vector2.ZERO, size).grow(-3.0).has_point(lsp):
				dots.append(dot.call(lsp, lr + 1.0, Color(0, 0, 0, 0.5)))
				dots.append(dot.call(lsp, lr, LOOT_DOT))
	var tdm: TdmMatch = session.get("tdm")
	var me: int = session.my_id()
	var seen: Dictionary = session.get("shot_seen") if session.get("shot_seen") != null else {}
	var now := Time.get_ticks_msec()
	# A battle's squad: each teammate a disc in their slot's colour (the list at the top's), with
	# its number on the whole map (as PUBG's).
	var slots: Array = MatchHud.squad_order(tdm, me) if tdm and session.get("match_mode") == "op" else []
	for id in session.players:
		var o: NetPlayer = session.players[id]
		if o == p or not o.alive:
			continue
		var slot := slots.find(id)
		if slot > 0:
			var sp := xf * to_pixel(o.global_position, _corner, _px)
			if Rect2(Vector2.ZERO, size).grow(-3.0).has_point(sp):
				var sc: Color = MatchHud.SLOT_COLORS[slot % MatchHud.SLOT_COLORS.size()]
				if o.knocked:
					sc = Color(0.55, 0.55, 0.55)
				var sr := 8.0 if full else 5.0
				dots.append(dot.call(sp, sr + 1.5, Color(0, 0, 0, 0.7)))
				dots.append(dot.call(sp, sr, sc))
				if full:
					var nf := UITheme.font(true)
					var num := str(slot + 1)
					var nw := nf.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
					words.append(draw_string.bind(nf, sp + Vector2(-nw * 0.5, 4.5), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.08, 0.08, 0.08)))
				if o.knocked:
					lines.append(draw_line.bind(sp + Vector2(-3, 0), sp + Vector2(3, 0), Color(0.95, 0.2, 0.15), 2.0))
					lines.append(draw_line.bind(sp + Vector2(0, -3), sp + Vector2(0, 3), Color(0.95, 0.2, 0.15), 2.0))
			continue
		if tdm and tdm.team_of(id) == tdm.team_of(me) and tdm.team_of(me) >= 0:
			# A teammate (the downed one's own icon while knocked down, in amber).
			if o.knocked:
				if not icon.call("map_downed_ally", o.global_position, 22.0, Color(1.0, 0.65, 0.25)):
					mark.call(o.global_position, Color(1.0, 0.65, 0.25), 4.0)
			else:
				var col := SQUAD if session.has_method("is_squad_mate") and session.is_squad_mate(id) else FRIEND
				if not icon.call("map_ally", o.global_position, 20.0, col):
					mark.call(o.global_position, col, 4.0)
		elif now - int(seen.get(id, -100000)) < SHOT_SHOWN or (tdm and session.uav_up(tdm.team_of(me))):
			# (Firing gives a position away for a moment; a UAV shows every enemy.)
			if not icon.call("map_enemy", o.global_position, 20.0, ENEMY):
				mark.call(o.global_position, ENEMY, 4.0)
	# Our falcons: the ground each watches (FalconSim.SIGHT round its point), and the enemies it
	# saw there a moment ago, where it saw them.
	var birds: Dictionary = session.get("falcons") if session.get("falcons") != null else {}
	for fid: int in birds:
		var bird: FalconSim = birds[fid]
		if bird.owner_id == me or (tdm and bird.team >= 0 and bird.team == tdm.team_of(me)):
			var c := xf * to_pixel(bird.target, _corner, _px)
			var r := FalconSim.SIGHT * scale_px / _px
			draw_arc(c, r, 0.0, TAU, 48, Color(FRIEND, 0.75 if bird.circling() else 0.35), 1.5)
	var marks: Array = session.get("falcon_marks") if session.get("falcon_marks") != null else []
	for m: Array in marks:
		if now - int(m[1]) < FALCON_SHOWN:
			if not icon.call("map_enemy", m[0], 20.0, ENEMY):
				mark.call(m[0], ENEMY, 4.0)
	flush.call()
	# A haboob: its front on the map as it comes (a band of dust), and the map itself dimmed by the
	# dust where we stand.
	var hab: HaboobSim = session.get("haboob")
	if hab:
		var fr := hab.origin + hab.dir * hab.front(hab.t)
		var side := Vector2(-hab.dir.y, hab.dir.x)
		var me2 := Vector2(p.global_position.x, p.global_position.z)
		var foot := fr + side * side.dot(me2 - fr)
		var inner := Rect2(Vector2.ZERO, size).grow(-2.0)
		for k in 41:
			var w := foot + side * (k - 20) * RANGE * 0.12
			for depth: float in [0.0, -6.0, -12.0]:
				var sp := xf * to_pixel(Vector3(w.x + hab.dir.x * depth, 0.0, w.y + hab.dir.y * depth), _corner, _px)
				if inner.has_point(sp):
					draw_circle(sp, 2.6, Color(0.72, 0.5, 0.3, 0.8 + depth * 0.03))
		var d := hab.density_at(p.global_position, hab.t)
		if d > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.55, 0.4, 0.26, 0.75 * d))
	# The town that remembers: quarters turned against us in red, those at peace in green.
	var memory: DistrictMemory = session.get("districts")
	if memory:
		for key: Vector2i in memory.cells:
			var v: float = memory.cells[key]
			if v > DistrictMemory.WARY and v < DistrictMemory.FRIENDLY:
				continue
			var col := Color(0.85, 0.15, 0.1, clampf(-v / 100.0, 0.15, 1.0) * 0.4) if v <= DistrictMemory.WARY else Color(0.3, 0.75, 0.3, clampf(v / 100.0, 0.0, 1.0) * 0.3)
			var c0 := Vector3(key.x * DistrictMemory.CELL, 0.0, key.y * DistrictMemory.CELL)
			var quad := PackedVector2Array()
			for off: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				quad.append(xf * to_pixel(c0 + Vector3(off.x, 0.0, off.y) * DistrictMemory.CELL, _corner, _px))
			draw_colored_polygon(quad, col)
	# The caravan: its road (dotted, gold) and its camels; whoever raided it, hunted, in red with a
	# ring, where he was last seen.
	var cv: CaravanSim = session.get("caravan")
	if cv:
		var gold := Color(0.95, 0.75, 0.3)
		var inner2 := Rect2(Vector2.ZERO, size).grow(-2.0)
		for k in range(0, cv.route.size(), 2):
			var sp := xf * to_pixel(cv.route[k], _corner, _px)
			if inner2.has_point(sp):
				draw_circle(sp, 1.4, Color(gold, 0.6))
		for i in CaravanSim.CAMELS:
			var sp := xf * to_pixel(cv.camel(i)[0], _corner, _px)
			if inner2.has_point(sp):
				draw_circle(sp, 4.5 if i == 0 else 3.2, Color(0, 0, 0, 0.6))
				draw_circle(sp, 3.5 if i == 0 else 2.4, gold)
	var hm: Dictionary = session.get("hunted_marks") if session.get("hunted_marks") != null else {}
	for hid: int in hm:
		if now - int(hm[hid][1]) < 2500 and hid != me:
			var sp := xf * to_pixel(hm[hid][0], _corner, _px)
			if Rect2(Vector2.ZERO, size).grow(-3.0).has_point(sp):
				draw_arc(sp, 9.0, 0.0, TAU, 24, Color(1.0, 0.25, 0.2), 2.0)
				draw_circle(sp, 4.0, Color(1.0, 0.25, 0.2))
	# The cars (PUBG's map shows them).
	if session.get("vehicles") != null:
		for vid: int in session.vehicles:
			icon.call("map_vehicle", (session.vehicles[vid] as Node3D).global_position, 20.0, Color(0.95, 0.95, 0.9))
	flush.call()
	# A combat operation's circle: the safe one now, and the next one it will close to.
	var z: ShrinkingZone = session.get("zone")
	if z:
		var per_m := scale_px / _px
		var zc := xf * to_pixel(Vector3(z.centre.x, 0, z.centre.y), _corner, _px)
		var zr := z.radius * per_m
		# Outside the circle tinted blue (PUBG's), as one wide ring reaching past the corners.
		if full:
			var reach := (size.length() + zc.distance_to(size * 0.5)) * 1.1
			if zr < reach:
				draw_arc(zc, zr + reach * 0.5, 0.0, TAU, 96, Color(0.2, 0.42, 0.95, 0.2), reach)
		draw_arc(zc, zr, 0.0, TAU, 96, Color(0.45, 0.7, 1.0, 0.9), 2.0)
		var nc := xf * to_pixel(Vector3(z.next_centre.x, 0, z.next_centre.y), _corner, _px)
		var nr := z.next_radius * per_m
		if z.state == ShrinkingZone.State.WAITING:
			draw_arc(nc, nr, 0.0, TAU, 96, Color(1, 1, 1, 0.85), 1.5)
		# Outside the next circle: a dashed line from the player to its nearest edge.
		if full and z.state != ShrinkingZone.State.DONE:
			var me_sp := xf * to_pixel(where, _corner, _px)
			var off := me_sp - nc
			if off.length() > nr + 2.0:
				draw_dashed_line(me_sp, nc + off.normalized() * nr, Color(1, 1, 1, 0.75), 2.0, 7.0)
	# The plane at a combat operation's start (PUBG's): its path dashed across the map, and where it
	# is now as a small arrow.
	var pl: Array = session.get("plane") if session.get("plane") != null else []
	if not pl.is_empty():
		var from: Vector3 = pl[0]
		var vel: Vector3 = pl[1]
		var to := from + vel * (float(int(pl[3]) - int(pl[2])) / Engine.physics_ticks_per_second)
		var a2 := xf * to_pixel(from, _corner, _px)
		var b2 := xf * to_pixel(to, _corner, _px)
		draw_dashed_line(a2, b2, Color(1, 1, 1, 0.8), 2.0, 8.0)
		var now3: Vector3 = session.plane_position()
		var at2 := xf * to_pixel(now3, _corner, _px)
		var fwd := (b2 - a2).normalized()
		var side := fwd.orthogonal()
		# The owner's plane seen from above, turned the way it flies.
		if not icon.call("map_plane", now3, 28.0, Color(1, 0.86, 0.45), fwd.angle() + PI * 0.5):
			draw_colored_polygon(PackedVector2Array([at2 + fwd * 9.0, at2 - fwd * 6.0 + side * 6.0, at2 - fwd * 3.0, at2 - fwd * 6.0 - side * 6.0]), Color(1, 0.86, 0.45))
	flush.call()
	# The quarters' power boxes by night: the current's mark, yellow, red where it is cut.
	var lights: CityLights = session.city_lights() if session.has_method("city_lights") else null
	if lights:
		for q in 4:
			if (lights.boxes[q] as Array).is_empty():
				continue
			var bp := xf * to_pixel(lights.boxes[q][0], _corner, _px)
			if not Rect2(Vector2.ZERO, size).grow(-8.0).has_point(bp):
				continue
			draw_circle(bp, 8.0, Color(0, 0, 0, 0.55))
			draw_polyline(PackedVector2Array([bp + Vector2(2.5, -6), bp + Vector2(-3, 0.5), bp + Vector2(3, -0.5), bp + Vector2(-2.5, 6)]),
				Color(1.0, 0.8, 0.2) if lights.power[q] else Color(1.0, 0.25, 0.2), 2.0, true)
	# The houses that shelter the hurt, while the player is hurt himself: the lantern's mark.
	var hv: Havens = session.havens() if session.has_method("havens") else null
	if hv and Havens.is_hurt(p.hp, p.knocked):
		for i in hv.houses.size():
			if hv.used[i] == 0:
				var door := hv.step_of(i, 0)
				icon.call("hud_haven", Vector3(door.x, 0, door.y), 17.0, Color(1.0, 0.8, 0.42))
		flush.call()
	# Domination's flags: a disc in the holder's colour with the letter.
	var dm: Domination = session.get("dom")
	if dm:
		var font := get_theme_default_font()
		var my_team := tdm.team_of(me) if tdm else 0
		for i in 3:
			var fp := xf * to_pixel(Vector3(dm.flags[i][0], 0, dm.flags[i][1]), _corner, _px)
			if not Rect2(Vector2.ZERO, size).grow(-6.0).has_point(fp):
				continue
			var owner: int = dm.flags[i][2]
			var fc := Color(0.92, 0.92, 0.9) if owner < 0 else (FRIEND if owner == my_team else ENEMY)
			draw_circle(fp, 7.0, Color(0, 0, 0, 0.6))
			draw_circle(fp, 5.5, fc)
			var lw := font.get_string_size(Domination.LETTERS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			draw_string(font, fp + Vector2(-lw * 0.5, 3.5), Domination.LETTERS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.08, 0.08, 0.08))
	# Hardpoint: the zone (a ring in the holder's colour) and, faintly, where it goes next.
	var hpz: Hardpoint = session.get("hardpoint")
	if hpz:
		var per_m3 := scale_px / _px
		var my_t := tdm.team_of(me) if tdm else 0
		var hcol := Color(0.92, 0.92, 0.9)
		if hpz.holder == 0 or hpz.holder == 1:
			hcol = FRIEND if hpz.holder == my_t else ENEMY
		elif hpz.holder == Hardpoint.CONTESTED:
			hcol = Color(1.0, 0.8, 0.3)
		var hp2 := hpz.position()
		draw_arc(xf * to_pixel(Vector3(hp2.x, 0, hp2.y), _corner, _px), maxf(Hardpoint.RADIUS * per_m3, 6.0), 0.0, TAU, 40, hcol, 2.5)
		var nx := hpz.next_position()
		draw_arc(xf * to_pixel(Vector3(nx.x, 0, nx.y), _corner, _px), maxf(Hardpoint.RADIUS * per_m3, 6.0), 0.0, TAU, 40, Color(1, 1, 1, 0.35), 1.0)
	# Case Run: each side's home (a ring in its colour) and the case (an amber diamond, with a
	# ring when someone carries it: theirs red, ours blue-green).
	var cr: CaseRun = session.get("case_run")
	if cr:
		var per_mc := scale_px / _px
		var my_tc := tdm.team_of(me) if tdm else 0
		for t in 2:
			var hcp := xf * to_pixel(Vector3(cr.homes[t].x, 0, cr.homes[t].y), _corner, _px)
			draw_arc(hcp, maxf(CaseRun.HOME_RADIUS * per_mc, 6.0), 0.0, TAU, 32, Color(FRIEND if t == my_tc else ENEMY, 0.85), 2.0)
		var inner_c := Rect2(Vector2.ZERO, size).grow(-8.0)
		var cp := xf * to_pixel(cr.pos, _corner, _px)
		cp = Vector2(clampf(cp.x, inner_c.position.x, inner_c.end.x), clampf(cp.y, inner_c.position.y, inner_c.end.y))
		var dia := PackedVector2Array([cp + Vector2(0, -6), cp + Vector2(6, 0), cp + Vector2(0, 6), cp + Vector2(-6, 0)])
		draw_colored_polygon(dia, Color(0, 0, 0, 0.6))
		draw_colored_polygon(PackedVector2Array([cp + Vector2(0, -4.5), cp + Vector2(4.5, 0), cp + Vector2(0, 4.5), cp + Vector2(-4.5, 0)]), Color(0.95, 0.72, 0.25))
		if cr.holder != 0 and cr.holder != me:
			var mine_c := tdm != null and not tdm.enemies(me, cr.holder)
			draw_arc(cp, 9.0, 0.0, TAU, 20, FRIEND if mine_c else ENEMY, 2.0)
	# The supply drop's landing place: a red square.
	var drop: Vector3 = session.get("airdrop_at") if session.get("airdrop_at") != null else Vector3.INF
	if drop != Vector3.INF and z:
		var dp := xf * to_pixel(drop, _corner, _px)
		if not icon.call("map_airdrop", drop, 22.0, Color(1.0, 0.4, 0.3)) and Rect2(Vector2.ZERO, size).grow(-4.0).has_point(dp):
			draw_rect(Rect2(dp - Vector2(4, 4), Vector2(8, 8)), Color(0.9, 0.2, 0.15))
	flush.call()
	# The wanted (Bounty): where they were last shown, a pulsing ring fading over Bounty.SHOWN
	# seconds (red for an enemy, gold for a teammate; not drawn for the wanted themselves).
	var wid: int = session.get("wanted_id") if session.get("wanted_id") != null else 0
	if wid != 0 and wid != me and int(session.wanted_seen) + int(Bounty.SHOWN * 1000.0) > now:
		var fade := 1.0 - float(now - int(session.wanted_seen)) / (Bounty.SHOWN * 1000.0)
		var wc := Color(0.91, 0.72, 0.29) if tdm and not tdm.enemies(me, wid) else Color(1.0, 0.22, 0.15)
		# (Off the minimap: held at its edge, on the way to them.)
		var inner := Rect2(Vector2.ZERO, size).grow(-10.0)
		var wp := xf * to_pixel(session.wanted_at, _corner, _px)
		if not inner.has_point(wp):
			var mid := size * 0.5
			var dir := wp - mid
			var k := minf(absf(inner.size.x * 0.5 / maxf(absf(dir.x), 0.001)), absf(inner.size.y * 0.5 / maxf(absf(dir.y), 0.001)))
			wp = mid + dir * minf(k, 1.0)
		var pulse := 9.0 + 5.0 * absf(sin(now * 0.006))
		draw_arc(wp, pulse, 0.0, TAU, 32, Color(wc, 0.9 * fade), 2.5)
		draw_circle(wp, 4.5, Color(wc, fade))
	# A red zone: a red disc over the area being shelled, while it lasts.
	var rz: Array = session.get("red_zone") if session.get("red_zone") != null else []
	if not rz.is_empty() and int(rz[2]) > now:
		var rc: Vector2 = rz[0]
		var rp := xf * to_pixel(Vector3(rc.x, 0, rc.y), _corner, _px)
		var rr := float(rz[1]) * scale_px / _px
		draw_circle(rp, rr, Color(0.9, 0.15, 0.1, 0.28))
		draw_arc(rp, rr, 0.0, TAU, 48, Color(0.95, 0.2, 0.12, 0.9), 2.0)
	# Mortar shells on their way: a blinking red ring where each will land.
	if session.get("strikes") != null:
		var per_m2 := scale_px / _px
		var blink := 0.55 + 0.45 * sin(now * 0.02)
		for s: Array in session.strikes:
			# (A red zone's shells are not marked one by one: only the zone is.)
			if int(s[1]) < now or int(s[2]) == -1:
				continue
			var sp := xf * to_pixel(s[0], _corner, _px)
			draw_arc(sp, maxf(GrenadeSim.OUTER * per_m2, 5.0), 0.0, TAU, 32, Color(1.0, 0.2, 0.12, blink), 2.0)
			draw_circle(sp, 2.0, Color(1.0, 0.2, 0.12, blink))
	for gid: int in session.get("_grenades"):
		mark.call((session._grenades[gid]["sim"] as GrenadeSim).position, Color(1.0, 0.75, 0.2), 3.0)
	flush.call()
	# The player's own marker: a pin where they tapped (held at the minimap's edge when off it),
	# with the distance on the whole map.
	var wp: Vector3 = session.get("waypoint") if session.get("waypoint") != null else Vector3.INF
	if wp != Vector3.INF:
		var wsp := xf * to_pixel(wp, _corner, _px)
		var inner_w := Rect2(Vector2.ZERO, size).grow(-12.0)
		if not inner_w.has_point(wsp):
			var mid_w := size * 0.5
			var dir_w := wsp - mid_w
			var kw := minf(absf(inner_w.size.x * 0.5 / maxf(absf(dir_w.x), 0.001)), absf(inner_w.size.y * 0.5 / maxf(absf(dir_w.y), 0.001)))
			wsp = mid_w + dir_w * minf(kw, 1.0)
		var pr := 8.0 if full else 5.5
		draw_pin(self, wsp, pr, WAYPOINT)
		if full:
			var dist := Vector2(wp.x - where.x, wp.z - where.z).length()
			var font_w := UITheme.font()
			var label := tr("hud.metres").replace("%d", Loc.num(roundi(dist)))
			var tw := font_w.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var lp := wsp + Vector2(-tw * 0.5, -pr * 3.2)
			draw_rect(Rect2(lp + Vector2(-5, -14), Vector2(tw + 10, 19)), Color(0, 0, 0, 0.6))
			draw_string(font_w, lp, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.95))
	# Lost: no arrow; a dashed ring round the last place he was sure of, and the map darker.
	if lost_now:
		var r := 16.0 * (1.6 if full else 1.0)
		for k in 12:
			draw_arc(centre, r, k * TAU / 12.0, k * TAU / 12.0 + TAU / 24.0, 4, Color(1, 1, 1, 0.7), 2.0)
		draw_string(UITheme.font(), centre + Vector2(-5, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.85))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.06, 0.35 * lost))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.78, 0.65, 0.5), false, 2.0)
		return
	# The player: an arrow in the middle, pointing up (the way the view faces); on the whole map, and
	# on a north-up match map, pointing the way the view faces.
	var turn := Transform2D(h if upright else 0.0, centre)
	var k := 1.6 if full else 1.0
	var arrow := PackedVector2Array([turn * (Vector2(0, -9) * k), turn * (Vector2(6, 6) * k), turn * (Vector2(0, 3) * k), turn * (Vector2(-6, 6) * k)])
	# A dark edge round it, so it shows on the match maps' pale streets and names too.
	var edge := arrow.duplicate()
	edge.append(arrow[0])
	draw_polyline(edge, Color(0, 0, 0, 0.85), 3.0 * k, true)
	draw_colored_polygon(arrow, Color(1, 1, 1))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.78, 0.65, 0.5), false, 2.0)
