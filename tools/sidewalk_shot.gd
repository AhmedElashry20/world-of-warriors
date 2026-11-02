extends Node
## The pavements (CityMap._sidewalks) seen from the street, and walked onto:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh_olaya --wow-sidewalk-shots=<dir>
## sidewalk_road.png from the road beside a painted kerb looking along it, sidewalk_on.png standing on
## the pavement; prints the height a player walking from the road onto it ends at.

var _dir := ""
var _yaw := [0.0]
var _pitch := [0.0]
var _walk := [false]


func _ready() -> void:
	_dir = String(GameState.cli.get("sidewalk-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var city: CityMap = r.map as CityMap
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = _yaw[0]
		f.pitch = _pitch[0]
		if _walk[0]:
			f.move = Vector2(0, -1)
		return f
	# The widest piece near the fighting area's middle, painted if there is one.
	var centre := city.play_centre()
	var best: Array = []
	var best_d := INF
	for p: Array in city.sidewalk_pieces:
		if float(p[4]) < CityMap.SIDEWALK_W - 0.01:
			continue
		var d := (p[0] as Vector2).distance_to(centre)
		if d < best_d:
			best_d = d
			best = p
	# (--wow-sidewalk-at=ax,az,bx,bz,outx,outz,half: the same place without pavements, for a before.)
	var given := String(GameState.cli.get("sidewalk-at", ""))
	if given != "":
		var v := given.split_floats(",")
		best = [Vector2(v[0], v[1]), Vector2(v[2], v[3]), Vector2(v[4], v[5]), v[6], CityMap.SIDEWALK_W]
	else:
		print("SIDEWALK at %s" % ",".join(PackedStringArray([best[0].x, best[0].y, best[1].x, best[1].y, best[2].x, best[2].y, best[3]].map(func(x: float) -> String: return str(x)))))
	if best.is_empty():
		print("SIDEWALK none near the middle")
		get_tree().quit()
		return
	var a: Vector2 = best[0]
	var b: Vector2 = best[1]
	var out: Vector2 = best[2]
	var half: float = best[3]
	var dir := (b - a).normalized()
	# On the road a metre and a half from the kerb, looking along it, turned a little to the pavement.
	# (The piece's ends are on the street's middle line: the kerb is `half` out from them.)
	var at := (a + b) * 0.5 + out * (half - 1.5) - dir * 6.0
	me.global_position = Vector3(at.x, 0.1, at.y)
	me.velocity = Vector3.ZERO
	print("SIDEWALK piece %s -> %s out %s half %.1f width %.1f; player put at %s" % [a, b, out, half, best[4], me.global_position])
	var look := (dir + out * 0.35).normalized()
	_yaw[0] = atan2(-look.x, -look.y)
	_pitch[0] = -0.12
	await _shot("road")
	# Close, looking down at the kerb.
	var near := (a + b) * 0.5 + out * (half - 1.2)
	me.global_position = Vector3(near.x, 0.1, near.y)
	me.velocity = Vector3.ZERO
	var at_kerb := (out + dir * 0.6).normalized()
	_yaw[0] = atan2(-at_kerb.x, -at_kerb.y)
	_pitch[0] = -0.55
	await _shot("kerb")
	# The parked cars nearest the middle, from 5 m off a front corner, and the row from 20 m.
	var car: Array = []
	var car_d := INF
	for cr: Array in city.cars:
		var d := (cr[0] as Vector2).distance_to(centre)
		if d < car_d:
			car_d = d
			car = cr
	if not car.is_empty():
		var cdir: Vector2 = car[1]
		var cside := cdir.orthogonal()
		for view: Array in [["car", 5.0, 0.6], ["cars", 20.0, 0.25]]:
			var from_at := (car[0] as Vector2) + (cdir * 0.9 + cside * float(view[2])).normalized() * float(view[1])
			me.global_position = Vector3(from_at.x, 0.1, from_at.y)
			me.velocity = Vector3.ZERO
			var look_at := (car[0] as Vector2) - from_at
			_yaw[0] = atan2(-look_at.x, -look_at.y)
			_pitch[0] = -0.22 if view[0] == "car" else -0.08
			await _shot(view[0])
		# A zebra crossing near the middle, from 12 m up the street, looking back to the junction.
	var cross: Array = []
	var cross_d := INF
	for c: Array in city.crossings:
		var d := (c[0] as Vector2).distance_to(centre)
		if d < cross_d:
			cross_d = d
			cross = c
	if not cross.is_empty():
		var cdir: Vector2 = cross[1]
		var stand := (cross[0] as Vector2) + cdir * 12.0
		me.global_position = Vector3(stand.x, 0.1, stand.y)
		me.velocity = Vector3.ZERO
		_yaw[0] = atan2(cdir.x, cdir.y)
		_pitch[0] = -0.18
		print("SIDEWALK %d crossings; the nearest at %s" % [city.crossings.size(), cross[0]])
		await _shot("crossing")
	print("SIDEWALK after the picture the player is at %s" % me.global_position)
	# Walking straight at it from the road, onto the pavement.
	var face := out
	_yaw[0] = atan2(-face.x, -face.y)
	_pitch[0] = 0.0
	var from := (a + b) * 0.5 + out * (half - 2.5)
	me.global_position = Vector3(from.x, 0.1, from.y)
	me.velocity = Vector3.ZERO
	_walk[0] = true
	var start_y := me.global_position.y
	var top_y := -INF
	for i in 120:
		await get_tree().physics_frame
		top_y = maxf(top_y, me.global_position.y)
	_walk[0] = false
	var on := Vector2(me.global_position.x, me.global_position.z)
	if given != "":
		await _shot("on")
		get_tree().quit()
		return
	print("SIDEWALK %s: walking from the road across the pavement the feet rose to %.2f m (the pavement is %.2f); ended %.1f m past the kerb at %.2f" % [city.city, top_y, CityMap.CURB_H, (on - ((a + b) * 0.5 + out * half)).dot(out), me.global_position.y])
	_yaw[0] = atan2(-dir.x, -dir.y)
	_pitch[0] = -0.1
	await _shot("on")
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("sidewalk_%s.png" % name))
