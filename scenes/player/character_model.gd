class_name CharacterModel
extends Node3D
## Placeholder humanoid built from primitive meshes, with procedural walk, crouch, sit and
## strike poses. It faces -Z. Replace it with a licensed rigged character (see docs/ASSETS.md);
## apply_appearance() and animate() are the contract the player relies on.

const SKIN_TONES: Array[Color] = [Color("f1c9a5"), Color("e0ac83"), Color("c68b5c"), Color("a5683f"), Color("7d4a2b"), Color("4e2e1c")]
const HAIR_COLORS: Array[Color] = [Color("17130f"), Color("3b2617"), Color("6b4424"), Color("8a3b1e"), Color("c9a25c"), Color("8d8a85")]
const OUTFIT_COLORS: Array[Color] = [Color("5a6142"), Color("a08a62"), Color("2f3d52"), Color("383b3e"), Color("6b2f2a"), Color("2f4a36")]
const BODY_WIDTH: Array[float] = [0.88, 1.0, 1.16]
## Visual layer (value 2) for head and hair; the first-person camera hides it.
const HEAD_LAYER := 2

const HIP_Y := 0.92
const THIGH := 0.45
const SHIN := 0.45
const UPPER_ARM := 0.29
const FOREARM := 0.28

var _rig: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _hair: Node3D
var _hip := {}
var _knee := {}
var _shoulder := {}
var _elbow := {}
var _mats := {}


func _init() -> void:
	for k in ["skin", "outfit", "pants", "hair"]:
		_mats[k] = _mat(Color.WHITE)
	_mats["boots"] = _mat(Color("3a2a1f"))
	_mats["belt"] = _mat(Color("4a3826"))
	_mats["eye"] = _mat(Color("15120f"))
	_build()
	apply_appearance(CharacterData.default_appearance())


func apply_appearance(look: Dictionary) -> void:
	var skin: Color = SKIN_TONES[clampi(int(look.get("skin_tone", 2)), 0, SKIN_TONES.size() - 1)]
	var outfit: Color = OUTFIT_COLORS[clampi(int(look.get("outfit_color", 0)), 0, OUTFIT_COLORS.size() - 1)]
	(_mats["skin"] as StandardMaterial3D).albedo_color = skin
	(_mats["outfit"] as StandardMaterial3D).albedo_color = outfit
	(_mats["pants"] as StandardMaterial3D).albedo_color = outfit.darkened(0.45)
	(_mats["hair"] as StandardMaterial3D).albedo_color = HAIR_COLORS[clampi(int(look.get("hair_color", 0)), 0, HAIR_COLORS.size() - 1)]
	var w: float = BODY_WIDTH[clampi(int(look.get("body_type", 1)), 0, BODY_WIDTH.size() - 1)]
	_hips.scale = Vector3(w, 1.0, lerpf(1.0, w, 0.6))
	_head.scale = Vector3(1.0 / w, 1.0, 1.0 / lerpf(1.0, w, 0.6))
	_build_hair(clampi(int(look.get("hair_style", 1)), 0, 4))


## phase: walk cycle in radians; move: 0..1 gait amount; crouch/sit: 0..1 blends;
## strike: 0..1 progress of the current punch (0 when idle).
func animate(phase: float, move: float, crouch: float, sit: float, strike: float) -> void:
	var swing := sin(phase) * 0.6 * move
	var lift_l := maxf(0.0, -sin(phase)) * 0.9 * move
	var lift_r := maxf(0.0, sin(phase)) * 0.9 * move
	var bend := crouch * 1.0 + sit * 1.57
	var knee_bend := crouch * 1.6 + sit * 1.57
	(_hip[-1] as Node3D).rotation.x = swing + bend
	(_hip[1] as Node3D).rotation.x = -swing + bend
	(_knee[-1] as Node3D).rotation.x = -(lift_l + knee_bend)
	(_knee[1] as Node3D).rotation.x = -(lift_r + knee_bend)
	_rig.position.y = -(crouch * 0.29 + sit * 0.45) - absf(sin(phase)) * 0.035 * move
	_torso.rotation.x = -0.22 * crouch - 0.07 * move

	var guard := 1.0 if strike > 0.0 else 0.0
	var punch := sin(clampf(strike, 0.0, 1.0) * PI)
	(_shoulder[-1] as Node3D).rotation.x = lerpf(-swing * 0.8 + sit * 0.35, 0.75, guard)
	(_elbow[-1] as Node3D).rotation.x = lerpf(0.3 + sit * 0.5, 1.7, guard)
	(_shoulder[1] as Node3D).rotation.x = lerpf(swing * 0.8 + sit * 0.35, 1.55, punch)
	(_elbow[1] as Node3D).rotation.x = lerpf(0.3 + sit * 0.5 + guard * 1.2, 0.05, punch)
	(_shoulder[1] as Node3D).rotation.z = lerpf(0.0, 0.12, punch)


