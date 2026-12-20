class_name PerfScan
extends Node
## The performance scan, on the player's own device: in a match, a tap on the performance box
## (HudPerf) runs it. Each step turns one part of the frame off for a few seconds (the sun's
## shadows, the city beyond the near streets, the other soldiers, half the 3D resolution, the
## screen's buttons and panels) and measures the frame rate, the frame's time, the slowest frame,
## and the draw calls against everything on. What a part costs on that
## phone is then read off, not guessed: the owner's phone drew 730 calls at 10 fps (Dec 14) where
## the cloud's measures gave about 400. Half the resolution faster means the graphics chip is the
## limit; the soldiers or the far city faster with the resolution not, the processor and the calls.
## Everything is put back after each step. The results are kept in user://perf_scan.txt too.

const SETTLE := 1.0
const MEASURE := 3.0
## "all_again": everything on once more at the end, so a scene that grew lighter or heavier while
## the steps ran (the plane flying on, a fight ending) is seen and not read as a part's cost: the
## owner's v28 in the plane, Dec 17, had "far city off" and "soldiers off" slower than all on.
## The parts are read against the mean of both.
const STEPS := ["all", "no_shadows", "no_far_city", "no_soldiers", "half_res", "no_hud", "world_20", "all_again"]
## The world's steps a second tried in "world_20" (from the phone host's 30): on the owner's v28
## the steps were most of a 66 ms frame (2 of 26 ms each), so how much fewer of them buy is
## measured on the phone itself before the game steps that slowly. Only on a match this machine
## hosts alone (a client joined keeps the rate it was welcomed at).
const WORLD_TRY := 20
const FILE := "user://perf_scan.txt"

signal finished(lines: PackedStringArray)

var results: Array = []
var _match: Node
var _step := -1
var _t := 0.0
var _deltas := PackedFloat32Array()
var _dc := 0
var _n := 0
var _undo: Array[Callable] = []
## The viewport whose resolution is halved (the match's own; set by start).
var viewport: Viewport
## Whether a scan is measuring now (DynRes leaves the resolution alone meanwhile).
static var busy := false


func _exit_tree() -> void:
	if running():
		busy = false


func running() -> bool:
	return _step >= 0


## Which step is measured now (1-based) and how many there are, for the box to show.
func progress() -> Vector2i:
	return Vector2i(_step + 1, STEPS.size())


func start(match_scene: Node) -> void:
	if running():
		return
	_match = match_scene
	if viewport == null:
		viewport = match_scene.get_viewport()
	results.clear()
	_cpu = {}
	_game_t = 0.0
	_pace = 1.0
	_step = -1
	busy = true
	_next()


## Where the processor's time goes while everything is on (the first step): the scripts' own
## frame work, the physics steps (and how many a frame: at a slow frame the engine runs up to 8
## of them to catch up, each as dear as the last), the match's own tick inside them (bots,
## players, circle) by part, the drawing's own work on the processor and on the graphics chip, and
## the dearest scripts. The owner's phone, Dec 15: everything drawn off saved under a millisecond
## of a 133 ms frame, so the time is here.
var _cpu := {}
func _cpu_begin() -> void:
	var vp := viewport.get_viewport_rid() if viewport else get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	_cpu = {"rid": vp, "frames": 0, "process": 0.0, "physics": 0.0, "draw_cpu": 0.0, "draw_gpu": 0.0,
		"steps0": Engine.get_physics_frames(), "server0": int(_match.get("server_tick_usec")) if _match.get("server_tick_usec") != null else 0,
		"cost0": (_match.get("cost") as Dictionary).duplicate() if _match.get("cost") is Dictionary else {},
		"anim0": SoldierModel.anim_usec, "rig0": RigCopy.spent_usec, "slide0": NetPlayer.slide_usec}
	FrameCost.usec.clear()
	FrameCost.calls.clear()
	FrameCost.on = true


