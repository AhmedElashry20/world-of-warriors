extends TestCase
## The caravan (CaravanSim, docs/IDEAS.md 5): its road, its walk, its camels, who is paid.


func _flat(_x: float, _z: float) -> float:
	return 0.0


func _road() -> CaravanSim:
	var pts := CaravanSim.densify([Vector3(0, 0, 0), Vector3(100, 0, 0), Vector3(100, 0, 60)], _flat)
	return CaravanSim.make(7, pts)


func test_a_road_every_few_metres_on_the_ground() -> void:
	var pts := CaravanSim.densify([Vector3(0, 5, 0), Vector3(40, 9, 0)], func(x: float, _z: float) -> float: return x * 0.1)
	check(pts.size() == 11, "40 m: a point every STEP m (%d)" % pts.size())
	check(is_equal_approx(pts[5].y, 2.0) and is_equal_approx(pts[10].y, 4.0), "each on the ground")
	var c := _road()
	check(is_equal_approx(c.length(), 160.0), "its length (%.1f m)" % c.length())
	check(c.point_at(130.0).is_equal_approx(Vector3(100, 0, 30)), "a point along it: round the corner")


func test_walks_at_its_pace_and_arrives() -> void:
	var c := _road()
	var start := c.distance
	check(is_equal_approx(start, (CaravanSim.CAMELS - 1) * CaravanSim.SPACING), "it starts with all its camels on the road")
	c.step(10.0)
	check(is_equal_approx(c.distance - start, CaravanSim.SPEED * 10.0), "a camel's walk: %.1f m in 10 s" % (c.distance - start))
	var arrived := false
	for i in 200:
		if c.step(1.0):
			arrived = true
			break
	check(arrived and c.state == CaravanSim.State.ARRIVED and is_equal_approx(c.distance, c.length()), "it arrives at the road's end")
	check(not c.step(1.0), "once")
	var r := _road()
	r.state = CaravanSim.State.RAIDED
	var at := r.distance
	r.step(5.0)
	check(r.distance == at, "stopped, it walks no more")


func test_its_camels_in_a_string() -> void:
	var c := _road()
	c.distance = 50.0
	for i in CaravanSim.CAMELS:
		var cam: Array = c.camel(i)
		check((cam[0] as Vector3).is_equal_approx(Vector3(50.0 - i * CaravanSim.SPACING, 0, 0)), "camel %d SPACING behind the one before" % i)
	check(is_equal_approx(c.heading_at(50.0), -PI * 0.5), "facing the way it goes (+x)")


func test_paid_once_each() -> void:
	var a := CaravanSim.txn(7, 3, "escort")
	check(a == CaravanSim.txn(7, 3, "escort"), "the same payment, the same id")
	check(a != CaravanSim.txn(7, 4, "escort") and a != CaravanSim.txn(8, 3, "escort") and a != CaravanSim.txn(7, 3, "raid"), "another player, caravan or kind: another")


func test_the_same_caravan_everywhere() -> void:
	var c := _road()
	c.distance = 77.0
	c.tick = 555
	var d := CaravanSim.from_array(c.to_array())
	check(d.id == 7 and d.tick == 555 and is_equal_approx(d.distance, 77.0) and d.lead().is_equal_approx(c.lead()), "as sent")
	check(CaravanSim.from_array([1, PackedVector3Array([Vector3.ZERO]), 0, 0, 0]) == null, "a road of one point is no caravan")


func test_a_payment_is_taken_once() -> void:
	var c := cfg()
	var ch := CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)
	var t := CaravanSim.txn(3, 1, "escort")
	check(ch.take_payment(t, 150.0, c) and is_equal_approx(ch.xp, 150.0) or ch.level > 1, "paid")
	var xp := ch.xp
	var lv := ch.level
	check(not ch.take_payment(t, 150.0, c) and ch.xp == xp and ch.level == lv, "the same payment again: nothing")
	var back := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())), c)
	check(not back.take_payment(t, 150.0, c), "nor after a save")
