class_name ShotgunModel
extends RefCounted
## A generic pump-action shotgun built by code (our own, until a licensed model is added; no
## maker's shape or marks): a receiver with rounded edges, its ejection port and bolt, the barrel
## with a rib over the shell tube, a wooden pump that slides on its action bars, a trigger guard, a
## pistol grip and a shaped wooden stock with a recoil pad, a brass bead at the muzzle, and a shell
## that shows at the loading port while reloading. Facing -Z, about 1.0 m long, the origin in the
## receiver.
##
## (Until Nov 27 it was boxes and cylinders: a flat grey block of a receiver and a plank of a
## stock, the poorest of the weapons in the hands. The solid parts are now lofted through rounded
## sections, the wood's grain running along them.)

const PUMP_TRAVEL := 0.085
## Where the receiver begins (z), and half the pump's length: the pump stands PUMP_TRAVEL ahead of
## the receiver and comes back to it.
const RECEIVER_FRONT := -0.02
const PUMP_HALF := 0.07
## How the receiver's top falls behind its flat (radians: 9 mm over 4 cm), for what lies on it.
const TANG_SLOPE := 0.222
## The top of the bead, and the point just above the back of the receiver's top on its line
## ("bead" and "sight" of build()).
const BEAD_TOP := Vector3(0, 0.0371, -0.535)
const SIGHT := Vector3(0, 0.037, 0.14)
## Points round a lofted part, and how often the wood's grain repeats along a metre of it.
const LOFT_SEGS := 16
const GRAIN_PER_M := 3.0

static var _steel: StandardMaterial3D
static var _polymer: StandardMaterial3D
static var _brass: StandardMaterial3D
static var _shell: StandardMaterial3D
static var _bead: StandardMaterial3D
static var _worn: StandardMaterial3D
## Walnut furniture (the pump, the grip and the stock): it was all black polymer, so the gun read as
## one dark block in the hands; wood with its grain shows its parts and reads as a shotgun.
static var _wood: StandardMaterial3D


