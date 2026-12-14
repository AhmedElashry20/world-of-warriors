extends TestCase
## The nearby list (HudNearby), as PUBG Mobile's loot list: a dark card a row with a gap between,
## the picture on a tile coloured by the item's level, and a tap on a row takes that row's item.


func test_rows_tiles_and_taps() -> void:
	var s := 1.5
	var r0 := HudNearby.row_rect(0, 300.0, s)
	var r1 := HudNearby.row_rect(1, 300.0, s)
	check(r1.position.y - r0.end.y > 0.0, "a gap between two rows (%s px)" % (r1.position.y - r0.end.y))
	check(HudNearby.row_at(r0.get_center().y, s) == 0 and HudNearby.row_at(r1.get_center().y, s) == 1, "a tap on a row's card takes that row")
	check(HudNearby.row_at(0.0, s) == -1, "above the list takes nothing")
	check(HudNearby.tile_color(1).a < 0.1 and HudNearby.tile_color(0).a < 0.1, "plain gear and no level: a plain dark tile")
	var blue := HudNearby.tile_color(2)
	var purple := HudNearby.tile_color(3)
	check(blue.b > blue.r and purple.r > purple.g and blue != purple, "level 2 blue, level 3 purple")


## A level is the same colour on the ground (the nearby list) as in the bag.
func test_level_colours_match_the_bag() -> void:
	for level in [1, 2, 3]:
		check(HudNearby.level_color(level) == HudBackpack.level_color(level), "level %d the bag's colour" % level)
	check(HudNearby.level_color(0).a == 0.0, "no level: no band")
