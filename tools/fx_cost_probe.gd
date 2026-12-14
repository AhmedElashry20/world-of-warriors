extends SceneTree
## What the fighting's effects and sounds cost on the phone's renderer (gl_compatibility), scene by
## scene: a quiet street, a firefight (four rifles, full auto, into concrete, sand, metal and
## bodies), shotgun blasts, a grenade barrage and all of it at once. For each: draw calls and
## primitives (the renderer's own count, the same on a phone), the particles alive, the sound
## voices playing, and the CPU time of the effects' own frame work.
##   xvfb-run -a godot --path . --resolution 1280x720 --rendering-driver opengl3 --script res://tools/fx_cost_probe.gd -- <out_dir> [nosound]
## With --write-movie the sound is mixed on the main thread, frame by frame, so a run with sound
## and one without ("nosound") show what the mixing costs:
##   ... --write-movie /tmp/m.avi --fixed-fps 60 --script res://tools/fx_cost_probe.gd -- <out_dir> [nosound]
## Writes <out_dir>/fx_cost[_nosound].json and fight.png (the firefight's busiest frame).
## FX_TRACE=<scene> prints that scene's frames one by one (a hitch shows as one long frame).

const SHOOTERS := [Vector3(-8, 0, -14), Vector3(-3, 0, -18), Vector3(4, 0, -16), Vector3(9, 0, -12)]
const TARGETS := [[Vector3(-6, 0.5, -3), 2], [Vector3(-2, 0.8, -4), 1], [Vector3(3, 0.4, -3.5), 4], [Vector3(6, 1.0, -5), 3]]
const ROUNDS_A_SECOND := 10.0
const SCENE_TIME := 3.0

var _fx: RangeFx
var _cam: Camera3D
var _out := ""
var _sound := true
var _rng := RandomNumberGenerator.new()
var _wall_us: Array = []
var _last_us := 0
## Each 3D voice's last frame: [stream, position, playing]; and how long each sound was heard
## before a sound from somewhere else took its voice ("cut"), by kind (explosion, shot, impact).
var _seen := {}
var _cuts := {}
var _heard := {}


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _build_world() -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a9b4bd")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("cfd3d6")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	world.add_child(sun)
	# The ground and four walls, each its own surface (what an impact looks and sounds like).
	var specs := [[Vector3(60, 0.2, 60), Vector3(0, -0.1, -10), Color("b59f7c"), RangeFx.Surface.SAND],
		[Vector3(4, 3, 0.4), Vector3(-6, 1.5, -2.8), Color("c9c2b4"), RangeFx.Surface.CONCRETE],
		[Vector3(4, 3, 0.4), Vector3(-2, 1.5, -3.8), Color("c9c2b4"), RangeFx.Surface.CONCRETE],
		[Vector3(4, 3, 0.4), Vector3(3, 1.5, -3.3), Color("6f767c"), RangeFx.Surface.METAL],
		[Vector3(4, 3, 0.4), Vector3(6, 1.5, -4.8), Color("b59f7c"), RangeFx.Surface.SAND]]
	for spec in specs:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[0]
		shape.shape = box
		body.add_child(shape)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[0]
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[2]
		mi.material_override = mat
		body.add_child(mi)
		body.position = spec[1]
		body.set_meta("surface", spec[3])
		world.add_child(body)
	return world


## The particles that can be alive now: every emitting CPU particle system's amount (an upper
## bound: the oldest of a one-shot burst may already be gone).
func _particles() -> Vector2i:
	var systems := 0
	var amount := 0
	for p in _fx.find_children("*", "CPUParticles3D", true, false):
		var cp := p as CPUParticles3D
		if cp.emitting and cp.visible:
			systems += 1
			amount += cp.amount
	return Vector2i(systems, amount)


func _voices() -> Vector2i:
	var three := 0
	var flat := 0
	for v in _fx.find_children("*", "AudioStreamPlayer3D", true, false):
		if (v as AudioStreamPlayer3D).playing:
			three += 1
	for v in _fx.find_children("*", "AudioStreamPlayer", true, false):
		if (v as AudioStreamPlayer).playing:
			flat += 1
	return Vector2i(three, flat)