## Builds it under `parent`. Returns, in `parent` space: "muzzle", "sight" (just above the rear of
## the receiver's top, level with the top of the bead), "bead" (the top of the bead), "grip" (centre
## of the pistol grip), "fore" (centre of the pump); and the nodes "pump" (moves back PUMP_TRAVEL to
## cycle), "shell" and "stock" (not drawn in first person when aiming: it is against the cheek,
## under the eye).
static func build(parent: Node3D) -> Dictionary:
	_make_materials()
	var root := Node3D.new()
	parent.add_child(root)
	# Receiver: one body with rounded edges, a little slimmer at the front where the barrel and the
	# shell tube leave it and lower at the back where the stock takes over. Rings: [z, y, half
	# width, half height, roundness]. Its front is PUMP_TRAVEL behind the pump's back (RECEIVER_FRONT).
	# Its back closes in a small dome inside the stock's wrist: aimed in first person the stock is
	# not drawn, and the eye, just behind and above, sees a rounded end instead of a flat cut.
	loft(root, [[RECEIVER_FRONT, -0.002, 0.0195, 0.03, 0.3], [RECEIVER_FRONT + 0.02, -0.002, 0.021, 0.0315, 0.3],
		[0.11, -0.002, 0.021, 0.0315, 0.3], [0.15, -0.006, 0.0195, 0.0265, 0.45],
		[0.156, -0.007, 0.0155, 0.0195, 0.7], [0.161, -0.007, 0.011, 0.014, 0.9],
		[0.1645, -0.007, 0.006, 0.0075, 1.0], [0.166, -0.007, 0.0015, 0.002, 1.0]], LOFT_SEGS, _steel)
	# The safety: a slide on the slope behind the receiver's top (under the eye when aiming), in
	# its dark slot.
	_box(root, Vector3(0, 0.0254, 0.129), Vector3(0.011, 0.0012, 0.024), _polymer).rotation.x = TANG_SLOPE
	_box(root, Vector3(0, 0.0268, 0.126), Vector3(0.007, 0.003, 0.009), _worn).rotation.x = TANG_SLOPE
	# The groove along its top that the eye follows to the bead.
	_box(root, Vector3(0, 0.0297, 0.055), Vector3(0.012, 0.0012, 0.11), _polymer)
	# The ejection port on the right, the bright bolt in it.
	_box(root, Vector3(0.0209, 0.008, 0.035), Vector3(0.0012, 0.021, 0.06), _polymer)
	_box(root, Vector3(0.0212, 0.008, 0.026), Vector3(0.0012, 0.014, 0.036), _worn)
	# The loading port underneath.
	_box(root, Vector3(0, -0.0335, 0.035), Vector3(0.022, 0.001, 0.07), _polymer)
	# Two pins through the receiver, their ends bright.
	for pin: Array in [[Vector3(0, -0.012, 0.02), 0.003, 0.0426], [Vector3(0, -0.016, 0.105), 0.003, 0.0426]]:
		_cyl(root, pin[0], pin[1], pin[2], _worn).rotation = Vector3(0, 0, PI * 0.5)
	# The trigger's plate, its guard (a ring on edge, longer than tall, its top in the plate) and
	# the trigger.
	_box(root, Vector3(0, -0.034, 0.09), Vector3(0.017, 0.007, 0.08), _steel)
	var guard := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0165
	ring.outer_radius = 0.0195
	ring.rings = 20
	ring.ring_segments = 6
	guard.mesh = ring
	guard.material_override = _steel
	guard.rotation.z = PI * 0.5
	guard.scale = Vector3(1.0, 1.25, 1.75)
	guard.position = Vector3(0, -0.04, 0.087)
	root.add_child(guard)
	var trigger := _box(root, Vector3(0, -0.044, 0.093), Vector3(0.005, 0.02, 0.004), _worn)
	trigger.rotation.x = 0.25
	# The barrel, its collar at the receiver and a ring at the muzzle; the dark bore.
	_cyl(root, Vector3(0, 0.012, (RECEIVER_FRONT - 0.55) * 0.5), 0.011, 0.55 + RECEIVER_FRONT, _steel)
	_cyl(root, Vector3(0, 0.012, RECEIVER_FRONT - 0.008), 0.0135, 0.016, _steel)
	_cyl(root, Vector3(0, 0.012, -0.546), 0.0122, 0.014, _steel)
	_cyl(root, Vector3(0, 0.012, -0.5535), 0.0078, 0.0012, _polymer)
	# A ventilated rib along the top of the barrel, level with the receiver's top: the eye runs
	# along it to the bead.
	_box(root, Vector3(0, 0.0285, (RECEIVER_FRONT - 0.53) * 0.5), Vector3(0.009, 0.003, 0.53 + RECEIVER_FRONT), _steel)
	for i in 10:
		_box(root, Vector3(0, 0.0245, -0.045 - i * 0.053), Vector3(0.006, 0.005, 0.012), _steel)
	# The shell tube under it with its cap, and the clamp that holds the two together.
	_cyl(root, Vector3(0, -0.016, (RECEIVER_FRONT - 0.47) * 0.5), 0.0105, 0.47 + RECEIVER_FRONT, _steel)
	_cyl(root, Vector3(0, -0.016, -0.478), 0.0122, 0.02, _worn)
	_cyl(root, Vector3(0, 0.012, -0.44), 0.013, 0.012, _steel)
	_cyl(root, Vector3(0, -0.016, -0.44), 0.0125, 0.012, _steel)
	_box(root, Vector3(0, -0.002, -0.44), Vector3(0.007, 0.012, 0.012), _steel)
	# The bead on a short post, so it sits on the line along the receiver's top.
	var bead := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.0036
	sphere.height = 0.0072
	sphere.radial_segments = 10
	sphere.rings = 5
	bead.mesh = sphere
	bead.material_override = _bead
	bead.position = BEAD_TOP - Vector3(0, sphere.radius, 0)
	root.add_child(bead)
	_box(root, Vector3(0, 0.0295, -0.535), Vector3(0.003, 0.006, 0.004), _steel)
	# The pump: a wooden sleeve round the shell tube, fuller in the middle, grooved for the hand,
	# with the two action bars that run back from it into the receiver. Forward (as built) its back
	# is PUMP_TRAVEL short of the receiver, the tube and the bars bare between them; pulled back it
	# comes up to the receiver. (The one before stood against the receiver and slid into it.)
	var pump := Node3D.new()
	pump.position = Vector3(0, -0.012, RECEIVER_FRONT - PUMP_TRAVEL - PUMP_HALF)
	root.add_child(pump)
	loft(pump, [[-PUMP_HALF, -0.004, 0.0205, 0.0205, 1.0], [-PUMP_HALF + 0.011, -0.004, 0.0238, 0.0238, 1.0], [0.0, -0.004, 0.0248, 0.0248, 1.0],
		[PUMP_HALF - 0.011, -0.004, 0.0238, 0.0238, 1.0], [PUMP_HALF, -0.004, 0.0205, 0.0205, 1.0]], LOFT_SEGS, _wood)
	for i in 7:
		_cyl(pump, Vector3(0, -0.004, -0.045 + i * 0.015), 0.0249, 0.003, _polymer)
	for x: float in [-0.0125, 0.0125]:
		_box(pump, Vector3(x, 0.004, PUMP_HALF + 0.055), Vector3(0.0025, 0.007, 0.11), _steel)
	# The pistol grip: oval, a little fuller where the palm closes, a dark cap under it. Lofted
	# down its own length (the part is turned so its length hangs).
	var grip_at := Vector3(0, -0.075, 0.17)
	var hangs := Transform3D(Basis(Vector3.RIGHT, -0.32) * Basis(Vector3.RIGHT, PI * 0.5), grip_at)
	loft(root, [[-0.058, 0.0, 0.0155, 0.024, 0.75], [-0.02, 0.0, 0.016, 0.0235, 0.75],
		[0.03, 0.0, 0.0166, 0.0246, 0.75], [0.055, 0.0, 0.0155, 0.023, 0.75]], 12, _wood).transform = hangs
	loft(root, [[0.055, 0.0, 0.016, 0.0236, 0.75], [0.06, 0.0, 0.0155, 0.023, 0.75]], 12, _polymer).transform = hangs
	# The stock: a slim wrist behind the receiver, the comb falling a little to the heel, the
	# underside running down to the toe; rounder at the wrist, flatter-sided at the butt. Then a
	# black rubber recoil pad.
	var stock := Node3D.new()
	root.add_child(stock)
	loft(stock, [[0.146, -0.007, 0.017, 0.021, 0.75], [0.2, -0.01, 0.0165, 0.02, 0.75], [0.26, -0.022, 0.018, 0.028, 0.7],
		[0.35, -0.045, 0.02, 0.043, 0.6], [0.445, -0.0685, 0.021, 0.0565, 0.55]], LOFT_SEGS, _wood)
	loft(stock, [[0.445, -0.0685, 0.0215, 0.057, 0.55], [0.461, -0.0685, 0.0215, 0.057, 0.55], [0.464, -0.0685, 0.0195, 0.055, 0.55]], LOFT_SEGS, _polymer)
	# A shell at the loading port (shown while reloading).
	var shell := Node3D.new()
	shell.position = Vector3(0, -0.05, 0.06)
	shell.visible = false
	root.add_child(shell)
	_cyl(shell, Vector3(0, 0, -0.005), 0.0105, 0.055, _shell)
	_cyl(shell, Vector3(0, 0, 0.027), 0.011, 0.014, _brass)
	# One mesh a material in each part that moves as one (the body, the pump, the stock, the
	# shell): a dozen draw calls a shotgun, not one for every pin and groove.
	for part: Node3D in [root, pump, stock, shell]:
		join(part)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var to_parent := func(p: Vector3) -> Vector3: return root.transform * p
	return {"muzzle": to_parent.call(Vector3(0, 0.012, -0.555)), "sight": to_parent.call(SIGHT),
		"bead": to_parent.call(BEAD_TOP), "grip": to_parent.call(grip_at), "fore": to_parent.call(pump.position), "pump": pump, "shell": shell, "stock": stock}


