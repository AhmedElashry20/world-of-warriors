class_name CaravanView
extends Node3D
## The caravan as everyone sees it (CaravanSim says where): its camels in a string along the road,
## a rope from each to the one before, walking; raided, they stand.

var session: Node
var _camels: Array[CamelModel] = []
var _ropes: Array[MeshInstance3D] = []
var _last := -1.0


func _process(_dt: float) -> void:
	var c: CaravanSim = session.get("caravan") if session else null
	if c == null:
		if not _camels.is_empty():
			for n in _camels + _ropes:
				n.queue_free()
			_camels.clear()
			_ropes.clear()
		_last = -1.0
		return
	if _camels.is_empty():
		var rope := StandardMaterial3D.new()
		rope.albedo_color = Color(0.3, 0.24, 0.17)
		for i in CaravanSim.CAMELS:
			var cm := CamelModel.new()
			add_child(cm)
			_camels.append(cm)
			if i > 0:
				var r := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.015
				cyl.bottom_radius = 0.015
				cyl.height = 1.0
				r.mesh = cyl
				r.material_override = rope
				add_child(r)
				_ropes.append(r)
	var moved := 0.0 if _last < 0.0 else maxf(c.distance - _last, 0.0)
	_last = c.distance
	for i in _camels.size():
		var cam: Array = c.camel(i)
		_camels[i].position = cam[0]
		_camels[i].rotation = Vector3(0.0, cam[1], 0.0)
		_camels[i].walk(moved)
	# The rope: from each camel's head down to the tail of the one before... (the one ahead's tail
	# to this one's head).
	for i in _ropes.size():
		var head := _camels[i + 1].global_transform * Vector3(0.0, 2.4, -1.5)
		var tail := _camels[i].global_transform * Vector3(0.0, 1.7, 0.9)
		var mid := (head + tail) * 0.5
		var len := head.distance_to(tail)
		_ropes[i].global_position = mid
		if len > 0.05:
			var up := (tail - head) / len
			var side := up.cross(Vector3.UP)
			if side.length() < 0.01:
				side = Vector3.RIGHT
			var x := side.normalized()
			_ropes[i].global_basis = Basis(x, up * len, x.cross(up))
