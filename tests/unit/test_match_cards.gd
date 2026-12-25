extends TestCase
## The all-matches screen, as PUBG Mobile's mode screen: every place is a card with its picture on
## top, its name over the foot of the picture, and its modes in a row under it (the team match lit).


func test_place_card_has_picture_name_and_modes() -> void:
	var menu: Control = load("res://scenes/main_menu/main_menu.gd").new()
	var card: PanelContainer = menu.match_card("riyadh", "Riyadh")
	check(card.name == "Card_riyadh", "the card is named after its place (%s)" % card.name)
	var col := card.get_child(0) as VBoxContainer
	check(col != null and col.get_child_count() == 2, "a picture band and a row of modes")
	var band := col.get_child(0) as Control
	check(band.clip_contents and is_equal_approx(band.custom_minimum_size.y, menu.CARD_ART_H), "the picture keeps to its band")
	var title: Label = null
	for c in band.get_children():
		if c is Label:
			title = c
	check(title != null and title.text == "Riyadh", "the name sits on the picture")
	check(band.get_child_count() >= 3, "picture (or dark band), shade and name")
	var modes := col.get_child(1) as HBoxContainer
	check(modes != null and modes.get_child_count() == 7, "seven modes under it (%d)" % (modes.get_child_count() if modes else -1))
	var town: PanelContainer = menu.match_card("town", "Town")
	var tband := (town.get_child(0) as VBoxContainer).get_child(0) as Control
	check(not (tband.get_child(0) is ColorRect), "the town has a picture too, not a bare band")
	town.free()
	card.free()
	menu.free()
