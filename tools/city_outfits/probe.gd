extends SceneTree
const Uniform = preload("res://scenes/range/city_uniform.gd")
const CITIES := ["riyadh", "cairo", "damascus"]

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.fov = 40
	cam.look_at_from_position(Vector3(0,1.1,-2.95),Vector3(0,0.93,0))
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("83909c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c9cdd2")
	env.ambient_light_energy = 0.7
	cam.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40,30,0)
	world.add_child(sun)
	var model := NimrModel.instantiate()
	world.add_child(model)
	var body := model.find_child("NimrBody",true,false) as MeshInstance3D
	var shared: Material
	var original := Outfits.clean({})
	for city in Uniform.TINT:
		if not Uniform.apply(model,original,city):
			quit(1)
			return
		if shared == null:
			shared = body.get_surface_override_material(0)
		if shared != body.get_surface_override_material(0):
			quit(2)
			return
	print("CITY shared=1 maps=",Uniform.TINT.size())
	for city in CITIES:
		Outfits.city = city
		for stage in ["before","after"]:
			NimrModel.set_team(model,-1)
			if stage == "before":
				NimrModel.dress(model,original)
			else:
				Uniform.apply(model,original,city)
			var calls := []
			for frame in 15:
				await RenderingServer.frame_post_draw
				if frame >= 5:
					calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			calls.sort()
			print("CITY ",city," ",stage," draws=",calls[5])
			if calls[5] <= 0 or root.get_texture().get_image().save_png("res://shots/%s_%s.png" % [city,stage]) != OK:
				quit(3)
				return
	NimrModel.set_kit(model,1,0,0)
	if body.get_instance_shader_parameter("cloth_tint") != Vector4.ONE or body.get_instance_shader_parameter("team") != 1.0:
		quit(4)
		return
	if Uniform.apply(model,original,"riyadh"):
		quit(5)
		return
	var squad := [model, NimrModel.instantiate(), NimrModel.instantiate()]
	for i in 3:
		var member: Node3D = squad[i]
		if i > 0:
			world.add_child(member)
		member.position.x = 1.1 - 1.1*i
		NimrModel.set_team(member,-1)
	cam.look_at_from_position(Vector3(0,1.15,-5.95),Vector3(0,0.93,0))
	for stage in ["before","after"]:
		var materials := {}
		for i in 3:
			var member: Node3D = squad[i]
			Outfits.city = CITIES[i]
			if stage == "before":
				NimrModel.dress(member,original)
			else:
				Uniform.apply(member,original,CITIES[i])
			var mesh := member.find_child("NimrBody",true,false) as MeshInstance3D
			materials[mesh.get_surface_override_material(0)] = true
		var batch := []
		for frame in 15:
			await RenderingServer.frame_post_draw
			if frame >= 5:
				batch.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		batch.sort()
		print("CITY lineup ",stage," draws=",batch[5]," materials=",materials.size())
		if stage == "after" and materials.size() != 1:
			quit(6)
			return
		if root.get_texture().get_image().save_png("res://shots/lineup_%s.png" % stage) != OK:
			quit(7)
			return
	print("CITY PASS")
	quit()
