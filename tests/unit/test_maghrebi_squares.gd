extends TestCase

## The squares' paving (styles/maghrebi.gd _plaza_ground, part 21): a light grey limestone, not the
## sandstone set's yellow-brown; cut by the car roads only, not by the footpaths across it.

const MaghrebiStyle := preload("res://scenes/maps/styles/maghrebi.gd")


func test_the_slabs_are_grey() -> void:
	# (The set's mean colour, CityMap.WALL_MEANS, times the tint.)
	var mean := Color(0.297, 0.243, 0.147)
	var old := Color(mean.r * MaghrebiStyle.SQUARE_TINT.r, mean.g * MaghrebiStyle.SQUARE_TINT.g, mean.b * MaghrebiStyle.SQUARE_TINT.b)
	var now := Color(mean.r * MaghrebiStyle.SQUARE_GREY.r, mean.g * MaghrebiStyle.SQUARE_GREY.g, mean.b * MaghrebiStyle.SQUARE_GREY.b)
	check(old.b / old.r < 0.5, "part 8's slabs were yellow-brown (blue %.2f of red)" % (old.b / old.r))
	check(now.b / now.r > 0.75 and now.b / now.r < 1.0, "now a warm light grey (blue %.2f of red)" % (now.b / now.r))
	check(now.get_luminance() > old.get_luminance() * 0.75 and now.get_luminance() < old.get_luminance() * 1.05,
			"a little darker than before, not blown out in the sun (%.3f, was %.3f)" % [now.get_luminance(), old.get_luminance()])
	check(MaghrebiStyle.SQUARE_SAND < 0.15, "less drifted sand on it")


func test_only_car_roads_cut_it() -> void:
	var map: CityMap = load("res://scenes/maps/city_map.gd").new()
	map.data = {"streets": [
		{"kind": "footway", "width": 2.0, "pts": [[0.0, 0.0], [10.0, 0.0]]},
		{"kind": "pedestrian", "width": 4.0, "pts": [[0.0, 5.0], [10.0, 5.0]]},
		{"kind": "residential", "width": 7.0, "pts": [[0.0, 10.0], [10.0, 10.0], [20.0, 10.0]]},
	]}
	var segs := MaghrebiStyle._car_segments(map, Vector2.ZERO, 100.0)
	check(segs.size() == 2, "the residential street's two pieces only (%d)" % segs.size())
	check(is_equal_approx(float(segs[0][2]), 7.0), "with its width")
	check(MaghrebiStyle._car_segments(map, Vector2(500, 500), 100.0).is_empty(), "none out of reach")
	map.free()
