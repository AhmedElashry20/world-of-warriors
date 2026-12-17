extends SceneTree
## Isolated street fixture. Run in the scratch project built by tools/high_probe/run.sh.
const Profile = preload("res://env/city_high.gd")
const Street = preload("res://street.gd")
var world := Node3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var street := Street.new()

func _init() -> void:
	call_deferred("run")

func box(pos: Vector3, size: Vector3, color: Color, lit := false) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b.material = mat
	m.mesh = b
	m.position = pos
	world.add_child(m)

func run() -> void:
	root.add_child(world)
	world.add_child(street)
	world.add_child(sun)
	sun.shadow_blur = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 100
	sun.rotation_degrees = Vector3(-36, -52, 0)
	env.fog_enabled = true
	env.fog_density = 0.0016
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bbcde2")
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0, 1.65, 5)
	camera.look_at(Vector3(0, 1.4, -15))
	camera.environment = env
	box(Vector3(0,-0.1,-25),Vector3(24,0.2,80),Color("424753"))
	for i in 10:
		box(Vector3(0,0.003,-i*5),Vector3(0.12,0.005,2),Color("d7d5bd"))
	for side in [-1,1]:
		box(Vector3(6*side,0,-25),Vector3(3,0.25,80),Color("b9ad96"))
		for i in 6:
			var z := -float(i)*9.0
			var h := 6.0 + (i%3)*2
			box(Vector3(side*10,h/2,z),Vector3(6,h,8.8),Color("c3a988"))
			for j in 3:
				box(Vector3(side*6.95,4.5,z+2.6*(j-1)),Vector3(0.2,1.6,1.4),Color("344355"))
			box(Vector3(side*5,2.9,z),Vector3(0.11,5.8,0.11),Color("343538"))
			box(Vector3(side*4.2,5.8,z),Vector3(1.7,0.1,0.15),Color("343538"))
			box(Vector3(side*3.45,5.72,z),Vector3(0.52,0.15,0.32),Color("ffdc98"),true)
			street._lamp_feet.append(Transform3D(Basis.IDENTITY,Vector3(side*3.45,0,z)))
	for preset in ["noon_city","night","night_rain"]:
		var day: bool = preset == "noon_city"
		sun.light_energy = 1.0 if day else 0.1
		env.background_color = Color("91bad9") if day else Color("121e33")
		env.ambient_light_energy = 0.48 if day else 0.19
		var initial := Vector4(env.fog_density,sun.light_energy,sun.shadow_blur,env.ambient_light_energy)
		var wet := 1.0 if preset == "night_rain" else 0.0
		if not day:
			street.set_wet(wet,true)
			if wet > 0:
				street.set_high_sheen(wet,false)
		for stage in ["before","after","restored"]:
			var high: bool = stage == "after"
			for repeat in 10:
				Profile.apply(env,sun,preset,high)
				if not day and stage != "before":
					street.set_high_sheen(Profile.road_wet(preset,wet,high),high)
			var values := Vector4(env.fog_density,sun.light_energy,sun.shadow_blur,env.ambient_light_energy)
			if not high and not values.is_equal_approx(initial) or high and not is_equal_approx(sun.shadow_blur,1.755):
				quit(1)
				return
			if not day and stage != "before":
				var expected := 1.0 if wet > 0 else (0.36 if high else 0.0)
				if street.get_child_count()!=1 or street.get_child(0).visible != (expected>0) or not is_equal_approx(street._wet_glow.get_shader_parameter("strength"),expected):
					quit(1)
					return
			if DisplayServer.get_name() != "headless":
				var draws := []
				for frame in 15:
					await RenderingServer.frame_post_draw
					if frame >= 5:
						draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				draws.sort()
				print("STREET ",preset," ",stage," draws=",draws[5]," values=",values)
				if root.get_texture().get_image().save_png("res://shots/%s_%s.png" % [preset,stage]) != OK:
					quit(1)
					return
	print("PASS 3 presets x 3 stages x 10 applications")
	quit()
