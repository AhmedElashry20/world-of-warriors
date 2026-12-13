extends TestCase
## The performance box's numbers (HudPerf.summarise, fps_color) and moving between teammates
## while watching after a fall (SpectateCam.next_in, the card's ‹ and ›).


func test_perf_numbers() -> void:
	var d := PackedFloat32Array([1.0 / 60.0, 1.0 / 60.0, 1.0 / 60.0, 0.05])
	var s := HudPerf.summarise(d)
	check(absf(s["worst"] - 50.0) < 0.01, "the slowest frame is 50 ms")
	check(absf(s["ms"] - (3.0 / 60.0 + 0.05) / 4.0 * 1000.0) < 0.01, "the average frame")
	check(absf(s["fps"] - 1000.0 / s["ms"]) < 0.01, "frames a second from the average")
	check_eq(HudPerf.summarise(PackedFloat32Array())["fps"], 0.0, "nothing yet")
	check_eq(HudPerf.fps_color(60.0), HudPerf.fps_color(50.0), "50 and up: green")
	check(HudPerf.fps_color(40.0) != HudPerf.fps_color(60.0), "fair: another colour")
	check(HudPerf.fps_color(20.0) != HudPerf.fps_color(40.0), "low: red")


func test_watch_moves_between_teammates() -> void:
	var mates := [3, 7, 9]
	check_eq(SpectateCam.next_in(mates, 3, 1), 7, "› to the next")
	check_eq(SpectateCam.next_in(mates, 9, 1), 3, "› round from the last")
	check_eq(SpectateCam.next_in(mates, 3, -1), 9, "‹ round from the first")
	check_eq(SpectateCam.next_in(mates, 5, 1), 3, "one no longer standing: the first")
	check_eq(SpectateCam.next_in([], 5, 1), 0, "nobody left")
