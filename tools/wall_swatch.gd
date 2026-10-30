extends SceneTree
## A wall material on its own, lit like the city's noon, for tuning the plaster quickly without
## loading a match (a match takes minutes under software GL):
##   godot --path . --resolution 1280x720 --script res://tools/wall_swatch.gd -- --out=<png> [--style=najdi]
## Draws an 8 m high, 16 m wide wall with a strip of ground, from 10 m away, and saves the view.

func _initialize() -> void:
	var out := "user://wall_swatch.png"
	var style := "najdi"
	var at := Vector3.ZERO
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--at="):
			var xz := a.substr(5).split(",")
			at = Vector3(float(xz[0]), 0, float(xz[1]))
		elif a.begins_with("--style="):
			style = a.substr(8)
	var root := Node3D.new()
	get_root().add_child(root)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = TimeOfDay.environment("noon_city", sun)
	root.add_child(env)
	sun.shadow_enabled = true
	var mats := {
		"najdi": MapKit.building("clay_plaster", 2.2, "2k", Color.WHITE, "clay_block_wall"),
		"cairene": MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.93, 0.84, 0.7), "red_brick_plaster_patch_02"),
		"hijazi": MapKit.building("white_rough_plaster", 1.6, "2k", Color(0.96, 0.94, 0.9), "plaster_stone_wall_02"),
	}
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(16, 8, 0.6)
	wall.mesh = box
	wall.position = at + Vector3(0, 4, 0)
	wall.material_override = mats.get(style, mats["najdi"])
	root.add_child(wall)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	ground.position = at
	ground.material_override = MapKit.ground("gravelly_sand", 3.0, "2k", Color.WHITE, 0.0, 0.2)
	root.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 70
	root.add_child(cam)
	var eye := at + Vector3(0, 1.7, 10)
	cam.transform = Transform3D(Basis.looking_at(at + Vector3(0, 3.2, 0) - eye), eye)
	# The wear noise texture is generated on a thread: give it and the shaders a few frames.
	for i in 120:
		await process_frame
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png(out)
	print("SWATCH saved ", out)
	quit()
