extends RefCounted
## Only built for High and Ultra. One indexed surface per district, no per-frame work.
const Catalog = preload("res://scenes/maps/signs/catalog.gd")
const SHADER = preload("res://scenes/maps/signs/lightbox.gdshader")
const CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
const DEPTH := 0.22
const MOUNT := 0.15


static func designs(rows: Array) -> PackedInt32Array:
	var picks := PackedInt32Array()
	for i in rows.size():
		var row: Array = rows[i]
		var mid: Vector2 = row[0]
		var seed_at := hash(Vector2i((mid * 100.0).round()))
		var tagged := Catalog.trade(str(row[4]) if row.size() > 4 else "")
		var kind := tagged if tagged >= 0 else posmod(seed_at, Catalog.TRADES.size())
		var layout := posmod(seed_at >> 8, 3)
		# Keep the mapped trade if known. Avoid reusing a nearby name on
		# parallel walls, even when they belong to different buildings.
		var nearby := {}
		var trades := {}
		for j in i:
			var gap := mid.distance_squared_to(rows[j][0])
			if gap < 25.0 * 25.0 and row[1].dot(rows[j][1]) > 0.7:
				nearby[picks[j]] = minf(gap, nearby.get(picks[j], INF))
				trades[floori(picks[j] / 3.0)] = true
		if tagged < 0:
			for k in Catalog.TRADES.size():
				if not trades.has(kind):
					break
				kind = (kind + 5) % Catalog.TRADES.size()
		# For a street of the same trade, prefer the least recently seen design
		# by distance rather than depending on OSM array order.
		var best := kind * 3 + layout
		for k in range(1, 3):
			var candidate := kind * 3 + (layout + k) % 3
			if nearby.get(candidate, INF) > nearby.get(best, INF):
				best = candidate
		picks.append(best)
	return picks


static func colors(picks: PackedInt32Array) -> Array:
	var result := []
	for pick in picks:
		var trade: Array = Catalog.TRADES[floori(pick / 3.0)]
		result.append(Color(trade[2]).lerp(Color(trade[4]), 0.64))
	return result


static func wall_ids(rows: Array, city: CityMap) -> PackedInt32Array:
	var tags := PackedInt32Array()
	for row: Array in rows:
		var mid: Vector2 = row[0]
		var n: Vector2 = row[1]
		# Sample just behind the wall, not at the projecting metal face.
		tags.append(city.fall_at(mid - n * 0.23) + 1 if city else 0)
	return tags


static func build(rows: Array, picks: PackedInt32Array, tags: PackedInt32Array,
		mobile: bool, city_name := "") -> MeshInstance3D:
	var mount := MOUNT
	if city_name == "cairo_downtown":
		# In CaireneStyle._iron_balcony the stone supports sit halfway
		# along the slab. Keep the lettering 4 cm clear of their faces.
		var bracket := 0.03 + CaireneStyle.BALCONY_OUT * 0.5
		mount = maxf(mount, bracket + 0.04 - DEPTH)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
	for i in rows.size():
		var mid: Vector2 = rows[i][0]
		var n: Vector2 = rows[i][1]
		st.set_custom(0, Color(float(tags[i]), 0, 0, 0))
		var right := Vector3(n.y, 0, -n.x)
		var facing := Vector3(n.x, 0, n.y)
		var tile := Vector2(picks[i] % 3, floori(picks[i] / 3.0))
		var width := right * (3.65 + 0.10 * (picks[i] % 5))
		var height := Vector3.DOWN * (width.length() / 4.0)
		var depth := facing * DEPTH
		# A few overlapping map footprints in Al Batha share a frontage.
		# Hang the second sign higher on those walls without moving the shop.
		var mount_y := 2.91
		if rows[i].size() > 5 and rows[i][5] >= 4.6:
			for j in i:
				if mid.distance_squared_to(rows[j][0]) < 4.1 * 4.1 and n.dot(rows[j][1]) > 0.94:
					mount_y += 1.09
					break
		var center := Vector3(mid.x, mount_y, mid.y) + facing * (mount + DEPTH * 0.5)
		# Red marks the printed face, green a permanently failed tube.
		_quad(st, center + depth * 0.5, width, height, tile, Color(1, 1 if i % 8 == 3 else 0, 0))
		_quad(st, center - depth * 0.5, -width, height)
		_quad(st, center + width * 0.5, -depth, height)
		_quad(st, center - width * 0.5, depth, height)
		_quad(st, center - height * 0.5, width, depth)
		_quad(st, center + height * 0.5, width, -depth)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var size := 1024 if mobile else 2048
	material.set_shader_parameter("artwork", load("res://assets/ui/street/signs/fascias_%d.webp" % size))
	var panels := MeshInstance3D.new()
	panels.name = "StreetLightboxes"
	st.index()
	panels.mesh = st.commit()
	panels.material_override = material
	panels.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return panels


static func _quad(st: SurfaceTool, center: Vector3, across: Vector3, down: Vector3,
		tile := Vector2.ZERO, flags := Color.BLACK) -> void:
	var normal := down.cross(across).normalized()
	for i in [0, 1, 2, 0, 2, 3]:
		var uv: Vector2 = CORNERS[i]
		st.set_normal(normal)
		st.set_color(flags)
		st.set_uv(uv)
		st.set_uv2(tile)
		st.add_vertex(center + across * (uv.x - 0.5) + down * (uv.y - 0.5))
