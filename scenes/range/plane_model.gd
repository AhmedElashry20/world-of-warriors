class_name PlaneModel
extends Node3D
## The transport plane a combat operation's round starts in (PUBG's): a four-engined high-wing
## transport, nose to -Z, about 30 m long (the real model, else one built from boxes and cylinders).

const GREY := Color(0.55, 0.58, 0.6)
const DARK := Color(0.32, 0.34, 0.36)


## The real model: a four-engined transport (Dave Love, Sketchfab, CC-BY 4.0; its tail's emblem and
## serial and its roundels painted out; assets/vehicles/transport_plane). Turned nose to -Z and
## sized LENGTH long; the built one below if it is missing.
const MODEL := "res://assets/vehicles/transport_plane/transport_plane.gltf"
const LENGTH := 30.0
## The model's turn about Y to put its nose to -Z (found from a look at it from above).
const MODEL_YAW := PI


func _ready() -> void:
	if ResourceLoader.exists(MODEL):
		_real()
		return
	_built()


func _real() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var model: Node3D = (load(MODEL) as PackedScene).instantiate()
	holder.add_child(model)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := holder.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb() if holder.is_inside_tree() else mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	holder.rotation.y = MODEL_YAW
	# Its length along the fuselage (the shorter of the two level sides: the wings are wider).
	var along := minf(box.size.x, box.size.z)
	var k := LENGTH / maxf(along, 0.001)
	model.scale = Vector3.ONE * k
	model.position = -box.get_center() * k


func _built() -> void:
	var body := StandardMaterial3D.new()
	body.albedo_color = GREY
	body.roughness = 0.55
	body.metallic = 0.3
	var dark := StandardMaterial3D.new()
	dark.albedo_color = DARK
	dark.roughness = 0.7
	# The fuselage, a rounded nose and a tail cone rising to the fin.
	_cyl(Vector3(0, 0, 0), 1.9, 22.0, body, Vector3.RIGHT * PI * 0.5)
	_ball(Vector3(0, -0.1, -11.0), 1.9, body)
	_box(Vector3(0, 0.6, 13.5), Vector3(2.6, 2.4, 6.0), body, Vector3(deg_to_rad(-8), 0, 0))
	# The cockpit windows.
	_box(Vector3(0, 0.9, -11.9), Vector3(2.2, 0.5, 0.9), dark)
	# The wing on top, its four engines and propeller discs.
	_box(Vector3(0, 1.85, -1.5), Vector3(36.0, 0.35, 4.2), body)
	for x in [-12.5, -6.5, 6.5, 12.5]:
		_cyl(Vector3(x, 1.35, -3.2), 0.6, 3.6, body, Vector3.RIGHT * PI * 0.5)
		_cyl(Vector3(x, 1.35, -5.05), 1.9, 0.05, dark, Vector3.RIGHT * PI * 0.5)
	# The tail: the fin and the tailplane.
	_box(Vector3(0, 4.3, 15.5), Vector3(0.35, 5.6, 3.6), body, Vector3(deg_to_rad(18), 0, 0))
	_box(Vector3(0, 2.4, 16.2), Vector3(12.0, 0.3, 2.8), body)


func _box(at: Vector3, size: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_add(bm, at, mat, rot)


func _cyl(at: Vector3, r: float, length: float, mat: Material, rot := Vector3.ZERO) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = length
	cm.radial_segments = 16
	_add(cm, at, mat, rot)


func _ball(at: Vector3, r: float, mat: Material) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	_add(sm, at, mat, Vector3.ZERO)


func _add(mesh: Mesh, at: Vector3, mat: Material, rot: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	add_child(mi)
