extends Node
## The match's pause panel and its settings, for a look:
##   godot --path . -- --wow-host --wow-map=riyadh --wow-match=tdm --wow-touch --wow-pause-shots=<dir>

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("pause-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("_hud") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	r._hud._set_paused(true)
	await _shot("pause")
	var settings: Button = null
	for b: Button in r._hud._pause.find_children("*", "Button", true, false):
		if b.text == "menu.settings" or b.text == tr("menu.settings"):
			settings = b
	print("PAUSE settings button %s" % (settings != null))
	if settings:
		settings.pressed.emit()
		await _shot("settings")
		var sc: ScrollContainer = null
		for s: ScrollContainer in r._hud._pause.find_children("*", "ScrollContainer", true, false):
			if s.is_visible_in_tree() and s.get_child(0) is SettingsPanel:
				sc = s
		if sc:
			sc.scroll_vertical = 100000
			await _shot("settings_bottom")
			print("PAUSE settings scroll max %d" % sc.get_v_scroll_bar().max_value)
	print("PAUSE DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("pause_%s.png" % name))
