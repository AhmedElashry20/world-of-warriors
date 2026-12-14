extends Node
## Whether a point light's first touch on a map's materials freezes the game (the phone's renderer,
## gl_compatibility, builds a shader the first time a material is lit by an omni light; the
## pre-match warm-up had none, and the burning wrecks' glow, WarDressing, is one):
##   godot --rendering-method gl_compatibility --path . --resolution 1280x720 -- --wow-host --wow-bots=0
##     --wow-map=jeddah --wow-light-probe[=x,z;x,z;...]
## At each spot (eye height, four ways round): the longest of 6 frames with no light, then the
## longest of the first 4 frames with an omni light (30 m, as a wreck's) over the camera. Prints
## "LIGHT <x,z> plain_ms=… lit_ms=…" per spot and "LIGHT done", then quits. Clear the shader cache
## first for a cold run (user://shader_cache), as a phone's first match is.

const SPOTS := "19,84;76,-52;75,-67;-29,-107;0,0;-60,40"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var city := r.get("map") as CityMap
	var waited := 0.0
	while city and city.facades_pending and waited < 120.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	# (Past the warm-up and the loading screen.)
	for i in 60:
		await get_tree().process_frame
	for layer in r.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var me := r.get("local_player") as Node3D
	if me and "camera_held" in me:
		me.set("camera_held", true)
	var cam := Camera3D.new()
	cam.far = 1500.0
	add_child(cam)
	var arg := String(GameState.cli.get("light-probe", "1"))
	var spots := (SPOTS if arg == "1" else arg).split(";")
	for s: String in spots:
		var xz := s.split(",")
		var at := Vector3(float(xz[0]), 1.7, float(xz[1]))
		if me:
			me.global_position = Vector3(at.x, 0.1, at.z)
		cam.global_position = at
		var plain := 0.0
		var lit := 0.0
		for turn in 4:
			cam.rotation = Vector3(-0.05, TAU * turn / 4.0, 0.0)
			cam.current = true
			plain = maxf(plain, await _longest(6))
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.55, 0.25)
		glow.omni_range = 30.0
		glow.light_energy = 0.8
		glow.shadow_enabled = false
		add_child(glow)
		glow.global_position = at + Vector3(0.0, 1.0, 0.0)
		for turn in 4:
			cam.rotation = Vector3(-0.05, TAU * turn / 4.0, 0.0)
			cam.current = true
			lit = maxf(lit, await _longest(4))
		glow.queue_free()
		await get_tree().process_frame
		print("LIGHT %s plain_ms=%d lit_ms=%d" % [s, plain, lit])
	print("LIGHT done")
	get_tree().quit()


## The longest of the next `n` frames, in ms (wall clock, frame to frame).
func _longest(n: int) -> float:
	var worst := 0.0
	var t := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - t) / 1000.0)
		t = now
	return worst
