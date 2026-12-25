class_name NightLight
extends RefCounted
## A city's lamps by night. The phones' renderer cannot light a street with a lamp a dozen metres
## (each real light draws all it reaches again), so the lamps stood lit over streets as dark as
## without them. Here all their light is painted once, as the map is built, into one small picture
## of the district from above (alpha: the street lamps; red, green, blue: everything lower down in
## its own colour, the lanterns by the doors, the shops, the neon), and the shaders of the ground, the walls, the plants, the cars and the
## soldiers read it where they stand (night_light.gdshaderinc): one read a pixel, however many lamps.

## Metres a point of the picture covers, and its size at the most.
const PX := 1.5
const MAX := 1024
## How far a lamp and a lantern reach (m).
const LAMP_REACH := 13.0
const LANTERN_REACH := 7.5
## The picture covers the fighting area and this far round it (m): beyond, a lamp's own glow is
## all there is to see of it.
const MARGIN := 110.0
const LANTERN_COLOUR := Color(1.0, 0.62, 0.32)
## Stands for a street lamp's light in paint's list (its own channel, coloured in the shader).
const STREET := Color(0, 0, 0, 0)

## Lanterns on the houses' walls: this far from each other at the least, and from a street lamp (m).
## (The old quarters have few lamps or none, and were black by night, Cairo and Damascus.)
const LANTERN_APART := 11.0
const LAMP_APART := 9.0
const LANTERN_Y := 2.75
const LANTERN_FAR := 90.0


## The picture and where it lies: [Image (RGBA8), Vector4 (x0, z0, 1/width, 1/depth), its bytes]. `lit`: [where the
## light falls, which way it faces (zero: all round), its colour (STREET: a street lamp)] each.
static func paint(area: Rect2, lit: Array) -> Array:
	var px := maxf(PX, maxf(area.size.x, area.size.y) / MAX)
	var w := clampi(ceili(area.size.x / px), 4, MAX)
	var h := clampi(ceili(area.size.y / px), 4, MAX)
	var bytes := PackedByteArray()
	bytes.resize(w * h * 4)
	# (Called straight from here: handed on by a function between, the bytes were copied for every lamp.)
	for l: Array in lit:
		var c: Color = l[2]
		var street := c.a == 0.0
		_splat(bytes, w, Rect2i(0, 0, w, h), ((l[0] as Vector2) - area.position) / px, (LAMP_REACH if street else LANTERN_REACH) / px, l[1],
			Color(0, 0, 0, 0.8) if street else Color(c.r * 0.8, c.g * 0.8, c.b * 0.8, 0))
	# (Its edge dark: past it the last row is read on.)
	for x in w:
		bytes.encode_u32(x * 4, 0)
		bytes.encode_u32(((h - 1) * w + x) * 4, 0)
	for y in h:
		bytes.encode_u32(y * w * 4, 0)
		bytes.encode_u32((y * w + w - 1) * 4, 0)
	return [Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes),
		Vector4(area.position.x, area.position.y, 1.0 / (w * px), 1.0 / (h * px)), bytes]


## The piece of the picture within `reach` of `at` painted again with the lights in `lit`.
static func repaint(bytes: PackedByteArray, tex: ImageTexture, rect: Vector4, at: Vector2, reach: float, lit: Array) -> void:
	var w := tex.get_width()
	var h := tex.get_height()
	var px := 1.0 / (rect.z * w)
	var from := Vector2(rect.x, rect.y)
	var mid := (at - from) / px
	var r := ceili(reach / px) + 1
	var clip := Rect2i(floori(mid.x) - r, floori(mid.y) - r, r * 2 + 1, r * 2 + 1).intersection(Rect2i(1, 1, w - 2, h - 2))
	if clip.size.x <= 0 or clip.size.y <= 0:
		return
	for y in range(clip.position.y, clip.end.y):
		for x in range(clip.position.x, clip.end.x):
			bytes.encode_u32((y * w + x) * 4, 0)
	for l: Array in lit:
		var c: Color = l[2]
		var street := c.a == 0.0
		_splat(bytes, w, clip, ((l[0] as Vector2) - from) / px, (LAMP_REACH if street else LANTERN_REACH) / px, l[1],
			Color(0, 0, 0, 0.8) if street else Color(c.r * 0.8, c.g * 0.8, c.b * 0.8, 0))
	tex.update(Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, bytes))


