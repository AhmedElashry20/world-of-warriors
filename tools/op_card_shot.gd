extends Node
## A combat operation's cards as the player sees them: the card when their squad is out (place 7
## of 16 with a made-up run) over the game, and the results when their squad is the last standing:
##   godot --path . --resolution 1600x720 -- --wow-host --wow-bots=1 --wow-map=riyadh --wow-match=op --wow-squad=2 --wow-op-lobby=3 --wow-op-card-shots=<dir>
## op_card_out.png and op_card_win.png.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("op-card-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("tdm") == null or r.tdm.phase != TdmMatch.Phase.PLAYING:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(4.0).timeout
	var m: TdmMatch = r.tdm
	var me: int = r.multiplayer.get_unique_id()
	m.stats[me][0] = 6
	# (As in a match: the card comes when you are down for good.)
	if GameState.cli.has("op-card-dead"):
		r._damage(r.ZONE_KILLER, null, r.local_player, 9999.0, false)
		await get_tree().create_timer(1.0).timeout
	r._rpc_run_card([7, 16, 6, 1340, 754, 2350])
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("op_card_out.png"))
	# Spectate, then every other squad falls: the player's squad wins.
	r.my_run = {}
	r._runs[me] = [1712.0, 3420.0, 1104.0, r.local_player.global_position.x, r.local_player.global_position.z]
	for id: int in m.teams.keys():
		if m.enemies(me, id) and r.players.has(id):
			for k in 2:
				if r.players[id].alive:
					r._damage(r.ZONE_KILLER, null, r.players[id], 9999.0, false)
	await get_tree().create_timer(5.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("op_card_win.png"))
	print("OPCARD DONE place %s" % str(r.my_run))
	get_tree().quit()
