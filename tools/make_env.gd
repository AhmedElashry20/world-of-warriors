extends SceneTree
## Writes the base environment (TimeOfDay.base_environment) to res://env/main_env.tres, the
## resource the maps load and that can be tuned in the Inspector afterwards. Re-running
## overwrites Inspector changes, so tune in one place.
##   godot --headless --path . --script res://tools/make_env.gd


func _initialize() -> void:
	var err := ResourceSaver.save(TimeOfDay.base_environment(), TimeOfDay.MAIN_ENV)
	print("main_env.tres: %s" % ("written" if err == OK else "error %d" % err))
	quit()
