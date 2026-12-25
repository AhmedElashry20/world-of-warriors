extends SceneTree
## Plays the game by hand from outside, a step at a time, as somebody at the screen would (for going
## through it as a new player does): commands come in a file, the game stands still between them.
##   xvfb-run ... godot --fixed-fps 20 --resolution 1280x576 --path . -s res://tools/hand_play.gd -- --hand=<dir> [--wow-touch ...]
## Write <dir>/in (one command a line), wait for <dir>/out. Commands:
##   run N            N frames
##   shot NAME        <dir>/NAME.png
##   list             the buttons and labels showing, with their middles
##   tap X Y          a finger down and up
##   hold X Y N       a finger held N frames
##   drag X Y X2 Y2 N a finger moved over N frames, then held there N more, then up
##   down I X Y / move I X Y / up I     finger I
##   eval EXPR        an expression, with `s` the scene, `r` the root
##   quit

var _dir := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hand="):
			_dir = a.trim_prefix("--hand=")
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await _frames(3)
	while true:
		while not FileAccess.file_exists(_dir + "/in"):
			OS.delay_msec(50)
		OS.delay_msec(30)
		var lines := FileAccess.get_file_as_string(_dir + "/in").split("\n", false)
		DirAccess.remove_absolute(_dir + "/in")
		var out := PackedStringArray()
		for l in lines:
			out.append(await _do(l))
		var f := FileAccess.open(_dir + "/out.part", FileAccess.WRITE)
		f.store_string("\n".join(out) + "\n")
		f.close()
		DirAccess.rename_absolute(_dir + "/out.part", _dir + "/out")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _do(line: String) -> String:
	var a := line.strip_edges().split(" ", false)
	match a[0]:
		"run":
			RenderingServer.render_loop_enabled = false
			await _frames(maxi(int(a[1]) - 2, 0))
			RenderingServer.render_loop_enabled = true
			await _frames(2)
		"shot":
			RenderingServer.render_loop_enabled = true
			await _frames(3)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s.png" % [_dir, a[1]])
		"list":
			var out := PackedStringArray()
			_list(root, out)
			return "\n".join(out)
		"tap":
			_touch(0, Vector2(float(a[1]), float(a[2])), true)
			await _frames(2)
			_touch(0, Vector2(float(a[1]), float(a[2])), false)
			await _frames(2)
		"hold":
			_touch(0, Vector2(float(a[1]), float(a[2])), true)
			await _frames(int(a[3]))
			_touch(0, Vector2(float(a[1]), float(a[2])), false)
		"drag":
			var from := Vector2(float(a[1]), float(a[2]))
			var to := Vector2(float(a[3]), float(a[4]))
			_touch(0, from, true)
			await _frames(1)
			for i in int(a[5]):
				_move(0, from.lerp(to, (i + 1.0) / float(a[5])), (to - from) / float(a[5]))
				await _frames(1)
			await _frames(int(a[5]))
			_touch(0, to, false)
		"down":
			_touch(int(a[1]), Vector2(float(a[2]), float(a[3])), true)
		"up":
			_touch(int(a[1]), Vector2(float(a[2]), float(a[3])), false)
		"move":
			_move(int(a[1]), Vector2(float(a[2]), float(a[3])), Vector2.ZERO)
		"eval":
			var e := Expression.new()
			var err := e.parse(line.strip_edges().trim_prefix("eval "), ["s", "r"])
			if err != OK:
				return "ERR " + e.get_error_text()
			return str(e.execute([current_scene, root], self))
		"quit":
			quit()
	return "ok " + line


func _touch(i: int, at: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = at
	e.pressed = on
	Input.parse_input_event(e)


func _move(i: int, at: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = at
	e.relative = by
	Input.parse_input_event(e)


func _list(n: Node, out: PackedStringArray) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree():
		return
	if n is Control:
		var c := n as Control
		var text := String(n.get("text")) if n.get("text") != null else ""
		if n is BaseButton or text != "":
			# (In the window's pixels, as a finger gives them.)
			var mid := root.get_final_transform() * (c.get_global_transform_with_canvas() * (c.size * 0.5))
			out.append("%s%s (%d,%d) %s" % ["B " if n is BaseButton else "  ", n.get_class() if n is BaseButton else "", mid.x, mid.y, text.replace("\n", " / ").left(110) if text != "" else String(c.tooltip_text) + " " + String(n.name)])
	for k in n.get_children():
		_list(k, out)
