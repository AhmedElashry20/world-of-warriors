extends SceneTree
## Writes a district as the Godot test bed builds it, with everything Unreal needs to draw it better:
## every material's shader and settings (not flattened, as a glTF must), the props once each with
## their places, the lamps, the signs' texts, and the collision the game was tuned on.
##   Godot --path <godot repo> --rendering-driver opengl3 --script <this file> -- <city> <out dir> [half]
## `half`: the fighting area at least this many metres each way (doors, stairs and rooms are built in it).
## Read by UWowCityLibrary (Source/WorldOfWarriorsEditor); see Tools/import_city.py.
##
## <out dir>/city.json : materials, meshes, instances, lights, texts, colliders, spawns
## <out dir>/city.bin  : the arrays city.json points into (little endian; the rules' axes, metres)
## <out dir>/fronts.json: every building's outline, floors, plaster and openings (fronts_map.gd)
## <out dir>/textures/ : the pictures made at run time (noise, sign sheets)
##
## A mesh marked "front" is a district's painted windows, doors, balconies and shop fronts: left out of
## Unreal where Tools/kit has modelled ones for the district's style (Tools/import_fronts.py).

const CELL := 48.0            # merged meshes: one per material and square of this side (m)
## What the fronts' own meshes are drawn with (city_map.gd _add_facades): windows, frames, doors, railings.
const FRONT_KINDS := ["openings", "lit_windows", "own_fronts"]

var _city: Node3D               # fronts_map.gd: a CityMap that keeps its fronts
var _town: TownMap              # (the walled town of Najd, "town": a map drawn in code, not a district)
var _map: Node3D
var _out := ""
var _bin: FileAccess
var _mats := []               # the manifest's materials
var _mat_of := {}             # material instance id -> index
var _pictures := {}           # texture instance id -> name
var _arrays := {}             # mesh id -> [[material id or null, arrays], ...]
var _merged := {}             # [material, cell x, cell z] -> builder
var _props := {}              # [mesh id, material ids] -> {mesh, places}
var _dropped := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <city> <out dir> [half]")
		quit(2)
		return
	_out = args[1]
	DirAccess.make_dir_recursive_absolute(_out.path_join("textures"))
	if args[0] == "town":
		_town = TownMap.new()
		_map = _town
		get_root().add_child(_town)
		_town.build(false)
		_export.call_deferred()
		return
	_city = (load((get_script() as Script).resource_path.get_base_dir().path_join("fronts_map.gd")) as Script).new()
	_map = _city
	get_root().add_child(_city)
	if args.size() > 2:
		_city.area_half = float(args[2])
	_city.build(args[0], false)
	_city.facades_everywhere = true
	_city.facades_done.connect(_export)


func _drop(why: String) -> void:
	_dropped[why] = int(_dropped.get(why, 0)) + 1


