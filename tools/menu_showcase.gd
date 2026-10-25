extends Node
## The online menu (with the city districts) as a screenshot:
##   godot --path . --resolution 1280x720 -- --wow-menu-shots=<dir> [--wow-lang=ar]
## With --wow-menu-settings, the settings panel instead (add --wow-touch for the phone controls,
## scrolled to the end where they are).

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("menu-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var menu: Node = null
	while menu == null or not menu.has_method("_show_range"):
		await get_tree().process_frame
		menu = get_tree().current_scene
	await get_tree().create_timer(1.0).timeout
	if GameState.cli.has("menu-settings"):
		menu._show_settings()
		await get_tree().create_timer(0.8).timeout
		for sc: ScrollContainer in menu.find_children("*", "ScrollContainer", true, false):
			sc.scroll_vertical = 100000
		await get_tree().create_timer(0.3).timeout
		get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_settings.png"))
		print("MENU SHOT DONE")
		get_tree().quit()
		return
	menu._show_range()
	await get_tree().create_timer(0.8).timeout
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_online.png"))
	print("MENU SHOT DONE")
	get_tree().quit()
