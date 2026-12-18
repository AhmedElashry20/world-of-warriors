extends SceneTree
const Shops = preload("res://scenes/maps/night_shops.gd")
var scene: Node3D

func _init() -> void:
	call_deferred("run")

func block(pos: Vector3, size: Vector3, tint: Color, yaw: float) -> void:
	var box := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	b.material = m
	box.mesh = b
	box.position = pos
	box.rotation.y = yaw
	scene.add_child(box)

func run() -> void:
	TranslationServer.set_locale("ar")
	for city: String in Shops.ROADS:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/"+city+".json"))
		var rows := Shops.fronts(data,city)
		print("SHOP ",city," fronts=",rows.size())
		scene = Node3D.new()
		root.add_child(scene)
		var cam := Camera3D.new()
		scene.add_child(cam)
		cam.current = true
		cam.fov = 47.0
		var env := Environment.new()
		cam.environment = env
		env.background_mode = Environment.BG_COLOR
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("c6d3ef")
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-50,40,0)
		scene.add_child(sun)
		var main: Array = rows[0]
		var foot: Vector2 = main[2]
		var facing: Vector2 = main[1]
		var wall: Vector2 = main[0]
		var target := Vector3(wall.x,1.9,wall.y)
		var eye := Vector3(foot.x,1.65,foot.y)+Vector3(facing.y,0,-facing.x)*4.0
		cam.look_at_from_position(eye,target)
		block(Vector3(foot.x,-0.07,foot.y),Vector3(120,0.2,120),Color("363a44"),0)
		for row: Array in rows:
			var mid: Vector2 = row[0]
			var n: Vector2 = row[1]
			var dir := Vector3(n.x,0,n.y)
			var yaw := atan2(n.x,n.y)
			var loc := Vector3(mid.x,0,mid.y)
			block(loc-dir*2+Vector3.UP*4,Vector3(6.9,8,4),Color("aa8d72"),yaw)
			block(loc+dir*0.05+Vector3.UP*1.2,Vector3(4.3,2.35,0.08),Color("354756"),yaw)
			block(loc+dir*0.11+Vector3.UP*2.84,Vector3(3.35,0.92,0.1),Color("343033"),yaw)
			for j in [-1,0,1]:
				block(loc+dir*0.1+Vector3.UP*5.5+Vector3(n.y,0,-n.x)*j*1.9,Vector3(1.2,1.6,0.08),Color("364556"),yaw)
			var f: Vector2 = row[2]
			var v := f.direction_to(mid)
			var pos := f+v*8.25
			block(Vector3(pos.x,0.07,pos.y),Vector3(6.95,0.14,2.5),Color("aa9982"),atan2(v.x,v.y))
		var lights := Shops.new()
		lights.visible = false
		scene.add_child(lights)
		lights.build(rows,false)
		for frame in 3:
			await RenderingServer.frame_post_draw
		if lights.atlas == null or lights.get_child_count() != 3:
			push_error("Missing baked text or retained viewport")
			quit(3)
			return
		var baked := lights.atlas
		var image := baked.get_image()
		for row in Shops.WORDS.size():
			var ink := image.get_region(Rect2i(0, row * 128, 512, 128)).get_used_rect()
			if ink.size.x < 60 or absf(ink.get_center().x - 256) > 40:
				push_error("Missing or off-centre Arabic row %d" % row)
				quit(5)
				return
		for dark in [false,true]:
			sun.light_energy = 0.10 if dark else 1.0
			env.ambient_light_energy = 0.23 if dark else 0.65
			env.background_color = Color("0a1229") if dark else Color("94b9df")
			for high in [false,true]:
				root.scaling_3d_scale = 1.0 if high else 0.75
				root.msaa_3d = Viewport.MSAA_2X if high else Viewport.MSAA_DISABLED
				lights.set_high(high)
				var tag := city+("_night" if dark else "_day")+("_high" if high else "_low")
				var counts := []
				for after in [false,true]:
					lights.visible = dark and after
					var samples := []
					for frame in 15:
						await RenderingServer.frame_post_draw
						if frame >= 5:
							samples.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
					samples.sort()
					counts.append(samples[5])
					if root.get_texture().get_image().save_png("res://shots/"+tag+("_after.png" if after else "_before.png")) != OK:
						quit(1)
						return
				print("SHOP ",tag," ",counts)
				if counts[0] <= 0 or counts[1]-counts[0] != ((3 if high else 2) if dark else 0):
					quit(2)
					return
		for layer in lights.get_children():
			if layer.material_override.get_shader_parameter("letters") != baked:
				push_error("Shop layers did not retain the shared texture")
				quit(4)
				return
		scene.queue_free()
		await process_frame
	print("SHOP PASS")
	quit()
