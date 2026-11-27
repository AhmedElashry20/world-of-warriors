class_name CaravanView
extends Node3D
## The caravan as everyone sees it (CaravanSim says where): its camels in a string along the road,
## a rope from each to the one before, walking; raided, they stand.

var session: Node
var _camels: Array[CamelModel] = []
var _ropes: Array[MeshInstance3D] = []
var _last := -1.0
## Its driver: a man of the town, dressed as its people (Townsfolk's look), walking at the lead
## camel's head on its left, its halter rope in his hand.
var _driver: SoldierModel
var _halter: MeshInstance3D
## Where he walks, in the lead camel's space (ahead of its shoulder, by its head, on its left).
const DRIVER_AT := Vector3(-0.85, 0.0, -2.35)


func _process(dt: float) -> void:
	var c: CaravanSim = session.get("caravan") if session else null
	if c == null:
		if not _camels.is_empty():
			for n in _camels + _ropes:
				n.queue_free()
			_camels.clear()
			_ropes.clear()
			if _driver:
				_driver.queue_free()
				_halter.queue_free()
				_driver = null
		_last = -1.0
		return
	if _camels.is_empty():
		var rope := StandardMaterial3D.new()
		rope.albedo_color = Color(0.3, 0.24, 0.17)
		for i in CaravanSim.CAMELS:
			var cm := CamelModel.new()
			cm.bells = i == 0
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
	if _driver == null:
		_driver = SoldierModel.new()
		var tf: Node = session.get("townsfolk")
		var style: String = tf.wardrobe if tf else "gulf"
		var a: Array = Townsfolk.AVATARS[0]
		_driver.avatar_name = a[0]
		_driver.female = a[1]
		_driver.dress = Townsfolk.look(3, a[1], style)
		_driver.armed = false
		_driver.manual_animation = true
		add_child(_driver)
		_halter = MeshInstance3D.new()
		var hc := CylinderMesh.new()
		hc.top_radius = 0.012
		hc.bottom_radius = 0.012
		hc.height = 1.0
		_halter.mesh = hc
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.3, 0.24, 0.17)
		_halter.material_override = hm
		add_child(_halter)
	var moved := 0.0 if _last < 0.0 else maxf(c.distance - _last, 0.0)
	_last = c.distance
	for i in _camels.size():
		var cam: Array = c.camel(i)
		_camels[i].position = cam[0]
		_camels[i].rotation = Vector3(0.0, cam[1], 0.0)
		_camels[i].walk(moved, dt)
	# The driver at the lead camel's head, walking as it walks (standing when it stops), and the
	# halter rope from his hand to its muzzle.
	var lead_cam: Array = c.camel(0)
	var lb := Basis(Vector3.UP, float(lead_cam[1]))
	_driver.position = (lead_cam[0] as Vector3) + lb * DRIVER_AT
	_driver.rotation.y = float(lead_cam[1])
	var walking := c.state == CaravanSim.State.MOVING and moved > 0.0
	_driver.act(CaravanSim.SPEED if walking else 0.0, "move" if walking else "wait")
	_driver.step_animation(dt)
	var hand := _driver.global_position + lb * Vector3(0.35, 1.0, -0.1)
	var muzzle := _camels[0].global_transform * Vector3(0.0, 2.05, -2.3)
	var hl := hand.distance_to(muzzle)
	if hl > 0.05:
		var up := (muzzle - hand) / hl
		var side := up.cross(Vector3.UP)
		if side.length() < 0.01:
			side = Vector3.RIGHT
		var x := side.normalized()
		_halter.global_transform = Transform3D(Basis(x, up * hl, x.cross(up)), (hand + muzzle) * 0.5)
	# The ropes: from each camel's muzzle to the saddle of the one ahead.
	for i in _ropes.size():
		var head := _camels[i + 1].global_transform * Vector3(0.0, 2.05, -2.15)
		var tail := _camels[i].global_transform * Vector3(0.0, 2.2, 0.75)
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
