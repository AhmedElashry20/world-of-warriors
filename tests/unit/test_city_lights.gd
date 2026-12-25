extends TestCase
## Shooting the city's lamps out and cutting a quarter's power (CityLights), and what the bots make of
## the dark.


static func _street() -> CityLights:
	var l := CityLights.new()
	l.add(Vector3(10, 5.75, 10), CityLights.STREET)
	l.add(Vector3(-20, 2.77, 10), CityLights.LANTERN)
	l.add(Vector3(40, 5.75, 10), CityLights.STREET)
	l.boxes[1] = [Vector3(30, 1.35, -5), Vector2(0, 1)]
	return l


func test_a_round_through_the_glass_and_no_other() -> void:
	var l := _street()
	var eye := Vector3(10, 1.7, -30)
	var at := (l.spots[0] - eye).normalized()
	check_eq(l.hit(eye, at, 200.0), 0, "aimed at the lamp: it")
	check_eq(l.hit(eye, at.rotated(Vector3.UP, 0.02), 200.0), -1, "80 cm wide of it: nothing")
	check_eq(l.hit(eye, at, 20.0), -1, "stopped by a wall before it: nothing")
	check_eq(l.hit(eye, -at, 200.0), -1, "fired the other way: nothing")
	var row := Vector3(-15, 5.75, 10)
	check_eq(l.hit(row, Vector3.RIGHT, 200.0), 0, "two in a line: the nearer")
	l.broken[0] = 1
	check_eq(l.hit(row, Vector3.RIGHT, 200.0), 2, "that one already out: the next")
	check_eq(Array(l.around(Vector3(-20, 0.2, 12), CityLights.BLAST)), [1], "a grenade under a lantern takes it")


func test_the_street_is_dark_without_its_lamp() -> void:
	var l := _street()
	check(l.light_at(Vector3(10, 0, 10)) > 0.6, "lit under the lamp")
	check(l.light_at(Vector3(10, 0, -20)) < 0.01, "dark 30 m off")
	l.broken[0] = 1
	check(l.light_at(Vector3(10, 0, 10)) < 0.01, "dark once it is out")
	l.restore()
	check(l.light_at(Vector3(10, 0, 10)) > 0.6, "a new match: whole again")


func test_a_quarters_power() -> void:
	var l := _street()
	check_eq(l.box_near(Vector3(30, 0, -4)), 1, "the box in reach")
	check_eq(l.box_near(Vector3(20, 0, -4)), -1, "not from 10 m")
	l.set_power(3, false)
	check(not l.is_lit(0) and not l.is_lit(2) and l.is_lit(1), "its own quarter's lamps, no other's")
	check_eq(l.light_at(Vector3(10, 0, 10)), 0.0, "and dark on its street")
	check(l.tick(CityLights.DARK_TIME - 1.0).is_empty(), "dark for its time")
	check_eq(Array(l.tick(1.5)), [3], "then the town puts it back")
	l.set_power(1, false)
	check_eq(l.box_near(Vector3(30, 0, -4)), -1, "a box rests after a use")
	l.tick(CityLights.BOX_REST + 0.1)
	check_eq(l.box_near(Vector3(30, 0, -4)), 1, "then can be used again")


func test_one_who_joins_gets_it_as_it_stands() -> void:
	var a := _street()
	check(a.is_whole(), "whole at first")
	a.broken[2] = 1
	a.set_power(0, false)
	var b := _street()
	b.from_array(a.to_array())
	check(b.broken == a.broken and b.power == a.power and not b.is_whole(), "the same on both")


func test_the_dark_hides_and_a_lamp_shows() -> void:
	check(AiSenses.light_sight(0.0) < 0.7, "far less far in the dark")
	check(AiSenses.light_sight(1.0) > 1.4, "further under a lamp")
	var day := AiSenses.sight_range_for(true, false, FpsMovement.STAND, false)
	check(AiSenses.sight_range_for(true, false, FpsMovement.STAND, true) * AiSenses.light_sight(1.0) < day, "never as far as by day")


## The server's city and a player's have the same lamps under the same numbers.
func test_the_server_and_a_player_count_the_same_lamps() -> void:
	var server := CityMap.new()
	server.build("dubai", true)
	server.set_night(true)
	var player := CityMap.new()
	player.build("dubai", false)
	player.set_night(true)
	check(server.lights.spots.size() > 100, "lamps on the server (%d)" % server.lights.spots.size())
	check(server.lights.spots == player.lights.spots and server.lights.kinds == player.lights.kinds, "the same lamps in the same order")
	check(server.lights.glows == player.lights.glows, "the same neon")
	check(server.lights.boxes == player.lights.boxes and not server.lights.boxes.has([]), "a power box in every quarter, the same one")
	# One out: its glare gone, the street under it dark in the picture, its neighbour's not.
	var i := 0
	var at := Vector2(player.lights.spots[i].x, player.lights.spots[i].z)
	var px := func() -> float:
		var uv := (at - Vector2(player.night_rect.x, player.night_rect.y)) * Vector2(player.night_rect.z, player.night_rect.w)
		var w := player.night_map.get_width()
		return player._night_bytes[(int(uv.y * player.night_map.get_height()) * w + int(uv.x * w)) * 4 + 3] / 255.0
	var before: float = px.call()
	player.lights.broken[i] = 1
	player.show_light(i)
	var t0 := Time.get_ticks_usec()
	player.repaint_lights(PackedInt32Array([i]))
	print("    a lamp out repainted in %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	check(before > 0.5 and px.call() < before * 0.6, "the street under it goes dark (%.2f to %.2f)" % [before, px.call()])
	check(player._glows[i] != null and not player.lights.is_lit(i), "its own glare known, and out")
	player.lights.set_power(player.lights.quarter_of(at), false)
	player.show_lights()
	check(px.call() < 0.01, "its quarter's power cut: nothing at all")
	server.free()
	player.free()
