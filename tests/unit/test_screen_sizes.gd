extends TestCase
## Part 48, the screen sizes (16:9 and 4:3 beside the 20:9 the layout was made on): the phone
## buttons under an open panel (the scoreboard) go while it is up, and the weapon bar moves left
## off the reload button where the screen is narrow.


func _entry(name: String) -> Array:
	return TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == name)[0]


## Where button `name` sits on a screen `at` (as TouchControls lays it out with nothing moved).
func _rect(at: Vector2, name: String) -> Rect2:
	var b := _entry(name)
	var r := float(b[2]) * at.y / 720.0 * Settings.touch_size
	var c := Vector2(at.x * b[1].x, at.y * b[1].y)
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func test_buttons_under_a_panel_go() -> void:
	var saved: Dictionary = Settings.touch_layout.duplicate()
	Settings.touch_layout = {}
	var tc := TouchControls.new()
	tc.size = Vector2(1024, 768)
	var reload := _rect(tc.size, "reload")
	check(tc._shows("reload"), "the reload button shows")
	tc.cover = reload.grow(-4.0)
	check(not tc._shows("reload"), "under the open panel it goes")
	check(tc._shows("fire"), "the fire button, clear of the panel, stays")
	check_eq(tc._button_at(reload.get_center()), "", "and it takes no tap there")
	tc.editing = true
	check(tc._shows("reload"), "laying the buttons out, every one shows")
	tc.editing = false
	tc.cover = Rect2()
	check(tc._shows("reload"), "the panel shut, it is back")
	tc.free()
	Settings.touch_layout = saved


func test_weapon_bar_clears_the_reload_button() -> void:
	for at: Vector2 in [Vector2(1600, 720), Vector2(1280, 720), Vector2(1024, 768)]:
		var s := at.y / 720.0
		var width := HudWeaponBar.SLOT.x * s * 2.0 + HudWeaponBar.GAP * s * 2.0 + HudWeaponBar.CHIP * s
		var streaks := 2.0 * (HudWeaponBar.SLOT.y * s + HudWeaponBar.GAP * s)
		var reload := _rect(at, "reload")
		var limit := reload.position.x - 10.0 * s
		var moved := HudWeaponBar.slide(at.x, width, s, 0.0, streaks, limit)
		var right := (at.x - width) * 0.5 + width + 8.0 * s + HudWeaponBar.CHIP * s + moved
		check(right <= limit + 0.01, "%s: the bar ends left of the reload button (%s <= %s)" % [at, right, limit])
		check((at.x - width) * 0.5 - streaks + moved >= 0.0, "%s: and still starts on the screen" % at)
		if at.x == 1600.0:
			check_eq(moved, 0.0, "on 20:9 it stays in the middle")
		if at.x == 1024.0:
			check(moved < 0.0, "on 4:3 it moves left")
