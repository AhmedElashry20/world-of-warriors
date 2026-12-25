class_name Neon
extends RefCounted
## The cities' night in colour (the owner's clips, Dec 25: a city by night with its signs lit): neon
## words and drawings over the shops and out from the walls, tubes along the fronts, strings of bulbs
## across the lanes and round the palms' trunks, light lines up the towers. One picture
## (tools/textures/make_neon.py), one additive material, a mesh a square of the district; each
## lamp's own light on the street and the walls is painted into NightLight's picture with the rest.
## Drawn only, by night only: nothing here is solid or matters to the rules.

const SHEET := preload("res://assets/textures/neon/neon_signs.png")
## Words and drawings in the sheet (make_neon.py's order).
const WORDS := 8
const SIGNS := 16
const COLOURS: Array[Color] = [Color(0.12, 0.82, 1.0), Color(1.0, 0.16, 0.62), Color(0.16, 1.0, 0.42), Color(1.0, 0.56, 0.12),
	Color(1.0, 0.13, 0.1), Color(0.24, 0.4, 1.0), Color(0.66, 0.26, 1.0)]
const WARM := Color(1.0, 0.66, 0.3)
## How much of a street's shopfronts carry neon, by style: the new cities' many, the old
## quarters' few.
const SHARE := {"gulf_modern": 0.75, "gulf": 0.6, "hijazi": 0.4, "cairene": 0.42, "damascene": 0.3, "maghrebi": 0.3, "baghdadi": 0.34, "najdi": 0.16}
const CELL := 90.0
const SEEN := 170.0
## The towers' lines are seen across the city.
const TOWER := 24.0
const TOWER_SEEN := 900.0


## All of a district's neon. {"meshes": [[ArrayMesh, visibility range, middle]], "lights": [[where,
## the way it faces, its colour] each, for NightLight.paint], "signs": n, "strings": n}.
static func build(map: CityMap, area: Rect2, walls: Array) -> Dictionary:
	var cells := {}
	var lights := []
	var style := String(map.data.get("style", ""))
	var share: float = SHARE.get(style, 0.3)
	var signs := 0
	for w: Dictionary in walls:
		if float(w["height"]) < 4.6:
			continue
		# A long wall is several shops.
		var shops := maxi(1, roundi(float(w["len"]) / 9.0))
		for k in shops:
			var part := w.duplicate()
			part["len"] = float(w["len"]) / shops
			part["at"] = (w["at"] as Vector2) + (w["dir"] as Vector2) * float(w["len"]) * ((k + 0.5) / shops - 0.5)
			var h := posmod(hash(Vector2i((part["at"] as Vector2) * 9.0)), 100000)
			if float(h % 1000) / 1000.0 < share * (1.0 if float(part["len"]) > 6.0 else 0.45):
				signs += _front(cells, lights, part, h / 1000, style)
	var strings := _strings(map, area, cells, lights)
	var meshes := []
	for c: Vector2i in cells:
		meshes.append([(cells[c] as SurfaceTool).commit(), SEEN])
	var tall := _towers(map)
	if tall:
		meshes.append([tall, TOWER_SEEN])
	return {"meshes": meshes, "lights": lights, "signs": signs, "strings": strings}


static func material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/maps/neon.gdshader")
	m.set_shader_parameter("sheet", SHEET)
	return m


static func _cell(cells: Dictionary, at: Vector2) -> SurfaceTool:
	var c := Vector2i((at / CELL).floor())
	if not cells.has(c):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		cells[c] = st
	return cells[c]


## A quad about `mid`, `across` and `up` its half sides, its picture `uv` (from its top left).
static func _quad(st: SurfaceTool, mid: Vector3, across: Vector3, up: Vector3, uv: Rect2, c: Color) -> void:
	st.set_color(c)
	for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		st.set_uv(uv.position + uv.size * (k * 0.5 + Vector2(0.5, 0.5)))
		st.add_vertex(mid + across * k.x - up * k.y)


## The part of the sheet that holds sign `i`.
static func sign_uv(i: int) -> Rect2:
	if i < WORDS:
		return Rect2((i % 2) * 0.5 + 0.08, int(i * 0.5) * 0.125, 0.34, 0.125)
	var k := i - WORDS
	return Rect2((k % 4) * 0.25, 0.5 + int(k * 0.25) * 0.25, 0.25, 0.25)