func _cpu_sample() -> void:
	if _cpu.is_empty():
		return
	_cpu["frames"] = int(_cpu["frames"]) + 1
	_cpu["process"] = float(_cpu["process"]) + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_cpu["physics"] = float(_cpu["physics"]) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_cpu["draw_cpu"] = float(_cpu["draw_cpu"]) + RenderingServer.viewport_get_measured_render_time_cpu(_cpu["rid"]) + RenderingServer.get_frame_setup_time_cpu()
	# The chip's own time comes from timer queries, which many phones' GL drivers lack: there it is
	# garbage (the owner's v28, Dec 17: "7788625255901.9 ms"), so only sane frames count.
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(_cpu["rid"])
	if gpu > 0.0 and gpu < 1000.0:
		_cpu["draw_gpu"] = float(_cpu["draw_gpu"]) + gpu
		_cpu["gpu_frames"] = int(_cpu.get("gpu_frames", 0)) + 1


func _cpu_end() -> void:
	if _cpu.is_empty():
		return
	var n := maxf(float(_cpu["frames"]), 1.0)
	var steps := maxi(Engine.get_physics_frames() - int(_cpu["steps0"]), 0)
	var out := {"process": float(_cpu["process"]) / n, "step": float(_cpu["physics"]) / n,
		"steps": steps / n, "draw_cpu": float(_cpu["draw_cpu"]) / n, "draw_gpu": float(_cpu["draw_gpu"]) / int(_cpu["gpu_frames"]) if int(_cpu.get("gpu_frames", 0)) > n / 2.0 else -1.0,
		"anim": (SoldierModel.anim_usec - int(_cpu["anim0"])) / 1000.0 / n,
		"rig": (RigCopy.spent_usec - int(_cpu["rig0"])) / 1000.0 / n,
		"slide": (NetPlayer.slide_usec - int(_cpu["slide0"])) / 1000.0 / n}
	out["server"] = ((int(_match.get("server_tick_usec")) if _match.get("server_tick_usec") != null else 0) - int(_cpu["server0"])) / 1000.0 / n
	# (The match's own tick by part, ms a frame, the dearest three.)
	var parts := {}
	var now: Dictionary = _match.get("cost") if _match.get("cost") is Dictionary else {}
	var was: Dictionary = _cpu["cost0"]
	for k: String in now:
		if k == "ticks" or k.begins_with("client: largest"):
			continue
		var d := (int(now[k]) - int(was.get(k, 0))) / 1000.0 / n
		if d > 0.05:
			parts[k] = d
	out["parts"] = parts
	var scripts := {}
	for k: String in FrameCost.usec:
		scripts[k] = float(FrameCost.usec[k]) / 1000.0 / n
	out["scripts"] = scripts
	FrameCost.on = false
	FrameCost.usec.clear()
	FrameCost.calls.clear()
	RenderingServer.viewport_set_measure_render_time(_cpu["rid"], false)
	_cpu = out


## The processor's lines under the scan (cpu: what _cpu_end measured): its split, then the dearest
## parts of the match's tick and of the scripts, three of each.
static func cpu_lines(cpu: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if not cpu.has("steps"):
		return out
	# The engine's process time holds the scripts, the drawing and the wait on the graphics chip (the
	# owner's v28 in the plane, Dec 17: 28.9 ms process, ~3 ms of scripts, 10 ms drawing), so it is
	# split, and what is left is named as the wait rather than called scripts.
	var mine := script_sum(cpu.get("scripts", {}))
	var rest := maxf(float(cpu["process"]) - mine - float(cpu["draw_cpu"]), 0.0)
	out.append(TranslationServer.translate("perf.scan.cpu") % [float(cpu["process"]), mine, float(cpu["draw_cpu"]),
		gpu_text(float(cpu.get("draw_gpu", -1.0))), rest, float(cpu["steps"]) * float(cpu["step"]),
		float(cpu["steps"]), float(cpu["step"])])
	out.append(TranslationServer.translate("perf.scan.cpu_match") % [float(cpu["server"]), _top(cpu.get("parts", {}), 3),
		float(cpu["slide"]), float(cpu["anim"]) + float(cpu["rig"])])
	out.append(TranslationServer.translate("perf.scan.cpu_scripts") % _top(cpu.get("scripts", {}), 4))
	return out


## The game's own scripts, ms a frame, all together.
static func script_sum(ms: Dictionary) -> float:
	var total := 0.0
	for k in ms:
		total += float(ms[k])
	return total


## The graphics chip's time, or a dash where the phone can't time it.
static func gpu_text(ms: float) -> String:
	return "%.1f" % ms if ms >= 0.0 and ms < 1000.0 else "—"


static func _top(ms: Dictionary, count: int) -> String:
	var keys := ms.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(ms[a]) > float(ms[b]))
	var out := PackedStringArray()
	for k: String in keys.slice(0, count):
		out.append("%s %.1f" % [k, float(ms[k])])
	return "، ".join(out) if not out.is_empty() else "-"


