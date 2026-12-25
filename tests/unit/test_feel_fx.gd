extends TestCase
## The shot's and the hit's look (Dec 17): the muzzle bursts, and the red edge's side.


func test_muzzle_bursts_differ_and_are_warm() -> void:
	var sheet := Image.load_from_file(ProjectSettings.globalize_path(RangeFx.FX_FLASH.resource_path))
	var a := sheet.get_region(Rect2i(0, 0, 256, 256))
	var b := sheet.get_region(Rect2i(256, 0, 256, 256))
	a.resize(64, 64)
	b.resize(64, 64)
	var differ := 0
	var warm := 0
	var lit := 0
	for y in range(0, 64, 4):
		for x in range(0, 64, 4):
			var ca := a.get_pixel(x, y)
			if absf(ca.a - b.get_pixel(x, y).a) > 0.2:
				differ += 1
			if ca.a > 0.3:
				lit += 1
				if ca.b < ca.g and ca.g <= ca.r:
					warm += 1
	check(differ > 10, "two kinds of burst are not the same picture (%d)" % differ)
	check(lit > 10 and warm == lit, "every lit part is warm, red over green over blue (%d of %d)" % [warm, lit])
	check(a.get_pixel(32, 32).a > 0.95, "the core is solid")
	check(a.get_pixel(1, 1).a < 0.05, "the corner is empty")
	check(RangeFx.flash_material(1) != RangeFx.flash_material(2), "a material for each kind")
	check(RangeFx.flash_material(-1) is StandardMaterial3D, "a random one")


func test_the_red_edge_gathers_on_the_shooters_side() -> void:
	var cam := Transform3D(Basis(), Vector3.ZERO)  # looking along -Z
	var now := Time.get_ticks_msec()
	check_eq(RangeHud.hurt_side(cam, []), Vector2.ZERO, "no hits: even")
	var left := RangeHud.hurt_side(cam, [[Vector3(-10, 0, 0), now]])
	check(left.x < -0.9, "shot from the left: the left edge (%s)" % left)
	var ahead := RangeHud.hurt_side(cam, [[Vector3(0, 0, -10), now]])
	check(ahead.y < -0.9, "shot from ahead: the top edge (%s)" % ahead)
	check_eq(RangeHud.hurt_side(cam, [[Vector3(-10, 0, 0), now - 2000]]), Vector2.ZERO, "an old hit: even")
