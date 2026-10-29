extends SceneTree
## The music from the lobby to a battle royale's plane: which track at each step, and a button's
## sound:
##   godot --path . --script res://tools/music_check.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	change_scene_to_file(gs.MAIN_MENU)
	for i in 60:
		await process_frame
	print("MUSIC lobby: '%s' playing %s" % [gs.music_track, gs._music.playing if gs._music else false])
	var b: Button = null
	for x: Button in current_scene.find_children("*", "Button", true, false):
		if x.text == "menu.settings" or x.text == TranslationServer.translate("menu.settings"):
			b = x
			break
	b.pressed.emit()
	await process_frame
	print("MUSIC button: a UI player playing %s" % gs._ui.any(func(p: AudioStreamPlayer) -> bool: return p.playing))
	current_scene._launch_range("host", "", "riyadh", "op")
	for i in 30:
		await process_frame
	print("MUSIC intro: '%s' (scene %s)" % [gs.music_track, current_scene.scene_file_path.get_file()])
	var seen := {}
	var t := 0.0
	while t < 40.0:
		await create_timer(0.25).timeout
		t += 0.25
		var where := current_scene.scene_file_path.get_file() if current_scene else "-"
		var lp: Node = current_scene.get("local_player") if current_scene else null
		var key := "%s/%s/%s" % [where, gs.music_track, "aboard" if lp and lp.in_plane else ""]
		if not seen.has(key):
			seen[key] = true
			print("MUSIC at %.1f s: %s" % [t, key])
		if lp and lp.in_plane and gs.music_track == "plane":
			break
	quit()
