extends TestCase
## The touch buttons told apart at a glance (Dec 25): a dark edge round every picture and rim, a
## button that answers the thumb, the magazine round the fire button.


func _pad() -> TouchControls:
	var t := TouchControls.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(t)
	t.size = Vector2(1640, 720)
	return t


func test_a_button_answers_the_thumb() -> void:
	var t := _pad()
	check_eq(t.press_part("jump"), 0.0, "at rest")
	var at := Vector2.ZERO
	for b: Array in TouchControls.BUTTONS:
		if b[0] == "jump":
			at = t._centre(b)
	t._touch(0, at, true)
	t._touch(0, at, false)
	check(t.press_part("jump") > 0.5, "lit though the thumb has already left it")
	t._press_at["jump"] = Time.get_ticks_msec() - TouchControls.PRESS_MS - 1
	check_eq(t.press_part("jump"), 0.0, "and back")
	t._process_timed(0.016)
	check(t._press_at.is_empty(), "nothing left drawing each frame")
	t.queue_free()


func test_the_magazine_round_the_fire_button() -> void:
	var t := _pad()
	check(not t.mag_low(), "no gun: nothing to say")
	t.set_gun(1.0, -1.0)
	check(not t.mag_low(), "full")
	t.set_gun(0.2, -1.0)
	check(t.mag_low(), "nearly out: the reload button lit")
	t.set_gun(0.2, 0.4)
	check(not t.mag_low(), "reloading already")
	t.set_gun(-1.0, -1.0)
	check(not t.mag_low(), "the fists up")
	t.queue_free()


func test_a_dark_edge_round_the_pictures() -> void:
	var t := _pad()
	for kind: String in ["fire", "aim", "jump", "run"]:
		check(t._icon_for(kind) != null, "%s has its picture" % kind)
		var r := Rect2i(t._icon_regions[t._icon_key(kind)])
		var dark := 0
		var light := 0
		var grown := r.grow(TouchControls.EDGE)
		for y in range(grown.position.y, grown.end.y):
			for x in range(grown.position.x, grown.end.x):
				var c := t._atlas_img.get_pixel(x, y)
				if c.a > 0.3 and c.v < 0.2:
					dark += 1
				elif c.a > 0.8 and c.v > 0.8:
					light += 1
		check(dark > 200 and light > 200, "%s: white (%d) with a dark edge (%d)" % [kind, light, dark])
	check(t._atlas_used <= (TouchControls.ATLAS_SIDE / TouchControls.ATLAS_CELL) ** 2, "all in one picture")
	t.queue_free()
