extends Node
## What each kind of thing in the view costs the renderer: every kind (as tools/scene_cost.gd names
## them) hidden in turn, then its shadows alone switched off, and the draw calls, objects and
## primitives the frame lost each time. For finding the dearest things to draw in a real view:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-draw-cost[=street|cover|here]
## `street` and `cover` stand where tools/look_shot.gd does; `here` (a match) measures wherever the
## player is when it starts. The tier is fixed (--wow-gfx=N, medium by default).
## --wow-draw-report=<dir> saves frame.png and prints a JSON line with exact
## counters and the preceding 20 live frames. With --wow-draw-pause it also
## isolates the storefront batch on the same frozen frame.

const Capture = preload("res://tools/match_capture.gd")
const REPORT_FRAMES := 20
const STREET := [Vector3(-178.9, 0.0, -166.6), -133.0]

var _where := "street"
var _line: Array = []


func _process(_delta: float) -> void:
	for e: Array in _line:
		if is_instance_valid(e[0]):
			(e[0] as Node3D).global_position = e[1]


func _ready() -> void:
	_where = String(GameState.cli.get("draw-cost", "street"))
	if _where == "1" or _where == "":
		_where = "street"
	Settings.auto_graphics = false
	Settings.graphics = clampi(int(GameState.cli.get("gfx", Quality.MEDIUM)), 0, 3)
	Settings.changed.emit()
	_run.call_deferred()


