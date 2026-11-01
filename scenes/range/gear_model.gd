class_name GearModel
extends RefCounted
## The gear a player finds and wears, built from simple shapes (no outside models, no makers'
## marks): vests, helmets and backpacks in three levels each (the owner: "from the weakest to the
## strongest"), a syringe and a bottle of pills. Each one is built lying as it lies on the ground
## (+Y up, about its middle); the first-person hands (MedView) and the icon tool use the syringe
## and the pills too. Each level looks plainly different: level 1 a soft dark police-style vest,
## a steel pot helmet and a small day pack; level 2 an olive carrier with pouches, a rimmed combat
## helmet and a medium pack; level 3 a heavy tan plate carrier with side plates and a collar, a
## cut-away ballistic helmet with a rail and a visor, and a large frame pack.

## The colours of each level: [main, darker, trim].
const VEST_COLOURS := [
	[Color(0.12, 0.13, 0.15), Color(0.08, 0.08, 0.1), Color(0.55, 0.55, 0.58)],
	[Color(0.31, 0.33, 0.21), Color(0.24, 0.26, 0.16), Color(0.17, 0.17, 0.12)],
	[Color(0.55, 0.48, 0.34), Color(0.44, 0.38, 0.26), Color(0.26, 0.23, 0.17)],
]
const HELMET_COLOURS := [
	[Color(0.33, 0.35, 0.3), Color(0.2, 0.2, 0.18)],
	[Color(0.3, 0.32, 0.21), Color(0.17, 0.17, 0.12)],
	[Color(0.5, 0.45, 0.33), Color(0.16, 0.16, 0.15)],
]
const PACK_COLOURS := [
	[Color(0.2, 0.24, 0.28), Color(0.12, 0.14, 0.16)],
	[Color(0.32, 0.34, 0.22), Color(0.2, 0.21, 0.14)],
	[Color(0.5, 0.44, 0.31), Color(0.3, 0.27, 0.19)],
]


