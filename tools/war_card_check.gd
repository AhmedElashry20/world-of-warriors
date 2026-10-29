extends SceneTree
## The lobby's war card (the mode not built yet): a tap plays its video, then the lobby again.
##   godot --path . --script res://tools/war_card_check.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs: Node = root.get_node("GameState")
	change_scene_to_file(gs.MAIN_MENU)
	for i in 30:
		await process_frame
	var war: Button = null
	for b: Button in current_scene.find_children("*", "Button", true, false):
		for l: Label in b.find_children("*", "Label", true, false):
			if l.text == "mode.war" or l.text == TranslationServer.translate("mode.war"):
				war = b
	print("WAR CARD found %s, disabled %s" % [war != null, war.disabled if war else "-"])
	if war:
		war.pressed.emit()
	for i in 10:
		await process_frame
	print("WAR CARD then: %s, clip %s" % [current_scene.scene_file_path, gs.intro_clip])
	var waited := 0.0
	while not current_scene.scene_file_path.contains("main_menu") and waited < 20.0:
		await create_timer(0.5).timeout
		waited += 0.5
	print("WAR CARD back to: %s after %.1f s" % [current_scene.scene_file_path, waited])
	quit()