static func sound_class(path: String) -> String:
	var n := path.get_file().get_basename()
	if n.begins_with("explosion"):
		return "explosion"
	if n.begins_with("impact") or n.begins_with("ricochet"):
		return "impact"
	if n.ends_with("_close") or n.ends_with("_far"):
		return "shot"
	return "other"


## Which voices were taken from a sound still playing this frame, and how far into it.
func _watch_cuts() -> void:
	for v in _fx.find_children("*", "AudioStreamPlayer3D", true, false):
		var p := v as AudioStreamPlayer3D
		var was: Array = _seen.get(p, [null, 0.0, false, Vector3.INF])
		var pos := p.get_playback_position() if p.playing else 0.0
		if was[2] and p.stream != null and (p.stream != was[0] or pos < was[1]):
			var length: float = (was[0] as AudioStream).get_length() / maxf(p.pitch_scale, 0.01) if was[0] else 0.0
			var k := sound_class((was[0] as AudioStream).resource_path if was[0] else "")
			# (A shooter's next shot over the last one's tail is how a burst sounds: not counted.)
			if length - was[1] > 0.1 and p.global_position.distance_to(was[3]) > 1.0:
				_cuts[k] = _cuts.get(k, 0) + 1
				(_heard.get_or_add(k, []) as Array).append(was[1] / maxf(length, 0.01))
		_seen[p] = [p.stream, pos, p.playing, p.global_position]


func _shoot(from: Vector3, target: Vector3, surface: int, kind := "rifle", pellet := 0) -> void:
	var end := target + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(-0.3, 0.6), 0.0)
	_fx.shot(from + Vector3(0, 1.4, 0), end, surface as RangeFx.Surface, Vector3.BACK, int(from.x * 10.0), pellet)
	if pellet == 0 and _sound:
		_fx.gunshot(kind, from + Vector3(0, 1.4, 0), false)


