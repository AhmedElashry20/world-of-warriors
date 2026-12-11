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
	# A computer: the wheel zooms where the pointer is, the left button drags.
	if event is InputEventMouseButton and event.pressed and get_global_rect().has_point(event.position):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_map(1.15, event.position - global_position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_map(1.0 / 1.15, event.position - global_position)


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
		var area := get_parent_area_size()
		var side := minf(area.y * 0.92, area.x * 0.5 - 16.0)
		size = Vector2(side, side)
		position = Vector2(area.x - side - 16.0, (area.y - side) * 0.5)
	else:
		size = Vector2(SIZE, SIZE)
		position.y = 46.0
		# On the start side of the screen (under the status line), across from the kill feed.
		position.x = get_parent_area_size().x - SIZE - 20.0 if is_layout_rtl() else 20.0
	var map: Node = session.get("map") if session else null
	if map and map != _for_map and p:
		_for_map = map
		# A big map (a city district) gives the area a player can see from inside its fighting
		# area, imaged with coarser pixels, about 900 a side at most.
		var area := Rect2(-EXTENT, -EXTENT, EXTENT * 2.0, EXTENT * 2.0)
		if map.has_method("minimap_area"):
			area = map.call("minimap_area")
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
	queue_redraw()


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
			_img.set_pixel(x, y, shade(h))
		_done[y] = 1
		_outline_row(y)
		if y > 0:
			_outline_row(y - 1)
	var now := Time.get_ticks_msec()
	if _todo.is_empty() or now - _refreshed > REFRESH_MS:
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
		_icons[name] = load(path) if ResourceLoader.exists(path) else null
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
	draw_texture(_tex, Vector2.ZERO, Color(1, 1, 1, 0.9))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if full and _osm:
		var font := UITheme.font()
		var fs := int(maxf(11.0, size.y / 60.0))
		var at := Vector2(8.0, size.y - 8.0)
		draw_string(font, at + Vector2(1, 1), OSM_CREDIT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.7))
		draw_string(font, at, OSM_CREDIT, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.85))
	# The owner's map icons (white on clear, tinted): `angle` turns one from pointing up.
	var icon := func(name: String, world: Vector3, px: float, col: Color, angle := 0.0) -> bool:
		var tex := _map_icon(name)
		var sp := xf * to_pixel(world, _corner, _px)
		if tex == null or not Rect2(Vector2.ZERO, size).grow(-3.0).has_point(sp):
			return tex != null
		draw_set_transform(sp, angle, Vector2.ONE)
		draw_texture_rect(tex, Rect2(Vector2(-px, -px) * 0.5 + Vector2(1, 1), Vector2(px, px)), false, Color(0, 0, 0, 0.55))
		draw_texture_rect(tex, Rect2(Vector2(-px, -px) * 0.5, Vector2(px, px)), false, col)
		draw_set_transform_matrix(Transform2D.IDENTITY)
		return true
	var mark := func(world: Vector3, col: Color, r: float) -> void:
		var sp := xf * to_pixel(world, _corner, _px)
		if Rect2(Vector2.ZERO, size).grow(-3.0).has_point(sp):
			draw_circle(sp, r + 1.5, Color(0, 0, 0, 0.6))
			draw_circle(sp, r, col)
	var tdm: TdmMatch = session.get("tdm")
	var me: int = session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1
	var seen: Dictionary = session.get("shot_seen") if session.get("shot_seen") != null else {}
	var now := Time.get_ticks_msec()
	for id in session.players:
		var o: NetPlayer = session.players[id]
		if o == p or not o.alive:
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
	# A combat operation's circle: the safe one now, and the next one it will close to.
	var z: ShrinkingZone = session.get("zone")
	if z:
		var per_m := scale_px / _px
		draw_arc(xf * to_pixel(Vector3(z.centre.x, 0, z.centre.y), _corner, _px), z.radius * per_m, 0.0, TAU, 96, Color(0.45, 0.7, 1.0, 0.9), 2.0)
		if z.state == ShrinkingZone.State.WAITING:
			draw_arc(xf * to_pixel(Vector3(z.next_centre.x, 0, z.next_centre.y), _corner, _px), z.next_radius * per_m, 0.0, TAU, 96, Color(1, 1, 1, 0.85), 1.5)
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
	# The supply drop's landing place: a red square.
	var drop: Vector3 = session.get("airdrop_at") if session.get("airdrop_at") != null else Vector3.INF
	if drop != Vector3.INF and z:
		var dp := xf * to_pixel(drop, _corner, _px)
		if not icon.call("map_airdrop", drop, 22.0, Color(1.0, 0.4, 0.3)) and Rect2(Vector2.ZERO, size).grow(-4.0).has_point(dp):
			draw_rect(Rect2(dp - Vector2(4, 4), Vector2(8, 8)), Color(0.9, 0.2, 0.15))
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
