extends Node
## A soldier standing in the open seen from 4 to 80 m, for a look at how his levels of detail, his
## near detail (eyes, lenses: SoldierModel.DETAIL_FAR) and his shadow (SHADOW_FROM) read by distance:
##   godot --path . -- --wow-host --wow-bots=0 --wow-lod-shots=<dir>
## at_<m>.png, the body cut out round him and scaled up to 360 px tall (fov 50, as in play).

const AWAY := [4.0, 15.0, 28.0, 34.0, 45.0, 80.0]

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("lod-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.set_third_person(true)
	me.global_position = Vector3(0, 0.1, 20)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = PI * 0.75
		return f
	var cam := Camera3D.new()
	cam.fov = 50.0
	get_tree().current_scene.add_child(cam)
	cam.make_current()
	await get_tree().create_timer(1.5).timeout
	for d: float in AWAY:
		var base := me.global_position
		cam.global_position = base + Vector3(-0.6, 0.35, -0.8).normalized() * d + Vector3(0.0, 1.0, 0.0)
		cam.look_at(base + Vector3(0.0, 0.9, 0.0))
		for i in 4:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var k := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var top := cam.unproject_position(base + Vector3(0.0, 2.1, 0.0)) * k
		var foot := cam.unproject_position(base + Vector3(0.0, -0.3, 0.0)) * k
		var side := maxi(int(foot.y - top.y), 8)
		var x := clampi(int(foot.x) - side / 2, 0, img.get_width() - side)
		var y := clampi(int(top.y), 0, img.get_height() - side)
		var cut := img.get_region(Rect2i(x, y, side, side))
		cut.resize(360, 360, Image.INTERPOLATE_NEAREST if side < 120 else Image.INTERPOLATE_BILINEAR)
		cut.save_png(_dir.path_join("at_%d.png" % int(d)))
		var shadows := 0
		var detail := false
		for g: GeometryInstance3D in me.find_children("*", "GeometryInstance3D", true, false):
			if g.is_visible_in_tree() and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadows += 1
			if g.name == "NimrDetail":
				detail = g.visibility_range_end <= 0.0 or d < g.visibility_range_end
		print("LOD at %d m: %d px tall, shadow casters %d, eyes and lenses %s" % [int(d), side, shadows, detail])
	print("LOD DONE")
	get_tree().quit()
