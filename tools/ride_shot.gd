extends Node
## Riders seen in a car: the local player driving and a bot beside them, from behind (the driving
## camera) and from the side, for the seated clips and the car's clear glass:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=1 --wow-ride-shots=<dir>[,name]

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("ride-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 120:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	r.input_source = func() -> NetInput: return NetInput.new()
	if r.vehicles.is_empty():
		print("RIDE no car")
		get_tree().quit()
		return
	var car: Vehicle = r.vehicles.values()[0]
	me.global_position = car.global_position + car.global_basis.x * 2.0
	await get_tree().physics_frame
	print("RIDE driver in: %s" % r._server_enter_vehicle(me))
	var bot: NetPlayer = null
	for id: int in r.players:
		if id != me.peer_id:
			bot = r.players[id]
	if bot:
		r._bots.erase(bot.peer_id)
		bot.global_position = car.global_position + car.global_basis.x * 2.0
		print("RIDE passenger in: %s (seat %d)" % [r._server_enter_vehicle(bot), bot.seat])
	for i in 60:
		await get_tree().process_frame
	await _shot("behind")
	me.camera_held = true
	var side := car.global_position + car.global_basis.x * 4.2 + Vector3.UP * 1.5
	me.camera.global_position = side
	me.camera.look_at(car.global_position + Vector3.UP * 1.0)
	await _shot("side")
	print("RIDE done; seats %s" % [car.seats])
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("ride_%s_%s.png" % [_name, name]))
