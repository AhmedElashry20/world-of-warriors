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
	_split_rear(model)


## The rear doors (PUBG's ride, the owner, Dec 14: "the rear door opens, seen as it opens"): the
## model is one shell, its tail closed. The shell's triangles over the opening (under the tail,
## |x| < DOOR_HALF, aft of RAMP_HINGE and under DOOR_TOP) are taken out of it into `_shut`, drawn
## while the doors are shut; opening, they give way to two leaves of our own: the ramp, hinged on
## the hold's floor at its aft end, that swings down to level, and the upper door aft of it that
## swings up under the tail. (The model's own triangles there are long slivers: turned on a hinge
## they stood out of the tail as spikes.) `open(k)` sets them, 0 shut, 1 open.
## (Plane-local, nose to -Z: the hold's floor is at about FLOOR, the shell's underside rises aft
## from -4.7 at z 4 to -1.1 at z 14.)
const FLOOR := -4.55
const RAMP_HINGE := Vector3(0.0, -4.62, 3.6)
const RAMP_SPLIT := 8.2
const RAMP_LENGTH := 4.9
const DOOR_TOP := -1.6
const DOOR_HINGE := Vector3(0.0, -1.5, 13.2)
const DOOR_LENGTH := 5.2
const DOOR_HALF := 1.62
const DOOR_END := 13.2
## The leaves' turn (radians, about the plane's X): shut they lie along the underside, the ramp
## RAMP_SHUT up from level, the door DOOR_SHUT; open, the ramp RAMP_OPEN (a little under level),
## the door up under the tail.
const RAMP_SHUT := -0.36
const RAMP_OPEN := 0.05
const DOOR_SHUT := -0.26
const DOOR_OPEN := 0.06
var _ramp: Node3D
var _door: Node3D
var _shut: Node3D
var _open := -1.0


func _split_rear(model: Node3D) -> void:
	_shut = Node3D.new()
	_shut.name = "ShutShell"
	add_child(_shut)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var mat := mi.mesh.surface_get_material(0) if mi.mesh.get_surface_count() > 0 else null
		if mat == null or mat.resource_name == "wheel":
			continue
		# (The model's own transform down to this mesh, in the plane's frame.)
		var t := _local_of(mi)
		var keep := ArrayMesh.new()
		var cut := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			if idx.is_empty():
				idx.resize(v.size())
				for i in v.size():
					idx[i] = i
			# (Packed arrays are values: each part its own variable, appended to in place.)
			var p0 := PackedInt32Array()
			var p1 := PackedInt32Array()
			for i in range(0, idx.size(), 3):
				var c := t * ((v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0)
				var tri := PackedInt32Array([idx[i], idx[i + 1], idx[i + 2]])
				if c.z > RAMP_HINGE.z and c.z < DOOR_END and c.y < DOOR_TOP and absf(c.x) < DOOR_HALF:
					p1.append_array(tri)
				else:
					p0.append_array(tri)
			var smat := mi.mesh.surface_get_material(s)
			if p1.is_empty():
				continue
			for j in 2:
				var part: PackedInt32Array = p0 if j == 0 else p1
				if part.is_empty():
					continue
				var a := arr.duplicate()
				a[Mesh.ARRAY_INDEX] = part
				var into: ArrayMesh = keep if j == 0 else cut
				into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
				into.surface_set_material(into.get_surface_count() - 1, smat)
		if cut.get_surface_count() == 0:
			continue
		mi.mesh = keep
		var cm := MeshInstance3D.new()
		cm.mesh = cut
		cm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shut.add_child(cm)
		cm.transform = t
	_build_leaves()
	open(0.0)


## The ramp and the upper door: plates the opening's width, the hold's metal floor on the inside
## (dark, with its rails), the plane's paint underneath.
func _build_leaves() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.33, 0.38, 0.29)
	paint.roughness = 0.75
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.2, 0.21, 0.22)
	metal.roughness = 0.6
	metal.metallic = 0.4
	var rail := StandardMaterial3D.new()
	rail.albedo_color = Color(0.42, 0.43, 0.44)
	rail.roughness = 0.4
	rail.metallic = 0.7
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.85, 0.66, 0.12)
	stripe.roughness = 0.6
	_ramp = Node3D.new()
	_ramp.name = "Ramp"
	_ramp.position = RAMP_HINGE
	add_child(_ramp)
	var w := DOOR_HALF * 2.0
	_box_on(_ramp, Vector3(0, -0.06, RAMP_LENGTH * 0.5), Vector3(w, 0.1, RAMP_LENGTH), paint)
	_box_on(_ramp, Vector3(0, 0.0, RAMP_LENGTH * 0.5), Vector3(w - 0.06, 0.03, RAMP_LENGTH - 0.04), metal)
	for x in [-1.05, -0.35, 0.35, 1.05]:
		_box_on(_ramp, Vector3(x, 0.035, RAMP_LENGTH * 0.5), Vector3(0.08, 0.05, RAMP_LENGTH - 0.1), rail)
	# (A yellow edge at its lip, as on a real ramp, and its side walls.)
	_box_on(_ramp, Vector3(0, 0.03, RAMP_LENGTH - 0.12), Vector3(w - 0.06, 0.04, 0.2), stripe)
	for x in [-DOOR_HALF + 0.04, DOOR_HALF - 0.04]:
		_box_on(_ramp, Vector3(x, 0.2, RAMP_LENGTH * 0.5), Vector3(0.06, 0.4, RAMP_LENGTH), paint)
	_door = Node3D.new()
	_door.name = "UpperDoor"
	_door.position = DOOR_HINGE
	add_child(_door)
	_box_on(_door, Vector3(0, -0.05, -DOOR_LENGTH * 0.5), Vector3(w, 0.1, DOOR_LENGTH), paint)
	_box_on(_door, Vector3(0, 0.01, -DOOR_LENGTH * 0.5), Vector3(w - 0.08, 0.02, DOOR_LENGTH - 0.06), metal)


func _box_on(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## `mi`'s transform in this plane's frame (through the model's nodes, before it is in the tree).
func _local_of(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var at: Node = n
	while at != null and at != self:
		t = (at as Node3D).transform * t
		at = at.get_parent()
	return t


## The rear doors `k` open (0 shut, 1 the ramp level and the upper door up under the tail).
func open(k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	if k == _open or _ramp == null:
		return
	_open = k
	# Shut: the model's own shell; once they move, the leaves.
	_shut.visible = k <= 0.0
	_ramp.visible = k > 0.0
	_door.visible = k > 0.0
	# (The door up first, the ramp down after it, as a real one.)
	_door.rotation.x = lerpf(DOOR_SHUT, DOOR_OPEN, ease(clampf(k * 1.6, 0.0, 1.0), -1.8))
	_ramp.rotation.x = lerpf(RAMP_SHUT, RAMP_OPEN, ease(clampf(k * 1.4 - 0.4, 0.0, 1.0), -1.8))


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
