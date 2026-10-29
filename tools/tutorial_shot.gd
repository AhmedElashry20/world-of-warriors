extends Node
## The how-to-play pages over the lobby, each one, for a look:
##   godot --path . --resolution 1280x720 -- --wow-tutorial-shots=<dir>[,name] [--wow-touch] [--wow-lang=ar]
## tutorial_<name>_<page>.png; then "Let's go" pressed on the last page and the setting printed.

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("tutorial-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	get_tree().change_scene_to_file(GameState.MAIN_MENU)
	for i in 90:
		await get_tree().process_frame
	var menu: Node = get_tree().current_scene
	var t: TutorialPanel = null
	for c in menu.find_children("*", "TutorialPanel", true, false):
		t = c
	if t == null:
		menu.call("show_tutorial")
		await get_tree().process_frame
		t = menu.find_children("*", "TutorialPanel", true, false)[0]
	var ended := [""]
	t.finished.connect(func(skipped: bool) -> void: ended[0] = "skipped" if skipped else "completed")
	for page in TutorialPanel.PAGES.size():
		t.show_page(page)
		for i in 10:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("tutorial_%s_%d.png" % [_name, page]))
	t.call("_on_next")
	await get_tree().process_frame
	print("TUTORIAL %d pages, ended %s, tutorial_done %s" % [TutorialPanel.PAGES.size(), ended[0], Settings.tutorial_done])
	get_tree().quit()
