class_name CarModel
extends RefCounted
## The drivable car's look (our own, built in code): a sedan 4.6 m long, nose to -Z, made from its
## side profile drawn out across its width: the body (bumper, hood, belt line, trunk) in paint, the
## cabin narrower above it in dark glass under a painted roof, round wheels with silver rims,
## headlights and tail lights that glow, a black grille and the mirrors.

## The body's side profile (z, y), round its edge: front bumper, hood, windscreen's foot, the belt
## line along the doors, the rear window's foot, the trunk, the rear bumper.
const BODY := [Vector2(-2.28, 0.3), Vector2(-2.3, 0.62), Vector2(-2.12, 0.8), Vector2(-0.86, 0.92),
	Vector2(1.42, 0.96), Vector2(2.18, 0.9), Vector2(2.3, 0.62), Vector2(2.28, 0.3)]
## The cabin's profile above the belt line: the windscreen raked back, the roof, the rear window.
const CABIN := [Vector2(-0.86, 0.92), Vector2(-0.22, 1.42), Vector2(0.78, 1.43), Vector2(1.42, 0.96)]
const WHEEL_Z := 1.42
const WHEEL_R := 0.33


## A pickup, 5.2 m long: the side profile of its nose and the cab's lower half (the bed behind is
## open, its sides and tailgate boxes, see build_pickup), and the cab's glass above.
const PICKUP_NOSE := [Vector2(-2.58, 0.36), Vector2(-2.6, 0.75), Vector2(-2.38, 0.98), Vector2(-1.15, 1.08),
	Vector2(0.15, 1.08), Vector2(0.15, 0.36)]
const PICKUP_CAB := [Vector2(-1.15, 1.08), Vector2(-0.62, 1.68), Vector2(0.05, 1.7), Vector2(0.15, 1.08)]
const PICKUP_WHEEL_Z := [-1.62, 1.55]
const PICKUP_WHEEL_R := 0.38


## The real sedan and pickup (assets/vehicles: Comrade1280's "Generic passenger car pack", CC BY
## 4.0), each made one mesh (a surface per material, the four wheels in one) for the parked rows,
## the body's paint grey (a copy of its texture, *_body_grey.png) so each instance's colour paints
## it. Facing as the shapes below.
const SEDAN_SCENE := "res://assets/vehicles/sedan_01/sedan_01.glb"
const SEDAN_GREY := "res://assets/vehicles/sedan_01/sedan_01_body_grey.png"
const PICKUP_SCENE := "res://assets/vehicles/pickup_01/pickup_01.glb"
const PICKUP_GREY := "res://assets/vehicles/pickup_01/pickup_01_body_grey.png"
## Turned as the shapes below face (measured: with PI the near car faced the other way from the far
## shape it turns into).
const MODEL_TURN := 0.0
static var _sedan_model: ArrayMesh
static var _pickup_model: ArrayMesh

## Our own cars (tools/assets/blender/own/make_cars.py; Dec 25, the owner of the ask: "design them
## yourself, buy nothing"): drawn here in code, no real make. Each is one mesh of two surfaces, the car
## and its glass (the pack's had four), its cabin fitted out behind clear glass, and a far shape of
## one. OWN false brings the pack's back: its files stay where they were.
const OWN := true
const OWN_DIR := "res://assets/vehicles/own/"
## The two saloons: today's, and the square-cut one of thirty years ago.
const SALOONS := ["sedan", "classic"]
static var _own := {}


## The own car `style` ("sedan", "classic", "pickup") as one mesh painted by each instance's colour:
## near, or `far` (one surface).
static func own_mesh(style: String, far := false) -> ArrayMesh:
	var key := style + ("/far" if far else "/near")
	if _own.has(key):
		return _own[key]
	var root: Node = (load("%s%s/%s.glb" % [OWN_DIR, style, style]) as PackedScene).instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		for s in mesh.get_surface_count():
			var glass := mesh.surface_get_material(s).resource_name == "Glass"
			mesh.surface_set_material(s, own_material(style, glass))
		_own[style + "/" + String(mi.name)] = mesh
	root.free()
	return _own[key]


