extends SceneTree
## Pictures of the Life world (the test bed's open world) from fixed points, without playing it
## through (autoplay takes minutes on a slow machine):
##   Godot --path . --resolution 1280x720 --script res://tools/life_shots.gd -- --wow-save-dir=<tmp> --wow-shots=<dir> [--wow-hour=17.5] [--wow-nvg]
## A new character is made (saved under --wow-save-dir, never the player's own saves); the HUD is
## hidden; each view is a camera of its own: camp, village street, village well, oasis, training
## ground, open desert rocks.

const VIEWS := [
	["camp", Vector3(-3.0, 2.2, 9.0), Vector3(1.0, 1.0, -3.0)],
	["village_street", Vector3(48.0, 1.8, -32.0), Vector3(40.0, 2.0, -50.0)],
	["village_well", Vector3(36.0, 2.0, -40.0), Vector3(42.0, 1.2, -47.0)],
	["oasis", Vector3(22.0, 2.4, 22.0), Vector3(34.0, 0.5, 30.0)],
	["training", Vector3(-30.0, 3.0, -5.0), Vector3(-30.0, 0.5, -22.0)],
	["rocks", Vector3(0.0, 9.0, 40.0), Vector3(0.0, 0.0, 90.0)],
]

var _dir := ""
var _hour := 9.5
var _nvg := false  # (--wow-nvg: the goggles carried and worn)
var _frame := 0
var _step := 0
var _cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wow-shots="):
			_dir = a.get_slice("=", 1)
		elif a == "--wow-nvg":
			_nvg = true
		elif a.begins_with("--wow-hour="):
			_hour = float(a.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(_dir)


func _process(_dt: float) -> bool:
	_frame += 1
	var gs: Node = root.get_node("GameState")
	if _frame == 3:
		var attrs := {"strength": 6, "endurance": 6, "agility": 6, "reflexes": 6, "stamina": 6, "tactical": 6}
		# (scripts loaded here, not named: names that use autoloads do not compile before the tree runs)
		var cd: Script = load("res://core/character_data.gd")
		var ch: Object = cd.create("Shots", cd.default_appearance(), attrs, gs.config, 0)
		gs.start_new_game(ch, 0)
		change_scene_to_file(gs.WORLD)
		return false
	if _frame == 40:
		gs.calendar.total_seconds = float(gs.calendar.day()) * 86400.0 + _hour * 3600.0
		var world := current_scene
		if world.get("hud"):
			world.hud.visible = false
		if _nvg:
			gs.character.supplies["item.nvg"] = 1
			world.call("set_night_vision", true)
		_cam = Camera3D.new()
		_cam.far = 900.0
		world.add_child(_cam)
	if _frame >= 40 and _frame % 30 == 10:
		if _step > 0:
			var v: Array = VIEWS[_step - 1]
			root.get_texture().get_image().save_png(_dir.path_join("life_%s.png" % v[0]))
			print("saved life_%s.png  draw calls %d" % [v[0], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		if _step >= VIEWS.size():
			return true
		var view: Array = VIEWS[_step]
		_cam.look_at_from_position(view[1], view[2])
		_cam.make_current()
		_step += 1
	return false
