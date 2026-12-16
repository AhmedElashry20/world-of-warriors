extends SceneTree
# Standalone comparison. Run outside the game tree; do not load gameplay autoloads.
var folder: String
var stats := {}
var models := []
var camera: Camera3D
var daylight: DirectionalLight3D
func _initialize() -> void:
	call_deferred("measure")

func load_body(file: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(folder.path_join(file),state)!=OK:
		return null
	var node := doc.generate_scene(state) as Node3D
	root.add_child(node)
	return node

func count_geometry(node: Node3D) -> Array:
	var surfaces := 0
	var triangles := 0
	var bounds := AABB()
	for m: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		if not m.mesh:continue
		var box := m.global_transform * m.get_aabb()
		bounds = box if surfaces==0 else bounds.merge(box)
		for i in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(i)
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			var n: int = idx.size() if idx!=null else a[Mesh.ARRAY_VERTEX].size()
			triangles += int(n/3.0)
			surfaces+=1
	return [surfaces,triangles,bounds]

func measure() -> void:
	folder = OS.get_cmdline_user_args()[0]
	for file in ["before.glb","body.glb"]:
		var node := load_body(file.replace(".glb","_still.glb"))
		if not node:
			quit(2)
			return
		node.hide()
		models.append(node)
		var counts := count_geometry(node)
		stats[file] = {"surfaces":counts[0],"triangles":counts[1]}
		if models.size()==1:
			var bounds: AABB=counts[2]
			camera=Camera3D.new()
			camera.projection=Camera3D.PROJECTION_ORTHOGONAL
			print("Measured bounds ",bounds)
			camera.size=maxf(bounds.size.y,bounds.size.x+0.2*bounds.size.z)*1.12
			camera.near=camera.size*0.005
			camera.far=camera.size*6.0
			root.add_child(camera)
			camera.position=bounds.get_center()+Vector3(0.35,0.12,2.0)*camera.size
			camera.look_at(bounds.get_center())
			camera.current=true
	if stats["before.glb"].surfaces!=8 or stats["body.glb"].surfaces!=1 or stats["before.glb"].triangles!=stats["body.glb"].triangles:
		printerr(stats)
		quit(3)
		return
	if DisplayServer.get_name()=="headless":
		print("Geometry only: ",stats)
		quit(0 if "--geometry-only" in OS.get_cmdline_user_args() else 4)
		return
	daylight=DirectionalLight3D.new()
	root.add_child(daylight)
	daylight.rotation_degrees=Vector3(-28,25,0)
	daylight.shadow_enabled=false
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("303946")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color.WHITE
	env.ambient_light_energy=0.55
	camera.environment=env
	var empty: int = await sample()
	var background := root.get_texture().get_image()
	var baseline: Image
	stats["pose"]="evaluated static body, no shadows"
	for i in 2:
		var key := "before.glb" if i==0 else "body.glb"
		models[i].show()
		var calls: int = await sample()
		var image := root.get_texture().get_image()
		if calls<=empty or image.is_empty() or image.save_png(folder.path_join(key.get_basename()+".png"))!=OK:
			quit(5)
			return
		var visible := 0
		var changed := 0
		for y in range(0,image.get_height(),2):
			for x in range(0,image.get_width(),2):
				var pixel := image.get_pixel(x,y)
				if pixel!=background.get_pixel(x,y):
					visible+=1
				if i==1:
					var diff := pixel-baseline.get_pixel(x,y)
					if maxf(absf(diff.r),maxf(absf(diff.g),absf(diff.b)))>12.0/255.0:
						changed+=1
		if i==0:
			baseline=image
		else:
			stats["sample_pixels_delta_over_12"]=changed
		print(key," foreground samples: ",visible," changed: ",changed)
		if visible<image.get_width()*image.get_height()*0.005:
			printerr("Insufficient visible body area")
			quit(6)
			return
		stats[key]["sample_foreground"]=visible
		stats[key]["viewport_draw_calls"]=calls
		stats[key]["body_draw_calls"]=calls-empty
		models[i].hide()
	stats["baseline_draw_calls"]=empty
	stats["renderer"]=RenderingServer.get_current_rendering_method()
	var report := FileAccess.open(folder.path_join("draws.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify(stats,"  "))
	report.close()
	print(stats)
	quit()

func sample() -> int:
	var values: Array[int]=[]
	for i in 40:
		await RenderingServer.frame_post_draw
		if i>=10:
			values.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	values.sort()
	return values[15]