static func own_material(style: String, glass := false) -> ShaderMaterial:
	var key := "mat/%s/%s" % [style, glass]
	if _own.has(key):
		return _own[key]
	var mat := ShaderMaterial.new()
	mat.resource_name = "Glass" if glass else "Body"
	mat.shader = load("res://scenes/range/own_car_glass.gdshader" if glass else "res://scenes/range/own_car.gdshader")
	var base := "%s%s/%s" % [OWN_DIR, style, style]
	mat.set_shader_parameter("diff", load(MobileRes.pick(base + "_diff_2k.png")))
	mat.set_shader_parameter("mre", load(base + "_mre_1k.png"))
	if not glass:
		mat.set_shader_parameter("nor", load(base + "_nor_1k.png"))
		mat.set_shader_parameter("by_instance", true)
	_own[key] = mat
	return mat


## How many saloons in a hundred are the old square one, by a city's style (and name).
const CLASSICS := {"cairene": 45, "baghdadi": 45, "damascene": 50, "maghrebi": 40, "hijazi": 22, "najdi": 15, "gulf": 12, "gulf_modern": 0}
## The taxis' paints (Baghdad's orange, Algiers' and Khartoum's yellow, old Cairo's black): the old saloon.
const TAXIS := [Color(0.92, 0.48, 0.12), Color(0.92, 0.74, 0.14), Color(0.88, 0.7, 0.12), Color(0.95, 0.76, 0.1), Color(0.1, 0.1, 0.11)]


## The parked saloons at `xforms` sorted into their styles: {style: [places, colours]}. By each one's
## place, the same on every machine; a taxi's paint (TAXIS) goes on the old one.
static func sort_saloons(xforms: Array[Transform3D], colours: Array[Color], classics: int) -> Dictionary:
	var out := {}
	for i in xforms.size():
		var o := xforms[i].origin
		var h := absi(hash(Vector2i(roundi(o.x * 3.0) + 17, roundi(o.z * 3.0))))
		var style: String = SALOONS[1] if h % 100 < classics or colours[i] in TAXIS else SALOONS[0]
		if not out.has(style):
			out[style] = [[] as Array[Transform3D], [] as Array[Color]]
		(out[style][0] as Array[Transform3D]).append(xforms[i])
		(out[style][1] as Array[Color]).append(colours[i])
	return out


## What to draw for the parked `xforms` (saloons or pickups): [[near mesh, far mesh, places, colours]].
static func parked_sets(xforms: Array[Transform3D], colours: Array[Color], pickup: bool, classics := 0) -> Array:
	if xforms.is_empty():
		return []
	if not OWN:
		return [[pickup_model() if pickup else sedan_model(), parked_pickup_mesh() if pickup else parked_mesh(), xforms, colours]]
	if pickup:
		return [[own_mesh("pickup"), own_mesh("pickup", true), xforms, colours]]
	var out := []
	var by := sort_saloons(xforms, colours, classics)
	for style: String in by:
		out.append([own_mesh(style), own_mesh(style, true), by[style][0], by[style][1]])
	return out


static func sedan_model() -> ArrayMesh:
	if _sedan_model == null:
		_sedan_model = _model_mesh(SEDAN_SCENE, SEDAN_GREY)
	return _sedan_model


static func pickup_model() -> ArrayMesh:
	if _pickup_model == null:
		_pickup_model = _model_mesh(PICKUP_SCENE, PICKUP_GREY)
	return _pickup_model


