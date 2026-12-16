extends SceneTree
var folder: String
var cam: Camera3D
var box: AABB
var stats := {}
var shared: ShaderMaterial
var control := {}
var textures := {}
var meshes := {}
var shader: Shader
var poses: Array=[]
var crowd: Array=[]
var colors := [Color("ff6b55"), Color("51aaff")]

func _initialize() -> void:
	call_deferred("run")

func material(key: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for kind in ["color","normal","orm"]:
		var path := "res://%s_%s.png" % [key,kind]
		var tex := load(path) as Texture2D
		mat.set_shader_parameter(kind+"_map",tex)
		var img := tex.get_image()
		textures[path] = [img.get_width(), img.get_height(), img.get_format(), img.get_data_size(),img.is_compressed()]
	if key=="packed":
		var mask:=load("res://team_mask.png") as Texture2D
		mat.set_shader_parameter("team_mask",mask)
		var data:=mask.get_image()
		textures["res://packed_mask"]=[4,2,data.get_format(),data.get_data_size(),data.is_compressed()]
	return mat

func read_model(key: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(folder.path_join(key+".glb"),state)!=OK:
		quit(4)
		return null
	var node := doc.generate_scene(state) as Node3D
	root.add_child(node)
	for m: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		print(key," surfaces ",m.mesh.get_surface_count())
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in m.mesh.get_surface_count():
			if key=="before_still":
				var slot := m.mesh.surface_get_material(i).resource_name.split("_comparison")[0]
				print("assign ",slot)
				m.set_surface_override_material(i,control[slot])
			else:
				m.mesh.surface_set_material(i,shared)
		meshes[key]=m
	return node

func view(y: float, scale: float, x:=0.0) -> void:
	var target := box.get_center()+Vector3(x,y-0.5,0)*box.size.y
	cam.size=box.size.y*scale
	cam.position=target+Vector3(0.22,0.06,2)*box.size.y
	cam.look_at(target)

func snap(key: String) -> void:
	for i in 4: await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.save_png(folder.path_join(key+".png"))!=OK: quit(8)

func flush_stats() -> void:
	var f:=FileAccess.open(folder.path_join("bench.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(stats,"  "))
	f.close()

func measure(key: String) -> void:
	var frames: Array[int]=[]
	var draws: Array[int]=[]
	var prim: Array[int]=[]
	var t:=0
	for i in 42:
		if not crowd.is_empty():
			for j in crowd.size():
				var rig: Skeleton3D=crowd[j]
				var pose: Array=poses[(i+j)%poses.size()]
				for bone in pose.size():
					rig.set_bone_pose(bone,pose[bone])
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if i>=12:
			frames.append(now-t)
			draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		t=now
	frames.sort()
	draws.sort()
	prim.sort()
	stats[key]={"draws":draws[15],"primitives":prim[15],"ms":frames[15]*0.001,"fps":30000000.0/float(frames.reduce(func(a,b):return a+b)),"p95_ms":frames[28]*0.001}
	print(key,stats[key])
	flush_stats()

func run() -> void:
	folder=OS.get_cmdline_user_args()[0]
	shader=load("res://team.gdshader")
	cam=Camera3D.new()
	root.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.near=0.001
	cam.far=10000
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("303946")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color.WHITE
	env.ambient_light_energy=0.65
	cam.environment=env
	var sun:=DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees=Vector3(-28,25,0)
	stats["adapter"]=RenderingServer.get_video_adapter_name()
	stats["renderer"]=RenderingServer.get_current_rendering_method()
	stats["textures"]=textures
	await measure("empty")
	for key in ["before","packed"]:
		var start:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
		if key=="before":
			for slot in JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("tiles.json"))):
				control[slot]=material(slot)
		else: shared=material("packed")
		for i in 5: await RenderingServer.frame_post_draw
		stats[key+"_texture_delta"]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)-start
		flush_stats()
	for key in ["before_still","body_still","lod0_still","lod1_still","lod2_still"]:
		var node:=read_model(key)
		var mesh: MeshInstance3D=meshes[key]
		if key=="before_still": box=mesh.global_transform*mesh.get_aabb()
		view(0.5,1.12)
		stats[key+"_surfaces"]=mesh.mesh.get_surface_count()
		await measure(key)
		await snap(key)
		if key in ["before_still","body_still","lod0_still"]:
			for part in [["face",0.89,0.26],["vest",0.69,0.4],["boots",0.09,0.36]]:
				view(part[1],part[2])
				await snap(key+"_"+part[0])
		node.hide()
	var model:=read_model("lod0")
	var target: Skeleton3D=model.find_children("*","Skeleton3D",true,false)[0]
	var body: MeshInstance3D=meshes["lod0"]
	print("skeleton ",target.get_bone_count()," ",body.global_transform," ",body.get_aabb()," reference ",box)
	body.extra_cull_margin=100
	view(0.5,1.35)
	await snap("bind")
	for clip in ["idle","run"]:
		var src: Node3D=load("res://"+clip+".fbx").instantiate()
		root.add_child(src)
		src.hide()
		var driver: Skeleton3D=src.find_children("*","Skeleton3D",true,false)[0]
		var player: AnimationPlayer=src.find_children("*","AnimationPlayer",true,false)[0]
		var copier=load("res://rig_copy.gd").new()
		root.add_child(copier)
		copier.setup(driver,target)
		print(clip," ",player.get_animation_list()," ",driver.get_bone_name(0)," ",target.get_bone_name(0))
		for anim in player.get_animation_list():
			if anim!="RESET":
				player.play(anim)
				break
		player.pause()
		var samples: Array=[]
		var anchor:Vector3
		for j in 8:
			player.seek(player.current_animation_length*j/8.0,true)
			copier._copy_now()
			var hip:=target.find_bone("CC_Base_Hip")
			var point:=target.get_bone_pose_position(hip)
			if j==0:anchor=point
			target.set_bone_pose_position(hip,Vector3(anchor.x,point.y,anchor.z))
			await snap(clip+str(j))
			if clip=="run":
				var pose: Array=[]
				for bone in target.get_bone_count():
					pose.append(target.get_bone_pose(bone))
				poses.append(pose)
			samples.append(str(target.get_bone_global_pose(target.find_bone("CC_Base_L_Foot")).origin))
		stats[clip]=samples
		flush_stats()
		copier.free()
		src.free()
	for count in [1,10,30]:
		var group: Array=[]
		var cols:=ceili(sqrt(count))
		var rows:=ceili(float(count)/cols)
		view(0.5,1.35*rows)
		for j in count:
			var unit:=model if j==0 else model.duplicate() as Node3D
			if j>0:root.add_child(unit)
			group.append(unit)
			crowd.append(unit.find_children("*","Skeleton3D",true,false)[0])
			unit.position=Vector3((j%cols-(cols-1)*0.5)*0.8,(floorf(float(j)/cols)-(rows-1)*0.5)*1.25,0)*box.size.y
			var m: MeshInstance3D=unit.find_children("*","MeshInstance3D",true,false)[0]
			m.set_instance_shader_parameter("team_color",colors[j%2])
			if m.mesh.surface_get_material(0)!=shared:quit(7)
		await measure("units_"+str(count))
		await snap("units_"+str(count))
		crowd.clear()
		for unit in group:
			if unit!=model:unit.free()
	quit()