## A point of a part's section at angle `a` (0 to the right, a quarter turn up): `w` and `h` its half
## width and half height, `roundness` from 0 (flat sides, rounded corners) to 1 (an ellipse).
static func section(a: float, w: float, h: float, roundness: float) -> Vector2:
	var power := 2.0 / lerpf(6.0, 2.0, clampf(roundness, 0.0, 1.0))
	var c := cos(a)
	var s := sin(a)
	return Vector2(w * signf(c) * pow(absf(c), power), h * signf(s) * pow(absf(s), power))


## The mesh of a solid part lofted along Z through `rings`, each [z, y (its middle's height), half
## width, half height, roundness (see section)], `segs` points round each, its two ends closed. Its
## faces turn smoothly from ring to ring and round each ring. UV: round the ring across the
## texture, GRAIN_PER_M of the texture along each metre (a wood's grain runs along the part).
static func loft_mesh(rings: Array, segs: int) -> ArrayMesh:
	var count := rings.size()
	var pos: Array[PackedVector3Array] = []
	for ring: Array in rings:
		var pts := PackedVector3Array()
		for i in segs:
			# From the underside round: the seam of the texture is under the part.
			var p := section(-PI * 0.5 + TAU * i / segs, ring[2], ring[3], ring[4])
			pts.append(Vector3(p.x, float(ring[1]) + p.y, ring[0]))
		pos.append(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The sides: each ring's points once more at the seam, for the texture.
	for r in count:
		for i in segs + 1:
			var k := i % segs
			var round_it := pos[r][(k + 1) % segs] - pos[r][(k + segs - 1) % segs]
			var along := pos[mini(r + 1, count - 1)][k] - pos[maxi(r - 1, 0)][k]
			st.set_normal(round_it.cross(along).normalized())
			st.set_uv(Vector2(float(i) / segs, float(rings[r][0]) * GRAIN_PER_M))
			st.add_vertex(pos[r][k])
	for r in count - 1:
		for i in segs:
			var a := r * (segs + 1) + i
			var b := a + 1
			var c := a + segs + 1
			var d := c + 1
			for v: int in [a, c, d, a, d, b]:
				st.add_index(v)
	# The ends: flat, facing out.
	for end: Array in [[0, Vector3(0, 0, -1)], [count - 1, Vector3(0, 0, 1)]]:
		var r: int = end[0]
		var first := (count * (segs + 1)) + (0 if r == 0 else segs + 1)
		var middle := Vector3(0.0, rings[r][1], rings[r][0])
		st.set_normal(end[1])
		st.set_uv(Vector2(0.5, float(rings[r][0]) * GRAIN_PER_M))
		st.add_vertex(middle)
		for i in segs:
			st.set_normal(end[1])
			st.set_uv(Vector2(float(i) / segs, float(rings[r][0]) * GRAIN_PER_M))
			st.add_vertex(pos[r][i])
		for i in segs:
			var p0 := first + 1 + i
			var p1 := first + 1 + (i + 1) % segs
			for v: int in ([first, p0, p1] if r == 0 else [first, p1, p0]):
				st.add_index(v)
	return st.commit()


## A lofted part (loft_mesh) under `parent`, drawn in `mat`.
static func loft(parent: Node3D, rings: Array, segs: int, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = loft_mesh(rings, segs)
	mi.material_override = mat
	parent.add_child(mi)
	return mi


## Joins the meshes that are `node`'s own children and drawn in the same material into one mesh
## each, where they stand (their places, turns and sizes taken into the mesh): one draw call a
## material instead of one a part. The children that are not meshes (the parts that move on their
## own) are left as they are.
static func join(node: Node3D) -> void:
	var by_material := {}
	for child: Node in node.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or mi.material_override == null:
			continue
		if not by_material.has(mi.material_override):
			by_material[mi.material_override] = []
		(by_material[mi.material_override] as Array).append(mi)
	for mat: Material in by_material:
		var parts: Array = by_material[mat]
		if parts.size() < 2:
			continue
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var idx := PackedInt32Array()
		for mi: MeshInstance3D in parts:
			var arrays := mi.mesh.surface_get_arrays(0)
			var from := verts.size()
			var own: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			# A face's direction turns with the part, and where the part is stretched it leans the
			# other way (the inverse, transposed).
			var turn := mi.transform.basis.inverse().transposed()
			for v: Vector3 in own:
				verts.append(mi.transform * v)
			for n: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
				normals.append((turn * n).normalized())
			uvs.append_array(arrays[Mesh.ARRAY_TEX_UV])
			if arrays[Mesh.ARRAY_INDEX] == null:
				for i in own.size():
					idx.append(from + i)
			else:
				for i: int in arrays[Mesh.ARRAY_INDEX]:
					idx.append(from + i)
			node.remove_child(mi)
			mi.free()
		var joined := []
		joined.resize(Mesh.ARRAY_MAX)
		joined[Mesh.ARRAY_VERTEX] = verts
		joined[Mesh.ARRAY_NORMAL] = normals
		joined[Mesh.ARRAY_TEX_UV] = uvs
		joined[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, joined)
		var one := MeshInstance3D.new()
		one.mesh = mesh
		one.material_override = mat
		node.add_child(one)


static func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


## A cylinder along Z.
static func _cyl(parent: Node3D, at: Vector3, radius: float, length: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 14
	c.rings = 1
	mi.mesh = c
	mi.material_override = mat
	mi.rotation.x = PI * 0.5
	mi.position = at
	parent.add_child(mi)
	return mi


static func _make_materials() -> void:
	if _steel:
		return
	# Dark steel that takes the light and the shade (little metal in it: this renderer shows a
	# metal only what it mirrors), with a sheen along its edges. A neutral dark: the sky's light
	# blues it in the game (a bluish grey came out bright blue there).
	_steel = StandardMaterial3D.new()
	_steel.albedo_color = Color("2f2e2d")
	_steel.metallic = 0.3
	_steel.roughness = 0.46
	_steel.rim_enabled = true
	_steel.rim = 0.15
	_steel.rim_tint = 0.3
	_polymer = StandardMaterial3D.new()
	_polymer.albedo_color = Color("1d1e20")
	_polymer.roughness = 0.8
	_brass = StandardMaterial3D.new()
	_brass.albedo_color = Color("b08d48")
	_brass.metallic = 0.9
	_brass.roughness = 0.3
	# The bead catches the light: a pale brass that shows against sand and shade alike.
	_bead = StandardMaterial3D.new()
	_bead.albedo_color = Color("e8d9a8")
	_bead.metallic = 0.6
	_bead.roughness = 0.25
	_bead.emission_enabled = true
	_bead.emission = Color("7a6a40")
	_worn = StandardMaterial3D.new()
	_worn.albedo_color = Color("8d9196")
	_worn.metallic = 0.5
	_worn.roughness = 0.3
	# Oiled walnut: a satin sheen over the grain.
	_wood = StandardMaterial3D.new()
	_wood.albedo_texture = _grain()
	_wood.albedo_color = Color(1, 1, 1)
	_wood.roughness = 0.42
	_wood.rim_enabled = true
	_wood.rim = 0.12
	_wood.rim_tint = 0.6
	_shell = StandardMaterial3D.new()
	_shell.albedo_color = Color("8a1f1a")
	_shell.roughness = 0.55


## A walnut grain: dark lines running along the wood (down the texture), wavering, over a brown
## that is lighter and darker in broad bands.
static func _grain() -> Texture2D:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var n := FastNoiseLite.new()
	n.seed = 11
	n.frequency = 0.035
	var light := Color("523621")
	var dark := Color("27160c")
	for y in h:
		for x in w:
			var wave := n.get_noise_2d(x * 0.6, y * 0.08) * 6.0
			var line := 0.5 + 0.5 * sin((x + wave) * 0.85 + n.get_noise_2d(x * 2.0, y * 0.02) * 3.0)
			var k := clampf(pow(line, 5.0) * 0.55 + 0.12 * n.get_noise_2d(x * 3.0, y * 0.5), 0.0, 1.0)
			# Broad bands of tone across the grain, slow along it.
			var tone := 0.82 + 0.22 * n.get_noise_2d(x * 0.9 + 300.0, y * 0.05)
			var c := light.lerp(dark, k)
			img.set_pixel(x, y, Color(c.r * tone, c.g * tone, c.b * tone))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