static func _model_mesh(scene_path: String, grey_path: String) -> ArrayMesh:
	var root: Node3D = (load(scene_path) as PackedScene).instantiate()
	var by_mat := {}
	var turn := Transform3D(Basis(Vector3.UP, MODEL_TURN), Vector3.ZERO)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		# Its place in the model, from the parents' transforms (not in a tree: no global ones).
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var key := mat.resource_name if mat else "none"
			if not by_mat.has(key):
				var st := SurfaceTool.new()
				by_mat[key] = [st, mat]
			(by_mat[key][0] as SurfaceTool).append_from(mi.mesh, s, turn * xf)
	root.free()
	# (Through an ImporterMesh, which makes the lower details as the import does: joined by
	# SurfaceTool the parts had none, and a Cairo street view drew 106 thousand triangles of parked
	# cars and 63 thousand again in their shadows, Dec 16.)
	var mesh := ImporterMesh.new()
	for key: String in by_mat:
		var st: SurfaceTool = by_mat[key][0]
		var mat: BaseMaterial3D = (by_mat[key][1] as BaseMaterial3D).duplicate() if by_mat[key][1] else StandardMaterial3D.new()
		if key.begins_with("Body"):
			# The paint: grey, coloured by the instance.
			mat.albedo_texture = load(grey_path)
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mat.metallic = 0.35
			mat.roughness = 0.35
		mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, mat, key)
	mesh.generate_lods(25.0, 60.0, [])
	return mesh.get_mesh()


## The drivable car's look: the real sedan (as sedan_model) in `paint`, its glass clear enough to
## see the driver and passengers.
static func build_real(parent: Node3D, paint: Color, pickup := false) -> Node3D:
	if OWN:
		var own := MeshInstance3D.new()
		var style := "pickup" if pickup else "sedan"
		own.mesh = own_mesh(style)
		parent.add_child(own)
		for i in own.mesh.get_surface_count():
			if own.mesh.surface_get_material(i).resource_name == "Body":
				own.set_surface_override_material(i, own_painted(style, paint))
		return own
	var mi := MeshInstance3D.new()
	mi.mesh = pickup_model() if pickup else sedan_model()
	parent.add_child(mi)
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
		if m == null:
			continue
		if m.resource_name.begins_with("Body"):
			var own := m.duplicate() as BaseMaterial3D
			own.vertex_color_use_as_albedo = false
			own.albedo_color = paint
			mi.set_surface_override_material(i, own)
		elif m.resource_name.begins_with("Glass"):
			var glass := m.duplicate() as BaseMaterial3D
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.albedo_color = Color(0.1, 0.13, 0.15, 0.38)
			glass.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.set_surface_override_material(i, glass)
	return mi


## One own car's paint as its own material (a car that is driven, the lobby's), kept by colour.
static func own_painted(style: String, paint: Color) -> ShaderMaterial:
	var key := "paint/%s/%s" % [style, paint.to_html()]
	if not _own.has(key):
		var m := own_material(style).duplicate() as ShaderMaterial
		m.set_shader_parameter("by_instance", false)
		m.set_shader_parameter("paint", paint)
		_own[key] = m
	return _own[key]


static var _parked: ArrayMesh
static var _parked_pickup: ArrayMesh
## The pickup as one mesh for the parked rows, painted by each instance's colour.
static func parked_pickup_mesh() -> ArrayMesh:
	if _parked_pickup:
		return _parked_pickup
	var holder := Node3D.new()
	var root := build_pickup(holder, Color.WHITE)
	_paint_by_instance(root)
	_parked_pickup = one_surface(MapKit.merge_nodes(holder))
	holder.free()
	return _parked_pickup


static func _paint_by_instance(root: Node3D) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as StandardMaterial3D
		if m and m.albedo_color == Color.WHITE and m.metallic < 0.5:
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true


