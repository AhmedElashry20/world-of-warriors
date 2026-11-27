extends Node
## The town that remembers, on its shops (DistrictMemory, CityMap.set_shutters):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh_olaya --wow-shutter-shots=<dir>[,name]
## shutter_<name>_calm.png: 14 m out from the shops nearest the fighting's middle, facing them;
## _hostile.png: the same once that quarter has turned against us (its shops all shut);
## _friendly.png: once it is at peace.

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("shutter-shots", "")).split(",")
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
	var at := Vector3(xf.origin.x, 0.1, xf.origin.z) + out * 14.0
	var face := atan2(out.x, out.z)
	print("SHUTTER quarter %s, %d bays in it, standing at %s" % [best[2], city.shutter_bays.filter(func(b: Array) -> bool: return b[2] == best[2]).size(), at])
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = face
		f.pitch = 0.05
		return f
	var keep := func() -> void:
		me.global_position = at
		me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	await _shot("calm", city)
	var q: Vector2i = best[2]
	var spot := Vector3((q.x + 0.5) * DistrictMemory.CELL, 0.0, (q.y + 0.5) * DistrictMemory.CELL)
	r.districts.change(spot, -90.0)
	await get_tree().create_timer(2.5).timeout
	await _shot("hostile", city)
	r.districts.change(spot, 150.0)
	await get_tree().create_timer(2.5).timeout
	await _shot("friendly", city)
	get_tree().physics_frame.disconnect(keep)
	get_tree().quit()


func _shot(which: String, city: CityMap) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("shutter_%s_%s.png" % [_name, which]))
	print("SHUTTER shot %s: %d shops shut in all" % [which, city.shop_shutters_down])
