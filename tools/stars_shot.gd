extends Node
## Navigating by the stars, pictured (docs/IDEAS.md 7):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-time=night --wow-stars-shots=<dir>,name[,x,z]
## stars_<name>_dark.png: at night on a street point far from every lamp (or at x, z), facing north
## and up a little (the pole star 25 degrees up): the map and the compass as they are there.

var _dir := ""
var _name := "now"
var _at := Vector3.INF


func _ready() -> void:
	var arg := String(GameState.cli.get("stars-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	if arg.size() > 3:
		_at = Vector3(float(arg[2]), 0.0, float(arg[3]))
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
	var me: NetPlayer = r.local_player
	var city := r.map as CityMap
	if _at == Vector3.INF and city and city.get("lamp_spots") != null:
		# The street point within the play area furthest from every lamp.
		var best := -1.0
		for w: Vector3 in city.waypoints:
			if Vector2(w.x, w.z).distance_to(city.play_centre()) > city.area_half * 0.8:
				continue
			var near := INF
			for s: Vector2 in city.lamp_spots:
				near = minf(near, s.distance_to(Vector2(w.x, w.z)))
			if near > best:
				best = near
				_at = w
		print("STARS darkest street point %s, %.0f m from a lamp" % [_at, best])
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = 0.0
		f.pitch = 0.3
		return f
	var keep := func() -> void:
		me.global_position = _at
		me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	await get_tree().create_timer(3.0).timeout
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("stars_%s_dark.png" % _name))
	print("STARS shot at %s" % _at)
	get_tree().physics_frame.disconnect(keep)
	get_tree().quit()
