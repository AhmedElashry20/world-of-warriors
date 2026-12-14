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
