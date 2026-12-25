extends TestCase
## The sun through the covered souqs' roofs (SouqLight) and Damascus's vaults made whole.


func test_short_openings_are_vaulted_over() -> void:
	var map := CityMap.new()
	map.data = {"buildings": []}
	var along := Vector2(1, 0)
	var bay := func(k: int, span: float) -> Dictionary:
		return {"at": Vector2(k * 4.0, 0), "p": Vector2(k * 4.0, 0), "off": 0.0, "across": Vector2(0, 1), "along": along, "span": span, "step": 4.0, "y": 6.0}
	var none := func(k: int) -> Dictionary:
		return {"none": true, "p": Vector2(k * 4.0, 0), "along": along, "step": 4.0}
	var bays: Array = []
	for k in 20:
		bays.append(none.call(k) if k in [3, 4, 5] or k > 8 and k < 18 else bay.call(k, 8.0 if k < 6 else 10.0))
	DamasceneStyle.close_vaults(map, bays)
	check(range(0, 9).all(func(k: int) -> bool: return not bays[k].is_empty()), "three bays with one wall are roofed")
	check(range(9, 18).all(func(k: int) -> bool: return bays[k].is_empty()), "nine are open to the sky")
	check(float(bays[4]["span"]) >= 8.0 and float(bays[4]["span"]) <= 10.0, "their width between the two (%.1f)" % float(bays[4]["span"]))
	for k in range(1, 9):
		check(absf(float(bays[k]["span"]) - float(bays[k - 1]["span"])) < 0.01, "one roof, not hoops of every size")
	map.free()


func test_beams_only_under_a_high_sun() -> void:
	var map := CityMap.new()
	map.data = {"buildings": []}
	map.set_meta("souq_vault_xforms", [Transform3D(Basis.IDENTITY, Vector3(3, 6, 3)), Transform3D(Basis.IDENTITY, Vector3(3, 6, 7))])
	var holes := SouqLight.holes(map)
	check_eq(holes.size(), SouqLight.BAY_HOLES * 2, "the vault's holes")
	check(holes == SouqLight.holes(map), "the same ones every time")
	check(holes.all(func(h: Array) -> bool: return (h[0] as Vector3).y > 7.0 and (h[0] as Vector3).y < 10.6), "up in the iron")
	var noon := Vector3(0.3, 0.8, 0.2).normalized()
	check_eq(SouqLight.light(map, noon, Color.WHITE, 1.5, 0), SouqLight.BAY_BEAMS * 2, "a beam from each of the bigger ones")
	check(map.get_node_or_null("SouqLight") != null and map.get_node("SouqLight").get_child_count() <= 2, "in a mesh or two")
	check_eq(SouqLight.light(map, Vector3(0.9, 0.2, 0.0).normalized(), Color.WHITE, 1.5, 0), 0, "none with the sun low")
	check(map.get_node_or_null("SouqLight") == null, "and the old ones gone")
	check_eq(SouqLight.light(map, noon, Color.WHITE, 0.3, 0), 0, "none under the moon")
	map.free()


func test_a_beam_ends_on_the_ground() -> void:
	var map := CityMap.new()
	map.data = {"buildings": []}
	var end := SouqLight.beam_end(map, Vector3(0, 8, 0), Vector3(0.6, -0.8, 0.0))
	check(end[1] and absf((end[0] as Vector3).y) < 0.01 and absf((end[0] as Vector3).x - 6.0) < 0.05, "8 m up, 6 m on (%s)" % end[0])
	map.free()


func test_no_beam_hangs_where_a_canopy_fell() -> void:
	var map := CityMap.new()
	var ring := [[0, 0], [10, 0], [10, 8], [0, 8]]
	map.data = {"buildings": [{"kind": "roof", "height": 6.0, "poly": ring}]}
	map._fall_by_corner[Vector2.ZERO] = 0
	var noon := Vector3(0.2, 0.9, 0.1).normalized()
	check(SouqLight.light(map, noon, Color.WHITE, 1.5, 0) > 3, "the sun through a canopy's gaps")
	map._falling[0] = [0.0, 0.0]
	SouqLight.canopy_falls(map)
	await Engine.get_main_loop().process_frame
	check(map.get_node_or_null("SouqLight") == null, "gone with it")
	map.free()