## A pickup truck (our own, as the sedan): nose and cab in paint, dark glass, an open bed with a
## floor and sides, big tyres, lights.
static func build_pickup(parent: Node3D, paint: Color) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = paint
	body_mat.metallic = 0.35
	body_mat.roughness = 0.4
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.07, 0.09, 0.11)
	glass_mat.metallic = 0.8
	glass_mat.roughness = 0.08
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.05, 0.05, 0.05)
	dark_mat.roughness = 0.85
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.7, 0.71, 0.73)
	chrome.metallic = 0.9
	chrome.roughness = 0.25
	# The nose and the cab's lower half, full width; the bed's two sides and its tailgate.
	_add(root, _extrude(PackedVector2Array(PICKUP_NOSE), 0.95, -0.95), body_mat)
	for x: float in [-0.95, 0.83]:
		_add(root, _box(Vector3(x, 0.5, 0.15), Vector3(x + 0.12, 1.12, 2.58)), body_mat)
	_add(root, _box(Vector3(-0.95, 0.5, 2.48), Vector3(0.95, 1.1, 2.6)), body_mat)
	_add(root, _box(Vector3(-0.95, 0.36, 0.15), Vector3(0.95, 0.56, 2.6)), dark_mat)
	# The cab's glass, a little in from the sides, under a painted roof.
	var cab := PackedVector2Array(PICKUP_CAB)
	cab.append(Vector2(0.15, 1.08))
	_add(root, _extrude(cab, 0.82, -0.82), glass_mat)
	_add(root, _box(Vector3(-0.8, 1.67, -0.6), Vector3(0.8, 1.72, 0.05)), body_mat)
	_add(root, _box(Vector3(-0.55, 0.5, -2.62), Vector3(0.55, 0.72, -2.57)), dark_mat)
	var head := StandardMaterial3D.new()
	head.albedo_color = Color(1.0, 0.97, 0.88)
	head.emission_enabled = true
	head.emission = Color(1.0, 0.95, 0.8)
	head.emission_energy_multiplier = 0.6
	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color(0.6, 0.04, 0.03)
	tail.emission_enabled = true
	tail.emission = Color(0.8, 0.05, 0.03)
	tail.emission_energy_multiplier = 0.5
	for x: float in [-0.72, 0.72]:
		_add(root, _box(Vector3(x - 0.17, 0.74, -2.61), Vector3(x + 0.17, 0.88, -2.52)), head)
		_add(root, _box(Vector3(x * 1.2 - 0.06, 0.8, 2.6), Vector3(x * 1.2 + 0.06, 1.05, 2.64)), tail)
	var tyre := CylinderMesh.new()
	tyre.top_radius = PICKUP_WHEEL_R
	tyre.bottom_radius = PICKUP_WHEEL_R
	tyre.height = 0.28
	tyre.radial_segments = 18
	var rim := CylinderMesh.new()
	rim.top_radius = PICKUP_WHEEL_R * 0.55
	rim.bottom_radius = PICKUP_WHEEL_R * 0.55
	rim.height = 0.29
	rim.radial_segments = 12
	for z: float in PICKUP_WHEEL_Z:
		for x: float in [-0.9, 0.9]:
			for pair: Array in [[tyre, dark_mat], [rim, chrome]]:
				var w := MeshInstance3D.new()
				w.mesh = pair[0]
				w.material_override = pair[1]
				w.position = Vector3(x, PICKUP_WHEEL_R, z)
				w.rotation.z = PI * 0.5
				root.add_child(w)
	return root
## The same car as one mesh for the parked rows (a MultiMesh each): its paint is white, taken from
## each instance's colour instead (the body's material uses it; glass, tyres, lights do not).
static func parked_mesh() -> ArrayMesh:
	if _parked:
		return _parked
	var holder := Node3D.new()
	var root := build(holder, Color.WHITE)
	_paint_by_instance(root)
	_parked = one_surface(MapKit.merge_nodes(holder))
	holder.free()
	return _parked


