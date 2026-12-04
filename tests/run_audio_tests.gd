extends SceneTree
## Sound that needs a physics world: how the listener's spot is classed (open, alley, covered,
## inside) from rays against walls and a roof.
##   godot --headless --path . --script res://tests/run_audio_tests.gd

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _box(root: Node, at: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	root.add_child(b)
	b.global_position = at


func _class_at(at: Vector3) -> String:
	var amb: GDScript = load("res://scenes/range/ambience.gd")
	return amb.classify(root.get_world_3d().direct_space_state, at)


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	await physics_frame
	check(_class_at(Vector3(0, 1.6, 0)) == "open", "nothing round: open")
	# A street 4 m wide between two long walls, open to the sky.
	var street := Node3D.new()
	root.add_child(street)
	_box(street, Vector3(-2.5, 4, 0), Vector3(1, 8, 60))
	_box(street, Vector3(2.5, 4, 0), Vector3(1, 8, 60))
	await physics_frame
	await physics_frame
	check(_class_at(Vector3(0, 1.6, 0)) == "alley", "between two close walls under the sky: alley (%s)" % _class_at(Vector3(0, 1.6, 0)))
	check(_class_at(Vector3(0, 1.6, 20)) == "alley", "...all along the street")
	# One wall alone is not an alley.
	var lone := Node3D.new()
	root.add_child(lone)
	_box(lone, Vector3(100.5, 4, 0), Vector3(1, 8, 60))
	await physics_frame
	await physics_frame
	check(_class_at(Vector3(98, 1.6, 0)) == "open", "one wall only: open")
	# A roof over the street makes it covered or inside, never an alley.
	_box(street, Vector3(0, 6, 0), Vector3(6, 0.5, 60))
	await physics_frame
	await physics_frame
	var under := _class_at(Vector3(0, 1.6, 0))
	check(under == "covered" or under == "inside", "a roof over it: %s" % under)
	check((load("res://core/audio_mix.gd") as GDScript).enclosure_of("alley") > 0.0 and (load("res://core/audio_mix.gd") as GDScript).enclosure_of("alley") < (load("res://core/audio_mix.gd") as GDScript).enclosure_of("covered"), "an alley sounds a little closed in, less than a roofed street")
	await _swim_in_a_session()
	_finish()


const RANGE := "res://scenes/range/range.tscn"
var _wet := false


func _side(side_name: String, mode: String, port: int) -> Node:
	var vp := SubViewport.new()
	vp.name = side_name
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var r: Node = load(RANGE).instantiate()
	r.mode = mode
	r.port = port
	r.map_name = "town"
	r.ui_enabled = false
	r.bots_passive = true
	r.input_source = func() -> NetInput: return NetInput.new()
	vp.add_child(r)
	return r


func _wait(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return cond.call()


## A server and a client over ENet: the client's body is put in "water" (a pond callable on its
## own body); the splash, the strokes and the muffle follow, and the bubbles once it has no
## breath; out of the water the muffle goes and a splash is heard coming out.
func _swim_in_a_session() -> void:
	AudioSetup.ensure()
	var port := 20000 + randi() % 20000
	var server := _side("Server", "server", port)
	for i in 5:
		await process_frame
	var client := _side("Client", "client", port)
	var up := await _wait(func() -> bool: return client.local_player != null and client._fx != null, 60.0)
	check(up, "a client with its sound effects is up")
	if not up:
		return
	var me: Node = client.local_player
	var played: Dictionary = client._fx.played
	check(int(played.get("splash_in", 0)) == 0 and AudioSetup.underwater == 0.0, "dry on the bank: no splash, no muffle")
	me.water_at = func(_x: float, _z: float) -> bool: return _wet
	_wet = true
	var splashed := await _wait(func() -> bool: return int(played.get("splash_in", 0)) >= 1 and me.swimming, 20.0)
	check(splashed, "into the water: a splash (%d), swimming %s" % [int(played.get("splash_in", 0)), me.swimming])
	await _wait(func() -> bool: return AudioSetup.underwater > 0.7, 5.0)
	check(AudioSetup.underwater > 0.7 and AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(AudioSetup.SFX), AudioSetup.SFX_WATER_LOW),
		"swimming: the muffle is on (%.2f)" % AudioSetup.underwater)
	await _wait(func() -> bool: return int(played.get("swim_stroke_1", 0)) + int(played.get("swim_stroke_2", 0)) >= 1, 6.0)
	check(int(played.get("swim_stroke_1", 0)) + int(played.get("swim_stroke_2", 0)) >= 1, "a stroke is heard (%d, %d)" % [int(played.get("swim_stroke_1", 0)), int(played.get("swim_stroke_2", 0))])
	check(int(played.get("bubbles", 0)) == 0, "no bubbles while there is breath")
	me.stamina = 0.0
	var drown := await _wait(func() -> bool: me.stamina = 0.0; return int(played.get("bubbles", 0)) >= 1, 8.0)
	check(drown and me.drowning(), "no breath left: drowning, bubbles (%d)" % int(played.get("bubbles", 0)))
	_wet = false
	var out := await _wait(func() -> bool: return int(played.get("splash_out", 0)) >= 1, 8.0)
	await _wait(func() -> bool: return AudioSetup.underwater == 0.0, 5.0)
	check(out and AudioSetup.underwater < 0.01 and not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(AudioSetup.SFX), AudioSetup.SFX_WATER_LOW),
		"out of the water: a splash (%d), the muffle off (%.2f)" % [int(played.get("splash_out", 0)), AudioSetup.underwater])
	# A wounded player has a heartbeat; a blast beside the body rings and ducks the world.
	me.hp = 15.0
	var beats := await _wait(func() -> bool:
		me.hp = 15.0
		return int(played.get("heartbeat", 0)) >= 2, 6.0)
	check(beats, "at 15 hp the heart is heard (%d beats)" % int(played.get("heartbeat", 0)))
	me.hp = 100.0
	var ring_before := int(played.get("flash_ring", 0))
	client._explode_fx(-1, me.global_position + Vector3(3, 0, 0))
	check(int(played.get("flash_ring", 0)) == ring_before + 1 and AudioSetup.duck > 0.5, "a blast 3 m off: ringing and the world ducked (%.2f)" % AudioSetup.duck)
	await _wait(func() -> bool: return AudioSetup.duck <= 0.0, 6.0)
	check(AudioSetup.duck == 0.0 and not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index(AudioSetup.SFX), AudioSetup.SFX_DUCK), "the ducking is gone within seconds")
	var far_before := int(played.get("flash_ring", 0))
	client._explode_fx(-1, me.global_position + Vector3(40, 0, 0))
	check(int(played.get("flash_ring", 0)) == far_before, "a blast 40 m off does not ring")
	# A shot in the open plays on the Weapons bus, a step on SFX.
	var fx: Node = client._fx
	var ear: Vector3 = client.get_viewport().get_camera_3d().global_position
	fx.play_3d("rifle_close", ear + Vector3(0.3, 0, 0))
	var last: AudioStreamPlayer3D = fx._voices3d[(fx._voice3d_i - 1 + fx._voices3d.size()) % fx._voices3d.size()]
	check(last.bus == AudioSetup.WEAPONS, "a shot beside the ear plays on %s" % last.bus)
	fx.play_3d("impact_sand_1", ear + Vector3(0.3, 0, 0))
	last = fx._voices3d[(fx._voice3d_i - 1 + fx._voices3d.size()) % fx._voices3d.size()]
	check(last.bus == AudioSetup.SFX, "an impact beside the ear plays on %s" % last.bus)
	print("sounds played: ", played)


func check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok    ", label)
	else:
		_failures.append(label)
		print("  FAIL  ", label)


func _finish() -> void:
	print("%d checks, %d failed" % [_checks, _failures.size()])
	quit(1 if _failures.size() > 0 else 0)
