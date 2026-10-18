class_name TrainingDummy
extends StaticBody3D
## Padded striking post. Strikes from the player wobble it and train melee through
## GameState.train("strike").

var _bag: Node3D
var _tilt := Vector2.ZERO
var _tilt_vel := Vector2.ZERO


func _ready() -> void:
	add_to_group("training_dummy")
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 1.8
	col.shape = shape
	col.position.y = 0.9
	add_child(col)

	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.38
	bm.bottom_radius = 0.42
	bm.height = 0.12
	base.mesh = bm
	base.position.y = 0.06
	base.material_override = _mat(Color("4b3a2a"))
	add_child(base)

	_bag = Node3D.new()
	_bag.position.y = 0.12
	add_child(_bag)
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.05
	pm.bottom_radius = 0.06
	pm.height = 0.5
	post.mesh = pm
	post.position.y = 0.25
	post.material_override = _mat(Color("5c4532"))
	_bag.add_child(post)
	var bag := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.24
	cm.height = 1.2
	bag.mesh = cm
	bag.position.y = 1.05
	bag.material_override = _mat(Color("8a6e45"))
	_bag.add_child(bag)
	for y in [0.75, 1.3]:
		var band := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.245
		tm.bottom_radius = 0.245
		tm.height = 0.06
		band.mesh = tm
		band.position.y = y
		band.material_override = _mat(Color("3d2f22"))
		_bag.add_child(band)


func take_hit(direction: Vector3) -> void:
	_tilt_vel += Vector2(direction.z, -direction.x) * 2.4


func _physics_process(dt: float) -> void:
	_tilt_vel += -_tilt * 60.0 * dt - _tilt_vel * 7.0 * dt
	_tilt += _tilt_vel * dt
	_bag.rotation = Vector3(_tilt.x, 0.0, _tilt.y)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m
