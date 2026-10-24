class_name HudMinimap
extends Control
## A square map in the corner, turned so the view points up. The map image is made from the
## world itself, by rays straight down over the whole map (a few rows a frame, so it costs no
## hitch): open ground, low things, and roofs lighter by height, with dark outlines where heights
## jump (walls). On it: the player's arrow in the middle, teammates (blue), enemies who just fired
## (red, for a moment, as gunfire gives a position away), and live grenades.

const SIZE := 190.0
## Metres from the middle to the edge of the square.
const RANGE := 55.0
## Metres per image pixel, and the half-size of the area imaged.
const PX := 0.6
const EXTENT := 135.0
## This map's extent and pixel size (metres), set when the map is first seen.
var _extent := EXTENT
var _px := PX
const ROWS_PER_FRAME := 12
## Gunfire shows an enemy on the map this long (msec).
const SHOT_SHOWN := 2500
const FRIEND := Color("5aa0d8")
const ENEMY := Color("d0614b")

var session: Node
var _img: Image
var _tex: ImageTexture
var _heights := PackedFloat32Array()
var _row := 0
var _side := 0
var _for_map: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	position = Vector2(20, 46)
	size = Vector2(SIZE, SIZE)


## Image pixel for a world point (x east, y south: north is up).
static func to_pixel(world: Vector3, extent := EXTENT, px := PX) -> Vector2:
	return Vector2((world.x + extent) / px, (world.z + extent) / px)


## Colour of the map at a spot whose highest surface is `h` metres up (or none: -INF).
static func shade(h: float) -> Color:
	if h < 0.45:
		return Color(0.6, 0.5, 0.37)
	if h < 2.6:
		return Color(0.47, 0.39, 0.3)
	return Color(0.78, 0.68, 0.52).lerp(Color(0.92, 0.84, 0.7), clampf((h - 3.0) / 4.0, 0.0, 1.0))


func _process(_dt: float) -> void:
	var p: Node = session.local_player if session else null
	visible = p != null and p.alive
	# On the start side of the screen (under the status line), across from the kill feed.
	position.x = get_parent_area_size().x - SIZE - 20.0 if is_layout_rtl() else 20.0
	var map: Node = session.get("map") if session else null
	if map and map != _for_map:
		_for_map = map
		# A big map (a city district) covers its own extent with coarser pixels, about 900 a side.
		_extent = float(map.call("minimap_extent")) if map.has_method("minimap_extent") else EXTENT
		_px = maxf(PX, _extent * 2.0 / 900.0)
		_side = int(_extent * 2.0 / _px)
		_img = Image.create(_side, _side, false, Image.FORMAT_RGB8)
		_img.fill(Color(0.6, 0.5, 0.37))
		_heights.resize(_side * _side)
		_row = 0
		_tex = null
	if _img and _row < _side:
		_build_rows(ROWS_PER_FRAME)
	queue_redraw()


func _build_rows(n: int) -> void:
	var space: PhysicsDirectSpaceState3D = (session as Node3D).get_world_3d().direct_space_state
	var end := mini(_row + n, _side)
	for y in range(_row, end):
		for x in _side:
			var wx := -_extent + (x + 0.5) * _px
			var wz := -_extent + (y + 0.5) * _px
			var q := PhysicsRayQueryParameters3D.create(Vector3(wx, 400.0, wz), Vector3(wx, -10.0, wz), 1)
			var hit := space.intersect_ray(q)
			var h: float = (hit["position"] as Vector3).y if not hit.is_empty() else -10.0
			_heights[y * _side + x] = h
			_img.set_pixel(x, y, shade(h))
	_row = end
	if _row >= _side:
		_outline()
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	else:
		_tex.update(_img)


## Dark lines where the height jumps by more than a metre: walls seen from above.
func _outline() -> void:
	for y in range(1, _side - 1):
		for x in range(1, _side - 1):
			var h := _heights[y * _side + x]
			var jump := maxf(absf(h - _heights[y * _side + x + 1]), absf(h - _heights[(y + 1) * _side + x]))
			if jump > 1.0 and h > 1.0:
				_img.set_pixel(x, y, Color(0.24, 0.19, 0.14))


func _draw() -> void:
	var p: Node3D = session.local_player
	if p == null or _tex == null or p.camera == null:
		return
	var h := deg_to_rad(HudCompass.heading(p.camera.global_basis))
	var scale_px := SIZE / (RANGE * 2.0) * _px
	var centre := Vector2(SIZE, SIZE) * 0.5
	var xf := Transform2D(-h, Vector2.ONE * scale_px, 0.0, centre) * Transform2D(0.0, -to_pixel(p.global_position, _extent, _px))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.09, 0.08, 0.85))
	draw_set_transform_matrix(xf)
	draw_texture(_tex, Vector2.ZERO, Color(1, 1, 1, 0.9))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var mark := func(world: Vector3, col: Color, r: float) -> void:
		var sp := xf * to_pixel(world, _extent, _px)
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
			mark.call(o.global_position, FRIEND, 4.0)
		elif now - int(seen.get(id, -100000)) < SHOT_SHOWN:
			mark.call(o.global_position, ENEMY, 4.0)
	for gid: int in session.get("_grenades"):
		mark.call((session._grenades[gid]["sim"] as GrenadeSim).position, Color(1.0, 0.75, 0.2), 3.0)
	# The player: an arrow in the middle, pointing up (the way the view faces).
	draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -9), centre + Vector2(6, 6), centre + Vector2(0, 3), centre + Vector2(-6, 6)]), Color(1, 1, 1))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.85, 0.78, 0.65, 0.5), false, 2.0)
