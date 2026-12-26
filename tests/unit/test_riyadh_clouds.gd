extends TestCase

const DAY := preload("res://env/hazy_sky.gdshader")
const NOON := preload("res://env/riyadh/noon_sky.gdshader")
const NIGHT := preload("res://env/riyadh_night_sky.gdshader")
const PROFILE := preload("res://env/city_high.gd")


func test_noon_has_a_sun_even_when_range_lights_only_the_city() -> void:
	var sun := DirectionalLight3D.new()
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	var env := TimeOfDay.environment("noon_city", sun)
	var mat := env.sky.sky_material as ShaderMaterial
	var base := _params(mat)
	var preset: Dictionary = TimeOfDay.PRESETS.noon_city
	var phone := Quality.phone_look
	Quality.phone_look = true
	for district in ["riyadh", "riyadh_olaya"]:
		for tier in [Quality.MEDIUM, Quality.HIGH, Quality.ULTRA]:
			Grade.apply_riyadh(env, district, "noon_city", tier)
			check_eq(mat.shader, NOON, "city sky above Low")
			check_eq(mat.get_shader_parameter("noon_direction"), TimeOfDay.panorama_direction(preset.sun_uv), "direction matches panorama")
			check_eq(mat.get_shader_parameter("noon_tint"), preset.sun_color, "use the preset sun colour")
			check_eq(_params(mat), base, "same panorama, noise and coverage")
			Grade.apply_riyadh(env, district, "noon_city", tier)
			check_eq(env.sky.sky_material, mat, "keep one sky material")
			Grade.apply_riyadh(env, district, "noon_city", Quality.LOW)
			check_eq(mat.shader, DAY, "Low uses the original shader")
			check_eq(_params(mat), base, "Low gets back the original parameters")
			check_near(mat.get_shader_parameter("day_blue"), preset.day_blue, "Low keeps the clear blue gradient")
	Quality.phone_look = phone
	sun.free()


func test_the_cloud_correction_does_not_follow_other_districts_or_hours() -> void:
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("noon_city", sun)
	var mat := env.sky.sky_material as ShaderMaterial
	for district in ["cairo_downtown", "damascus", "baghdad"]:
		Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.MEDIUM)
		Grade.apply_riyadh(env, district, "noon_city", Quality.HIGH)
		check_eq(mat.shader, DAY, district)
	for hour in ["rain", "sunset", "morning", "night_rain", "noon"]:
		Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.HIGH)
		Grade.apply_riyadh(env, "riyadh", hour, Quality.HIGH)
		check_eq(mat.shader, DAY, hour)
	Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.HIGH)
	Grade.apply_riyadh(env, "riyadh", "night", Quality.HIGH)
	check_eq((env.sky.sky_material as ShaderMaterial).shader, NIGHT, "night profile remains separate")
	Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.MEDIUM)
	check_eq(env.sky.sky_material, mat, "restore the day material")
	check_eq(mat.shader, NOON, "back at noon")
	sun.free()


func test_high_haze_survives_a_repeat_and_resets_on_low() -> void:
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("noon_city", sun)
	var mat := env.sky.sky_material as ShaderMaterial
	var original := _params(mat)
	for pass_index in 2:
		Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.HIGH)
		PROFILE.apply(env, sun, "noon_city", true)
		check_near(mat.get_shader_parameter("haze_amount"), original[3] * 0.86, "apply haze once")
	Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.LOW)
	PROFILE.apply(env, sun, "noon_city", false)
	check_eq(mat.shader, DAY, "reset the shader on downgrade")
	check_eq(_params(mat), original, "restore textures and haze")
	sun.free()


func _params(mat: ShaderMaterial) -> Array:
	return [mat.get_shader_parameter("panorama"), mat.get_shader_parameter("cloud_noise"),
			mat.get_shader_parameter("cloud_amount"), mat.get_shader_parameter("haze_amount"),
			mat.get_shader_parameter("energy"), mat.get_shader_parameter("saturation"),
			mat.get_shader_parameter("ground_energy"), mat.get_shader_parameter("haze_color")]
