extends SceneTree
## NIMR with his kit (Gear) from the back, the side and the front, for fitting it:
##   godot --path . --resolution 1200x500 --script res://tools/gear_preview.gd -- <out.png>
## Prints where his spine and knee bones are in his own frame.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	w.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.64, 0.66)
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.7
	we.environment = env
	w.add_child(we)
	var nimr := NimrModel.instantiate()
	w.add_child(nimr)
	await process_frame
	var skel: Skeleton3D = nimr.find_children("*", "Skeleton3D", true, false)[0]
	for b in ["CC_Base_Spine02", "CC_Base_L_KneeShareBone", "CC_Base_R_KneeShareBone", "CC_Base_Head"]:
		var i := skel.find_bone(b)
		if i >= 0:
			print("BONE %s at %s" % [b, (nimr.global_transform.affine_inverse() * skel.global_transform * skel.get_bone_global_pose(i)).origin.snapped(Vector3.ONE * 0.01)])
	Gear.wear(nimr)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 35
	var shots: Array[Image] = []
	for view: Vector3 in [Vector3(0, 1.1, -4.2), Vector3(4.2, 1.1, 0), Vector3(0, 1.1, 4.2)]:
		cam.position = view
		cam.look_at(Vector3(0, 0.95, 0))
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	var ww := shots[0].get_width() / 3
	var hh := shots[0].get_height()
	var strip := Image.create(ww * 3, hh, false, Image.FORMAT_RGBA8)
	for i in 3:
		strip.blit_rect(shots[i], Rect2i(shots[i].get_width() / 3, 0, ww, hh), Vector2i(i * ww, 0))
	strip.save_png(out)
	quit()
