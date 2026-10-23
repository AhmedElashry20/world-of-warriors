class_name ShotgunModel
extends RefCounted
## A generic pump-action shotgun built from simple meshes (our own placeholder until a licensed
## model is added): receiver, barrel over the shell tube, a grooved pump that slides, pistol grip
## and stock, a brass bead at the muzzle, and a shell that shows at the loading port while
## reloading. Facing -Z, about 0.95 m long, the origin in the receiver.

const PUMP_TRAVEL := 0.085

static var _steel: StandardMaterial3D
static var _polymer: StandardMaterial3D
static var _brass: StandardMaterial3D
static var _shell: StandardMaterial3D


## Builds it under `parent`. Returns, in `parent` space: "muzzle", "sight" (the rear of the
## receiver's top, on the line to the bead), "grip" (centre of the pistol grip), "fore" (centre of
## the pump); and the nodes "pump" (moves back PUMP_TRAVEL to cycle), "shell" and "stock" (not drawn
## in first person when aiming: it is against the cheek, under the eye).
static func build(parent: Node3D) -> Dictionary:
	_make_materials()
	var root := Node3D.new()
	parent.add_child(root)
	# Receiver: a body and a narrower top, so the edge reads rounded.
	_box(root, Vector3(0, -0.004, 0.05), Vector3(0.042, 0.052, 0.2), _steel)
	_box(root, Vector3(0, 0.025, 0.05), Vector3(0.034, 0.01, 0.2), _steel)
	# Ejection port and the groove along the top that the eye follows to the bead.
	_box(root, Vector3(0.0215, 0.008, 0.03), Vector3(0.002, 0.022, 0.06), _polymer)
	_box(root, Vector3(0, 0.0305, 0.05), Vector3(0.012, 0.002, 0.2), _polymer)
	_cyl(root, Vector3(0, 0.012, -0.3), 0.011, 0.5, _steel)
	_cyl(root, Vector3(0, -0.016, -0.26), 0.0105, 0.42, _steel)
	# The muzzle: a darker bore end and the bead.
	_cyl(root, Vector3(0, 0.012, -0.551), 0.0075, 0.003, _polymer)
	var bead := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.0028
	sphere.height = 0.0056
	bead.mesh = sphere
	bead.material_override = _brass
	# On a short post, so it sits on the line along the receiver's top.
	bead.position = Vector3(0, 0.031, -0.535)
	root.add_child(bead)
	_box(root, Vector3(0, 0.026, -0.535), Vector3(0.003, 0.008, 0.004), _steel)
	# Pump with grooves round it.
	var pump := Node3D.new()
	pump.position = Vector3(0, -0.012, -0.135)
	root.add_child(pump)
	_cyl(pump, Vector3.ZERO, 0.021, 0.17, _polymer)
	for i in 6:
		_cyl(pump, Vector3(0, 0, -0.06 + i * 0.024), 0.0222, 0.006, _steel)
	# Pistol grip, trigger guard and trigger.
	var grip := Node3D.new()
	grip.position = Vector3(0, -0.075, 0.17)
	grip.rotation.x = -0.32
	root.add_child(grip)
	_box(grip, Vector3.ZERO, Vector3(0.032, 0.11, 0.046), _polymer)
	_box(root, Vector3(0, -0.044, 0.085), Vector3(0.008, 0.004, 0.06), _steel)
	_box(root, Vector3(0, -0.037, 0.056), Vector3(0.008, 0.016, 0.004), _steel)
	_box(root, Vector3(0, -0.04, 0.095), Vector3(0.005, 0.02, 0.004), _steel)
	# Stock: a straight comb on top, the underside sloping down to the butt pad.
	var stock := Node3D.new()
	root.add_child(stock)
	_box(stock, Vector3(0, -0.012, 0.3), Vector3(0.034, 0.036, 0.29), _polymer)
	var under := _box(stock, Vector3(0, -0.05, 0.33), Vector3(0.033, 0.045, 0.25), _polymer)
	under.rotation.x = 0.2
	_box(stock, Vector3(0, -0.048, 0.452), Vector3(0.037, 0.105, 0.018), _steel)
	# A shell at the loading port (shown while reloading).
	var shell := Node3D.new()
	shell.position = Vector3(0, -0.05, 0.06)
	shell.visible = false
	root.add_child(shell)
	_cyl(shell, Vector3(0, 0, -0.005), 0.0105, 0.055, _shell)
	_cyl(shell, Vector3(0, 0, 0.027), 0.011, 0.014, _brass)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var to_parent := func(p: Vector3) -> Vector3: return root.transform * p
	return {"muzzle": to_parent.call(Vector3(0, 0.012, -0.555)), "sight": to_parent.call(Vector3(0, 0.032, 0.14)),
		"grip": to_parent.call(grip.position), "fore": to_parent.call(pump.position), "pump": pump, "shell": shell, "stock": stock}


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
	mi.mesh = c
	mi.material_override = mat
	mi.rotation.x = PI * 0.5
	mi.position = at
	parent.add_child(mi)
	return mi


static func _make_materials() -> void:
	if _steel:
		return
	_steel = StandardMaterial3D.new()
	_steel.albedo_color = Color("3b3e42")
	_steel.metallic = 0.55
	_steel.roughness = 0.42
	_polymer = StandardMaterial3D.new()
	_polymer.albedo_color = Color("2a2b2c")
	_polymer.roughness = 0.75
	_brass = StandardMaterial3D.new()
	_brass.albedo_color = Color("b08d48")
	_brass.metallic = 0.9
	_brass.roughness = 0.3
	_shell = StandardMaterial3D.new()
	_shell.albedo_color = Color("8a1f1a")
	_shell.roughness = 0.55
