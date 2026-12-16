extends SceneTree
const Journal = preload("res://scenes/archive/echo_journal.gd")
const Echo = preload("res://scenes/archive/echo.gd")
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var path := "user://echo_test_%d.cfg" % Time.get_ticks_usec()
	var ok := not Journal.write(4,path)
	for i in 3:
		var scene := Echo.new()
		scene.journal_path = path
		root.add_child(scene)
		ok = ok and scene.page == i and not Journal.read(path).earned
		scene._answer([0,1,2][i])
		ok = ok and scene.page == i
		scene._answer([1,2,0][i])
		scene.queue_free()
		await process_frame
	ok = ok and Journal.read(path).earned and Journal.read(path).page == 3
	ok = ok and Journal.write(0,path) and Journal.read(path).earned
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Resume and replay: ", ok)
	quit(0 if ok else 1)
