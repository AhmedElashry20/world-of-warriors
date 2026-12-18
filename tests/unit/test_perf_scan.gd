extends TestCase
## The on-device performance scan (PerfScan, a tap on the performance box in a match): each step
## turns one part off and puts it back after; the report reads each part against everything on.


func _fake_match() -> Node3D:
	var src := GDScript.new()
	src.source_code = "extends Node3D\nvar map: Node3D\nvar _sun: DirectionalLight3D\nvar _crowd: Node3D\nfunc ping_ms() -> int:\n\treturn 0\n"
	src.reload()
	var m: Node3D = src.new()
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	m.add_child(sun)
	m.set("_sun", sun)
	var map := Node3D.new()
	var far := MeshInstance3D.new()
	far.set_meta("sky", true)
	map.add_child(far)
	map.add_child(MeshInstance3D.new())
	m.add_child(map)
	m.set("map", map)
	var crowd := Node3D.new()
	m.add_child(crowd)
	m.set("_crowd", crowd)
	m.add_child(CanvasLayer.new())
	return m


func test_every_step_turns_its_part_off_and_puts_it_back() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var m := _fake_match()
	tree.root.add_child(m)
	var scan := PerfScan.new()
	m.add_child(scan)
	scan._match = m
	scan.viewport = tree.root
	var sun := m.get("_sun") as DirectionalLight3D
	var map := m.get("map") as Node3D
	var crowd := m.get("_crowd") as Node3D
	var layer: CanvasLayer = m.find_children("*", "CanvasLayer", false, false)[0]
	var scale := tree.root.scaling_3d_scale
	var off := {
		"no_shadows": func() -> bool: return not sun.shadow_enabled,
		"no_far_city": func() -> bool: return not (map.get_child(0) as Node3D).visible and (map.get_child(1) as Node3D).visible,
		"no_soldiers": func() -> bool: return GameState.cli.has("others-hidden") and not crowd.visible,
		"half_res": func() -> bool: return is_equal_approx(tree.root.scaling_3d_scale, scale * 0.5),
		"no_hud": func() -> bool: return not layer.visible,
	}
	for step: String in off:
		check(step in PerfScan.STEPS, "%s is a step" % step)
		scan._turn_off(step)
		check((off[step] as Callable).call(), "%s turns its part off" % step)
		scan._put_back()
	check(sun.shadow_enabled and (map.get_child(0) as Node3D).visible and crowd.visible and layer.visible, "all back on")
	check(not GameState.cli.has("others-hidden"), "the soldiers shown again")
	check(is_equal_approx(tree.root.scaling_3d_scale, scale), "the resolution as it was")
	# The world's steps: fewer a second while that step is measured on a match hosted here alone,
	# as often as before after it.
	check("world_20" in PerfScan.STEPS, "world_20 is a step")
	check(PerfScan.hosted_alone(null, PackedInt32Array()) and PerfScan.hosted_alone(OfflineMultiplayerPeer.new(), PackedInt32Array()),
		"no network at all: hosted alone")
	var joined := ENetMultiplayerPeer.new()
	check(not PerfScan.hosted_alone(joined, PackedInt32Array([2])), "a peer not hosting with someone joined: not alone")
	check(not PerfScan.may_change_world_rate(null), "no match: nothing to change")
	var ticks := Engine.physics_ticks_per_second
	scan._world_rate(PerfScan.WORLD_TRY)
	check_eq(Engine.physics_ticks_per_second, PerfScan.WORLD_TRY, "the step's rate set")
	scan._world_rate(ticks)
	check_eq(Engine.physics_ticks_per_second, ticks, "and put back")
	m.free()


func test_report_reads_each_part_against_everything_on() -> void:
	var rows := [
		{"step": "all", "fps": 10.0, "ms": 100.0, "worst": 140.0, "dc": 730},
		{"step": "no_soldiers", "fps": 20.0, "ms": 50.0, "worst": 70.0, "dc": 330},
	]
	var lines := PerfScan.report(rows)
	check(lines.size() == 2, "a line for everything on and one for the step")
	check(lines[0].contains("10") and lines[0].contains("730"), "everything on: its frame rate and draw calls (%s)" % lines[0])
	check(lines[1].contains("20") and lines[1].contains("50.0") and lines[1].contains("400"), "the step: its frame rate, the time and calls it saves (%s)" % lines[1])
	check(PerfScan.report([]).is_empty(), "nothing measured, nothing said")
	check(PerfScan.STEPS[0] == "all", "everything on measured first")
	check(PerfScan.STEPS[-1] == "all_again", "and again last")
	rows.append({"step": "all_again", "fps": 12.5, "ms": 80.0, "worst": 120.0, "dc": 730})
	lines = PerfScan.report(rows)
	check(lines.size() == 3 and lines[1].contains("40.0"), "the step read against the mean of both (%s)" % lines[1])
	check(lines[2].contains("80.0") and lines[2].contains("-20.0"), "the scene's drift shown (%s)" % lines[2])



