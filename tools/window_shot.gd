extends Node
## The rooms behind the windows (openings.gdshader, room_seen), from the street:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh_olaya --wow-window-shots=<dir>[,name]
## window_<name>_a.png: 9 m out from the houses nearest the fighting's middle, 6 m along, looking up
## at their upper floors at a slant; _b.png: 5 m further along (the rooms should move between the
## two as rooms do, not as pictures on the glass).

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("window-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	Settings.auto_graphics = false
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	var city := r.map as CityMap
	var me: NetPlayer = r.local_player
	var best: Array = city.shutter_bays[0]
	var mid := city.play_centre()
	for b: Array in city.shutter_bays:
		if Vector2((b[1] as Transform3D).origin.x, (b[1] as Transform3D).origin.z).distance_to(mid) < Vector2((best[1] as Transform3D).origin.x, (best[1] as Transform3D).origin.z).distance_to(mid):
			best = b
	var xf: Transform3D = best[1]
	var out := Vector3(xf.basis.z.x, 0.0, xf.basis.z.z).normalized()
	var along := Vector3(-out.z, 0.0, out.x)
	var target := Vector3(xf.origin.x, 0.0, xf.origin.z)
	var at := target + out * 9.0 + along * 6.0
	var spot := [at]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		var to: Vector3 = target - (spot[0] as Vector3)
		f.yaw = atan2(-to.x, -to.z)
		f.pitch = 0.32
		return f
	var keep := func() -> void:
		me.global_position = spot[0]
		me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	await _shot("a")
	spot[0] = at + along * 5.0
	await get_tree().create_timer(1.0).timeout
	await _shot("b")
	get_tree().physics_frame.disconnect(keep)
	get_tree().quit()


func _shot(which: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("window_%s_%s.png" % [_name, which]))
	print("WINDOW shot %s" % which)
