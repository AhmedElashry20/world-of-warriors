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


## The circle's banner (as PUBG's): when a wait starts, as the wait passes 60, 30 and 10 s, and
## when the circle starts closing; nothing in between.
func test_zone_banner() -> void:
	var W := ShrinkingZone.State.WAITING
	var S := ShrinkingZone.State.SHRINKING
	check_eq(MatchHud.zone_banner(-1, W, INF, 90.0), ["match.zone_banner_wait", 90], "a new wait: closes in 1:30")
	check_eq(MatchHud.zone_banner(W, W, 75.0, 74.9), [], "in between: nothing")
	check_eq(MatchHud.zone_banner(W, W, 60.02, 59.99), ["match.zone_banner_wait", 60], "passing 60 s")
	check_eq(MatchHud.zone_banner(W, W, 10.01, 9.98), ["match.zone_banner_wait", 10], "passing 10 s")
	check_eq(MatchHud.zone_banner(W, S, 0.01, 0.0), ["match.zone_banner_closing", 0], "it starts closing")
	check_eq(MatchHud.zone_banner(S, S, 0.0, 0.0), [], "closing on: nothing new")


## The nearby list: which row a tap at `y` falls on, at 720 px and at twice that.
func test_nearby_rows() -> void:
	check_eq(HudNearby.row_at(1.0, 1.0), -1, "above the first row: none")
	check_eq(HudNearby.row_at(10.0, 1.0), 0, "the first row")
	check_eq(HudNearby.row_at(2.0 + HudNearby.ROW_H * 1.5, 1.0), 1, "the second row")
	check_eq(HudNearby.row_at((2.0 + HudNearby.ROW_H * 2.5) * 2.0, 2.0), 2, "the third row on a screen twice as tall")
