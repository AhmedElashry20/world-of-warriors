extends TestCase
## The radios by the doors (Radios): where they hang, what breaks them.


func _wall(x: float, long := 8.0, kind := "house", door := true) -> Dictionary:
	return {"at": Vector2(x, 0.0), "dir": Vector2(1, 0), "out": Vector2(0, 1), "len": long, "height": 6.0, "door": door, "house": int(x), "kind": kind}


func test_by_doors_and_apart() -> void:
	var faces: Array = [_wall(0.0), _wall(30.0), _wall(70.0), _wall(-80.0, 5.0), _wall(-90.0, 9.0, "entered"), _wall(140.0, 9.0, "house", false), _wall(150.0)]
	var area := Rect2(-200, -50, 400, 100)
	var r := Radios.choose(faces, area, func(_at: Vector2, _out: Vector2) -> bool: return true)
	check_eq(r.places.size(), 3, "a set each %d m at the nearest, on doors' walls with room" % int(Radios.APART))
	check(r.places.all(func(p: Array) -> bool: return absf((p[0] as Vector3).y - Radios.HIGH) < 0.01 and (p[0] as Vector3).z > 0.1), "on the shelf, out of the wall")
	check(r.places[0][2] != r.places[1][2], "two stations")
	check(Radios.choose(faces, area, func(_at: Vector2, _out: Vector2) -> bool: return false).places.is_empty(), "none where none can hang")


func test_a_round_breaks_one() -> void:
	var r := Radios.new()
	r.add(Vector3(0, 1.5, 0), Vector2(0, 1))
	r.add(Vector3(10, 1.5, 0), Vector2(0, 1))
	check_eq(r.hit(Vector3(0, 1.5, 9), Vector3(0, 0, -1), 9.1), 0, "through the set")
	check_eq(r.hit(Vector3(1, 1.5, 9), Vector3(0, 0, -1), 9.1), -1, "a metre beside it")
	check_eq(r.hit(Vector3(0, 1.5, 9), Vector3(0, 0, -1), 5.0), -1, "stopped before it")
	check_eq(r.around(Vector3(7, 0, 0), Radios.BLAST), PackedInt32Array([1]), "a blast by the other")
	r.broken[0] = 1
	check(not r.is_whole() and r.hit(Vector3(0, 1.5, 9), Vector3(0, 0, -1), 9.1) == -1, "once")
	r.mend()
	check(r.is_whole(), "a new match")


func test_the_tunes_go_round() -> void:
	for k in Radios.STATIONS:
		var s: AudioStreamWAV = load("res://assets/audio/ambience/radio_%d.wav" % (k + 1))
		check(s.loop_mode == AudioStreamWAV.LOOP_FORWARD and s.get_length() > 30.0, "station %d: %.0f s and round again" % [k + 1, s.get_length()])
