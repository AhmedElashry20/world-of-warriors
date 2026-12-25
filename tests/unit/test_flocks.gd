extends TestCase
## The city's pigeons (Flocks): where they feed, who puts them up, when they come down.


func test_who_puts_them_up() -> void:
	var f := Flocks.new()
	f.add(Vector2(0, 0), 12.0)
	f.add(Vector2(60, 0), 12.0)
	check(Flocks.reach_of(0.0, false, false, false) == 0.0, "standing still, no one")
	check(Flocks.reach_of(6.0, true, false, false) > Flocks.reach_of(4.5, false, false, false), "running harder, from further off")
	check(Flocks.reach_of(1.5, false, true, false) < 1.5, "crouched, one goes right by them")
	check_eq(f.startled(Vector3(5, 0, 0), Flocks.reach_of(4.5, false, false, false)), PackedInt32Array([0]), "a runner 5 m off")
	check(f.startled(Vector3(5, 0, 0), Flocks.reach_of(1.5, false, true, false)).is_empty(), "not one who crouches there")
	check_eq(f.startled(Vector3(30, 0, 0), Flocks.SHOT).size(), 2, "a shot between them, both")


func test_up_and_down_again() -> void:
	var f := Flocks.new()
	f.add(Vector2.ZERO, 12.0)
	f.rise(0)
	check(not f.down(0) and f.startled(Vector3.ZERO, 10.0).is_empty(), "in the air")
	f.tick(Flocks.UP + 0.1)
	check(f.down(0) and not f.can_rise(0), "down, and left in peace a while")
	f.tick(Flocks.CALM)
	check(f.can_rise(0), "then as before")
	f.rise(0)
	f.settle()
	check(f.can_rise(0), "a new match: all on the ground")


func test_apart_and_under_a_clear_sky() -> void:
	var spots: Array = []
	for i in 40:
		spots.append([Vector2(i * 10.0, 0.0), float((i * 7) % 11)])
	var f := Flocks.choose(spots, func(at: Vector2) -> float: return INF if at.x > 300.0 else (60.0 if at.x < 50.0 else 8.0))
	check(f.places.size() >= 4, "several (%d)" % f.places.size())
	for i in f.places.size():
		check(f.places[i][0].x >= 50.0 and f.places[i][0].x <= 300.0, "not by a tower nor where it cannot feed")
		check_near(float(f.places[i][1]), 8.0 + Flocks.OVER, "over the roofs", 0.01)
		for k in i:
			check((f.places[i][0] as Vector2).distance_to(f.places[k][0]) >= Flocks.APART, "apart")
	var again := Flocks.choose(spots, func(at: Vector2) -> float: return INF if at.x > 300.0 else (60.0 if at.x < 50.0 else 8.0))
	check(again.places == f.places, "the same on the server and on a client")


func test_the_bird_stands_on_the_ground() -> void:
	var box := FlockView.bird().get_aabb()
	check(absf(box.position.y) < 0.005 and box.size.y < 0.3 and box.size.z > 0.3, "a pigeon's size (%s)" % box)