func _export() -> void:
	_bin = FileAccess.open(_out.path_join("city.bin"), FileAccess.WRITE)
	var lights := []
	var texts := []
	for n: Node in _map.find_children("*", "Node3D", true, false):
		if n is Label3D:
			_text(n, texts)
		elif n is OmniLight3D or n is SpotLight3D:
			_light(n, lights)
		elif n is GeometryInstance3D:
			_geometry(n)
	_map.visible = false     # (all of it is read by now: not drawn again with every name)
	_names(texts)
	var meshes := []
	for key: Array in _merged:
		var b: Dictionary = _merged[key]
		meshes.append({"name": ("Front" if key[3] else "Cell") + "_%d_%d_%d" % [key[1], key[2], key[0]], "front": key[3], "origin": [b.o.x, b.o.y, b.o.z],
			"sections": [_section(key[0], b.v, b.n, b.uv, b.uv2, b.c, b.i)]})
	var instances := []
	var pi := 0
	for key: Array in _props:
		var p: Dictionary = _props[key]
		var secs := []
		for s: Array in p.surfaces:
			var a: Array = s[1]
			var b := _new_builder(Vector3.ZERO)
			_append(b, a, Transform3D.IDENTITY)
			secs.append(_section(s[0], b.v, b.n, b.uv, b.uv2, b.c, b.i))
		meshes.append({"name": "Prop_%03d" % pi, "node": p.node, "sections": secs})
		var at := _bin.get_position()
		_bin.store_buffer((p.places as PackedFloat32Array).to_byte_array())
		instances.append({"mesh": "Prop_%03d" % pi, "at": at, "count": (p.places as PackedFloat32Array).size() / 20})
		pi += 1
	var info := {"materials": _mats, "meshes": meshes, "instances": instances, "lights": lights, "texts": texts, "colliders": _colliders()}
	info.merge(_about_town() if _town else _about_city())
	_bin.close()
	var f := FileAccess.open(_out.path_join("city.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	if _city:
		f = FileAccess.open(_out.path_join("fronts.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(_city.written(func(m: Material) -> int: return _mat_of.get(m.get_instance_id(), -1))))
		f.close()
	var placed := 0
	for i: Dictionary in instances:
		placed += int(i.count)
	print("export: %d merged meshes, %d props in %d places, %d materials, %d lights, %d texts; left out %s"
		% [_merged.size(), _props.size(), placed, _mats.size(), lights.size(), texts.size(), _dropped])
	quit(0)


func _geometry(g: GeometryInstance3D) -> void:
	# (Hidden, shadow-only, and the stand-ins drawn only from afar: Nanite needs none of them.)
	if not g.is_visible_in_tree():
		return _drop("hidden")
	if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
		return _drop("shadow only")
	if g.visibility_range_begin > 0.5:
		return _drop("far stand-ins")
	var mesh: Mesh = null
	var mm: MultiMesh = null
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D:
		mm = (g as MultiMeshInstance3D).multimesh
		mesh = mm.mesh if mm else null
	if mesh == null:
		return _drop("no mesh: " + g.get_class())
	if _town and mesh.get_aabb().size.x > 1000.0:
		return _drop("the town's plain, which is made again")
	var surfaces := _surfaces(mesh)
	var mats := []
	for s in surfaces.size():
		var m: Material = g.material_override
		if m == null and g is MeshInstance3D:
			m = (g as MeshInstance3D).get_surface_override_material(s)
		if m == null:
			m = mesh.surface_get_material(s)
		mats.append(_material(m))
	if mm == null:
		var t := g.global_transform
		for s in surfaces.size():
			var a: Array = surfaces[s]
			var c := t * _middle(a[Mesh.ARRAY_VERTEX])
			var key := [mats[s], floori(c.x / CELL), floori(c.z / CELL), String(_mats[mats[s]].kind) in FRONT_KINDS]
			if not _merged.has(key):
				_merged[key] = _new_builder(Vector3((key[1] + 0.5) * CELL, 0.0, (key[2] + 0.5) * CELL))
			_append(_merged[key], a, t)
		return
	var key := [mesh.get_instance_id(), str(mats)]
	if not _props.has(key):
		var list := []
		for s in surfaces.size():
			list.append([mats[s], surfaces[s]])
		_props[key] = {"node": String(g.name) + " " + mesh.resource_name, "surfaces": list, "places": PackedFloat32Array()}
	var places: PackedFloat32Array = _props[key].places
	var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	for i in count:
		var t := g.global_transform * mm.get_instance_transform(i)
		var c := mm.get_instance_color(i) if mm.use_colors else Color.WHITE
		var d := mm.get_instance_custom_data(i) if mm.use_custom_data else Color(0, 0, 0, 0)
		if String(_mats[mats[0]].kind) == "grass":
			# (Its shader's own stretch: a desert bush is wider than it is tall.)
			var plant := floorf((1.0 - c.a) * 4.0 + 0.5)
			if plant == 1.0 or plant == 2.0:
				t.basis = t.basis * Basis.from_scale(Vector3(1.45, 1.05, 1.45))
		places.append_array([t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z,
			t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z,
			c.r, c.g, c.b, c.a, d.r, d.g, d.b, d.a])
	_props[key].places = places


func _surfaces(mesh: Mesh) -> Array:
	var id := mesh.get_instance_id()
	if not _arrays.has(id):
		var list := []
		for s in mesh.get_surface_count():
			list.append(mesh.surface_get_arrays(s))
		_arrays[id] = list
	return _arrays[id]


func _middle(v: PackedVector3Array) -> Vector3:
	return v[v.size() / 2] if v.size() else Vector3.ZERO


func _new_builder(o: Vector3) -> Dictionary:
	return {"o": o, "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
		"uv2": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()}


func _append(b: Dictionary, a: Array, t: Transform3D) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	if v.is_empty():
		return
	var base: int = b.v.size()
	b.v.append_array(Transform3D(t.basis, t.origin - b.o) * v)
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	if n.size() != v.size():
		n.resize(v.size())
		n.fill(Vector3.UP)
	b.n.append_array(Transform3D(t.basis.inverse().transposed(), Vector3.ZERO) * n)
	for pair: Array in [["uv", Mesh.ARRAY_TEX_UV], ["uv2", Mesh.ARRAY_TEX_UV2]]:
		var uv: PackedVector2Array = a[pair[1]] if a[pair[1]] != null else PackedVector2Array()
		uv.resize(v.size())
		b[pair[0]].append_array(uv)
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	if c.size() != v.size():
		c.resize(v.size())
		c.fill(Color.WHITE)
	b.c.append_array(c)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(v.size())
		for k in v.size():
			idx[k] = k
	if base > 0:
		for k in idx.size():
			idx[k] += base
	b.i.append_array(idx)


func _section(mat: int, v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, c: PackedColorArray, i: PackedInt32Array) -> Dictionary:
	var at := _bin.get_position()
	_bin.store_buffer(v.to_byte_array())
	_bin.store_buffer(n.to_byte_array())
	_bin.store_buffer(uv.to_byte_array())
	_bin.store_buffer(uv2.to_byte_array())
	var rgba := PackedByteArray()
	rgba.resize(c.size() * 4)
	for k in c.size():
		rgba.encode_u32(k * 4, c[k].to_abgr32())
	_bin.store_buffer(rgba)
	_bin.store_buffer(i.to_byte_array())
	return {"material": mat, "at": at, "vertices": v.size(), "indices": i.size()}


func _material(m: Material) -> int:
	var id := m.get_instance_id() if m else 0
	if _mat_of.has(id):
		return _mat_of[id]
	var e := {"kind": "none", "params": {}, "textures": {}}
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		e.kind = sm.shader.resource_path.get_file().get_basename()
		if e.kind == "":
			e.kind = "inline"
			e["code"] = sm.shader.code
		for p: Dictionary in sm.shader.get_shader_uniform_list():
			var v: Variant = sm.get_shader_parameter(p.name)
			if v == null:
				v = RenderingServer.shader_get_parameter_default(sm.shader.get_rid(), p.name)
			if v is Texture2D:
				e.textures[p.name] = _picture(v)
			elif v is Color:
				e.params[p.name] = [v.r, v.g, v.b, v.a]
			elif v is Vector2:
				e.params[p.name] = [v.x, v.y]
			elif v is Vector3:
				e.params[p.name] = [v.x, v.y, v.z]
			elif v is Vector4:
				e.params[p.name] = [v.x, v.y, v.z, v.w]
			elif v is float or v is int or v is bool:
				e.params[p.name] = float(v)
			elif v is PackedColorArray or v is PackedVector3Array:
				var l := []
				for x: Variant in v:
					l.append([x.r, x.g, x.b] if x is Color else [x.x, x.y, x.z])
				e.params[p.name] = l
	elif m is StandardMaterial3D:
		var s := m as StandardMaterial3D
		e.kind = "standard"
		e["name"] = s.resource_name
		e.params = {"albedo": [s.albedo_color.r, s.albedo_color.g, s.albedo_color.b, s.albedo_color.a],
			"vertex_colour": float(s.vertex_color_use_as_albedo), "vertex_srgb": float(s.vertex_color_is_srgb),
			"roughness": s.roughness, "metallic": s.metallic, "transparency": float(s.transparency),
			"cutoff": s.alpha_scissor_threshold, "two_sided": float(s.cull_mode == BaseMaterial3D.CULL_DISABLED),
			"unlit": float(s.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED), "triplanar": float(s.uv1_triplanar),
			"uv_scale": [s.uv1_scale.x, s.uv1_scale.y, s.uv1_scale.z], "rough_channel": float(s.roughness_texture_channel),
			"emission": [s.emission.r, s.emission.g, s.emission.b, s.emission_energy_multiplier if s.emission_enabled else 0.0]}
		for t: Array in [["albedo_tex", s.albedo_texture], ["normal_tex", s.normal_texture if s.normal_enabled else null],
				["rough_tex", s.roughness_texture], ["metal_tex", s.metallic_texture], ["ao_tex", s.ao_texture if s.ao_enabled else null]]:
			if t[1]:
				e.textures[t[0]] = _picture(t[1])
	_mats.append(e)
	_mat_of[id] = _mats.size() - 1
	return _mats.size() - 1


## A picture's place: its path in the Godot repo, or the file written for one made at run time.
func _picture(t: Texture2D) -> String:
	if t.resource_path.begins_with("res://") and not "::" in t.resource_path:
		return t.resource_path
	var id := t.get_instance_id()
	if not _pictures.has(id):
		var name := "made_%02d.png" % _pictures.size()
		var img := t.get_image()
		if img == null:
			_pictures[id] = ""
		else:
			if img.is_compressed():
				img.decompress()
			img.save_png(_out.path_join("textures").path_join(name))
			_pictures[id] = "textures/" + name
	return _pictures[id]


func _light(l: Light3D, into: Array) -> void:
	var p := l.global_position
	var d := -l.global_basis.z
	into.append({"kind": "spot" if l is SpotLight3D else "omni", "at": [p.x, p.y, p.z], "to": [d.x, d.y, d.z],
		"colour": [l.light_color.r, l.light_color.g, l.light_color.b], "energy": l.light_energy,
		"range": (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range,
		"on": l.is_visible_in_tree()})


func _text(l: Label3D, into: Array) -> void:
	var t := l.global_transform
	into.append({"text": l.text, "basis": [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z],
		"at": [t.origin.x, t.origin.y, t.origin.z], "size": l.font_size * l.pixel_size, "width": l.width * l.pixel_size,
		"colour": [l.modulate.r, l.modulate.g, l.modulate.b], "node": String(l.name), "shown": l.is_visible_in_tree()})


## The street signs' names, shaped and set here (Unreal's text in the world does not join Arabic
## letters): each once on a sheet, white on the plate's blue, and a face with it for every sign.
func _names(texts: Array) -> void:
	if texts.is_empty():
		return
	const TILE := Vector2i(1024, 96)
	const ACROSS := 4
	const HIGH := 0.46     # metres of the plate a tile covers
	var signs: Script = load("res://scenes/maps/styles/riyadh_streets.gd")
	# The plate's blue as Unreal shows it (measured on a picture: the plate's paint is darker there
	# than its number, so the names' ground would stand out on it as a lighter box).
	var full: Color = signs.SIGN_BLUE.srgb_to_linear()
	var blue := Color(full.r * 0.25, full.g * 0.52, full.b * 0.62).linear_to_srgb()
	var px := TILE.y / HIGH
	var place := {}
	for t: Dictionary in texts:
		if not place.has(t.text):
			place[t.text] = place.size()
	var size := Vector2i(TILE.x * ACROSS, nearest_po2(ceili(float(place.size()) / ACROSS) * TILE.y))
	var view := SubViewport.new()
	view.size = TILE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	# (Drawn by hand, now: macOS gives no frames to a window behind others, so none is waited for.)
	var ink := RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(ink, view.find_world_2d().canvas)
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var tall := roundi(float(texts[0].size) * px * 0.88)     # (a little air round the letters)
	var step: float = font.get_height(tall) - 14.0 * tall / signs.SIGN_FONT
	var wide := {}
	var sheet := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	sheet.fill(blue)
	for text: String in place:
		var lines := text.split("\n")
		var y: float = (TILE.y - step * (lines.size() - 1) - font.get_height(tall)) * 0.5 + font.get_ascent(tall)
		var w := 0.0
		RenderingServer.canvas_item_clear(ink)
		RenderingServer.canvas_item_add_rect(ink, Rect2(Vector2.ZERO, TILE), blue)
		for line in lines:
			font.draw_string(ink, Vector2(0.0, y), line, HORIZONTAL_ALIGNMENT_CENTER, TILE.x, tall, Color(0.97, 0.97, 0.97))
			w = maxf(w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x)
			y += step
		RenderingServer.force_draw(false)
		var one := view.get_texture().get_image()
		one.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(one, Rect2i(Vector2i.ZERO, TILE), Vector2i(place[text] % ACROSS, place[text] / ACROSS) * TILE)
		wide[text] = minf(w + 8.0, TILE.x)
	sheet.save_png(_out.path_join("textures/street_names.png"))
	RenderingServer.free_rid(ink)
	view.queue_free()
	_mats.append({"kind": "street_names", "params": {}, "textures": {"albedo_tex": "textures/street_names.png"}})
	for t: Dictionary in texts:
		var b: Array = t.basis
		var x := Vector3(b[0], b[1], b[2])
		var y := Vector3(b[3], b[4], b[5])
		var z := Vector3(b[6], b[7], b[8])
		var o := Vector3(t.at[0], t.at[1], t.at[2])
		var half: float = wide[t.text] / px * 0.5
		var mid := Vector2((place[t.text] % ACROSS + 0.5) * TILE.x, (place[t.text] / ACROSS + 0.5) * TILE.y)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var v := PackedVector3Array()
		var uv := PackedVector2Array()
		for c: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			v.append(o + x * (c.x * half) + y * (c.y * HIGH * 0.5))
			uv.append((mid + Vector2(c.x * wide[t.text] * 0.5, -c.y * TILE.y * 0.5)) / Vector2(size))
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([z, z, z, z])
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		var key := [_mats.size() - 1, floori(o.x / CELL), floori(o.z / CELL), false]
		if not _merged.has(key):
			_merged[key] = _new_builder(Vector3((key[1] + 0.5) * CELL, 0.0, (key[2] + 0.5) * CELL))
		_append(_merged[key], a, Transform3D.IDENTITY)
	print("export: %d street names on a sheet of %s, %d signs" % [place.size(), size, texts.size()])


## Boxes as [middle, half sizes, basis]; everything else as triangles in the bin file.
func _colliders() -> Dictionary:
	var boxes := PackedFloat32Array()
	var tris := PackedVector3Array()
	var skipped := {}
	for c: CollisionShape3D in _map.find_children("*", "CollisionShape3D", true, false):
		if c.disabled or c.shape == null or not c.get_parent() is StaticBody3D:
			continue
		# (Only what stops a soldier: the world's own layer.)
		var t := c.global_transform
		var s := c.shape
		if s is BoxShape3D:
			var b := t.basis
			var h := (s as BoxShape3D).size
			# (The town's unseen walls: in Unreal its desert goes on, Tools/make_town_desert.py.)
			if _town and h.y == 30.0 and maxf(h.x, h.z) == TownMap.HALF * 2.0:
				continue
			boxes.append_array([b.x.x * h.x, b.x.y * h.x, b.x.z * h.x, b.y.x * h.y, b.y.y * h.y, b.y.z * h.y,
				b.z.x * h.z, b.z.y * h.z, b.z.z * h.z, t.origin.x, t.origin.y, t.origin.z])
		elif s is ConcavePolygonShape3D:
			tris.append_array(t * (s as ConcavePolygonShape3D).get_faces())
		elif s is HeightMapShape3D:
			var hm := s as HeightMapShape3D
			var w := hm.map_width
			var d := hm.map_depth
			var data := hm.map_data
			for j in d - 1:
				for i in w - 1:
					var q := []
					for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						q.append(t * Vector3(i + o.x - (w - 1) * 0.5, data[(j + o.y) * w + i + o.x], j + o.y - (d - 1) * 0.5))
					tris.append_array(PackedVector3Array([q[0], q[1], q[2], q[0], q[2], q[3]]))
		else:
			var m := s.get_debug_mesh()
			if m and s is CylinderShape3D:
				var cy := CylinderMesh.new()
				cy.top_radius = (s as CylinderShape3D).radius
				cy.bottom_radius = cy.top_radius
				cy.height = (s as CylinderShape3D).height
				cy.radial_segments = 8
				cy.rings = 0
				tris.append_array(t * cy.get_faces())
			elif s is ConvexPolygonShape3D:
				var pts := (s as ConvexPolygonShape3D).points
				var q := ConvexPolygonShape3D.new()
				q.points = pts
				var lo := pts[0]
				var hi := pts[0]
				for p in pts:
					lo = lo.min(p)
					hi = hi.max(p)
				var h := hi - lo
				var b := t.basis
				var o := t * ((lo + hi) * 0.5)
				boxes.append_array([b.x.x * h.x, b.x.y * h.x, b.x.z * h.x, b.y.x * h.y, b.y.y * h.y, b.y.z * h.y,
					b.z.x * h.z, b.z.y * h.z, b.z.z * h.z, o.x, o.y, o.z])
			else:
				skipped[s.get_class()] = int(skipped.get(s.get_class(), 0)) + 1
	var at := _bin.get_position()
	_bin.store_buffer(boxes.to_byte_array())
	var at2 := _bin.get_position()
	_bin.store_buffer(tris.to_byte_array())
	print("export: collision %d boxes, %d triangles, skipped %s" % [boxes.size() / 12, tris.size() / 3, skipped])
	return {"boxes_at": at, "boxes": boxes.size() / 12, "tris_at": at2, "tris": tris.size() / 3}


func _about_city() -> Dictionary:
	return {
		"city": _city.data.get("city", ""), "city_ar": _city.data.get("city_ar", ""),
		"district": _city.data.get("district", ""), "district_ar": _city.data.get("district_ar", ""),
		"style": _city.data.get("style", ""), "size": _city.data.get("size", []), "credits": _city.data.get("credits", []),
		"spawns": _spawns(), "landmark": _landmark(), "streets": _flat(_city.waypoints), "loot": _loot(),
		"play": {"centre": [_city.play_centre().x, _city.play_centre().y], "half": [_city.play_half().x, _city.play_half().y]},
	}


## The walled town: fought over round its square, from its east and west gates (range.gd TEAM_SPAWNS).
func _about_town() -> Dictionary:
	var sides := [[], []]
	for w: Vector3 in _town.waypoints:
		if absf(w.x) > 40.0:
			sides[0 if w.x < 0.0 else 1].append([w.x, 0.1, w.z])
	var loot := []
	for h: Dictionary in _town.open_houses:
		var t: Transform3D = h["at"]
		for q: Vector2 in [Vector2(-0.25, -0.2), Vector2(0.25, 0.2)]:
			var p := t * Vector3(q.x * float(h["w"]), 0.1, q.y * float(h["d"]))
			loot.append([p.x, p.y, p.z])
	return {
		"city": "Najd", "city_ar": "نجد", "district": "The walled town", "district_ar": "البلدة المسوّرة", "style": "najdi",
		"size": [TownMap.HALF * 2.0, TownMap.HALF * 2.0], "credits": [], "spawns": [], "streets": _flat(_town.waypoints), "loot": loot,
		"landmark": {"at": [0.0, 0.0], "ar": "الساحة", "en": "the square", "sides": sides},
		"play": {"centre": [0.0, 0.0], "half": [TownMap.HALF - 6.0, TownMap.HALF - 6.0]}, "rim": _rim(),
	}


## The town's ground at its edge, a height a metre: north, east, south, west (x or z rising).
func _rim() -> Array:
	var out := [[], [], [], []]
	var h := TownMap.HALF
	for k in int(h * 2.0) + 1:
		var t := k - h
		for s: Array in [[0, t, -h], [1, h, t], [2, t, h], [3, -h, t]]:
			(out[s[0]] as Array).append(TownMap.height_at(s[1], s[2]))
	return out


## Where the fight is held: the landmark's place, its names, and the street points each side starts from.
func _landmark() -> Dictionary:
	var lm: Dictionary = _city.landmark()
	if lm.is_empty():
		var c: Vector2 = _city.play_centre()
		var sides: Array = _city.landmark_sides(c)
		if (sides[0] as Array).size() < 3 or (sides[1] as Array).size() < 3:
			sides = _city.landmark_sides_straight(c)
		lm = {"pos": c, "ar": "", "en": "", "spawns": sides}
	return {"at": [lm["pos"].x, lm["pos"].y], "ar": lm["ar"], "en": lm["en"], "sides": [_flat(lm["spawns"][0]), _flat(lm["spawns"][1])]}


## The places the houses keep their loot (range.gd _place_loot): in the rooms, on every other roof.
func _loot() -> Array:
	var out := []
	var roofs := 0
	for hs: Dictionary in _city.house_spots:
		if hs.has("loot"):
			out.append_array(_flat(hs["loot"]))
			continue
		if hs.get("roof", false):
			roofs += 1
			if roofs % 2:
				continue
		out.append_array(_flat([hs["to"]]))
	return out


func _flat(points: Variant) -> Array:
	var out := []
	for p: Vector3 in points:
		out.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)])
	return out


func _spawns() -> Array:
	var out := []
	for team: Variant in _city.team_spawns:
		var l := []
		for p: Variant in team:
			l.append([p.x, p.y, p.z] if p is Vector3 else [p.x, 0.0, p.y])
		out.append(l)
	return out
