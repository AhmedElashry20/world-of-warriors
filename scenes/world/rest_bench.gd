class_name RestBench
extends StaticBody3D
## Wooden bench. Sitting recovers fatigue faster and doubles stamina regeneration.

const SEAT_HEIGHT := 0.0


func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.6, 0.45, 0.45)
	col.shape = shape
	col.position.y = 0.225
	add_child(col)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("7a5a3a")
	wood.roughness = 0.9
	var seat := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(1.6, 0.07, 0.45)
	seat.mesh = sm
	seat.position.y = 0.43
	seat.material_override = wood
	add_child(seat)
	for x in [-0.7, 0.7]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.08, 0.4, 0.4)
		leg.mesh = lm
		leg.position = Vector3(x, 0.2, 0)
		leg.material_override = wood
		add_child(leg)


func get_interaction_key() -> String:
	return "prompt.rest"


func interact(player: Node) -> void:
	# The seat faces the bench's -Z side; the player's feet go just in front of the bench.
	var seat := Transform3D(global_basis, global_position + global_basis * Vector3(0, SEAT_HEIGHT, 0.0))
	player.call("start_rest", seat)
