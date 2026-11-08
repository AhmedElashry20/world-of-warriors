extends Node
## How big the server's snapshot is: --wow-host --wow-bots=N --wow-map=<map> --wow-match=tdm --wow-net-size
## prints the bytes of one snapshot (players, targets, match), of one player's state, of the cars'
## and the townspeople's, and quits.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(8.0).timeout
	var states := []
	for id in r._peers:
		var ps = r._peers[id]
		if ps.player:
			var s: Array = ps.player.snapshot()
			s.append(ps.last_done)
			states.append(s)
	var whole := var_to_bytes([r._tick, states, r._target_states(), r._match_state()]).size()
	var others := PackedByteArray()
	for id in r._peers:
		if r._peers[id].player:
			others.append_array(BriefState.encode(r._peers[id].player))
	print("NETSIZE now, to one client with everyone near: %d bytes, %d of them the others' brief states; the match table %d in every %d-th" % [var_to_bytes([r._tick, states[0], others, PackedInt32Array(), r._target_states(), []]).size(), others.size(), var_to_bytes(r._match_state()).size(), r.MATCH_EVERY])
	var one := var_to_bytes(states[0]).size() if not states.is_empty() else 0
	var cars := []
	for vid: int in r.vehicles:
		cars.append(r.vehicles[vid].to_array())
	var npcs: int = var_to_bytes(r.townsfolk.snapshot()).size() if r.townsfolk else 0
	print("NETSIZE %d players: snapshot %d bytes (one player %d, match %d), cars %d bytes, townspeople %d bytes; sent every %d ticks at %d ticks/s" % [states.size(), whole, one, var_to_bytes(r._match_state()).size(), var_to_bytes(cars).size(), npcs, r.SNAPSHOT_EVERY, Engine.physics_ticks_per_second])
	if not states.is_empty():
		var parts := PackedStringArray()
		for k in (states[0] as Array).size():
			parts.append("%d:%d" % [k, var_to_bytes(states[0][k]).size()])
		print("NETSIZE one player's parts (index:bytes): %s" % ", ".join(parts))
		print("NETSIZE loadout %s" % str(states[0][13]).left(600))
	get_tree().quit()