## `mesh` (a surface per plain StandardMaterial3D) as one surface drawn by parked_car.gdshader, each
## vertex carrying its surface's index in UV.x and the materials passed as the shader's uniforms:
## a far car was seven draw calls (and seven again in each shadow pass), now one. Returned as it is
## when a material is not of the plain kind the shader draws the same way (a texture, transparency,
## another cull or shading mode, a specular other than 0.5).
const PARKED_SHADER := "res://scenes/range/parked_car.gdshader"
const PARKED_PARTS := 8
static func one_surface(mesh: ArrayMesh) -> ArrayMesh:
	if mesh.get_surface_count() < 2 or mesh.get_surface_count() > PARKED_PARTS:
		return mesh
	var albedos := PackedVector3Array()
	var params := PackedVector3Array()
	var emissions := PackedVector3Array()
	var energies := PackedFloat32Array()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	# (The surfaces last to first: where two parts' faces lie in one plane, the one the separate
	# surfaces showed is drawn last. In that order a picture of 20 far cars differed from the seven
	# surfaces' in 54 of 921,600 pixels; first to last, 710.)
	var count := mesh.get_surface_count()
	for part in count:
		var s := count - 1 - part
		var m := mesh.surface_get_material(s) as StandardMaterial3D
		if m == null or not plain(m):
			return mesh
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if a[Mesh.ARRAY_NORMAL] == null or a[Mesh.ARRAY_COLOR] != null:
			return mesh
		var base := verts.size()
		verts.append_array(v)
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		for k in v.size():
			uvs.append(Vector2(part, 0.0))
		var own: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if own.is_empty():
			for k in v.size():
				idx.append(base + k)
		else:
			for k: int in own:
				idx.append(base + k)
		var c := m.albedo_color
		albedos.append(Vector3(c.r, c.g, c.b))
		params.append(Vector3(m.metallic, m.roughness, 1.0 if m.vertex_color_use_as_albedo else 0.0))
		emissions.append(Vector3(m.emission.r, m.emission.g, m.emission.b))
		energies.append(m.emission_energy_multiplier if m.emission_enabled else 0.0)
	for k in range(mesh.get_surface_count(), PARKED_PARTS):
		albedos.append(Vector3.ZERO)
		params.append(Vector3.ZERO)
		emissions.append(Vector3.ZERO)
		energies.append(0.0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = load(PARKED_SHADER)
	mat.set_shader_parameter("albedos", albedos)
	mat.set_shader_parameter("params", params)
	mat.set_shader_parameter("emissions", emissions)
	mat.set_shader_parameter("energies", energies)
	out.surface_set_material(0, mat)
	return out


## Whether StandardMaterial3D `m` is drawn by parked_car.gdshader as by its own: plain colours lit
## per pixel, opaque, back faces culled, the default lighting models.
static func plain(m: StandardMaterial3D) -> bool:
	return m.albedo_texture == null and m.metallic_texture == null and m.roughness_texture == null and m.emission_texture == null \
			and not m.normal_enabled and not m.rim_enabled and not m.clearcoat_enabled and not m.anisotropy_enabled \
			and not m.ao_enabled and not m.heightmap_enabled and not m.subsurf_scatter_enabled and not m.backlight_enabled \
			and not m.refraction_enabled and not m.detail_enabled \
			and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and m.albedo_color.a >= 1.0 \
			and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and m.cull_mode == BaseMaterial3D.CULL_BACK \
			and m.diffuse_mode == BaseMaterial3D.DIFFUSE_BURLEY and m.specular_mode == BaseMaterial3D.SPECULAR_SCHLICK_GGX \
			and m.blend_mode == BaseMaterial3D.BLEND_MODE_MIX and m.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY \
			and is_equal_approx(m.metallic_specular, 0.5) and not m.use_point_size \
			and m.uv1_scale == Vector3.ONE and m.uv1_offset == Vector3.ZERO and not m.uv1_triplanar \
			and m.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and not m.grow and not m.disable_receive_shadows \
			and not m.disable_ambient_light and not m.disable_fog and not m.disable_specular_occlusion \
			and m.emission_operator == BaseMaterial3D.EMISSION_OP_ADD and not m.fixed_size and m.render_priority == 0 \
			and m.next_pass == null


## `clear_glass`: tinted glass one sees the people inside through (the cars that are driven; the
## parked ones, always empty, keep the dark glass, drawn without transparency).
static func build(parent: Node3D, paint: Color, clear_glass := false) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = paint
	body_mat.metallic = 0.45
	body_mat.roughness = 0.32
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.07, 0.09, 0.11)
	glass_mat.metallic = 0.8
	glass_mat.roughness = 0.08
	if clear_glass:
		glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass_mat.albedo_color = Color(0.1, 0.13, 0.15, 0.38)
		glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.05, 0.05, 0.05)
	dark_mat.roughness = 0.85
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.75, 0.76, 0.78)
	chrome.metallic = 0.9
	chrome.roughness = 0.25
	_add(root, _extrude(PackedVector2Array(BODY), 0.9, -0.9), body_mat)
	# The cabin, a little in from the sides (the body is wider at the doors than at the windows).
	var cab := PackedVector2Array(CABIN)
	cab.append(Vector2(1.2, 0.92))
	cab.append(Vector2(-0.7, 0.92))
	_add(root, _extrude(cab, 0.78, -0.78), glass_mat)
	# The roof over it in paint, and the pillars between the glass.
	_add(root, _box(Vector3(-0.74, 1.41, -0.2), Vector3(0.74, 1.45, 0.76)), body_mat)
	for x: float in [-0.77, 0.77]:
		_add(root, _box(Vector3(x - 0.02, 0.92, 0.2), Vector3(x + 0.02, 1.42, 0.3)), body_mat)
	# The grille, the lights, the mirrors.
	_add(root, _box(Vector3(-0.5, 0.42, -2.31), Vector3(0.5, 0.6, -2.26)), dark_mat)
	var head := StandardMaterial3D.new()
	head.albedo_color = Color(1.0, 0.97, 0.88)
	head.emission_enabled = true
	head.emission = Color(1.0, 0.95, 0.8)
	head.emission_energy_multiplier = 0.6
	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color(0.6, 0.04, 0.03)
	tail.emission_enabled = true
	tail.emission = Color(0.8, 0.05, 0.03)
	tail.emission_energy_multiplier = 0.5
	for x: float in [-0.66, 0.66]:
		_add(root, _box(Vector3(x - 0.18, 0.58, -2.29), Vector3(x + 0.18, 0.7, -2.2)), head)
		_add(root, _box(Vector3(x - 0.2, 0.62, 2.22), Vector3(x + 0.2, 0.74, 2.31)), tail)
		_add(root, _box(Vector3(x * 1.42 - 0.06, 0.98, -0.82), Vector3(x * 1.42 + 0.06, 1.06, -0.7)), body_mat)
	# The wheels: tyres and rims, standing a little out of the body.
	var tyre := CylinderMesh.new()
	tyre.top_radius = WHEEL_R
	tyre.bottom_radius = WHEEL_R
	tyre.height = 0.24
	tyre.radial_segments = 18
	var rim := CylinderMesh.new()
	rim.top_radius = WHEEL_R * 0.6
	rim.bottom_radius = WHEEL_R * 0.6
	rim.height = 0.25
	rim.radial_segments = 12
	for z: float in [-WHEEL_Z, WHEEL_Z]:
		for x: float in [-0.84, 0.84]:
			for pair: Array in [[tyre, dark_mat], [rim, chrome]]:
				var w := MeshInstance3D.new()
				w.mesh = pair[0]
				w.material_override = pair[1]
				w.position = Vector3(x, WHEEL_R, z)
				w.rotation.z = PI * 0.5
				root.add_child(w)
	return root