## One lamp's light: brightest under it, gone at `reach` (points). A lantern on a wall (`out`, the
## way it faces) throws none behind it.
static func _splat(bytes: PackedByteArray, w: int, clip: Rect2i, at: Vector2, reach: float, out: Vector2, c: Color) -> void:
	var x0 := maxi(clip.position.x, floori(at.x - reach))
	var x1 := mini(clip.end.x - 1, ceili(at.x + reach))
	var street := c.a > 0.0
	var ca := c.a * 255.0
	var cr := c.r * 255.0
	var cg := c.g * 255.0
	var cb := c.b * 255.0
	var over := 1.0 / (reach * reach)
	for y in range(maxi(clip.position.y, floori(at.y - reach)), mini(clip.end.y - 1, ceili(at.y + reach)) + 1):
		var dy := y + 0.5 - at.y
		var i := (y * w + x0) * 4
		for x in range(x0, x1 + 1):
			var dx := x + 0.5 - at.x
			var k := 1.0 - (dx * dx + dy * dy) * over
			if k > 0.0:
				k = k * k * k * 0.75 + k * 0.25
				# (Two lights together are brighter, but never past full: each takes its share of what is
				# left, or a row of lamps ran into one flat white floor, Olaya.)
				if street:
					bytes[i + 3] += int(k * ca * (255 - bytes[i + 3]) * 0.0039215)
				else:
					if out != Vector2.ZERO:
						k *= clampf((dx * out.x + dy * out.y) / reach * 4.0 + 1.0, 0.0, 1.0)
					bytes[i] += int(k * cr * (255 - bytes[i]) * 0.0039215)
					bytes[i + 1] += int(k * cg * (255 - bytes[i + 1]) * 0.0039215)
					bytes[i + 2] += int(k * cb * (255 - bytes[i + 2]) * 0.0039215)
			i += 4


## Hands the picture to the shaders (`on` false, or no picture: no lamp lights anything).
static func show(tex: Texture2D, rect: Vector4, on: bool) -> void:
	if not on:
		RenderingServer.global_shader_parameter_set(&"night_power", Vector4.ONE)
	RenderingServer.global_shader_parameter_set(&"night_rect", rect if on and tex else Vector4.ZERO)
	if on and tex:
		RenderingServer.global_shader_parameter_set(&"night_map", tex)


## The houses' walls over open ground: {"at" (its middle), "dir", "out" (the way it faces), "len", "height" (the
## house's), "door" (the house's longest wall: its door is at the middle, CityMap._facade), "house" (its number
## in the map's data), "kind" ("entered": a house one walks into)} each.
static func walls(map: CityMap, area: Rect2) -> Array:
	var found := []
	var number := -1
	for b: Dictionary in map.data["buildings"]:
		number += 1
		if String(b["kind"]) not in ["house", "commercial"] or float(b["height"]) < 3.4 or OwnLandmarks.which(b) != "":
			continue
		var poly: PackedVector2Array = map._poly(b["poly"])
		if poly.size() < 3 or not area.has_point(poly[0]):
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var n := poly.size()
		var longest := 0
		for k in n:
			if poly[k].distance_to(poly[(k + 1) % n]) > poly[longest].distance_to(poly[(longest + 1) % n]):
				longest = k
		for k in n:
			var a := poly[k]
			var l := a.distance_to(poly[(k + 1) % n])
			if l < 4.0:
				continue
			var dir := (poly[(k + 1) % n] - a) / l
			var out := Vector2(dir.y, -dir.x)
			var mid := a + dir * l * 0.5
			if map._in_building(mid + out * 0.8) or map._in_building(mid + out * 2.2):
				continue
			found.append({"at": mid, "dir": dir, "out": out, "len": l, "height": float(b["height"]), "door": k == longest,
				"house": number, "kind": String(b["kind"]) if not b.get("entered", false) else "entered"})
	return found


