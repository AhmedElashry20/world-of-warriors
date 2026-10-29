extends SceneTree
## From the lobby with battle royale chosen, "Go": the drop video plays, then the match loads.
##   godot --path . --script res://tools/battle_intro_check.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var old_mode: String = root.get_node("Settings").lobby_mode
	change_scene_to_file(root.get_node("GameState").MAIN_MENU)
	for i in 30:
		await process_frame
	var menu := current_scene
	menu._launch_range("host", "", "riyadh", "op")
	for i in 10:
		await process_frame
	var first := current_scene.scene_file_path
	print("BATTLE INTRO first: %s, clip %s" % [first, root.get_node("GameState").intro_clip])
	var waited := 0.0
	while current_scene == null or not current_scene.scene_file_path.contains("range"):
		await create_timer(0.5).timeout
		waited += 0.5
		if waited > 60.0:
			break
	print("BATTLE INTRO then: %s after %.1f s, net_launch match %s" % [current_scene.scene_file_path if current_scene else "none", waited, root.get_node("GameState").net_launch.get("match")])
	root.get_node("Settings").set_value("lobby_mode", old_mode)
	quit()