## One scene for SCENE_TIME seconds at 60 frames a second, `each` called every frame with the frame's
## number; what it cost, at its most and on average.
func _measure(label: String, each: Callable, png := "") -> Dictionary:
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var frames := int(SCENE_TIME * 60.0)
	var peak := {"draw_calls": 0, "primitives": 0, "particle_systems": 0, "particles": 0, "voices_3d": 0, "voices_2d": 0}
	var sums := {"process_ms": 0.0, "render_cpu_ms": 0.0, "fx_ms": 0.0, "frame_wall_ms": 0.0}
	var worst := {"process_ms": 0.0, "render_cpu_ms": 0.0, "fx_ms": 0.0, "frame_wall_ms": 0.0}
	var busiest := -1
	_last_us = Time.get_ticks_usec()
	for f in frames:
		var t0 := Time.get_ticks_usec()
		each.call(f)
		var t_each := (Time.get_ticks_usec() - t0) / 1000.0
		await process_frame
		var now := Time.get_ticks_usec()
		var wall := (now - _last_us) / 1000.0
		_last_us = now
		var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		_watch_cuts()
		var pa := _particles()
		var vo := _voices()
		if dc > peak["draw_calls"]:
			busiest = f
		peak["draw_calls"] = maxi(peak["draw_calls"], dc)
		peak["primitives"] = maxi(peak["primitives"], pr)
		peak["particle_systems"] = maxi(peak["particle_systems"], pa.x)
		peak["particles"] = maxi(peak["particles"], pa.y)
		peak["voices_3d"] = maxi(peak["voices_3d"], vo.x)
		peak["voices_2d"] = maxi(peak["voices_2d"], vo.y)
		# The effects' own work this frame: what `each` started (impacts, sounds, bursts) and the
		# effects node's process (its tracers, flashes, pools), as Godot timed it.
		var proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var rcpu := RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		if OS.has_environment("FX_TRACE") and label == OS.get_environment("FX_TRACE"):
			print("    f%03d wall %.2f particles %d systems %d" % [f, wall, pa.y, pa.x])
		var vals := {"process_ms": proc, "render_cpu_ms": rcpu, "fx_ms": t_each, "frame_wall_ms": wall}
		for k in vals:
			sums[k] += vals[k]
			worst[k] = maxf(worst[k], vals[k])
		if png != "" and f == 40:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(_out.path_join(png))
	var avg := {}
	for k in sums:
		avg[k] = snappedf(sums[k] / frames, 0.01)
		worst[k] = snappedf(worst[k], 0.01)
	# Let everything die out before the next scene.
	await _frames(int(4.0 * 60.0))
	print("  %-10s peak %3d draw calls %7d prims  %2d systems %4d particles  voices 3d %2d 2d %2d | avg fx %.2f ms, process %.2f, render cpu %.2f, frame %.2f" % [
		label, peak["draw_calls"], peak["primitives"], peak["particle_systems"], peak["particles"], peak["voices_3d"], peak["voices_2d"],
		avg["fx_ms"], avg["process_ms"], avg["render_cpu_ms"], avg["frame_wall_ms"]])
	return {"peak": peak, "avg": avg, "worst": worst}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0]
	_sound = not args.has("nosound")
	DirAccess.make_dir_recursive_absolute(_out)
	_rng.seed = 1214
	seed(1214)
	_build_world()
	_cam = Camera3D.new()
	_cam.fov = 75
	_cam.position = Vector3(0, 1.6, 0)
	root.get_child(-1).add_child(_cam)
	_cam.current = true
	_cam.look_at(Vector3(0, 1.0, -12))
	AudioSetup.ensure()
	_fx = load("res://scenes/range/range_fx.gd").new()
	root.get_child(-1).add_child(_fx)
	await _frames(3)
	_fx.warm_up(_cam)
	await _frames(120)
	var every := int(60.0 / ROUNDS_A_SECOND)
	var fight := func(f: int) -> void:
		if f % every == 0 and f < 120:
			for i in SHOOTERS.size():
				_shoot(SHOOTERS[i], TARGETS[i][0], TARGETS[i][1])
	var shotgun := func(f: int) -> void:
		if f % 40 == 0 and f < 120:
			var from: Vector3 = SHOOTERS[f / 40 % SHOOTERS.size()]
			for pellet in 8:
				_shoot(from, TARGETS[pellet % 4][0], TARGETS[pellet % 4][1], "shotgun", pellet)
	var grenades := func(f: int) -> void:
		if f % 20 == 0 and f < 60:
			_fx.explosion(Vector3(-4 + f / 5.0, 0, -8 - f / 10.0))
	var everything := func(f: int) -> void:
		fight.call(f)
		shotgun.call(f)
		grenades.call(f)
	var result := {"renderer": RenderingServer.get_current_rendering_method(), "sound": _sound,
		"movie": OS.get_cmdline_args().has("--write-movie"), "scene_seconds": SCENE_TIME}
	print("fx cost probe (%s, sound %s):" % [result["renderer"], "on" if _sound else "off"])
	result["rest"] = await _measure("rest", func(_f: int) -> void: pass)
	result["firefight"] = await _measure("firefight", fight, "fight.png" if _sound else "")
	result["shotgun"] = await _measure("shotgun", shotgun)
	result["grenades"] = await _measure("grenades", grenades)
	result["everything"] = await _measure("everything", everything)
	result["sounds_played"] = _fx.played
	# How much of each kind was heard before its voice was taken (1: all of it).
	var cut := {}
	for k in _heard:
		var a: Array = _heard[k]
		a.sort()
		cut[k] = {"cut": _cuts[k], "median_share_heard": snappedf(a[a.size() / 2], 0.01)}
	result["cut_short"] = cut
	print("  sounds cut short (count, median share heard): %s" % cut)
	var f := FileAccess.open(_out.path_join("fx_cost%s.json" % ("" if _sound else "_nosound")), FileAccess.WRITE)
	f.store_string(JSON.stringify(result, " "))
	f.close()
	quit()