## Where a town's lanterns hang: [place on the wall, which way it faces] each. One beside the door of
## a house, more along its other long walls, where no lamp of the street's is near and no other
## lantern.
static func door_spots(map: CityMap, faces: Array, lamps: PackedVector2Array) -> Array:
	var spots := []
	var taken := {}
	var near := func(at: Vector2, apart: float, kind: int) -> bool:
		var c := Vector2i((at / LANTERN_APART).floor())
		for y in range(-1, 2):
			for x in range(-1, 2):
				for o: Array in taken.get(c + Vector2i(x, y), []):
					if int(o[1]) == kind and at.distance_to(o[0]) < apart:
						return true
		return false
	var put := func(at: Vector2, kind: int) -> void:
		var c := Vector2i((at / LANTERN_APART).floor())
		if not taken.has(c):
			taken[c] = []
		(taken[c] as Array).append([at, kind])
	for at in lamps:
		put.call(at, 0)
	# (The doors first, then the walls between.)
	var places := []
	for w: Dictionary in faces:
		if w["door"]:
			places.append([w["at"] + w["dir"] * 1.15, w["out"]])
	for w: Dictionary in faces:
		var each := ceili(float(w["len"]) / 16.0)
		for i in each:
			places.append([w["at"] + w["dir"] * float(w["len"]) * ((i + 0.5) / each - 0.5), w["out"]])
	for p: Array in places:
		var at: Vector2 = p[0]
		var out: Vector2 = p[1]
		if near.call(at, LAMP_APART, 0) or near.call(at, LANTERN_APART, 1):
			continue
		if map._in_building(at + out * 0.8) or map._in_building(at + out * 2.2):
			continue
		put.call(at, 1)
		spots.append(p)
	return spots


## A door's lantern on its bracket: iron frame and glowing glass (CityMap._lamp_material: the grey
## metal at u 0.25, the glass that lights at night at u 0.75). It hangs LANTERN_Y up, 0.28 m out
## along -z, the way it faces.
static func lantern_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(CityMap.dark_lamp_material())
	for part: Array in [[Vector3(0, 0.24, -0.14), Vector3(0.03, 0.03, 0.3), 0.25], [Vector3(0, 0.17, -0.28), Vector3(0.2, 0.04, 0.2), 0.25],
			[Vector3(0, 0.02, -0.28), Vector3(0.14, 0.24, 0.14), 0.75], [Vector3(0, -0.12, -0.28), Vector3(0.18, 0.03, 0.18), 0.25]]:
		var box := BoxMesh.new()
		box.size = part[1]
		var arrays := box.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			st.set_normal(normals[i])
			st.set_uv(Vector2(part[2], 0.5))
			st.add_vertex(verts[i] + (part[0] as Vector3))
	return st.commit()


## How far down and how wide the light stands in the dust under a street lamp (m).
const CONE := Vector2(5.6, 2.9)


## The glare about a lit lamp: a soft sheet turned to the eye, added, and its lit glass (`glass` its size); with
## `cone` the light standing in the dust under it too (Medium and up: on Low the phone would draw the
## same pixels over and over for it).
static func halo_mesh(size: float, glass: Vector3, cone := false) -> ArrayMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# (One put out is scaled to nothing: without this it was drawn full size all the same.)
	m.billboard_keep_scale = true
	m.albedo_texture = RangeFx._soft_texture()
	m.albedo_color = Color(1.0, 0.62, 0.3, 0.5)
	# (The haze between takes from it, it does not add its own.)
	m.disable_fog = true
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color(1.0, 0.9, 0.68)
	lit.disable_fog = true
	var box := BoxMesh.new()
	box.size = glass
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, q.get_mesh_arrays())
	out.surface_set_material(0, m)
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	out.surface_set_material(1, lit)
	if cone:
		var c := CylinderMesh.new()
		c.top_radius = 0.16
		c.bottom_radius = CONE.y
		c.height = CONE.x
		c.radial_segments = 20
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		var a := c.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		for i in v.size():
			uv[i] = Vector2(uv[i].x, 0.5 - v[i].y / CONE.x)
			v[i].y -= CONE.x * 0.5 + 0.1
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		var dust := ShaderMaterial.new()
		dust.shader = load("res://scenes/maps/lamp_cone.gdshader")
		dust.set_shader_parameter("noise_tex", TimeOfDay.cloud_noise())
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(2, dust)
	return out


