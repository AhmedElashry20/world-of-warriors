extends Node
## What a client's frame is spent on, by turning groups of nodes' _process off one at a time
## (5 s each) and measuring the frame time (TIME_PROCESS, ms) with and without:
##   godot --path . -- --wow-join=127.0.0.1 --wow-port=<p> --wow-frame-split=1


func _ready() -> void:
	_run.call_deferred()


func _measure(seconds: float) -> float:
	var sum := 0.0
	var n := 0
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		n += 1
	return sum / maxf(n, 1)


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(40.0).timeout
	var groups := {
		"players": func() -> Array: return r.players.values().filter(func(p: Node) -> bool: return p != r.local_player),
		"own player": func() -> Array: return [r.local_player],
		"range": func() -> Array: return [r],
		"map": func() -> Array: return [r.map] if r.map else [],
		"townsfolk": func() -> Array: return [r.townsfolk] if r.townsfolk else [],
		"hud": func() -> Array: return get_tree().root.find_children("*", "CanvasLayer", true, false),
	}
	var base := await _measure(3.0)
	print("SPLIT %d players: _process %.1f ms a frame" % [r.players.size(), base])
	groups["animation"] = func() -> Array: return []
	for name: String in groups:
		var diffs := 0.0
		var count := 0
		for rep in 4:
			var on_ms := await _measure(2.0)
			var undo := _switch_off(name, groups[name])
			var off_ms := await _measure(2.0)
			undo.call()
			diffs += on_ms - off_ms
			count += 1
		print("SPLIT   %-10s %.1f ms" % [name, diffs / count])
	get_tree().quit()


## Turns a group off; returns what turns it back on.
func _switch_off(name: String, pick: Callable) -> Callable:
	if name == "animation":
		var mixers: Array = get_tree().root.find_children("*", "AnimationMixer", true, false).filter(func(m: AnimationMixer) -> bool: return m.active)
		for m: AnimationMixer in mixers:
			m.active = false
		return func() -> void:
			for m: AnimationMixer in mixers:
				if is_instance_valid(m):
					m.active = true
	var off: Array = []
	for n: Node in pick.call():
		for x: Node in [n] + n.find_children("*", "", true, false):
			if x.is_processing():
				x.set_process(false)
				off.append(x)
	return func() -> void:
		for x: Node in off:
			if is_instance_valid(x):
				x.set_process(true)
