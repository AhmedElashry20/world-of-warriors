extends TestCase
## The compass reads headings clockwise from north (-Z); the minimap puts north up.


func test_compass_heading() -> void:
	var facing := func(dir: Vector3) -> float: return HudCompass.heading(Basis.looking_at(dir, Vector3.UP))
	check_near(facing.call(Vector3.FORWARD), 0.0, "facing -Z is north (0)")
	check_near(facing.call(Vector3.RIGHT), 90.0, "facing +X is east (90)")
	check_near(facing.call(Vector3.BACK), 180.0, "facing +Z is south (180)")
	check_near(facing.call(Vector3.LEFT), 270.0, "facing -X is west (270)")


func test_minimap_pixels() -> void:
	var c := HudMinimap.to_pixel(Vector3.ZERO)
	var north := HudMinimap.to_pixel(Vector3(0, 0, -10))
	var east := HudMinimap.to_pixel(Vector3(10, 0, 0))
	check(north.y < c.y and is_equal_approx(north.x, c.x), "north is up on the map image")
	check(east.x > c.x and is_equal_approx(east.y, c.y), "east is right")
	check_near((east - c).length() * HudMinimap.PX, 10.0, "ten metres are ten metres")
	check(HudMinimap.shade(5.0).v > HudMinimap.shade(0.0).v, "roofs are drawn lighter than the ground")
