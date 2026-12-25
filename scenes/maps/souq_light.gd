class_name SouqLight
extends RefCounted
## The sun through the roofs of the covered souqs. Souq al-Hamidiyya's iron vault is full of small holes, and at
## noon it is known for them: points of sky overhead, thin beams standing in the dust, coins of light on the
## paving. Over Damascus's vaults, and through the gaps of the other cities' canopies. Drawn only, one mesh
## and one draw call for each CELL of souq; nothing by night, under cloud, or with the sun near the ground.

const CELL := 32.0
## How far off it is drawn, by the graphics level.
const SEEN := [60.0, 80.0, 110.0, 140.0]
## In a vault's bay (4 m of street): holes seen, and how many of them throw a beam.
const BAY_HOLES := 15
const BAY_BEAMS := 4
## Under a flat canopy: a hole to so many square metres, and so many of them with a beam.
const FLAT_HOLE := 2.2
const FLAT_BEAM := 4
## The sun at least this high (its direction's up part) and this strong.
const SUN_UP := 0.34
const SUN_STRONG := 1.2
## The vault's shape (damascene_souq_vault): half its span, its rise.
const ARCH := Vector2(5.0, 4.6)


## The holes of `map`'s covered souqs: [where, whether it throws a beam, how wide] each.
static func holes(map: CityMap) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	for xf: Transform3D in map.get_meta("souq_vault_xforms", []):
		rng.seed = hash(Vector2i(roundi(xf.origin.x * 4.0), roundi(xf.origin.z * 4.0)))
		for k in BAY_HOLES:
			var a := rng.randf_range(0.17, 0.83) * PI
			var p := Vector3(cos(a) * ARCH.x * 0.985, sin(a) * ARCH.y * 0.985, rng.randf_range(-1.9, 1.9))
			out.append([xf * p, k < BAY_BEAMS, _width(rng, k < BAY_BEAMS)])
	for b: Dictionary in map.data["buildings"]:
		if String(b["kind"]) != "roof":
			continue
		var poly := CityMap._poly(b["poly"])
		# (No beam hangs where shelling has brought one down.)
		if poly.size() < 3 or map.fallen.has(map.fall_of(b)) or map._falling.has(map.fall_of(b)):
			continue
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		rng.seed = hash(Vector2i(roundi(poly[0].x * 4.0), roundi(poly[0].y * 4.0)))
		# (A canopy is a slab 0.3 m thick: CityMap._buildings.)
		var y := float(b["height"]) - 0.33
		for k in mini(floori(box.get_area() / FLAT_HOLE), 400):
			var q := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
			var beam := k % FLAT_BEAM == 0
			var wide := _width(rng, beam)
			if Geometry2D.is_point_in_polygon(q, poly):
				out.append([Vector3(q.x, y, q.y), beam, wide])
	return out


## A canopy is coming down: the souqs' light again without it, once for all that fall together.
static func canopy_falls(map: CityMap) -> void:
	if map.get_node_or_null("SouqLight") == null or map.has_meta("souq_light_again"):
		return
	map.set_meta("souq_light_again", true)
	(func() -> void:
		map.remove_meta("souq_light_again")
		light.callv([map] + map.get_meta("souq_light_sun"))).call_deferred()


static func _width(rng: RandomNumberGenerator, beam: bool) -> float:
	return rng.randf_range(0.10, 0.26) if beam else rng.randf_range(0.03, 0.09)


## Where a beam from `from` ends going `down`: [the point, whether that is the ground]. It stops at a house's wall.
static func beam_end(map: CityMap, from: Vector3, down: Vector3) -> Array:
	var whole := from.y / maxf(-down.y, 0.05)
	var d := 0.0
	while d < whole:
		d = minf(d + 0.4, whole)
		var p := from + down * d
		if map._in_building(Vector2(p.x, p.z)):
			return [from + down * maxf(d - 0.4, 0.0), false]
	return [from + down * whole, true]


## The beams of `map`'s souqs for a sun that stands towards `to_sun`, `strength` its light's energy. How many beams.
static func light(map: CityMap, to_sun: Vector3, colour: Color, strength: float, level: int) -> int:
	map.set_meta("souq_light_sun", [to_sun, colour, strength, level])
	var old := map.get_node_or_null("SouqLight")
	if old:
		map.remove_child(old)
		old.queue_free()
	if to_sun.y < SUN_UP or strength < SUN_STRONG:
		return 0
	var down := -to_sun.normalized()
	var cells := {}
	var beams := 0
	for h: Array in holes(map):
		var from: Vector3 = h[0]
		var key := Vector2i(floori(from.x / CELL), floori(from.z / CELL))
		if not cells.has(key):
			var made := SurfaceTool.new()
			made.begin(Mesh.PRIMITIVE_TRIANGLES)
			cells[key] = made
		var st: SurfaceTool = cells[key]
		var o := Vector3((key.x + 0.5) * CELL, 0.0, (key.y + 0.5) * CELL)
		var own := float(posmod(hash(from), 97)) / 97.0
		var wide: float = h[2]
		_quad(st, [from - o, from - o, from - o, from - o], Color(0.5, own, 0.6 + own * 0.4, wide))
		if not h[1]:
			continue
		var end := beam_end(map, from, down)
		var to: Vector3 = end[0]
		if from.distance_to(to) < 1.5:
			continue
		beams += 1
		_quad(st, [from - o, from - o, to - o, to - o], Color(0.0, own, 0.55 + own * 0.45, wide))
		if end[1]:
			# (The round hole's light on the flat ground: long the way the sun lies.)
			var lie := Vector3(down.x, 0.0, down.z).normalized() if absf(down.y) < 0.999 else Vector3.RIGHT
			var r := wide * 0.95
			var a := lie * (r / maxf(-down.y, 0.3))
			var b := lie.cross(Vector3.UP) * r
			var c := Vector3(to.x, 0.045, to.z) - o
			_quad(st, [c - a - b, c - a + b, c + a + b, c + a - b], Color(1.0, own, 0.55 + own * 0.45, wide))
	if cells.is_empty():
		return 0
	var root := Node3D.new()
	root.name = "SouqLight"
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/maps/souq_light.gdshader")
	m.set_shader_parameter("noise_tex", TimeOfDay.cloud_noise())
	m.set_shader_parameter("light", colour)
	m.set_shader_parameter("down", down)
	for key: Vector2i in cells:
		var mi := MeshInstance3D.new()
		mi.mesh = (cells[key] as SurfaceTool).commit()
		mi.material_override = m
		mi.position = Vector3((key.x + 0.5) * CELL, 0.0, (key.y + 0.5) * CELL)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 0.5
		mi.visibility_range_end = float(SEEN[level]) + CELL * 0.71
		root.add_child(mi)
	map.add_child(root)
	return beams


## Four corners (UV 0,0 1,0 1,1 0,1) as two triangles.
static func _quad(st: SurfaceTool, p: Array, c: Color) -> void:
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(c)
		st.set_uv(uv[i])
		st.add_vertex(p[i])
