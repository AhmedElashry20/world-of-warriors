extends Node
## The online menu (with the city districts) as a screenshot:
##   godot --path . --resolution 1280x720 -- --wow-menu-shots=<dir> [--wow-lang=ar]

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
	menu._show_range()
	await get_tree().create_timer(0.8).timeout
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_dir.path_join("menu_online.png"))
	print("MENU SHOT DONE")
	get_tree().quit()
