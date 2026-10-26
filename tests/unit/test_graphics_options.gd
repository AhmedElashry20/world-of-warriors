extends TestCase
## The graphics page's frame-rate cap, shadows and explosion shake (as Call of Duty Mobile's):
## only the offered caps are taken, the cap reaches the engine, and shadows off turn the sun's
## shadows off whatever the tier.


func test_frame_rate_cap() -> void:
	var saved := [Settings.max_fps, Settings.shadows, Settings.screen_shake]
	Settings.set_value("max_fps", 30)
	check(Settings.max_fps == 30 and Engine.max_fps == 30, "a 30 fps cap reaches the engine (%d)" % Engine.max_fps)
	Settings.set_value("max_fps", 45)
	check(Settings.max_fps == 0 and Engine.max_fps == 0, "a cap not offered falls back to none")
	Settings.set_value("max_fps", saved[0])
	Settings.set_value("shadows", saved[1])
	Settings.set_value("screen_shake", saved[2])


func test_shadows_off() -> void:
	var saved: bool = Settings.shadows
	var vp := SubViewport.new()
	var sun := DirectionalLight3D.new()
	vp.add_child(sun)
	Settings.shadows = true
	Quality.apply(Quality.HIGH, vp, sun, null, null, null)
	check(sun.shadow_enabled, "high graphics, shadows on: the sun casts shadows")
	Settings.shadows = false
	Quality.apply(Quality.HIGH, vp, sun, null, null, null)
	check(not sun.shadow_enabled, "shadows off: none, even on high graphics")
	Settings.shadows = saved
	vp.free()


## The slow hint's clock: it counts slow frames up and fast ones back down twice as fast.
func test_slow_hint_clock() -> void:
	var t := 0.0
	for i in 60:
		t = AutoQuality.slow_for(t, 0.1, 15.0)
	check(is_equal_approx(t, 6.0), "six seconds at 15 fps count six seconds (%.1f)" % t)
	for i in 20:
		t = AutoQuality.slow_for(t, 0.1, 40.0)
	check(is_equal_approx(t, 2.0), "two seconds at 40 fps take four off (%.1f)" % t)
	check(AutoQuality.slow_for(0.5, 1.0, 60.0) == 0.0, "never below zero")