static func _add(root: Node3D, mesh: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = mesh.get_meta("at", Vector3.ZERO)
	root.add_child(mi)


## A profile (z, y), round its edge, drawn out from x = `right` to x = `left`, flat shaded.
static func _extrude(profile: PackedVector2Array, right: float, left: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var p := profile.duplicate()
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	var tris := Geometry2D.triangulate_polygon(p)
	for k in range(0, tris.size(), 3):
		var a := p[tris[k]]
		var b := p[tris[k + 1]]
		var c := p[tris[k + 2]]
		# The right side faces +X, the left -X (Godot's front faces wind clockwise).
		for v: Vector2 in [a, b, c]:
			st.add_vertex(Vector3(right, v.y, v.x))
		for v: Vector2 in [a, c, b]:
			st.add_vertex(Vector3(left, v.y, v.x))
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var a0 := Vector3(left, a.y, a.x)
		var a1 := Vector3(right, a.y, a.x)
		var b0 := Vector3(left, b.y, b.x)
		var b1 := Vector3(right, b.y, b.x)
		for v: Vector3 in [a0, b0, b1, a0, b1, a1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


static func _box(lo: Vector3, hi: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = hi - lo
	return _offset_box(bm, (lo + hi) * 0.5)


## A box mesh with its middle at `at` (BoxMesh is centred on its origin).
static func _offset_box(bm: BoxMesh, at: Vector3) -> BoxMesh:
	bm.set_meta("at", at)
	return bm
