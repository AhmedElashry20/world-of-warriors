extends TestCase
## Turning on a phone: a fast swipe turns further than a slow one over the same distance (the
## phone shooters' "acceleration" turning), a slow one as before, and firing has its own share.


func test_turn_gain() -> void:
	check_eq(TouchControls.turn_gain(100.0, 0.5), 1.0, "a slow drag turns as before")
	check_eq(TouchControls.turn_gain(5000.0, 0.0), 1.0, "acceleration off: a flick turns as before")
	var mid := TouchControls.turn_gain(1000.0, 0.5)
	var top := TouchControls.turn_gain(TouchControls.ACCEL_FULL, 0.5)
	check(mid > 1.0 and mid < top, "faster turns further (x%.2f at 1000 px/s, x%.2f at full)" % [mid, top])
	check(is_equal_approx(top, 1.0 + TouchControls.ACCEL_MOST * 0.5), "the most at the default setting is x%.2f" % top)
	check_eq(TouchControls.turn_gain(9000.0, 0.5), top, "no more past full speed")


## The same 300 px across a 720 px screen, once in 75 drags a frame apart (1.25 s, 240 px a second) and
## once in 3 (a twentieth of a second): the flick turns the view further.
func test_fast_swipe_turns_further() -> void:
	var saved := [Settings.touch_turn_accel, Settings.touch_look_sensitivity, Settings.touch_fire_sensitivity]
	Settings.touch_turn_accel = 0.5
	Settings.touch_look_sensitivity = 0.55
	Settings.touch_fire_sensitivity = 0.85
	var slow := _turn(75, 4.0, 16667, false)
	var flick := _turn(3, 100.0, 16667, false)
	check(absf(flick) > absf(slow) * 1.8, "a flick turns further than a slow drag (%.0f against %.0f degrees)" % [rad_to_deg(absf(flick)), rad_to_deg(absf(slow))])
	var plain := 300.0 * TouchControls.LOOK_PER_PIXEL * 0.55
	check(absf(absf(slow) - plain) < 0.001, "the slow drag turns as without acceleration (%.1f degrees)" % rad_to_deg(absf(slow)))
	var firing := _turn(75, 4.0, 16667, true)
	check(is_equal_approx(absf(firing), absf(slow) * 0.85), "while firing it turns 0.85 as far")
	Settings.touch_turn_accel = saved[0]
	Settings.touch_look_sensitivity = saved[1]
	Settings.touch_fire_sensitivity = saved[2]


## Yaw turned by `n` drags of `px` pixels to the left, `gap_us` apart, by a finger on open screen.
func _turn(n: int, px: float, gap_us: int, firing: bool) -> float:
	var tc := TouchControls.new()
	tc.size = Vector2(1280, 720)
	tc.firing = firing
	tc._fingers[0] = ""
	var t := 1000000
	for i in n:
		t += gap_us
		tc._drag(0, Vector2(800, 300), Vector2(-px, 0), t)
	var turned := tc.take_look().x
	tc.free()
	return turned


## Sensitivity presets set the four touch sensitivities together, and the current one is known.
func test_sensitivity_presets() -> void:
	var saved := [Settings.touch_look_sensitivity, Settings.touch_aim_sensitivity, Settings.touch_turn_accel, Settings.touch_fire_sensitivity]
	Settings.apply_touch_preset("high")
	check_eq(Settings.touch_preset(), "high", "high applied and recognised")
	check(Settings.touch_look_sensitivity > 0.8 and Settings.touch_turn_accel > 0.7, "high turns faster")
	Settings.apply_touch_preset("low")
	check_eq(Settings.touch_preset(), "low", "low applied and recognised")
	Settings.touch_look_sensitivity = 0.6
	check_eq(Settings.touch_preset(), "custom", "a slider moved by hand: custom")
	Settings.touch_look_sensitivity = saved[0]
	Settings.touch_aim_sensitivity = saved[1]
	Settings.touch_turn_accel = saved[2]
	Settings.touch_fire_sensitivity = saved[3]
	Settings.save_settings()


## Gyroscope aiming: off does nothing; "while aiming" only while aiming; turning the phone left
## turns the view left, tilting its top towards you looks up, as far as the phone at 1; a still
## hand's drift does nothing.
func test_gyro_turn() -> void:
	var left := Vector3(0, 1.0, 0)
	check_eq(TouchControls.gyro_turn(left, 0.1, 0, true, 1.0), Vector2.ZERO, "off: no turn")
	check_eq(TouchControls.gyro_turn(left, 0.1, 1, false, 1.0), Vector2.ZERO, "while aiming, not aiming: no turn")
	var t := TouchControls.gyro_turn(left, 0.1, 1, true, 1.0)
	check(is_equal_approx(t.x, 0.1) and is_zero_approx(t.y), "while aiming: the phone turned 0.1 rad left, the view too (%s)" % t)
	var up := TouchControls.gyro_turn(Vector3(0.5, 0, 0), 0.1, 2, false, 2.0)
	check(is_equal_approx(up.y, 0.1) and is_zero_approx(up.x), "always: top tilted towards you looks up, twice as far at 2 (%s)" % up)
	check_eq(TouchControls.gyro_turn(Vector3(0.01, 0.02, 0.0), 0.1, 2, true, 1.0), Vector2.ZERO, "a still hand's drift: no turn")
	check_eq(TouchControls.gyro_turn(Vector3(0, 0, 3.0), 0.1, 2, true, 1.0), Vector2.ZERO, "turning about the screen's own axis (a tilt sideways): no turn")


