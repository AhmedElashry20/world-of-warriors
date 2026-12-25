extends TestCase
## A smoke grenade's cloud as drawn (SmokeCloud; what blocks a bot's sight is Range.smokes). Until
## 2026-11-27 its 34 puffs were each drawn 1 m across whatever their size: their material turned
## them to the eye and dropped their node's size. A scatter of discs one saw through, where the
## rule hides everything within 3.2 m.

const RADIUS := 3.2


func test_a_puff_keeps_its_size() -> void:
	var mat := SmokeCloud.puff_material()
	check_eq(mat.billboard_mode, BaseMaterial3D.BILLBOARD_ENABLED, "its puffs are turned to the eye")
	check(mat.billboard_keep_scale, "and keep their node's size (a sheet of 1 m sized by its node)")
	check_near(SmokeCloud.puff_mesh().get_aabb().size.x, 1.0, "the sheet is 1 m", 0.001)
	check_eq(mat.shading_mode, BaseMaterial3D.SHADING_MODE_UNSHADED, "it takes no light: cheap over a whole screen")
	check(mat.vertex_color_use_as_albedo, "its light is painted on the sheet")
	var colours: PackedColorArray = SmokeCloud.puff_mesh().surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var verts: PackedVector3Array = SmokeCloud.puff_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		check_near(colours[i].r, 1.0 if verts[i].y > 0.0 else SmokeCloud.FOOT_TONE, "lighter at its top than at its foot", 0.01)


## The sheet's box holds it turned any way. Its own box is flat and faces north: looking along
## it the engine took a puff still over half the screen for out of view and dropped it at once.
func test_a_turned_puff_is_not_left_out_of_the_picture() -> void:
	var box := SmokeCloud.puff_mesh().custom_aabb
	for turn in 8:
		for corner: Vector3 in [Vector3(0.5, 0.5, 0.0), Vector3(-0.5, 0.5, 0.0), Vector3(0.5, -0.5, 0.0)]:
			var p := corner.rotated(Vector3.UP, turn * TAU / 8.0).rotated(Vector3.RIGHT, turn * 0.3)
			check(box.has_point(p), "its corner %s is in its box" % p)


