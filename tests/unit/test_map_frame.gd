extends TestCase
## The whole map's frame (HudMapFrame): the bar over the map, what its circle part says, and its
## close and marker buttons.


func test_bar_sits_over_the_map() -> void:
	var map := Rect2(936, 60, 648, 648)
	var bar := HudMapFrame.bar_rect(map)
	check(bar.end.y <= map.position.y and bar.position.y >= 0.0, "the bar is above the map, on screen (%s)" % bar)
	check(is_equal_approx(bar.size.x, map.size.x) and is_equal_approx(bar.position.x, map.position.x), "as wide as the map")


func test_zone_and_safety_words() -> void:
	var w := HudMapFrame.zone_text(ShrinkingZone.State.WAITING, 83, 0.0, false)
	check_eq(w[0], "1:23", "waiting: the clock")
	var c := HudMapFrame.zone_text(ShrinkingZone.State.SHRINKING, 9, 40.0, false)
	check(String(c[0]).begins_with("0:09") and c[1] == HudMapFrame.WARN, "closing: the clock and the word, in orange")
	var h := HudMapFrame.zone_text(ShrinkingZone.State.WAITING, 60, 0.0, true)
	check(String(h[0]) != "1:00", "before the landing: says it waits for the landing")
	check(HudMapFrame.safe_text(0.0)[1] == HudMapFrame.SAFE, "inside the safe circle: green")
	var out: Array = HudMapFrame.safe_text(320.0)
	check(out[1] == HudMapFrame.WARN and Loc.num(320) in String(out[0]), "outside: the metres to it, in orange (%s)" % out[0])


func test_close_and_unmark() -> void:
	var session := _Session.new()
	var hud := _Hud.new()
	var mm := HudMinimap.new()
	mm.session = session
	var f := HudMapFrame.new()
	f.session = session
	f.minimap = mm
	hud.add_child(f)
	f.visible = true
	f._close = Rect2(950, 16, 32, 32)
	f._unmark = Rect2(990, 16, 110, 32)
	(f.session as _Session).waypoint = Vector3(1, 0, 1)
	check(f.tap_at(Vector2(1000, 30)) and (f.session as _Session).waypoint == Vector3.INF, "the marker's button takes the marker off")
	check(f.tap_at(Vector2(960, 30)) and hud.toggled == 1, "the close button closes the map")
	f.visible = false
	check(not f.tap_at(Vector2(960, 30)), "closed: the bar takes no taps")
	hud.free()
	mm.free()
	session.free()


class _Hud:
	extends Control
	var toggled := 0

	func toggle_map() -> void:
		toggled += 1


class _Session:
	extends Node
	var waypoint := Vector3.INF


## The open map sits in one dark card with its bar (PUBG's frame), kept on the screen, and the
## compass goes away under it.
func test_card_round_bar_and_map() -> void:
	var map_r := Rect2(934, 58, 650, 650)
	var card := HudMapFrame.card_rect(map_r)
	var bar := HudMapFrame.bar_rect(map_r)
	check(card.encloses(map_r) and card.encloses(bar), "the card holds the bar and the map (%s)" % card)
	check(card.position.y >= 0.0 and card.end.x <= 1600.0, "inside a 1600 px screen")
	var compass := HudCompass.new()
	compass.under_map = true
	compass._process_timed(0.0)
	check(not compass.visible, "no compass while the map is open")
	compass.free()


func test_phone_tap_out_closes_the_map() -> void:
	var screen := Vector2(1600, 720)
	var map := Rect2(936, 60, 648, 648)
	check(not RangeHud.map_tap_out(Vector2(200, 400), map, screen), "the left side still walks: no close")
	check(RangeHud.map_tap_out(Vector2(800, 300), map, screen), "a tap beside the map closes it")
	check(not RangeHud.map_tap_out(map.get_center(), map, screen), "a tap on the map itself stays a marker")


func test_made_up_mouse_from_a_finger_skipped() -> void:
	var m := InputEventMouseButton.new()
	m.device = InputEvent.DEVICE_ID_EMULATION
	check(HudMapFrame.is_touch_mouse(m, null), "the phone's mouse copy of a touch is skipped (no second toggle)")
	var real := InputEventMouseButton.new()
	check(not HudMapFrame.is_touch_mouse(real, null), "a real mouse on the PC still works")
	check(not HudMapFrame.is_touch_mouse(InputEventKey.new(), null), "a key is no mouse")


func test_close_button_finger_sized() -> void:
	check(HudMapFrame.BAR_H - 10.0 + 2.0 * HudMapFrame.CLOSE_REACH >= 60.0, "the close button takes a fingertip (60 px or more)")
