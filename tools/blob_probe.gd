extends Node
## What draws the white patch at the bottom right of the first-person view (seen in the fixed
## Riyadh views)? The street view shot as it is, then with one thing hidden at a time:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-blob-probe=<dir>
## For each: blob_<what>.png and the mean brightness of the patch's area.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("blob-probe", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	var yaw := [deg_to_rad(-133.0)]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw[0]
		return f
	me.global_position = Vector3(-178.9, 0.0, -166.6)
	await _shot("as_is")
	# Standing still: does it turn white after a few seconds (the fixed views waited 3 s)?
	for t in 5:
		await get_tree().create_timer(1.0).timeout
		await _shot("still_%d" % (t + 1))
	var hide := {"viewmodel": me.viewmodel, "hud": r._hud, "body": me._visual}
	for k: String in hide:
		var n: Node = hide[k]
		if n == null:
			continue
		var was: bool = n.visible
		n.visible = false
		await _shot(k)
		n.visible = was
	# Anything else under the camera.
	for c: Node in me.camera.get_children():
		if c is Node3D and (c as Node3D).visible and c != me.viewmodel:
			print("BLOB camera child: %s (%s)" % [c.name, c.get_class()])
	print("BLOB DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join("blob_%s.png" % name))
	var sum := 0.0
	var n := 0
	for y in range(620, 700, 4):
		for x in range(870, 960, 4):
			sum += img.get_pixel(x, y).get_luminance()
			n += 1
	print("BLOB %s: patch brightness %.2f" % [name, sum / n])