## Free look (PUBG's eye): a thumb held on the eye button and dragged turns the free look, not the
## player's view; let go, it stops.
func test_free_look_button() -> void:
	# An extra button: shown with Settings.touch_more_buttons.
	Settings.touch_more_buttons = true
	var tc := TouchControls.new()
	tc.size = Vector2(1280, 720)
	var at := tc._centre(["look", TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == "look")[0][1]])
	check_eq(tc._button_at(at), "look", "the eye button is where it is drawn, clear of the others")
	tc._touch(3, at, true)
	check(tc.free_looking, "held: free looking")
	tc._drag(3, at + Vector2(-100, 0), Vector2(-100, 0))
	var free := tc.take_free_look()
	check(free.x > 0.1 and tc.take_look() == Vector2.ZERO, "dragged left: the free look turns left (%.2f rad), the view itself not" % free.x)
	tc._touch(3, at, false)
	check(not tc.free_looking, "let go: no longer free looking")
	Settings.touch_more_buttons = false
	tc.free()


## The run lock (PUBG's): the stick pushed past LOCK_PAST and let go keeps running forward; the
## stick touched again ends it. Let go short of it, the soldier stops.
func test_run_lock() -> void:
	var tc := TouchControls.new()
	tc.size = Vector2(1280, 720)
	var home := Vector2(200, 520)
	var r := TouchControls.STICK_RADIUS * tc._scale()
	tc._touch(1, home, true)
	tc._drag(1, home + Vector2(0, -r * 1.6), Vector2(0, -r * 1.6))
	tc._touch(1, home + Vector2(0, -r * 1.6), false)
	check(not tc.run_locked and tc.move == Vector2.ZERO and tc.buttons() & NetInput.SPRINT == 0, "let go in the run zone: it stops")
	tc._touch(1, home, true)
	tc._drag(1, home + Vector2(0, -r * 3.1), Vector2(0, -r * 3.1))
	tc._touch(1, home + Vector2(0, -r * 3.1), false)
	check(tc.run_locked and tc.move == Vector2(0, -1) and tc.buttons() & NetInput.SPRINT != 0, "let go over the lock: running on, forward")
	tc._touch(2, home, true)
	check(not tc.run_locked, "the stick touched again: the lock is off")
	tc.free()


## The peek buttons (PUBG's): tapped, the soldier leans that way; tapped again, upright; the other
## one leans the other way at once.
func test_peek_buttons() -> void:
	# An extra button: shown with Settings.touch_more_buttons.
	Settings.touch_more_buttons = true
	var tc := TouchControls.new()
	tc.size = Vector2(1280, 720)
	var where := func(n: String) -> Vector2: return tc._centre(["", TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == n)[0][1]])
	var l: Vector2 = where.call("lean_l")
	var r: Vector2 = where.call("lean_r")
	check(tc._button_at(l) == "lean_l" and tc._button_at(r) == "lean_r", "both peek buttons are where they are drawn")
	tc._touch(4, l, true)
	tc._touch(4, l, false)
	check(tc.buttons() & NetInput.LEAN_LEFT != 0 and tc.buttons() & NetInput.LEAN_RIGHT == 0, "left tapped: leaning left")
	tc._touch(4, r, true)
	tc._touch(4, r, false)
	check(tc.buttons() & NetInput.LEAN_RIGHT != 0 and tc.buttons() & NetInput.LEAN_LEFT == 0, "right tapped: leaning right at once")
	tc._touch(4, r, true)
	tc._touch(4, r, false)
	check(tc.buttons() & (NetInput.LEAN_LEFT | NetInput.LEAN_RIGHT) == 0, "right tapped again: upright")
	Settings.touch_more_buttons = false
	tc.free()


## The layout editor's own size and see-through per button: kept within bounds when saved, a bigger
## button is hit further out, and laying out shows the default places (not the saved ones) once
## the layout is emptied.
func test_button_size_and_alpha() -> void:
	var saved: Dictionary = Settings.touch_layout.duplicate()
	var kept := Settings._layout({"fire": Vector2(0.8, 0.6), "size:fire": 9.0, "alpha:jump": 0.01, "size:aim": "big", "alpha:fire": 0.6})
	check_eq(kept["size:fire"], Settings.BUTTON_SIZE_MAX, "a size past the most is kept at the most")
	check_eq(kept["alpha:jump"], Settings.BUTTON_ALPHA_MIN, "a see-through under the least is kept at the least")
	check(not kept.has("size:aim"), "a size that is not a number is dropped")
	check_eq(kept["alpha:fire"], 0.6, "a see-through in range is kept")
	var tc := TouchControls.new()
	tc.size = Vector2(1280, 720)
	var fire: Array = TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == "fire")[0]
	var edge: float = float(fire[2]) * Settings.touch_size * 1.3
	var out := tc._centre(fire) + Vector2(0, edge)
	check(tc._button_at(out) != "fire", "at its usual size a touch that far off misses the fire button")
	tc.layout["size:fire"] = 1.4
	check_eq(tc._button_at(out), "fire", "made bigger, the same touch lands on it")
	Settings.touch_layout = {"jump": Vector2(0.1, 0.1)}
	tc.layout = {}
	var jump: Array = TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == "jump")[0]
	check_eq(tc._centre(jump), Vector2(1280.0 * 0.1, 720.0 * 0.1), "in play the saved place is used")
	tc.editing = true
	check_eq(tc._centre(jump), Vector2(1280.0 * jump[1].x, 720.0 * jump[1].y), "laying out with the layout emptied: the default place")
	tc.free()
	Settings.touch_layout = saved
