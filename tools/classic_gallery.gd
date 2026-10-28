extends SceneTree
## Renders each weapon of the Classic Weapons Pack (ClassicGun) dressed, from the side, and prints
## where its muzzle, magazine and front sight are:
##   godot --path . --resolution 800x400 --script res://tools/classic_gallery.gd -- <out_dir>
const DIR := "res://assets/weapons/classic/"
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	w.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.78, 0.78, 0.78)
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	we.environment = env
	w.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	w.add_child(cam)
	for name in ["AK47", "MP5", "M14", "M700", "1911", "Mac10", "Tec9"]:
		var scene: Node3D = ClassicGun.instantiate(name)
		w.add_child(scene)
		var box := AABB()
		var first := true
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var b := mi.global_transform * mi.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var skels := scene.find_children("*", "Skeleton3D", true, false)
		if not skels.is_empty():
			var sk: Skeleton3D = skels[0]
			var bones := []
			for i in sk.get_bone_count():
				bones.append(sk.get_bone_name(i))
			pass
		print(name, " muzzle ", ClassicGun.bone_at(scene, "FX_FIRE", w).origin if ClassicGun.bone_at(scene, "FX_FIRE", w) else null, " mag ", ClassicGun.bone_at(scene, "MAGAZINE", w).origin if ClassicGun.bone_at(scene, "MAGAZINE", w) else null, " sight ", ClassicGun.bone_at(scene, "IRONSIGHT", w).origin if ClassicGun.bone_at(scene, "IRONSIGHT", w) else null)
		var long := box.get_longest_axis_index()
		var view := Vector3.RIGHT if long != 0 else Vector3.BACK
		cam.size = box.get_longest_axis_size() * 1.15
		cam.position = box.get_center() + view * box.get_longest_axis_size() * 3.0
		cam.look_at(box.get_center(), Vector3.UP if long != 1 else Vector3.BACK)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/" + name + ".png")
		scene.queue_free()
		await process_frame
	quit()
