class_name CamelModel
extends Node3D
## A loaded camel of a caravan (CaravanView): a sandy body on long legs, one hump with its load
## (two bags hung either side and a cloth over), a long neck curving up to a small head. Its legs
## swing in a camel's pace (both legs of a side together) as it walks. Made here from simple
## shapes: a stand-in until Unreal's.

const SAND := Color(0.74, 0.58, 0.4)
const DARK := Color(0.52, 0.39, 0.26)
const CLOTH := Color(0.55, 0.16, 0.12)
const BAG := Color(0.42, 0.33, 0.22)
## Steps a second at its walk, how far its legs swing (radians).
const PACE := 1.1
const SWING := 0.35

var _legs: Array[Node3D] = []
var _walk := 0.0


func _ready() -> void:
	var sand := _mat(SAND)
	_part(_capsule(0.42, 1.7), Vector3(0, 1.75, 0), Vector3(PI * 0.5, 0, 0), sand)
	_part(_sphere(0.42, 0.7), Vector3(0, 2.15, 0.05), Vector3.ZERO, sand)
	# Its load: a cloth over the hump, a bag either side.
	_part(_box(Vector3(1.0, 0.08, 0.9)), Vector3(0, 2.42, 0.05), Vector3.ZERO, _mat(CLOTH))
	for side: float in [-1.0, 1.0]:
		_part(_box(Vector3(0.28, 0.6, 0.7)), Vector3(side * 0.55, 1.95, 0.05), Vector3(0, 0, side * 0.12), _mat(BAG))
	# Neck up and forward, the head at its end.
	var neck := _part(_capsule(0.14, 1.1), Vector3(0, 2.05, -0.95), Vector3(-0.55, 0, 0), sand)
	neck.name = "Neck"
	_part(_capsule(0.13, 0.55), Vector3(0, 2.55, -1.3), Vector3(PI * 0.5 - 0.25, 0, 0), _mat(DARK))
	# Legs from the shoulders and hips, each turning at its top.
	for at: Vector3 in [Vector3(0.25, 1.5, -0.6), Vector3(-0.25, 1.5, -0.6), Vector3(0.25, 1.5, 0.6), Vector3(-0.25, 1.5, 0.6)]:
		var hip := Node3D.new()
		hip.position = at
		add_child(hip)
		var leg := MeshInstance3D.new()
		leg.mesh = _capsule(0.08, 1.5)
		leg.position = Vector3(0, -0.75, 0)
		leg.material_override = sand
		hip.add_child(leg)
		_legs.append(hip)


## Walks it `metres` on (its legs' swing follows the ground it covers).
func walk(metres: float) -> void:
	_walk += metres
	var ph := _walk / CaravanSim.SPEED * PACE * TAU
	# A camel paces: both legs of one side forward together.
	for i in _legs.size():
		var side := 1.0 if i % 2 == 0 else -1.0
		_legs[i].rotation.x = sin(ph) * SWING * side


func _part(mesh: Mesh, at: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.rotation = rot
	m.material_override = mat
	add_child(m)
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


func _sphere(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	return s


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b
