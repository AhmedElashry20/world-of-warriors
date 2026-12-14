extends TestCase
## Steps on a house's rug are soft and carry less far: a cue to creep up on someone inside.

const RANGE := preload("res://scenes/range/range.gd")


func test_a_rug_step_is_soft() -> void:
	var rug := RangeFx.step_sound_for("rug", true)
	check(String(rug[0]).begins_with("footstep_grass_"), "a rug: the soft brush, not boots on tile (%s)" % rug[0])
	check(float(rug[2]) <= -8.0, "and much quieter (%.0f dB)" % rug[2])
	var tile := RangeFx.step_sound_for("stone", true)
	check(String(tile[0]).begins_with("footstep_tile_"), "the bare floor beside it: tile")
	check_eq(RangeFx.step_dust("rug"), 0.0, "no dust off a rug")
	check(RANGE.RUG_HEARD < 0.6, "marked round the crosshair from under half as far")
