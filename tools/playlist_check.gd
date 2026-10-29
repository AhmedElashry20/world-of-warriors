extends SceneTree
## The lobby's playlist: each track's end brings the next (its play position jumped to near the
## end to save the wait):
##   godot --path . --script res://tools/playlist_check.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	change_scene_to_file(gs.MAIN_MENU)
	for i in 120:
		await process_frame
	for k in 8:
		var s: AudioStream = gs._music.stream
		print("PLAYLIST %d: %s (%.0f s) playing %s" % [k, s.resource_path.get_file() if s else "-", s.get_length() if s else 0.0, gs._music.playing])
		gs._music.seek(maxf(s.get_length() - 0.3, 0.0))
		await create_timer(1.2).timeout
	quit()