## A shopfront's neon: a word over it or a drawing out from the wall, and on the long ones tubes along
## it. `h` its own number. How many signs it got.
static func _front(cells: Dictionary, lights: Array, w: Dictionary, h: int, style: String) -> int:
	var at: Vector2 = w["at"]
	var out: Vector2 = w["out"]
	var dir := Vector2(-out.y, out.x)
	var side := Vector3(dir.x, 0, dir.y)
	var face := Vector3(out.x, 0, out.y)
	var length: float = w["len"]
	var c := COLOURS[h % COLOURS.size()]
	var c2 := COLOURS[(h / 7) % COLOURS.size()]
	# One tube in nine is failing.
	c.a = 0.2 + 0.7 * float(h % 90) / 90.0 if h % 9 == 4 else 1.0
	var st := _cell(cells, at)
	var y := 4.15
	# (Read from the street: the picture's right at the reader's right, whichever way the wall faces.)
	var right := side if face.cross(Vector3.UP).dot(side) < 0.0 else -side
	var kind := h % 5
	var n := 0
	if kind < 3 or float(w["height"]) < 5.4:
		var half := clampf(length * 0.27, 1.1, 2.3)
		var mid := Vector3(at.x, y, at.y) + face * 0.3
		_quad(st, mid, right * half, Vector3.UP * half * 0.3676, sign_uv(h % WORDS), c)
		if h % 3 == 0:
			for s: float in [-1.0, 1.0]:
				_quad(st, mid + Vector3.UP * s * (half * 0.3676 + 0.1), right * half * 1.08, Vector3.UP * 0.16, Rect2(-2, 0, 1, 1), Color(c2, 1.0))
		n += 1
	if kind >= 2 and float(w["height"]) > 4.9:
		# Out from the wall, seen down the street from both sides.
		var end := at + dir * length * 0.36 * (1.0 if h % 2 == 0 else -1.0)
		var mid := Vector3(end.x, y + 0.2, end.y) + face * 1.0
		_quad(st, mid, face * 0.8, Vector3.UP * 0.8, sign_uv(WORDS + (h / 3) % (SIGNS - WORDS)), Color(c2, 1.0))
		n += 1
		lights.append([end + out * 1.2, out, c2])
	if length > 5.0 and h % 5 < 2 and style in ["gulf_modern", "gulf", "cairene", "hijazi"]:
		# Tubes along the whole front.
		for k in 2:
			_quad(st, Vector3(at.x, 3.32 + 0.16 * k, at.y) + face * 0.26, right * (length * 0.5 - 0.3), Vector3.UP * 0.2, Rect2(-2, 0, 1, 1), Color(c if k == 0 else c2, 1.0))
		var along := -length * 0.5 + 3.0
		while along < length * 0.5:
			lights.append([at + dir * along + out * 0.8, out, c.lerp(c2, 0.5) * 0.8])
			along += 6.0
	lights.append([at + out * 1.0, out, Color(c, 1.0)])
	return n


## Strings of bulbs across the lanes and narrow streets, wall to wall. How many.
static func _strings(map: CityMap, area: Rect2, cells: Dictionary, lights: Array) -> int:
	var count := 0
	for s: Dictionary in map.data["streets"]:
		var half := float(s.get("width", 5.0)) * 0.5
		if half > 6.0:
			continue
		var pts: PackedVector2Array = map._poly(s["pts"])
		var walked := 5.0
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var l := a.distance_to(pts[i])
			if l < 0.5:
				continue
			var dir := (pts[i] - a) / l
			while walked < l:
				var at := a + dir * walked
				var h := posmod(hash(Vector2i(at * 5.0)), 1000)
				walked += 11.0 + h % 9
				if h % 10 >= 6 or not area.has_point(at) or map._in_building(at):
					continue
				var across := Vector2(-dir.y, dir.x)
				var ends := []
				for sgn: float in [-1.0, 1.0]:
					var r := 1.0
					while r < 8.0 and not map._in_building(at + across * sgn * r):
						r += 0.4
					if r < 8.0:
						ends.append(at + across * sgn * (r - 0.2))
				if ends.size() < 2:
					continue
				_string(_cell(cells, at), ends[0], ends[1], 4.3 + 0.5 * float(h % 5) / 5.0, h % 3 == 0)
				lights.append([at, Vector2.ZERO, WARM * 0.75])
				count += 1
			walked -= l
	return count