## The wall clock at the last frame: a frame is timed by it, not by the engine's delta, which is
## cut to the physics steps it may catch up a frame (Quality.catch_up: 2 of 30 a second on a slow
## phone, so a frame slower than 66 ms read as 66, 15 fps, the game itself slowed instead).
var _wall_us := 0
## The game's own time over the first step's frames (the engine's deltas): beside their wall time,
## how fast the game itself ran.
var _game_t := 0.0


func _process(dt: float) -> void:
	if _step < 0:
		_wall_us = 0
		return
	var now := Time.get_ticks_usec()
	var wall := (now - _wall_us) / 1000000.0 if _wall_us > 0 else dt
	_wall_us = now
	_t += wall
	if _t < SETTLE:
		return
	_deltas.append(wall)
	if _step == 0:
		_game_t += dt
	_dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_n += 1
	if _step == 0:
		_cpu_sample()
	if _step == 0 and _cpu.is_empty():
		_cpu_begin()
	if _t < SETTLE + MEASURE:
		return
	if _step == 0:
		_cpu_end()
		var wall_sum := 0.0
		for d in _deltas:
			wall_sum += d
		_pace = _game_t / wall_sum if wall_sum > 0.0 else 1.0
	var s := HudPerf.summarise(_deltas)
	results.append({"step": STEPS[_step], "fps": s["fps"], "ms": s["ms"], "worst": s["worst"],
		"dc": int(float(_dc) / maxf(float(_n), 1.0))})
	_put_back()
	_next()


func _next() -> void:
	_step += 1
	_t = 0.0
	_deltas.clear()
	_dc = 0
	_n = 0
	if _step >= STEPS.size() or not is_instance_valid(_match):
		_step = -1
		busy = false
		var lines := report(results)
		if not lines.is_empty():
			var vp: Viewport = viewport if viewport else get_viewport()
			lines.append(setup_line(Settings.graphics, vp.scaling_3d_scale if vp else 1.0,
				Vector2i(vp.get_visible_rect().size) if vp else Vector2i.ZERO,
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)))
			lines.append(pace_line(_pace, Engine.max_physics_steps_per_frame))
			lines.append_array(cpu_lines(_cpu))
			if Settings.cpu_test_usec <= 0:
				Settings.cpu_test_usec = Quality.cpu_test()
			lines.append(bench_line(Settings.cpu_test_usec))
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		if f:
			f.store_string("\n".join(lines) + "\n")
		print("[perf scan] " + " | ".join(lines))
		finished.emit(lines)
		return
	_turn_off(String(STEPS[_step]))


func _turn_off(step: String) -> void:
	_undo.clear()
	match step:
		"no_shadows":
			var sun := _match.get("_sun") as DirectionalLight3D
			if sun and sun.shadow_enabled:
				sun.shadow_enabled = false
				_undo.append(_restore.bind(sun, "shadow_enabled", true))
		"no_far_city":
			var map := _match.get("map") as Node
			if map:
				for n in map.get_children():
					if n.has_meta("sky") and (n as Node3D).visible:
						(n as Node3D).visible = false
						_undo.append(_restore.bind(n, "visible", true))
		"no_soldiers":
			if not GameState.cli.has("others-hidden"):
				GameState.cli["others-hidden"] = true
				_undo.append(_show_others)
			var crowd := _match.get("_crowd") as Node3D
			if crowd and crowd.visible:
				crowd.visible = false
				_undo.append(_restore.bind(crowd, "visible", true))
		"half_res":
			var vp := viewport
			if vp == null:
				return
			var was := vp.scaling_3d_scale
			vp.scaling_3d_scale = was * 0.5
			_undo.append(_restore.bind(vp, "scaling_3d_scale", was))
		"world_20":
			var was := Engine.physics_ticks_per_second
			if may_change_world_rate(_match) and was > WORLD_TRY:
				Engine.physics_ticks_per_second = WORLD_TRY
				_undo.append(_world_rate.bind(was))
		"no_hud":
			for c in _match.get_children():
				if c is CanvasLayer and (c as CanvasLayer).visible:
					(c as CanvasLayer).visible = false
					_undo.append(_restore.bind(c, "visible", true))


