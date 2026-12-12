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


## Ambient occlusion (AoOverlay, env/ssao.gdshader): off on Low and Medium, on with more samples
## on High and Highest; one overlay on the camera however often the tier is applied.
func test_ambient_occlusion_by_tier() -> void:
	var cam := Camera3D.new()
	var vp := SubViewport.new()
	vp.add_child(cam)
	Quality.apply(Quality.MEDIUM, vp, null, null, null, cam)
	var quad := cam.get_node_or_null(NodePath(AoOverlay.NODE)) as MeshInstance3D
	check(quad == null or not quad.visible, "medium: no ambient occlusion")
	Quality.apply(Quality.HIGH, vp, null, null, null, cam)
	Quality.apply(Quality.ULTRA, vp, null, null, null, cam)
	quad = cam.get_node_or_null(NodePath(AoOverlay.NODE)) as MeshInstance3D
	if Quality.rich():
		# Forward+ (the desktop, and the headless test run): the engine's own occlusion instead.
		check(quad == null or not quad.visible, "Forward+: no overlay, the engine's ambient occlusion is used")
		vp.free()
		return
	check(quad != null and quad.visible, "highest: the overlay is on the camera and shown")
	var n := 0
	for c in cam.get_children():
		n += 1 if c.name == AoOverlay.NODE else 0
	check(n == 1, "one overlay after the tier was applied twice (%d)" % n)
	var samples: int = (quad.material_override as ShaderMaterial).get_shader_parameter("samples") if quad else 0
	check(samples == 12, "highest takes 12 samples (%d)" % samples)
	Quality.apply(Quality.LOW, vp, null, null, null, cam)
	check(not quad.visible, "low: hidden again")
	vp.free()


func test_forward_plus_lighting() -> void:
	check(Quality.rich_on("forward_plus", false), "the desktop on Forward+ has the engine's own light")
	check(not Quality.rich_on("forward_plus", true), "a phone does not, whatever the renderer")
	check(not Quality.rich_on("gl_compatibility", false), "a desktop that fell back to OpenGL does not")
	var env := Environment.new()
	Quality.apply_rich(Quality.ULTRA, env, true)
	check(env.ssao_enabled and env.ssil_enabled and env.volumetric_fog_enabled and not env.sdfgi_enabled, "highest on Forward+: occlusion, near bounced light and lit haze (no SDFGI)")
	Quality.apply_rich(Quality.LOW, env, true)
	check(not (env.ssao_enabled or env.ssil_enabled or env.sdfgi_enabled or env.volumetric_fog_enabled), "low: none of them")
	Quality.apply_rich(Quality.ULTRA, env, false)
	check(not (env.ssao_enabled or env.sdfgi_enabled), "the compatibility renderer: none, whatever the tier")