## What the texture is: thick through its middle, thinning over its outer half; puff_thick says
## the same (thin_through reckons by it).
func test_a_puff_is_thick_through_its_middle() -> void:
	check_eq(SmokeCloud.puff_material().albedo_texture, SmokeCloud.SHEET, "its picture")
	var img := Image.load_from_file(ProjectSettings.globalize_path(SmokeCloud.SHEET.resource_path))
	var cell := img.get_width() / 2
	for k in 4:
		var mid := Vector2(k % 2 + 0.5, floorf(k * 0.5) + 0.5) * cell
		for r: float in [0.0, 0.2, 0.45, 0.6, 0.72, 0.85, 0.98]:
			for deg in range(0, 360, 45):
				var a := img.get_pixelv(Vector2i(mid + Vector2.from_angle(deg_to_rad(deg)) * r * cell * 0.5)).a
				check_near(SmokeCloud.puff_thick(r), a * SmokeCloud.GREY.a, "billow %d as thick as reckoned at %.2f of its width" % [k, r], 0.03)
	var uvs: Array[Vector2] = []
	for k in 4:
		uvs.append((SmokeCloud.puff_mesh(k).surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[2])
	check_eq(uvs, [Vector2(0, 0), Vector2(0.5, 0), Vector2(0, 0.5), Vector2(0.5, 0.5)] as Array[Vector2], "a sheet for each billow")
	check(SmokeCloud.puff_thick(0.45) > 0.9, "nothing shows through its middle half")
	check_near(SmokeCloud.puff_thick(1.0), 0.0, "clear at its edge", 0.001)
	check_near(SmokeCloud.puff_thick(1.3), 0.0, "and past it", 0.001)


## Along any level line through it, at any height a man is seen at, standing or crouched.
func test_the_cloud_hides_what_is_behind_it() -> void:
	var worst := {0.0: 0.0, 0.25: 0.0, 0.5: 0.0, 0.7: 0.0, 0.85: 0.0, 1.0: 0.0}
	var mean_at_edge := 0.0
	var n := 0
	for part: float in worst:
		for h: float in [0.2, 0.5, 1.0, 1.6, 2.0]:
			for deg in range(0, 360, 5):
				for side: float in [-1.0, 1.0]:
					var shows := SmokeCloud.thin_through(RADIUS, deg_to_rad(deg), side * part * RADIUS, h)
					worst[part] = maxf(worst[part], shows)
					if part == 1.0:
						mean_at_edge += shows
						n += 1
	for part: float in [0.0, 0.25, 0.5, 0.7]:
		check(worst[part] < 0.012, "nothing shows through it %.2f of its radius from its middle (%.3f at the worst)" % [part, worst[part]])
	check(worst[0.85] < 0.04, "nor near its edge (%.3f at 0.85 of its radius)" % worst[0.85])
	# At the radius itself, where a bot's sight stops being blocked, it is thinning out.
	check(worst[1.0] < 0.4 and mean_at_edge / n < 0.2, "a shade at its radius (%.2f at the worst, %.2f at the mean)" % [worst[1.0], mean_at_edge / n])
	check(SmokeCloud.thin_through(RADIUS, 0.4, 1.6 * RADIUS, 1.0) > 0.99, "and clear beside it")


## It stands on the ground (a bot crouched behind it showed under it) and is as wide as the rule.
func test_the_cloud_stands_on_the_ground_as_wide_as_its_radius() -> void:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in SmokeCloud.PUFFS:
		var s := SmokeCloud.puff_spot(i, RADIUS)
		# A puff's thick middle: 0.45 of its width.
		var half := Vector3.ONE * s.w * 0.5 * 0.45
		lo = lo.min(Vector3(s.x, s.y, s.z) - half)
		hi = hi.max(Vector3(s.x, s.y, s.z) + half)
		if i < SmokeCloud.LOW_PUFFS:
			check(s.y - s.w * 0.5 * 0.45 < 0.0, "low puff %d is thick down to the ground" % i)
			check(s.y < 0.9, "and stays low")
	check(lo.x < -0.85 * RADIUS and hi.x > 0.85 * RADIUS and lo.z < -0.85 * RADIUS and hi.z > 0.85 * RADIUS, "thick out to its radius (%.1f..%.1f m across)" % [lo.x, hi.x])
	check(hi.y > 3.0 and hi.y < 4.5, "over a man's head, not a tower (thick to %.1f m)" % hi.y)
	check(hi.x < 1.2 * RADIUS and lo.x > -1.2 * RADIUS, "and no wider than it hides")


## Few and large. Each fills the screen once for a player standing in it: 34 of this size (the
## old count) would fill it fifteen times over.
func test_few_puffs() -> void:
	check(SmokeCloud.PUFFS <= 14, "%d puffs" % SmokeCloud.PUFFS)
	var area := 0.0
	for i in SmokeCloud.PUFFS:
		area += pow(SmokeCloud.puff_spot(i, RADIUS).w, 2.0)
	check(area < 200.0, "%.0f m2 of sheet to blend (13 puffs of 4 m: 208)" % area)


## A sheet is gone at once when the eye passes it. It thins out over its last steps before that,
## and only its last: over a long way a man in the cloud's last puffs would see out through them
## while those outside could not see him.
func test_a_puff_thins_as_the_eye_reaches_it() -> void:
	var mat := SmokeCloud.puff_material()
	check_eq(mat.distance_fade_mode, BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA, "it thins near the eye")
	check_near(mat.distance_fade_min_distance, SmokeCloud.NEAR_CLEAR, "clear at the eye", 0.001)
	check_near(mat.distance_fade_max_distance, SmokeCloud.NEAR_THICK, "whole a step away", 0.001)
	check(SmokeCloud.NEAR_CLEAR > 0.03 and SmokeCloud.NEAR_CLEAR < SmokeCloud.NEAR_THICK, "gone before the eye's near edge cuts it (0.03 m)")
	check(SmokeCloud.NEAR_THICK <= 0.8, "over a step, not over the cloud's edge (%.2f m)" % SmokeCloud.NEAR_THICK)


## It took no light and stood pale in the dark.
func test_the_smoke_is_dark_by_night() -> void:
	check_eq(SmokeCloud.tone(0.0), SmokeCloud.GREY, "by day its own grey")
	var night := SmokeCloud.tone(1.0)
	var of_day := night.get_luminance() / SmokeCloud.GREY.get_luminance()
	check(of_day > 0.3 and of_day < 0.55, "by night a shade in the night's light, neither pale nor black (%.2f of its day's)" % of_day)
	check(night.b > night.r, "moonlit: bluer")
	check_near(night.a, SmokeCloud.GREY.a, "as thick as by day", 0.001)
	check(SmokeCloud.tone(0.45).get_luminance() < SmokeCloud.GREY.get_luminance(), "dimmer at sunset")
	check_eq(SmokeCloud.puff_material(1.0).albedo_color, night, "the puffs' colour")
	check_eq(SmokeCloud.tone(3.0), night, "no darker than night")


## Where it goes off decides its turn and scatter: the same cloud for everyone who sees it, and
## no two alike. Turned and scattered, it is still the cloud that was reckoned.
func test_a_cloud_is_placed_by_where_it_goes_off() -> void:
	var here := SmokeCloud.puff_places(Vector3(12.3, 0.0, -7.4), RADIUS)
	check_eq(here.size(), SmokeCloud.PUFFS, "its puffs")
	check_eq(SmokeCloud.puff_places(Vector3(12.1, 0.2, -7.2), RADIUS), here, "the same cloud at the same place (to the metre)")
	check(SmokeCloud.puff_places(Vector3(40.0, 0.0, 3.0), RADIUS) != here, "another at another")
	for i in SmokeCloud.PUFFS:
		var spot := SmokeCloud.puff_spot(i, RADIUS)
		check_near(Vector2(here[i].x, here[i].z).length(), Vector2(spot.x, spot.z).length(), "puff %d as far from the can, to a step" % i, 0.3)
		check_near(here[i].y, spot.y, "as high", 0.13)
		check_near(here[i].w / spot.w, 1.0, "as wide, to 6 %", 0.061)
