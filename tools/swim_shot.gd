extends Node
## A soldier in deep water: walking in from the bank, treading water still, swimming ahead, from
## the side and from in front at an angle, for a look at how swimming reads:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=<city with water> --wow-swim-shots=<dir>
## enter_<0..3>.png (walking in, side), tread_<view>.png, stroke_<0..3>_<view>.png, each cut round
## the body (520 px). Prints the body's state and the drawn water's height there.

const VIEWS := {"side": Vector3(-4.2, 1.2, 0.0), "front": Vector3(-2.2, 1.6, -3.4)}

var _dir := ""
var _move := Vector2.ZERO
var _yaw := 0.0


func _ready() -> void:
	_dir = String(GameState.cli.get("swim-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var map := r.get("map") as CityMap
	if map == null:
		print("SWIM no city map")
		get_tree().quit()
		return
	# Deep water 10-25 m out from a bank, deep for 8 m around, the cameras' views clear of walls.
	var spot := Vector3.INF
	var c := me.global_position
	var waters: Array = map.get("_deep_water")
	var space := me.get_world_3d().direct_space_state
	print("SWIM %d deep waters" % waters.size())
	for e: Array in waters:
		var box: Rect2 = e[0]
		for i in 1500:
			var q := box.position + Vector2(randf(), randf()) * box.size
			var p := Vector3(q.x, 0.0, q.y)
			var ok := map.in_deep_water(p.x, p.z)
			for k in 8:
				if not ok:
					break
				var a := TAU * k / 8.0
				ok = map.in_deep_water(p.x + cos(a) * 8.0, p.z + sin(a) * 8.0)
			if not ok:
				continue
			var bank := map.ashore(p)
			var d := Vector2(bank.x - p.x, bank.z - p.z).length() if bank != Vector3.INF else 1e9
			if d < 10.0 or d > 25.0:
				continue
			for v: String in VIEWS:
				for yaw: float in [PI * 0.5, atan2(bank.x - p.x, bank.z - p.z)]:
					var from := p + Vector3(0.0, 0.4, 0.0)
					var to: Vector3 = p + Basis(Vector3.UP, yaw) * (VIEWS[v] as Vector3)
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to)).is_empty():
						ok = false
			if ok and (spot == Vector3.INF or p.distance_to(c) < spot.distance_to(c)):
				spot = p
	if spot == Vector3.INF:
		print("SWIM no deep water")
		get_tree().quit()
		return
	var bank := map.ashore(spot)
	print("SWIM water at %s, bank %s, surface %.2f" % [spot, bank, map.water_surface_at(spot.x, spot.z)])
	me.set_third_person(true)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = _yaw
		f.move = _move
		return f
	var cam := Camera3D.new()
	cam.fov = 40.0
	get_tree().current_scene.add_child(cam)
	cam.make_current()
	# Treading, swimming ahead (+x), then out to the bank and back in.
	me.global_position = Vector3(spot.x, 0.1, spot.z)
	_yaw = PI * 0.5
	await get_tree().create_timer(2.5).timeout
	await _shoot(cam, me, "tread")
	print("SWIM tread: swimming %s, y %.2f" % [me.swimming, me.global_position.y])
	_move = Vector2(0.0, 1.0)
	await get_tree().create_timer(1.5).timeout
	for i in 4:
		await get_tree().create_timer(0.25).timeout
		await _shoot(cam, me, "stroke_%d" % i)
	print("SWIM stroke: swimming %s, speed %.2f" % [me.swimming, Vector2(me.velocity.x, me.velocity.z).length()])
	if bank != Vector3.INF:
		me.global_position = Vector3(spot.x, 0.1, spot.z)
		_yaw = atan2(bank.x - spot.x, bank.z - spot.z)
		var was := true
		var t0 := Time.get_ticks_msec()
		var n := 0
		while Time.get_ticks_msec() - t0 < 90000 and n < 4:
			await get_tree().process_frame
			if me.swimming != was:
				was = me.swimming
				print("SWIM out: swimming %s at %.1f m from the bank" % [me.swimming, Vector2(bank.x - me.global_position.x, bank.z - me.global_position.z).length()])
			if not me.swimming or n > 0:
				await get_tree().create_timer(0.15).timeout
				await _shoot(cam, me, "exit_%d" % n, "side")
				n += 1
	print("SWIM DONE")
	get_tree().quit()
	return
	me.global_position = Vector3(spot.x, me.global_position.y, spot.z)
	_yaw = -PI * 0.5
	await get_tree().create_timer(2.5).timeout
	await _shoot(cam, me, "tread")
	print("SWIM tread: swimming %s, y %.2f" % [me.swimming, me.global_position.y])
	_move = Vector2(0.0, 1.0)
	await get_tree().create_timer(1.5).timeout
	for i in 4:
		await get_tree().create_timer(0.25).timeout
		await _shoot(cam, me, "stroke_%d" % i)
	print("SWIM stroke: swimming %s, speed %.2f" % [me.swimming, Vector2(me.velocity.x, me.velocity.z).length()])
	print("SWIM DONE")
	get_tree().quit()


func _shoot(cam: Camera3D, me: Node3D, name: String, only := "") -> void:
	for v: String in VIEWS:
		if only != "" and v != only:
			continue
		var base := me.global_position
		var b := Basis(Vector3.UP, _yaw)
		cam.global_position = base + b * VIEWS[v]
		cam.look_at(base + Vector3(0.0, 0.4, 0.0))
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var at := cam.unproject_position(base + Vector3(0.0, 0.4, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var side := mini(img.get_height(), 520)
		img.get_region(Rect2i(clampi(int(at.x) - side / 2, 0, img.get_width() - side), clampi(int(at.y) - side / 2, 0, img.get_height() - side), side, side)).save_png(_dir.path_join("%s_%s.png" % [name, v] if only == "" else "%s.png" % name))
