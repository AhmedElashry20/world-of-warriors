extends Node
## The shots' and the spent cases' sounds in a live game, counted (the owner, Nov 1: the shots and
## the cases falling on the ground should sound natural):
##   godot --path . -- --wow-host --wow-bots=0 --wow-shot-sound-probe=1
## Fires the rifle for 2 s standing on the range's sand, then on a hard slab, and prints which
## sounds played: the cases' ticks in sand and rings on stone, and the echo of the shots.


func _ready() -> void:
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
	var fire := [false]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = 0.0
		f.pitch = 0.05
		f.buttons = NetInput.FIRE if fire[0] else 0
		return f
	var fx: RangeFx = r._fx
	for ground: Array in [["sand", Vector3(0, 0.1, 14)], ["hard", Vector3.INF]]:
		var at: Vector3 = ground[1]
		if at == Vector3.INF:
			# A spot whose ground is stone, if the map has one near the start.
			at = Vector3.INF
			for x in range(-60, 61, 4):
				for z in range(-60, 61, 4):
					if at != Vector3.INF:
						continue
					# (The ground's height first: a city's streets are not at 0.)
					var q := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -30.0, z), 1)
					var hit: Dictionary = r.get_world_3d().direct_space_state.intersect_ray(q)
					if not hit.is_empty() and r._ground_hard(hit["position"] + Vector3.UP * 0.1):
						at = hit["position"] + Vector3.UP * 0.1
			if at == Vector3.INF:
				print("SHOTSOUND no hard ground found near the start")
				break
		me.global_position = at
		fx.played.clear()
		me.loadout.weapons[me.loadout.primary].reserve = 300
		fire[0] = true
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 2000:
			me.global_position.x = at.x
			me.global_position.z = at.z
			await get_tree().process_frame
		fire[0] = false
		for i in 90:
			await get_tree().process_frame
		var keys := fx.played.keys().filter(func(k: String) -> bool: return k.begins_with("case") or k.begins_with("shell") or k == "echo")
		print("SHOTSOUND %s at %s: %s" % [ground[0], at, str(keys.map(func(k: String) -> String: return "%s=%d" % [k, fx.played[k]]))])
	get_tree().quit()
