extends TestCase
## The lobby's yard (LobbyYard, Dec 25): the sun behind the soldier, the fire beside him, the town beyond.


func test_sun_behind_the_soldier() -> void:
	var s := LobbyYard.TOWARD_SUN
	check(s.z < 0.0 and absf(s.x) < absf(s.z), "the sun is behind him, in the picture")
	var up := rad_to_deg(asin(s.normalized().y))
	check(up > 8.0 and up < 20.0, "low, over the wall (%.0f degrees)" % up)


func test_fire_beside_not_on() -> void:
	for at: Vector3 in LobbyStage.SQUAD_AT + ([Vector3.ZERO] as Array[Vector3]):
		check(at.distance_to(LobbyYard.FIRE_AT) > 1.2, "nobody stands in the fire (%.1f m)" % at.distance_to(LobbyYard.FIRE_AT))
	var lo := 9.0
	var hi := 0.0
	for i in 600:
		var e := LobbyYard.flicker(i / 30.0)
		lo = minf(lo, e)
		hi = maxf(hi, e)
	check(lo > 1.2 and hi < 3.0 and hi - lo > 0.6, "it flickers and never goes out (%.1f to %.1f)" % [lo, hi])


func test_town_is_one_draw() -> void:
	var town := LobbyYard.skyline()
	check(town.mesh.get_surface_count() == 1, "the whole town in one draw")
	check(town.mesh.get_aabb().position.z < -70.0 and town.mesh.get_aabb().end.z < -40.0, "far beyond the wall")
	town.free()
	var rays := LobbyYard.shafts()
	check(rays.get_child_count() == 4, "four shafts of light")
	rays.free()
