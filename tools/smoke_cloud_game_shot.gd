extends Node
## A smoke grenade thrown down Riyadh's main street, for a look at its cloud in the game:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh [--wow-time=night] --wow-cloud-shots=<dir>[,name]
## cloud_<name>_0.png as the cloud spreads (1 s after it goes off), _1 standing (5 s), _near
## from 10 m, _in from inside it (the player moved into its middle). Prints where it went off.

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("cloud-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1 and arg[1] != "":
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	var yaw := deg_to_rad(-133.0)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		return f
	me.global_position = Vector3(-178.9, 0.0, -166.6)
	await get_tree().create_timer(1.0).timeout
	var f := NetInput.new()
	f.yaw = yaw
	f.pitch = 0.05
	r._server_throw(me, f, 0.0, r.GRENADE_SMOKE)
	# Until it goes off (a smoke grenade waits to land): a SmokeCloud in the scene.
	var cloud: Node3D = null
	var waited := 0.0
	while cloud == null and waited < 12.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
		for c: Node in r.get_children():
			if c is SmokeCloud:
				cloud = c
	if cloud == null:
		print("CLOUD no cloud in 12 s")
		get_tree().quit()
		return
	var born := Time.get_ticks_msec()
	print("CLOUD %s went off %.1f m from the player after %.1f s, %d puffs" % [_name, cloud.global_position.distance_to(me.global_position), waited, cloud.get_child_count()])
	for m in 2:
		var at: float = [1.0, 5.0][m]
		while (Time.get_ticks_msec() - born) / 1000.0 < at:
			await get_tree().process_frame
		await _shot("%d" % m)
	var back := me.global_position - cloud.global_position
	back.y = 0.0
	me.global_position = cloud.global_position + back.normalized() * 10.0
	await get_tree().create_timer(0.6).timeout
	await _shot("near")
	me.global_position = cloud.global_position + Vector3(0.3, 0.0, 0.3)
	await get_tree().create_timer(0.6).timeout
	await _shot("in")
	print("CLOUD DONE")
	get_tree().quit()


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("cloud_%s_%s.png" % [_name, what]))