## One string between two walls, hanging; `many`: bulbs of many colours.
static func _string(st: SurfaceTool, a: Vector2, b: Vector2, y: float, many: bool) -> void:
	var l := a.distance_to(b)
	var bulbs := l / 0.42
	var steps := clampi(int(l), 4, 12)
	var sag := l * 0.09
	st.set_color(Color(WARM, 1.0 if many else 0.0))
	for i in steps:
		var q := []
		for t: float in [float(i) / steps, float(i + 1) / steps]:
			var p := a.lerp(b, t)
			q.append([Vector3(p.x, y - sag * 4.0 * t * (1.0 - t), p.y), -10.0 - bulbs * t])
		for k: Array in [[0, 1.0], [1, 1.0], [1, -1.0], [0, 1.0], [1, -1.0], [0, -1.0]]:
			st.set_uv(Vector2(q[k[0]][1], 0.5 - 0.5 * k[1]))
			st.add_vertex((q[k[0]][0] as Vector3) + Vector3.UP * 0.14 * k[1])


## The towers' lines: up their corners and round their tops, seen from anywhere in the city.
static func _towers(map: CityMap) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for b: Dictionary in map.data["buildings"]:
		var height := float(b["height"])
		if height < TOWER or String(b["kind"]) not in ["house", "commercial", "public"]:
			continue
		var poly: PackedVector2Array = map._poly(b["poly"])
		if poly.size() < 3 or poly.size() > 24:
			continue
		var h := posmod(hash(Vector2i(poly[0] * 3.0)), 1000)
		if h % 5 > 1:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var c := Color(COLOURS[(h / 5) % COLOURS.size()], 1.0)
		var wide := clampf(height * 0.012, 0.35, 1.1)
		for k in poly.size():
			var a := poly[k]
			var e := poly[(k + 1) % poly.size()]
			var l := a.distance_to(e)
			if l < 2.0:
				continue
			var dir := (e - a) / l
			var face := Vector3(dir.y, 0, -dir.x) * 0.35
			var side := Vector3(dir.x, 0, dir.y)
			var mid := (a + e) * 0.5
			_quad(st, Vector3(mid.x, height - wide * 0.4, mid.y) + face, side * l * 0.5, Vector3.UP * wide, Rect2(-2, 0, 1, 1), c)
			if h % 2 == 0 and l > 6.0:
				# (Turned: along its height, UV.y across.)
				_upright(st, Vector3(a.x, 0, a.y) + face + side * wide * 0.6, side * wide, 5.0, height, c)
			n += 1
	return st.commit() if n > 0 else null


static func _upright(st: SurfaceTool, foot: Vector3, half: Vector3, from: float, to: float, c: Color) -> void:
	st.set_color(c)
	for k: Array in [[-1.0, from], [1.0, from], [1.0, to], [-1.0, from], [1.0, to], [-1.0, to]]:
		st.set_uv(Vector2(-1.5, 0.5 + 0.5 * k[0]))
		st.add_vertex(foot + half * k[0] + Vector3.UP * k[1])


## Bulbs wound round a palm's trunk: a sleeve one metre high and across, the instance's size makes it
## the trunk's.
static func sleeve_mesh(c: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(c, 0.0))
	const SIDES := 6
	const TURNS := 11
	for r in TURNS:
		for i in SIDES:
			var q := []
			for t in 2:
				var ang := TAU * (i + t) / SIDES
				q.append([Vector3(cos(ang) * 0.5, (r + float(i + t) / SIDES) / TURNS, sin(ang) * 0.5), -10.0 - (r * SIDES + i + t) * 0.75])
			for k: Array in [[0, 1.0], [1, 1.0], [1, -1.0], [0, 1.0], [1, -1.0], [0, -1.0]]:
				st.set_uv(Vector2(q[k[0]][1], 0.5 - 0.5 * k[1]))
				st.add_vertex((q[k[0]][0] as Vector3) + Vector3.UP * 0.045 * k[1])
	return st.commit()