static func _mat(col: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


static func _box(root: Node3D, size: Vector3, at: Vector3, col: Color, rot := Vector3.ZERO, rough := 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col, rough)
	mi.position = at
	mi.rotation = rot
	root.add_child(mi)
	return mi


static func _cyl(root: Node3D, r_top: float, r_bottom: float, h: float, at: Vector3, mat: Material, rot := Vector3.ZERO, sides := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	root.add_child(mi)
	return mi


## A vest of `level` (1-3) lying on its back: front panel up, the shoulder straps at -Z.
static func vest(root: Node3D, level: int) -> void:
	var lv := clampi(level, 1, 3)
	var c: Array = VEST_COLOURS[lv - 1]
	match lv:
		1:
			# A soft vest: one thin panel, a light reflective band, velcro straps.
			_box(root, Vector3(0.4, 0.04, 0.52), Vector3(0, 0.02, 0), c[0])
			_box(root, Vector3(0.36, 0.006, 0.07), Vector3(0, 0.043, 0.05), c[2], Vector3.ZERO, 0.4)
			for x in [-0.12, 0.12]:
				_box(root, Vector3(0.07, 0.02, 0.14), Vector3(x, 0.03, -0.31), c[1])
		2:
			# A carrier: the plate's panel, three magazine pouches across the front, straps.
			_box(root, Vector3(0.42, 0.05, 0.55), Vector3(0, 0.025, 0), c[0])
			_box(root, Vector3(0.34, 0.03, 0.4), Vector3(0, 0.06, 0.02), c[1])
			for k in 3:
				_box(root, Vector3(0.095, 0.05, 0.13), Vector3(-0.11 + k * 0.11, 0.095, 0.14), c[0])
				_box(root, Vector3(0.095, 0.012, 0.04), Vector3(-0.11 + k * 0.11, 0.124, 0.1), c[2])
			for x in [-0.15, 0.15]:
				_box(root, Vector3(0.06, 0.02, 0.6), Vector3(x, 0.08, -0.02), c[2])
		3:
			# A heavy plate carrier: a thick panel, side plates, a collar, pouches and a radio.
			_box(root, Vector3(0.46, 0.08, 0.58), Vector3(0, 0.04, 0), c[0])
			_box(root, Vector3(0.38, 0.04, 0.44), Vector3(0, 0.095, 0.02), c[1])
			for x in [-0.27, 0.27]:
				_box(root, Vector3(0.1, 0.07, 0.3), Vector3(x, 0.035, 0.05), c[1])
			_box(root, Vector3(0.36, 0.06, 0.08), Vector3(0, 0.07, -0.31), c[1], Vector3(0.35, 0, 0))
			for k in 4:
				_box(root, Vector3(0.08, 0.06, 0.13), Vector3(-0.135 + k * 0.09, 0.145, 0.15), c[0])
				_box(root, Vector3(0.08, 0.014, 0.035), Vector3(-0.135 + k * 0.09, 0.178, 0.11), c[2])
			_box(root, Vector3(0.06, 0.05, 0.1), Vector3(0.12, 0.14, -0.12), c[2])
			_cyl(root, 0.006, 0.006, 0.16, Vector3(0.12, 0.2, -0.12), _mat(c[2]), Vector3.ZERO, 6)
			for x in [-0.16, 0.16]:
				_box(root, Vector3(0.07, 0.025, 0.62), Vector3(x, 0.125, -0.02), c[2])


## A helmet of `level` (1-3) the right way up, its brow at -Z.
static func helmet(root: Node3D, level: int) -> void:
	var lv := clampi(level, 1, 3)
	var c: Array = HELMET_COLOURS[lv - 1]
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	sm.is_hemisphere = true
	sm.radial_segments = 24
	sm.rings = 10
	dome.mesh = sm
	dome.material_override = _mat(c[0], 0.75 if lv == 1 else 0.85, 0.3 if lv == 1 else 0.0)
	root.add_child(dome)
	match lv:
		1:
			# A steel pot: a round dome with a wide flat brim all round, a chin strap.
			dome.scale = Vector3(1.0, 0.8, 1.05)
			_cyl(root, 0.19, 0.19, 0.012, Vector3(0, 0.006, 0), _mat(c[0], 0.7, 0.3), Vector3.ZERO, 24)
			_box(root, Vector3(0.012, 0.004, 0.3), Vector3(0.12, 0.0, 0.0), Color(0.3, 0.24, 0.16))
		2:
			# A combat helmet: a deeper shell, a dark rim, a goggle band.
			dome.scale = Vector3(1.0, 0.88, 1.15)
			_cyl(root, 0.155, 0.158, 0.02, Vector3(0, 0.008, 0), _mat(c[1]), Vector3.ZERO, 24).scale = Vector3(1.0, 1.0, 1.15)
			_cyl(root, 0.152, 0.156, 0.03, Vector3(0, 0.06, 0), _mat(c[1]), Vector3.ZERO, 24).scale = Vector3(1.0, 1.0, 1.15)
		3:
			# A ballistic helmet cut high over the ears, side rails, a night-vision mount and a
			# dark visor folded up over the brow.
			dome.scale = Vector3(1.05, 0.95, 1.18)
			_cyl(root, 0.158, 0.16, 0.018, Vector3(0, 0.012, 0), _mat(c[1]), Vector3.ZERO, 24).scale = Vector3(1.05, 1.0, 1.18)
			for x in [-0.152, 0.152]:
				_box(root, Vector3(0.012, 0.03, 0.12), Vector3(x, 0.06, 0.0), c[1])
			_box(root, Vector3(0.05, 0.035, 0.03), Vector3(0, 0.1, -0.165), c[1], Vector3(-0.4, 0, 0))
			var visor := MeshInstance3D.new()
			var vm := SphereMesh.new()
			vm.radius = 0.16
			vm.height = 0.16
			vm.is_hemisphere = true
			visor.mesh = vm
			var glass := _mat(Color(0.05, 0.06, 0.07, 0.8), 0.15, 0.2)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			visor.material_override = glass
			visor.scale = Vector3(1.08, 0.5, 0.5)
			visor.position = Vector3(0, 0.1, -0.1)
			visor.rotation = Vector3(-1.1, 0, 0)
			root.add_child(visor)


## A backpack of `level` (1-3) lying on its back, the top at -Z: small, medium or large.
static func backpack(root: Node3D, level: int) -> void:
	var lv := clampi(level, 1, 3)
	var c: Array = PACK_COLOURS[lv - 1]
	var size: Vector3 = [Vector3(0.3, 0.14, 0.4), Vector3(0.36, 0.2, 0.5), Vector3(0.42, 0.26, 0.66)][lv - 1]
	var body := _box(root, size, Vector3(0, size.y * 0.5, 0), c[0])
	# A rounded top flap and a front pocket.
	_cyl(root, size.y * 0.5, size.y * 0.5, size.x, Vector3(0, size.y * 0.5, -size.z * 0.5), _mat(c[0]), Vector3(0, 0, PI * 0.5))
	_box(root, Vector3(size.x * 0.8, 0.02, size.z * 0.35), Vector3(0, size.y + 0.01, -size.z * 0.3), c[1])
	_box(root, Vector3(size.x * 0.7, size.y * 0.35, size.z * 0.4), Vector3(0, size.y + size.y * 0.15, size.z * 0.18), c[0])
	# Compression straps down the front, and the zips.
	for x in [-size.x * 0.32, size.x * 0.32]:
		_box(root, Vector3(0.025, 0.01, size.z * 0.95), Vector3(x, size.y + 0.006, 0), c[1])
	_box(root, Vector3(size.x * 0.6, 0.008, 0.01), Vector3(0, size.y + size.y * 0.33, size.z * 0.01), Color(0.08, 0.08, 0.08))
	if lv >= 2:
		# Side pockets.
		for x in [-size.x * 0.56, size.x * 0.56]:
			_box(root, Vector3(0.06, size.y * 0.7, size.z * 0.35), Vector3(x, size.y * 0.4, size.z * 0.15), c[1])
	if lv == 3:
		# A frame's top bar and a rolled mat strapped under it.
		_cyl(root, 0.012, 0.012, size.x * 1.1, Vector3(0, size.y * 0.3, -size.z * 0.62), _mat(Color(0.15, 0.15, 0.15), 0.5, 0.6), Vector3(0, 0, PI * 0.5), 8)
		_cyl(root, 0.07, 0.07, size.x * 1.05, Vector3(0, 0.07, size.z * 0.58), _mat(Color(0.2, 0.3, 0.22)), Vector3(0, 0, PI * 0.5))
	body.name = "Body"


## A syringe as a medic's auto-injector (as the owner's picture of it, item_syringe), along +Z
## with the needle end at -Z: a dark end cap, an olive grip, a clear window showing the red
## medicine (the node "Liquid", drained as it goes in) and the black stopper behind it ("Plunger",
## moved toward the needle), the needle, and an orange safety cap over it ("Cap", pulled off
## before it is used). About 0.16 m long.
static func syringe(root: Node3D) -> Node3D:
	var s := Node3D.new()
	s.name = "Syringe"
	root.add_child(s)
	var flat := Vector3(PI * 0.5, 0, 0)
	var olive := _mat(Color(0.33, 0.35, 0.24), 0.7)
	var dark := _mat(Color(0.16, 0.16, 0.15), 0.6)
	_cyl(s, 0.0135, 0.0135, 0.016, Vector3(0, 0, 0.072), dark, flat)
	_cyl(s, 0.014, 0.014, 0.07, Vector3(0, 0, 0.03), olive, flat)
	# Grip ridges.
	for k in 4:
		_cyl(s, 0.0148, 0.0148, 0.004, Vector3(0, 0, 0.012 + k * 0.012), dark, flat)
	# The window: a clear sleeve round the medicine.
	var glass := _mat(Color(0.85, 0.9, 0.92, 0.3), 0.08)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cyl(s, 0.0125, 0.0125, 0.05, Vector3(0, 0, -0.03), glass, flat)
	# The medicine: its back end stays at the stopper's start, so it is scaled from a pivot at the
	# needle end and shrinks toward it.
	var pivot := Node3D.new()
	pivot.name = "Liquid"
	pivot.position = Vector3(0, 0, -0.054)
	s.add_child(pivot)
	var red := _mat(Color(0.62, 0.04, 0.05), 0.25)
	red.emission_enabled = true
	red.emission = Color(0.25, 0.0, 0.0)
	_cyl(pivot, 0.01, 0.01, 0.046, Vector3(0, 0, 0.023), red, flat)
	var plunger := Node3D.new()
	plunger.name = "Plunger"
	s.add_child(plunger)
	_cyl(plunger, 0.0105, 0.0105, 0.006, Vector3(0, 0, -0.005), _mat(Color(0.08, 0.08, 0.08), 0.6), flat)
	# The needle end and the needle.
	_cyl(s, 0.006, 0.0125, 0.012, Vector3(0, 0, -0.061), olive, flat)
	_cyl(s, 0.0011, 0.0011, 0.022, Vector3(0, 0, -0.078), _mat(Color(0.8, 0.82, 0.85), 0.2, 0.9), flat, 6)
	var cap := _cyl(s, 0.0135, 0.012, 0.03, Vector3(0, 0, -0.08), _mat(Color(0.93, 0.42, 0.12), 0.5), flat)
	cap.name = "Cap"
	return s


## Pushes the syringe built by syringe() `t` (0..1) of the way in (the medicine drains toward the
## needle, the stopper follows it).
static func set_syringe(s: Node3D, t: float) -> void:
	var k := clampf(t, 0.0, 1.0)
	var plunger := s.get_node_or_null("Plunger") as Node3D
	if plunger:
		plunger.position.z = -0.044 * k
	var liquid := s.get_node_or_null("Liquid") as Node3D
	if liquid:
		liquid.scale = Vector3(1.0, 1.0, maxf(1.0 - k, 0.001))
		liquid.visible = k < 0.99


## Shows or hides the syringe's safety cap.
static func set_syringe_cap(s: Node3D, on: bool) -> void:
	var cap := s.get_node_or_null("Cap") as Node3D
	if cap:
		cap.visible = on


## A bottle of pills standing up: a white bottle, a green label band, a child-proof cap. About
## 0.1 m tall. The cap is the node "Cap" (taken off before the pills are taken).
static func pills(root: Node3D) -> Node3D:
	var b := Node3D.new()
	b.name = "Pills"
	root.add_child(b)
	_cyl(b, 0.024, 0.024, 0.075, Vector3(0, 0.0375, 0), _mat(Color(0.94, 0.94, 0.92), 0.35), Vector3.ZERO, 20)
	_cyl(b, 0.0245, 0.0245, 0.035, Vector3(0, 0.04, 0), _mat(Color(0.18, 0.55, 0.36), 0.6), Vector3.ZERO, 20)
	_cyl(b, 0.0246, 0.0246, 0.006, Vector3(0, 0.04, 0), _mat(Color(0.95, 0.95, 0.95), 0.6), Vector3.ZERO, 20)
	_cyl(b, 0.02, 0.024, 0.006, Vector3(0, 0.078, 0), _mat(Color(0.94, 0.94, 0.92), 0.35), Vector3.ZERO, 20)
	var cap := _cyl(b, 0.026, 0.026, 0.018, Vector3(0, 0.088, 0), _mat(Color(0.95, 0.42, 0.1), 0.55), Vector3.ZERO, 24)
	cap.name = "Cap"
	return b


## The thing of `kind` as a pickup lies (Range's kinds: 100 vest, 104 helmet, 111 backpack,
## 112 syringe, 113 pills) at `level`. Returns false for a kind it does not build.
static func build_pickup(root: Node3D, kind: int, level: int) -> bool:
	match kind:
		100:
			vest(root, level)
		104:
			helmet(root, level)
		111:
			backpack(root, level)
		112:
			var s := syringe(root)
			s.position.y = 0.017
			s.rotation.y = 0.5
		113:
			var b := pills(root)
			# Lying on its side.
			b.rotation.z = PI * 0.5
			b.position = Vector3(0.05, 0.025, 0)
		_:
			return false
	return true
