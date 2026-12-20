extends TestCase

const Shops = preload("res://scenes/maps/night_shops.gd")
const SkyLight = preload("res://env/riyadh_night_sky.gdshader")
const Ultra = preload("res://env/ultra_night.gd")


func test_clear_sky_only_on_high_riyadh_nights() -> void:
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("night", sun)
	var original := env.sky.sky_material as ShaderMaterial
	var panorama: Texture2D = original.get_shader_parameter("panorama")
	for level in [Quality.LOW, Quality.MEDIUM]:
		Grade.apply_riyadh(env, "riyadh", "night", level)
		check_eq(env.sky.sky_material, original, "lower levels keep the installed sky")
	for city in ["riyadh", "riyadh_olaya"]:
		Grade.apply_riyadh(env, city, "night", Quality.HIGH)
		var sky := env.sky.sky_material as ShaderMaterial
		check_eq(sky.shader, SkyLight, "city horizon at midnight")
		check_eq(sky.get_shader_parameter("panorama"), panorama, "reuse original stars")
		Grade.apply_riyadh(env, city, "night", Quality.HIGH)
		check_eq(env.sky.sky_material, sky, "settings signals must not allocate another sky")
		Grade.apply_riyadh(env, city, "night", Quality.LOW)
		check_eq(env.sky.sky_material, original, "downgrade restores the same material")
	Grade.apply_riyadh(env, "cairo_downtown", "night", Quality.HIGH)
	check_eq(env.sky.sky_material, original, "no change in Cairo")
	for preset in ["night_rain", "sunset", "morning", "noon_city"]:
		var other := TimeOfDay.environment(preset, sun)
		var old := other.sky.sky_material
		Grade.apply_riyadh(other, "riyadh", preset, Quality.HIGH)
		check_eq(other.sky.sky_material, old, "keep the sky for " + preset)
	sun.free()


func test_phone_ultra_keeps_its_fog_and_bloom() -> void:
	var phone := Quality.phone_look
	Quality.phone_look = true
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("night", sun)
	var old := env.sky.sky_material
	var fog := env.fog_light_color
	var bloom := env.glow_bloom
	Grade.apply_riyadh(env, "riyadh", "night", Quality.ULTRA)
	Ultra.apply(env, Quality.ULTRA, "night")
	check_eq((env.sky.sky_material as ShaderMaterial).shader, SkyLight, "phone Ultra sky")
	check_eq(env.fog_light_color, Ultra.FOG, "Ultra fog is independent")
	check_near(env.glow_bloom, Ultra.GLOW_BLOOM, "Ultra bloom is independent")
	Grade.apply_riyadh(env, "riyadh", "night", Quality.LOW)
	Ultra.apply(env, Quality.LOW, "night")
	check_eq(env.sky.sky_material, old, "automatic downgrade")
	check_eq(env.fog_light_color, fog, "fog restored")
	check_near(env.glow_bloom, bloom, "bloom restored")
	Quality.phone_look = phone
	sun.free()


func test_batha_projection_geometry_and_visibility() -> void:
	var shop := Shops.new()
	shop.batha_lamps.append(Transform3D(Basis.IDENTITY, Vector3(0, 0, -8)))
	shop._fronts = [[Vector2(10, 2), Vector2.LEFT, Vector2(0, 2), 6.0]]
	shop.reflection = MeshInstance3D.new()
	shop._pools = MeshInstance3D.new()
	shop.add_child(shop.reflection)
	shop.add_child(shop._pools)
	shop.set_high(false)
	check(not shop.reflection.visible and not shop.reflection.mesh, "no projected mesh required on Low")
	shop.set_high(true)
	var mesh := shop.reflection.mesh
	check_eq(mesh.get_surface_count(), 1, "all quads in one reflection surface")
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	check_eq(vertices.size(), 24, "four quads for a lamp and a shop")
	check_near(vertices[0].x, 9.79, "mirror tied to sign, not curb")
	check_near(vertices[0].y, 2.84, "sign height")
	check_near(vertices[18].y, 5.8, "lamp height")
	check(shop.reflection.custom_aabb.has_point(Vector3(-42, 0.04, 2)), "culling allows a 52 m projection")
	for i in 4:
		shop.set_high(false)
		check(shop._pools.visible and not shop.reflection.visible, "restore original sidewalk")
		shop.set_high(true)
		check(not shop._pools.visible and shop.reflection.visible, "no double pool")
		check_eq(shop.reflection.mesh, mesh, "reuse mesh after quality changes")
	shop.free()
