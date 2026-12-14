extends TestCase
## The HUD's small pictures on one shared sheet (part 50): the phone draws pictures from one
## texture together, so the weapon bar's meds, streaks and gear cost one draw call, not one each.


func test_pictures_share_one_sheet() -> void:
	var a := IconAtlas.icon("res://assets/ui/icons/bandage.png")
	var b := IconAtlas.icon("res://assets/ui/icons/first_aid.png")
	check(a != null and b != null, "both pictures found")
	check(IconAtlas.icon("res://assets/ui/icons/no_such_picture.png") == null, "a missing picture: none")
	check(IconAtlas.icon("res://assets/ui/icons/bandage.png") == a, "asked again: the same")
	# (Without a screen the pictures may have no pixels to copy: then each is handed back whole.)
	if IconAtlas.sheet() == null:
		return
	check(a is AtlasTexture and b is AtlasTexture, "each a part of the sheet")
	check((a as AtlasTexture).atlas == (b as AtlasTexture).atlas, "the same sheet")
	check((a as AtlasTexture).region != (b as AtlasTexture).region, "each its own cell")
	check((a as AtlasTexture).region.size.x <= IconAtlas.CELL, "fitted in a cell")


func test_disc_on_the_sheet() -> void:
	var d := IconAtlas.disc()
	check(d != null, "a disc")
	check(IconAtlas.disc() == d, "asked again: the same")
	if IconAtlas.sheet() == null or not (d is AtlasTexture):
		return
	var img: Image = IconAtlas._img  # (the sheet as built: a texture without a screen keeps no pixels)
	var r := Rect2i((d as AtlasTexture).region)
	check(r.size == Vector2i(IconAtlas.DISC, IconAtlas.DISC), "the disc's own size")
	check(img.get_pixelv(r.position + r.size / 2).a > 0.99, "solid in the middle")
	check(img.get_pixelv(r.position).a < 0.01, "clear in the corner")


func test_wide_weapon_picture_on_the_sheet() -> void:
	var pic := WeaponIcon.small("rifle")
	var full := WeaponIcon.picture("rifle")
	if full == null:
		check(pic == null, "no small picture without the file")
		return
	check(WeaponIcon.small("rifle") == pic, "the same each time")
	check(WeaponIcon.small("no_such_gun") == null, "none for a missing gun")
	if IconAtlas.sheet() == null or not (pic is AtlasTexture):
		return
	var a := pic as AtlasTexture
	check(a.atlas == IconAtlas.sheet(), "on the shared sheet")
	check(a.region.size.x > IconAtlas.CELL and a.region.size.x <= IconAtlas.CELL * 2 - 4, "two cells wide: %s" % a.region)
	var ratio := float(full.get_width()) / full.get_height()
	check(absf(a.region.size.x / a.region.size.y - ratio) < 0.05, "its shape kept")
	check(int(a.region.position.x - 2) % IconAtlas.CELL == 0, "on a cell's edge")
	var small_cell := IconAtlas.disc() as AtlasTexture
	if small_cell:
		check(not a.region.intersects(small_cell.region), "clear of the small pictures")


func test_triangle_points_up() -> void:
	var t := IconAtlas.tri()
	check(t != null and IconAtlas.tri() == t, "one triangle, the same each time")
	if IconAtlas.sheet() == null or not (t is AtlasTexture):
		return
	var reg := Rect2i((t as AtlasTexture).region)
	var img: Image = IconAtlas._img
	check(reg.size == Vector2i(32, 16), "twice as wide as tall: %s" % reg)
	check(img.get_pixelv(reg.position + Vector2i(16, 14)).a > 0.9, "solid at the base's middle")
	check(img.get_pixelv(reg.position + Vector2i(1, 1)).a < 0.1, "clear in a top corner")
	check(img.get_pixelv(reg.position + Vector2i(1, 15)).a > 0.5, "reaching the base's corner")


func test_map_pin_picture() -> void:
	var pic := IconAtlas.icon(HudMinimap.PIN_FILE)
	check(pic != null, "the pin's picture is there")
	if pic == null:
		return
	var at := HudMinimap.pin_rect(pic, Vector2(100, 100), 5.5)
	var k := 5.5 / HudMinimap.PIN_R
	check(at.position.is_equal_approx(Vector2(100, 100) - HudMinimap.PIN_TIP * k), "its tip on the point: %s" % at)
	check(absf(at.size.y - pic.get_height() * k) < 0.01, "scaled with the radius")
	check(at.end.y > 100.0 and at.end.y < 102.0, "ending just under the tip")