## The match is hosted here with nobody else joined (no client to fall out of step with it).
static func may_change_world_rate(match_scene: Node) -> bool:
	if match_scene == null or not match_scene.is_inside_tree():
		return false
	var mp := match_scene.multiplayer
	return mp != null and hosted_alone(mp.multiplayer_peer, mp.get_peers())


## No peer, or one that hosts here with nobody joined.
static func hosted_alone(peer: MultiplayerPeer, peers: PackedInt32Array) -> bool:
	if peer == null or peer is OfflineMultiplayerPeer:
		return true
	return peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and peer.get_unique_id() == 1 and peers.is_empty()


func _world_rate(ticks: int) -> void:
	Engine.physics_ticks_per_second = ticks


func _restore(o: Object, property: String, value: Variant) -> void:
	if is_instance_valid(o):
		o.set(property, value)


func _show_others() -> void:
	GameState.cli.erase("others-hidden")


func _put_back() -> void:
	for f: Callable in _undo:
		f.call()
	_undo.clear()


## The scan's lines: everything on first, then each step against it (its frame rate, how many
## milliseconds of the frame the part cost, its draw calls).
static func report(rows: Array) -> PackedStringArray:
	var out := PackedStringArray()
	if rows.is_empty():
		return out
	var base: Dictionary = rows[0]
	out.append(TranslationServer.translate("perf.scan.all") % [roundi(base["fps"]), base["ms"], roundi(base["worst"]), int(base["dc"])])
	var last: Dictionary = rows[-1]
	var again := rows.size() > 1 and String(last["step"]) == "all_again"
	var base_ms := (float(base["ms"]) + float(last["ms"])) * 0.5 if again else float(base["ms"])
	for i in range(1, rows.size()):
		var r: Dictionary = rows[i]
		if String(r["step"]) == "all_again":
			out.append(TranslationServer.translate("perf.scan.all_again") % [roundi(r["fps"]), float(r["ms"]), float(r["ms"]) - float(base["ms"])])
			continue
		out.append(TranslationServer.translate("perf.scan.row") % [TranslationServer.translate("perf.scan." + String(r["step"])),
			roundi(r["fps"]), base_ms - float(r["ms"]), int(base["dc"]) - int(r["dc"])])
	return out


## The line under the results that says what they were measured at: the graphics tier, the 3D
## resolution scale, the screen's size and the triangles of the last frame (a picture from the
## owner's phone then tells which tier it ran and how much was drawn).
## The processor test's time (Quality.cpu_test) beside the measuring machine's and the line past
## which a phone starts on Low.
static func bench_line(usec: int) -> String:
	return TranslationServer.translate("perf.scan.bench") % [usec / 1000.0, Quality.CPU_SLOW_USEC / 1000.0]


## How fast the game ran against the clock while everything was on (1: in real time; below, a frame
## took longer than the physics steps it may catch up and the game slowed down).
var _pace := 1.0
static func pace_line(pace: float, catch_up: int) -> String:
	return TranslationServer.translate("perf.scan.pace") % [roundi(clampf(pace, 0.0, 1.0) * 100.0), catch_up]


static func setup_line(tier: int, scale: float, screen: Vector2i, primitives: int) -> String:
	return TranslationServer.translate("perf.scan.setup") % [TranslationServer.translate(Quality.NAMES[clampi(tier, 0, Quality.NAMES.size() - 1)]),
		roundi(scale * 100.0), screen.x, screen.y, primitives / 1000]
