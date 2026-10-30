extends Node
## Sounds heard through walls (RangeFx.occluded, the Muffled bus): in Riyadh, a shot and a step in
## the open in front of the player, then a shot and a step just behind the first building the view
## meets; prints which bus each went through.
##   godot --path . --resolution 960x540 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-wall-sound-check


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(4.0).timeout
	var me: NetPlayer = r.local_player
	var yaw := deg_to_rad(-133.0)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		return f
	me.global_position = Vector3(-178.9, 0.0, -166.6)
	for i in 20:
		await get_tree().physics_frame
	var fx: RangeFx = r._fx
	var cam := get_viewport().get_camera_3d()
	var ahead := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var space := me.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + ahead * 150.0, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		print("WALLSOUND no building ahead")
		get_tree().quit()
		return
	var wall: Vector3 = hit["position"]
	var open := cam.global_position + ahead * (cam.global_position.distance_to(wall) * 0.5)
	open.y = 0.0
	var behind := wall + ahead * 4.0
	behind.y = 0.0
	for spot: Array in [["in the open", open], ["behind the wall", behind]]:
		fx.gunshot("rifle", spot[1], false)
		var shot_bus: StringName = fx._voices3d[(fx._voice3d_i - 1 + fx._voices3d.size()) % fx._voices3d.size()].bus
		fx.step(spot[1], true, 0.0)
		var step_bus: StringName = fx._steps[(fx._step_i - 1 + fx._steps.size()) % fx._steps.size()].bus
		print("WALLSOUND %s (%.0f m): shot on %s, step on %s" % [spot[0], cam.global_position.distance_to(spot[1]), shot_bus, step_bus])
	print("WALLSOUND muffled count %d" % fx.played.get("muffled", 0))
	get_tree().quit()