func test_setup_line_names_the_tier_and_resolution() -> void:
	var line := PerfScan.setup_line(0, 0.75, Vector2i(1640, 720), 312000)
	check(line.contains("75") and line.contains("1640") and line.contains("312"), "scale, screen and triangles (%s)" % line)
	check(line.contains(TranslationServer.translate(Quality.NAMES[0])), "the tier by its name (%s)" % line)


func test_bench_line_shows_the_processor_test() -> void:
	var line := PerfScan.bench_line(5200)
	check(line.contains("5.2") and line.contains("%.1f" % (Quality.CPU_SLOW_USEC / 1000.0)), "the test's time and the Low line: " + line)


func test_cpu_lines_split_the_processor_time() -> void:
	var cpu := {"process": 9.5, "step": 15.0, "steps": 7.6, "draw_cpu": 6.0, "draw_gpu": 3.0, "anim": 2.0, "rig": 1.5,
		"slide": 4.0, "server": 98.0, "parts": {"bots": 60.0, "players": 20.0, "townsfolk": 5.0, "snapshots": 1.0},
		"scripts": {"city": 1.2, "hud": 3.4}}
	var lines := PerfScan.cpu_lines(cpu)
	check(lines.size() == 3, "the split, the match's tick and the scripts")
	check(lines[0].contains("114.0") and lines[0].contains("7.6") and lines[0].contains("15.0"), "physics in all, steps a frame and each (%s)" % lines[0])
	check(lines[1].contains("98.0") and lines[1].contains("bots 60.0") and not lines[1].contains("snapshots"), "the dearest three parts of the tick (%s)" % lines[1])
	check(lines[0].contains("4.6") and lines[0].contains("6.0"), "the game's scripts summed, and drawing (%s)" % lines[0])
	cpu["process"] = 28.9
	check(PerfScan.cpu_lines(cpu)[0].contains("18.3"), "what scripts and drawing leave is shown as the wait (%s)" % PerfScan.cpu_lines(cpu)[0])
	cpu["process"] = 9.5
	check(lines[2].find("hud 3.4") < lines[2].find("city 1.2"), "the dearest script first (%s)" % lines[2])
	check(PerfScan.cpu_lines({}).is_empty(), "nothing measured, nothing said")
	cpu["draw_gpu"] = 7788625255901.9
	check(not PerfScan.cpu_lines(cpu)[0].contains("7788"), "a phone without GPU timers shows a dash, not garbage")
	check(PerfScan.gpu_text(-1.0) == "—" and PerfScan.gpu_text(3.0) == "3.0", "the chip's time or a dash")


## A bot standing still on the ground skips move_and_slide, but not every STILL_CHECK-th step, and
## never a player, a jump, a slide or one in the air.
func test_still_bot_skips_its_slide() -> void:
	check(NetPlayer.may_skip_slide(true, true, Vector3.ZERO, false, 3), "a still bot skips")
	check(not NetPlayer.may_skip_slide(true, true, Vector3.ZERO, false, NetPlayer.STILL_CHECK), "but slides every STILL_CHECK steps")
	check(not NetPlayer.may_skip_slide(false, true, Vector3.ZERO, false, 3), "a player never skips")
	check(not NetPlayer.may_skip_slide(true, false, Vector3.ZERO, false, 3), "nor a bot in the air")
	check(not NetPlayer.may_skip_slide(true, true, Vector3(0, 4.5, 0), false, 3), "nor one jumping")
	check(not NetPlayer.may_skip_slide(true, true, Vector3(1, 0, 0), false, 3), "nor one walking")
	check(not NetPlayer.may_skip_slide(true, true, Vector3.ZERO, true, 3), "nor one sliding")


## The pace line: how fast the game ran against the clock, never above real time.
func test_pace_line_says_how_fast_the_game_ran() -> void:
	var slow := PerfScan.pace_line(0.62, 2)
	check(slow.contains("62") and slow.contains("2"), "62%% of real time, 2 steps caught up a frame (%s)" % slow)
	check(PerfScan.pace_line(1.3, 4).contains("100"), "never faster than real time")
