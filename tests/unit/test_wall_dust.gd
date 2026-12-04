extends TestCase
## The dust at the foot of the walls (scenes/maps/building.gdshader): a light sandy dust and a soft
## contact shadow, not a near-black stripe (2026-11-27, the Riyadh door view: the foot of the wall
## in shade 49 against 66 sRGB above it; 58 after).


func _default(code: String, uniform: String) -> String:
	var re := RegEx.create_from_string("uniform [a-z0-9]+ %s[^=]*= ([^;]+);" % uniform)
	var m := re.search(code)
	return m.get_string(1) if m else ""


func test_dust_band_is_light() -> void:
	var code := (load("res://scenes/maps/building.gdshader") as Shader).code
	var grime := _default(code, "grime_color")
	var nums := RegEx.create_from_string("[0-9]+\\.[0-9]+").search_all(grime)
	check(nums.size() == 3, "grime_color has a default (%s)" % grime)
	if nums.size() == 3:
		var c := Color(float(nums[0].get_string()), float(nums[1].get_string()), float(nums[2].get_string()))
		var lum := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
		check(lum >= 0.65, "the dust darkens the wall at most to about two thirds (%.2f)" % lum)
		check(c.r >= c.g and c.g >= c.b, "the dust is sand-coloured")
	var contact := float(_default(code, "contact"))
	check(contact > 0.0 and contact <= 0.25, "the contact shadow is soft (%.2f)" % contact)


## The plaster's second look (building.gdshader `second_look`): on, blended in part, so one
## pattern no longer repeats every `metres` along a long wall (tile-to-tile correlation 1.0 ->
## 0.35-0.43 with 0.8, tools/tile_repeat.py).
func test_second_look_breaks_the_repeat() -> void:
	var code := (load("res://scenes/maps/building.gdshader") as Shader).code
	var look := float(_default(code, "second_look"))
	check(look >= 0.5 and look <= 1.0, "the second look is blended in (%.2f)" % look)
	check(code.contains("texture(albedo_tex, uv2)"), "the plaster is read a second time, turned and scaled")


## The relief and the AO take the second look too (they tiled every `metres` as the colour did:
## tile-to-tile correlation 1.0 -> 0.38-0.40, tools/tile_repeat.py on the normal and AO maps), the
## turned relief's slopes turned back.
func test_relief_takes_the_second_look() -> void:
	var code := (load("res://scenes/maps/building.gdshader") as Shader).code
	check(code.contains("texture(normal_tex, uv2)"), "the relief is read a second time")
	check(code.contains("mat2(vec2(0.8, -0.6), vec2(0.6, 0.8))"), "its slopes turned back (the transpose of the turn)")
	check(code.contains("texture(ao_tex, uv2)"), "the AO is read a second time")


## Each house its own fallen-plaster patches: the wear noise read from a place set by the house's
## tint (the same patches on every house at the same place: layouts' correlation 1.00 -> 0.08 over
## 40 pairs of city tints).
func test_each_house_its_own_patches() -> void:
	var code := (load("res://scenes/maps/building.gdshader") as Shader).code
	check(code.contains("vec2 house = vec2(COLOR.r"), "a place in the noise from the house's tint")
	check(code.contains("uv * metres / wear_metres + house"), "the patches read from that place")
	check(code.contains("buv += house"), "the bricks under them shifted too")


## Inside the open houses (vertex alpha 0) no fallen-plaster patches: the rooms are plastered and
## lime-washed (the street's patches showed on every room's walls until Nov 27).
func test_no_patches_inside() -> void:
	var code := (load("res://scenes/maps/building.gdshader") as Shader).code
	check(code.contains("float bare = smoothstep(0.675 + patch_shift, 0.715 + patch_shift, w) * worn * wall * COLOR.a;"), "the bricks show only outside")
	check(code.contains("smoothstep(0.69 + patch_shift, 0.73 + patch_shift, w)) * worn * wall * COLOR.a;"), "and the patches' rims too")
