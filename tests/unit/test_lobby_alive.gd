extends TestCase
## The lobby lives (the owner, Dec 14: "the player stands, it looks old, nothing happens"): the
## camera drifts slowly, the lantern flickers, the squad's places stand beside the soldier with a
## "+" over each, and the camera never lands far from where it rests.


func test_camera_drifts_a_little() -> void:
	var most := Vector3.ZERO
	var moved := 0.0
	var last := LobbyStage.drift(0.0)
	for i in 600:
		var d := LobbyStage.drift(i * 0.1)
		most = Vector3(maxf(most.x, absf(d.x)), maxf(most.y, absf(d.y)), maxf(most.z, absf(d.z)))
		moved = maxf(moved, d.distance_to(last) / 0.1)
		last = d
	check(most.x > 0.15 and most.x <= 0.3, "a sway across you can see (%.2f m)" % most.x)
	check(most.y <= 0.08 and most.z <= 0.15, "barely up and down, in and out")
	check(moved < 0.15, "slow (%.2f m/s at most)" % moved)


func test_lantern_flickers() -> void:
	var lo := 9.0
	var hi := 0.0
	for i in 400:
		var e := LobbyStage.lantern_energy(i * 0.025)
		lo = minf(lo, e)
		hi = maxf(hi, e)
	check(hi - lo > 0.3, "it flickers (%.2f to %.2f)" % [lo, hi])
	check(lo > 1.1 and hi < 2.1, "round its light, never out")


func test_squad_places_beside_you() -> void:
	check(LobbyStage.SQUAD_AT.size() == 3, "three places beside you (a squad of four)")
	for at: Vector3 in LobbyStage.SQUAD_AT:
		check(absf(at.x) >= LobbyStage.LINE_GAP and absf(at.x) < 4.0, "beside you, not on you (%.1f)" % at.x)
		check(at.z <= 0.0 and at.z > -2.0, "level with you or a step back (%.1f)" % at.z)


func test_place_button() -> void:
	var menu_script: GDScript = load("res://scenes/main_menu/main_menu.gd")
	var hits := [0]
	var b: Button = menu_script.place_button(func() -> void: hits[0] += 1)
	check(b.text == "+", "a plus")
	check(b.custom_minimum_size.x >= 48.0, "big enough for a thumb (%.0f)" % b.custom_minimum_size.x)
	b.pressed.emit()
	check(hits[0] == 1, "a press opens the squad screen")
	b.free()