## Where each quarter's power box hangs: on a wall with room for it, the nearest to the middle of the
## quarter's part of the fighting area. CityLights.boxes.
static func box_spots(map: CityMap, faces: Array, lights: CityLights) -> Array:
	var out := [[], [], [], []]
	var best: Array[float] = [INF, INF, INF, INF]
	var half := map.play_half()
	for w: Dictionary in faces:
		if float(w["len"]) < 6.0:
			continue
		# (Off the door and off the wall's end.)
		var at: Vector2 = w["at"] + w["dir"] * float(w["len"]) * 0.36
		var q := lights.quarter_of(at)
		var want := lights.centre + Vector2((0.4 if q % 2 == 1 else -0.4) * half.x, (0.4 if q >= 2 else -0.4) * half.y)
		var d := at.distance_to(want)
		if d < best[q] and not map._in_building(at + w["out"] * 1.2) and not map._in_water(at + w["out"] * 1.2):
			best[q] = d
			out[q] = [Vector3(at.x + w["out"].x * 0.16, 1.35, at.y + w["out"].y * 0.16), w["out"]]
	return out


## A power box: a grey steel cabinet with its door, conduit up the wall, and the mark of the current.
static func box_model(at: Array) -> Node3D:
	var out: Vector2 = at[1]
	var root := Node3D.new()
	root.name = "PowerBox"
	root.transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), at[0])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in [[Vector3.ZERO, Vector3(0.78, 1.12, 0.26), Color(0.4, 0.45, 0.44)], [Vector3(0, 0, 0.14), Vector3(0.68, 1.0, 0.03), Color(0.5, 0.55, 0.53)],
			[Vector3(0.27, -0.05, 0.17), Vector3(0.04, 0.16, 0.04), Color(0.12, 0.12, 0.12)], [Vector3(0, 0.6, 0.02), Vector3(0.86, 0.05, 0.36), Color(0.34, 0.38, 0.37)],
			[Vector3(-0.22, 1.5, -0.06), Vector3(0.07, 1.9, 0.07), Color(0.3, 0.31, 0.31)], [Vector3(-0.08, 0.16, 0.158), Vector3(0.3, 0.3, 0.01), Color(0.95, 0.72, 0.08)]]:
		var box := BoxMesh.new()
		box.size = part[1]
		var arrays := box.get_mesh_arrays()
		st.set_color(part[2])
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			st.set_normal((arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i])
			st.add_vertex((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i] + (part[0] as Vector3))
	# The current's mark on its yellow plate.
	st.set_color(Color(0.05, 0.05, 0.05))
	st.set_normal(Vector3.BACK)
	var o := Vector3(-0.08, 0.16, 0.166)
	for p: Vector2 in [Vector2(0.045, 0.125), Vector2(-0.065, -0.02), Vector2(0.02, -0.005), Vector2(-0.045, -0.125), Vector2(0.065, 0.02), Vector2(-0.02, 0.005)]:
		st.add_vertex(o + Vector3(p.x, p.y, 0))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.metallic = 0.3
	m.roughness = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.visibility_range_end = 70.0
	root.add_child(mi)
	# Its lamp: green while the quarter has power, red when it is cut (show_box). Seen from far off, by
	# day too: it is how one finds the box.
	var led := MeshInstance3D.new()
	led.name = "Led"
	led.mesh = halo_mesh(0.7, Vector3(0.09, 0.09, 0.05))
	led.position = Vector3(0.2, 0.34, 0.17)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	led.visibility_range_end = 120.0
	root.add_child(led)
	show_box(root, true)
	return root


static func show_box(box: Node3D, on: bool) -> void:
	var mesh := (box.get_node("Led") as MeshInstance3D).mesh
	(mesh.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(0.2, 1.0, 0.35, 0.7) if on else Color(1.0, 0.12, 0.08, 0.95)
	(mesh.surface_get_material(1) as StandardMaterial3D).albedo_color = Color(0.7, 1.0, 0.75) if on else Color(1.0, 0.55, 0.5)