func _build() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	_hips = Node3D.new()
	_hips.position.y = HIP_Y
	_rig.add_child(_hips)
	_box(_hips, Vector3(0.34, 0.17, 0.21), Vector3(0, 0.02, 0), "pants")

	_torso = Node3D.new()
	_torso.position.y = 0.08
	_hips.add_child(_torso)
	_box(_torso, Vector3(0.40, 0.50, 0.23), Vector3(0, 0.27, 0), "outfit")
	_box(_torso, Vector3(0.37, 0.06, 0.24), Vector3(0, 0.03, 0), "belt")

	_head = Node3D.new()
	_head.position.y = 0.55
	_torso.add_child(_head)
	_capsule(_head, 0.055, 0.14, Vector3(0, 0.03, 0), "skin", HEAD_LAYER)
	var skull := _sphere(_head, 0.115, 0.25, Vector3(0, 0.17, 0), "skin", HEAD_LAYER)
	skull.scale = Vector3(1.0, 1.0, 1.06)
	for side in [-1, 1]:
		_sphere(_head, 0.017, 0.034, Vector3(side * 0.042, 0.19, -0.108), "eye", HEAD_LAYER)
	_box(_head, Vector3(0.028, 0.045, 0.03), Vector3(0, 0.15, -0.122), "skin", HEAD_LAYER)
	_hair = Node3D.new()
	_head.add_child(_hair)

	for side in [-1, 1]:
		var sh := Node3D.new()
		sh.position = Vector3(side * 0.255, 0.47, 0)
		_torso.add_child(sh)
		_capsule(sh, 0.058, UPPER_ARM + 0.08, Vector3(0, -UPPER_ARM / 2.0, 0), "outfit")
		var el := Node3D.new()
		el.position.y = -UPPER_ARM
		sh.add_child(el)
		_capsule(el, 0.048, FOREARM + 0.06, Vector3(0, -FOREARM / 2.0, 0), "skin")
		_sphere(el, 0.052, 0.1, Vector3(0, -FOREARM - 0.03, 0), "skin")
		_shoulder[side] = sh
		_elbow[side] = el

		var hip := Node3D.new()
		hip.position = Vector3(side * 0.095, 0.0, 0)
		_hips.add_child(hip)
		_capsule(hip, 0.078, THIGH + 0.1, Vector3(0, -THIGH / 2.0, 0), "pants")
		var knee := Node3D.new()
		knee.position.y = -THIGH
		hip.add_child(knee)
		_capsule(knee, 0.064, SHIN + 0.06, Vector3(0, -SHIN / 2.0, 0), "pants")
		_box(knee, Vector3(0.115, 0.11, 0.24), Vector3(0, -SHIN + 0.035, -0.035), "boots")
		_hip[side] = hip
		_knee[side] = knee


func _build_hair(style: int) -> void:
	for c in _hair.get_children():
		c.free()
	match style:
		1:
			_sphere(_hair, 0.124, 0.16, Vector3(0, 0.215, 0.008), "hair", HEAD_LAYER)
		2:
			_sphere(_hair, 0.122, 0.13, Vector3(0, 0.21, 0.01), "hair", HEAD_LAYER)
			_box(_hair, Vector3(0.2, 0.06, 0.2), Vector3(0, 0.275, 0.01), "hair", HEAD_LAYER)
		3:
			_sphere(_hair, 0.126, 0.17, Vector3(0, 0.215, 0.01), "hair", HEAD_LAYER)
			_box(_hair, Vector3(0.22, 0.3, 0.07), Vector3(0, 0.08, 0.09), "hair", HEAD_LAYER)
		4:
			_sphere(_hair, 0.124, 0.16, Vector3(0, 0.215, 0.008), "hair", HEAD_LAYER)
			_sphere(_hair, 0.055, 0.11, Vector3(0, 0.2, 0.14), "hair", HEAD_LAYER)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat_key: String, layer: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = _mats[mat_key]
	mi.layers = layer
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat_key: String, layer: int = 1) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(parent, m, pos, mat_key, layer)


func _capsule(parent: Node3D, radius: float, height: float, pos: Vector3, mat_key: String, layer: int = 1) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(height, radius * 2.0)
	m.radial_segments = 12
	m.rings = 4
	return _add(parent, m, pos, mat_key, layer)


func _sphere(parent: Node3D, radius: float, height: float, pos: Vector3, mat_key: String, layer: int = 1) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 16
	m.rings = 8
	return _add(parent, m, pos, mat_key, layer)