func _run() -> void:
	var r: Node = await Capture.wait_for_play(get_tree())
	if r == null:
		return
	await get_tree().create_timer(float(GameState.cli.get("cost-after", 6.0))).timeout
	if _where != "here":
		var me: NetPlayer = r.local_player
		var at: Vector3 = STREET[0]
		var yaw := deg_to_rad(float(STREET[1]))
		# (--wow-draw-at=x,z,yaw: another city's street.)
		var at_cli := String(GameState.cli.get("draw-at", "")).split(",")
		if at_cli.size() == 3:
			at = Vector3(float(at_cli[0]), 0.1, float(at_cli[1]))
			yaw = deg_to_rad(float(at_cli[2]))
		if _where == "cover":
			var city := r.map as CityMap
			var near: Vector2 = city.cover_spots[0]
			var from := Vector2(at.x, at.z)
			for q: Vector2 in city.cover_spots:
				if q.distance_to(from) < near.distance_to(from):
					near = q
			var spot := near + (from - near).normalized() * 5.0
			var to := near - spot
			at = Vector3(spot.x, 0.1, spot.y)
			yaw = atan2(-to.x, -to.y)
		me.global_position = at
		r.input_source = func() -> NetInput:
			var f := NetInput.new()
			f.yaw = yaw
			return f
		# (--wow-draw-line: the other players stood in a line ahead, 8 m off and 5 m apart, so the
		# soldiers' cost is measured at the same distances every run.)
		if GameState.cli.has("draw-line"):
			var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var side := Vector3(ahead.z, 0.0, -ahead.x)
			var i := 0
			for id in r.players:
				var p: Node3D = r.players[id]
				if p == me:
					continue
				_line.append([p, at + ahead * (8.0 + 5.0 * i) + side * (2.0 if i % 2 == 0 else -2.0)])
				i += 1
			print("DRAW line: %d soldiers from 8 to %d m" % [_line.size(), 8 + 5 * (i - 1)])
		for i in 30:
			await get_tree().process_frame
	var report_dir := String(GameState.cli.get("draw-report", ""))
	var elapsed := 0
	if not report_dir.is_empty():
		if GameState.cli.has("draw-hud") or DisplayServer.get_name() == "headless":
			push_error("A draw report requires a display and the 3D census")
			get_tree().quit(1)
			return
		await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		for i in REPORT_FRAMES:
			await RenderingServer.frame_post_draw
		elapsed = Time.get_ticks_usec() - start
	# (--wow-draw-pause: the match stood still while measuring, so the bots' moves and shots leave
	# no noise in the rows: the frame drawn as it was.)
	if GameState.cli.has("draw-pause"):
		process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = true
		for i in 4:
			await RenderingServer.frame_post_draw
	# (--wow-draw-hud: the screen's own parts instead, each hidden in turn, two levels down from
	# every CanvasLayer, for the 2D draw calls the HUD costs over the 3D view.)
	if GameState.cli.has("draw-hud"):
		await _hud_rows(r)
		get_tree().quit()
		return
	var kinds := {}
	for gi in r.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var k := _kind(g)
		if not kinds.has(k):
			kinds[k] = []
		(kinds[k] as Array).append(g)
	var base := await _sample()
	if not report_dir.is_empty():
		var saved := await _report(r, report_dir, elapsed, base)
		if not saved:
			get_tree().quit(1)
			return
	_census(kinds)
	print("DRAW %s: all %d draw calls, %d objects, %dk primitives (%d kinds)" % [_where, base[0], base[1], base[2] / 1000, kinds.size()])
	# (--wow-draw-base: that line alone, for comparing tiers or builds quickly.)
	if GameState.cli.has("draw-base"):
		get_tree().quit()
		return
	var rows: Array = []
	for k: String in kinds:
		# (Things come and go in a match: those freed since the count are left out.)
		var list: Array = (kinds[k] as Array).filter(func(x) -> bool: return is_instance_valid(x))
		if list.is_empty():
			continue
		for g in list:
			(g as GeometryInstance3D).visible = false
		var hid := await _sample()
		for g in list:
			if is_instance_valid(g):
				(g as GeometryInstance3D).visible = true
		list = list.filter(func(x) -> bool: return is_instance_valid(x))
		var shadowed := list.filter(func(g) -> bool: return is_instance_valid(g) and (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		var no_shadow := [0, 0, 0]
		if not shadowed.is_empty():
			var was := []
			for g in shadowed:
				was.append((g as GeometryInstance3D).cast_shadow)
				(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			no_shadow = await _sample()
			for i in shadowed.size():
				if is_instance_valid(shadowed[i]):
					(shadowed[i] as GeometryInstance3D).cast_shadow = was[i]
		var dc: int = base[0] - hid[0]
		if dc <= 0 and base[2] - hid[2] <= 0:
			continue
		rows.append([k, list.size(), dc, base[1] - hid[1], base[2] - hid[2],
			base[0] - no_shadow[0] if not shadowed.is_empty() else 0, base[2] - no_shadow[2] if not shadowed.is_empty() else 0, shadowed.size(),
			str((list[0] as Node).get_path()).right(90)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	print("DRAW kind | nodes | draw calls | objects | k primitives | of them shadow draw calls | shadow k primitives | nodes casting | one of them")
	for row: Array in rows:
		print("DRAW %s | %d | %d | %d | %d | %d | %d | %d | %s" % [row[0], row[1], row[2], row[3], row[4] / 1000, row[5], row[6] / 1000, row[7], row[8]])
	print("DRAW done")
	get_tree().quit()


func _report(r: Node, dir: String, elapsed: int, base: Array) -> bool:
	var path := dir.path_join("frame.png")
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_error("Select a writable output directory without a previous frame.png")
		return false
	var camera := get_viewport().get_camera_3d()
	var img := get_viewport().get_texture().get_image()
	if camera == null or img == null or img.is_empty() or img.save_png(path) != OK:
		push_error("Could not capture " + path)
		return false
	var info := {
		"map": r.map_name, "time": r.time_of_day, "tier": Settings.graphics, "seed": r.match_seed,
		"bots": r._bots.size(), "players": r.players.size(), "camera": str(camera.global_position),
		"forward": str(-camera.global_basis.z), "size": str(img.get_size()), "paused": get_tree().paused,
		"draw_calls": base[0], "objects": base[1], "primitives": base[2],
		"frames": REPORT_FRAMES, "live_us": elapsed,
	}
	# Compare against this exact view with only the storefront batch hidden.
	# Require matching totals after restoring it to guard against UI drift.
	var city := r.map as CityMap
	var shops := city.get("_night_shops") as Node3D if city else null
	if get_tree().paused and shops and shops.is_visible_in_tree():
		shops.hide()
		var off := await _sample()
		shops.show()
		var restored := await _sample()
		info["shops_off"] = off
		info["restored"] = restored
		if base == restored:
			info["shop_calls"] = base[0] - off[0]
			info["shop_primitives"] = base[2] - off[2]
		else:
			push_warning("Frozen frame counters drifted. No isolated shop cost reported.")
	print("DRAW report " + JSON.stringify(info))
	return true


## Draw calls, objects and primitives of a frame drawn after the last change (two frames on).
func _sample() -> Array:
	for i in 2:
		await RenderingServer.frame_post_draw
	return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]


## A kind for the node: its script's class, or its name without the numbers, under its parent's
## (tools/scene_cost.gd's, plus a soldier's parts under "soldier").
func _kind(n: Node) -> String:
	if n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		var m := mm.mesh
		var what := m.resource_name if m and m.resource_name != "" else (m.resource_path.get_file() if m else "")
		if what == "" and m:
			var mat := m.surface_get_material(0)
			what = (mat.resource_path.get_file() if mat and mat.resource_path != "" else "%d surfaces" % m.get_surface_count())
		return "multi %s (to %d m)" % [what, int((n as MultiMeshInstance3D).visibility_range_end)]
	var up := n.get_parent()
	while up:
		if up is SoldierModel:
			return "soldier/" + String(n.name).rstrip("0123456789_@").split("_")[0]
		if up is NetPlayer:
			return "player/" + String(n.name).rstrip("0123456789_@").split("_")[0]
		up = up.get_parent()
	var p := n.get_parent()
	var parent: String = String(p.name) if p else ""
	var nm: String = String(n.name).rstrip("0123456789_@").split("_")[0]
	# (An unnamed mesh: by what it is drawn with, --wow-draw-split.)
	if GameState.cli.has("draw-split") and n is MeshInstance3D and String(n.name).begins_with("@"):
		var mesh := (n as MeshInstance3D).mesh
		var mat: Material = (n as MeshInstance3D).material_override
		if mat == null and mesh and mesh.get_surface_count() > 0:
			mat = mesh.surface_get_material(0)
		var how := "none"
		if mat is BaseMaterial3D:
			var bm := mat as BaseMaterial3D
			how = bm.albedo_texture.resource_path.get_file() if bm.albedo_texture and bm.albedo_texture.resource_path != "" else ("vc" if bm.vertex_color_use_as_albedo else "col %s" % bm.albedo_color.to_html(false))
			how += " t%d" % bm.transparency
		elif mat is ShaderMaterial:
			how = "shader " + ((mat as ShaderMaterial).shader.resource_path.get_file() if (mat as ShaderMaterial).shader else "")
			# (Which set it lays, for the ground's and the like: its albedo texture.)
			var tex: Variant = (mat as ShaderMaterial).get_shader_parameter("albedo_tex")
			if tex is Texture2D:
				how += " " + (tex as Texture2D).resource_path.get_file().get_basename()
		nm = "mesh[%s s%d r%d]" % [how, mesh.get_surface_count() if mesh else 0, int((n as MeshInstance3D).visibility_range_end)]
	var scr: Script = p.get_script() if p else null
	var cls: String = String(scr.get_global_name()) if scr else ""
	return "%s/%s%s" % [cls if cls != "" else parent.rstrip("0123456789@"), nm, " (multi)" if n is MultiMeshInstance3D else ""]


## Every kind with how many of its nodes are drawn and how many of those stand in the camera's view
## (by their boxes): what the hide-and-measure rows miss when things move between samples.
func _census(kinds: Dictionary) -> void:
	var cam := get_viewport().get_camera_3d()
	var rows: Array = []
	for k: String in kinds:
		var seen := 0
		for g in kinds[k]:
			if is_instance_valid(g) and cam and cam.is_position_in_frustum((g as GeometryInstance3D).global_transform * (g as GeometryInstance3D).get_aabb().get_center()):
				seen += 1
		rows.append([k, (kinds[k] as Array).size(), seen])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	for row: Array in rows.slice(0, 40):
		print("DRAW census %s | %d nodes | %d in view" % row)


## Each CanvasItem a level or two under a CanvasLayer of the match, hidden in turn, with the draw
## calls the frame lost (the 3D view stands still: the player is held where _run put him).
func _hud_rows(r: Node) -> void:
	var items: Array = []
	for layer in r.find_children("*", "CanvasLayer", true, false):
		if not (layer as CanvasLayer).visible:
			continue
		for c in layer.get_children():
			if c is CanvasItem and (c as CanvasItem).is_visible_in_tree():
				items.append(c)
				for cc in c.get_children():
					if cc is CanvasItem and (cc as CanvasItem).is_visible_in_tree():
						items.append(cc)
	var base := await _sample()
	var all_off: Array = []
	for layer in r.find_children("*", "CanvasLayer", true, false):
		if (layer as CanvasLayer).visible:
			(layer as CanvasLayer).visible = false
			all_off.append(layer)
	var none := await _sample()
	for layer in all_off:
		(layer as CanvasLayer).visible = true
	print("DRAW hud: all %d draw calls, no 2D layers %d (2D costs %d), %d parts" % [base[0], none[0], base[0] - none[0], items.size()])
	var rows: Array = []
	# (A part that costs more than two is opened up and its own parts measured too, to five down.)
	var todo: Array = items.map(func(x) -> Array: return [x, 0])
	while not todo.is_empty():
		var e: Array = todo.pop_front()
		var it = e[0]
		if not is_instance_valid(it):
			continue
		var ci := it as CanvasItem
		ci.visible = false
		var hid := await _sample()
		if is_instance_valid(ci):
			ci.visible = true
		var saved: int = base[0] - hid[0]
		var scr: Script = ci.get_script()
		var cls := String(scr.get_global_name()) if scr else ""
		if cls == "" and scr:
			cls = scr.resource_path.get_file()
		var label := ""
		if ci is Label:
			label = (ci as Label).text.left(20)
		elif ci is Button:
			label = (ci as Button).text.left(20)
		rows.append([saved, int(e[1]), "%s %s %s" % [ci.get_class(), cls, label], ci.get_child_count(), str(ci.get_path()).right(60)])
		if saved > 2 and int(e[1]) < 5 and int(e[1]) > 0 or (int(e[1]) == 0 and saved > 2):
			for cc in ci.get_children():
				if cc is CanvasItem and (cc as CanvasItem).is_visible_in_tree() and not items.has(cc):
					todo.append([cc, int(e[1]) + 1])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("DRAW hud part | draw calls saved | depth | class script text | children | path")
	for row: Array in rows:
		if row[0] != 0:
			print("DRAW hud %d | %d | %s | %d | %s" % row)
	print("DRAW done")
