extends Node
## What a death costs on the frame it happens: on the range with two bots, each bot's model is
## made to fall (SoldierModel.die) twice, the first time and again after a revive, each timed; and
## the frames round the player's own death are timed:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=2 --wow-death-probe


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r._bots.size() < 2:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	for brain: Variant in r._bots.values():
		var model: Node = brain.body._soldier
		for k in 2:
			var t0 := Time.get_ticks_usec()
			model.die(Vector3.ZERO, Vector3.BACK)
			print("DEATH bot model falls (%s): %.1f ms" % ["first time" if k == 0 else "again", (Time.get_ticks_usec() - t0) / 1000.0])
			for f in 20:
				await get_tree().process_frame
			model.revive()
			for f in 10:
				await get_tree().process_frame
	# The player's own death, through the server, and the frames after it.
	var me: NetPlayer = r.local_player
	var worst := 0.0
	r._damage(-1, null, me, 500.0, false)
	for f in 30:
		await get_tree().process_frame
		worst = maxf(worst, get_process_delta_time() * 1000.0)
	print("DEATH the player killed: the longest of the next 30 frames %.0f ms" % worst)
	get_tree().quit()
