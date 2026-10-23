extends SceneTree
## Builds one thing, draws it a few frames, frees it and quits, so a texture leak reported at
## exit can be pinned on it:  godot --path . --script res://tools/leak_probe.gd -- <grass|town|range|sky>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var what: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "grass"
	var holder := Node3D.new()
	root.add_child(holder)
	var cam := Camera3D.new()
	holder.add_child(cam)
	cam.position = Vector3(0, 2, 10)
	match what:
		"grass":
			MapKit.grass(holder, 7, 50, 10.0, func(_x: float, _z: float) -> float: return 0.0, func(_x: float, _z: float) -> float: return 1.0)
		"town":
			var t := TownMap.new()
			holder.add_child(t)
			t.build(false)
		"sky":
			var sun := DirectionalLight3D.new()
			holder.add_child(sun)
			var we := WorldEnvironment.new()
			we.environment = TimeOfDay.environment("noon", sun)
			var args := OS.get_cmdline_user_args()
			we.environment.fog_enabled = not args.has("nofog")
			if args.has("noglow"):
				we.environment.glow_enabled = false
			if args.has("noadj"):
				we.environment.adjustment_enabled = false
			if args.has("noambient"):
				we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
				we.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
			if args.has("nosun"):
				sun.queue_free()
			holder.add_child(we)
		"load-env":
			holder.set_meta("env", load("res://env/main_env.tres"))
		"plain-sky":
			var we := WorldEnvironment.new()
			we.environment = Environment.new()
			we.environment.background_mode = Environment.BG_SKY
			we.environment.sky = Sky.new()
			we.environment.sky.sky_material = ProceduralSkyMaterial.new()
			if OS.get_cmdline_user_args().has("r128"):
				we.environment.sky.radiance_size = Sky.RADIANCE_SIZE_128
			if OS.get_cmdline_user_args().has("pano"):
				var pano := PanoramaSkyMaterial.new()
				pano.panorama = load("res://assets/hdri/goegap_2k.hdr")
				we.environment.sky.sky_material = pano
			holder.add_child(we)
		"range":
			var r: Node3D = load("res://scenes/range/range_map.gd").new()
			holder.add_child(r)
			r.call("build", false)
	for i in 4:
		await process_frame
	if OS.get_cmdline_user_args().has("drop-sky"):
		for we: WorldEnvironment in holder.find_children("*", "WorldEnvironment", true, false):
			we.environment.sky = null
		await process_frame
	holder.queue_free()
	for i in 4:
		await process_frame
	print("PROBE DONE ", what)
	quit()
