extends TestCase
## SpawnDeal: a team's places at the start of play, never two on one.

## The town's first team's points (Range.TEAM_SPAWNS): six, two of them 2.5 m apart.
const TOWN := [Vector3(-62, 0.1, -1), Vector3(-62, 0.1, 1.5), Vector3(-55, 0.1, 0), Vector3(-48, 0.1, -1.5),
	Vector3(-1.5, 0.1, -62), Vector3(1.5, 0.1, -55)]


## Metres over the ground between the two nearest of `places`.
func _nearest_pair(places: Array) -> float:
	var best := INF
	for i in places.size():
		for j in range(i + 1, places.size()):
			var a: Vector3 = places[i]
			var b: Vector3 = places[j]
			best = minf(best, Vector2(a.x - b.x, a.z - b.z).length())
	return best


func test_a_point_each_while_they_last() -> void:
	var p := SpawnDeal.places(TOWN, 6)
	check_eq(p.size(), 6, "six members, six places")
	for i in 6:
		check(p[i] == TOWN[i], "member %d on point %d" % [i, i])
	check_eq(SpawnDeal.places(TOWN, 3).size(), 3, "fewer members than points: a point each")
	check_eq(SpawnDeal.places([], 4).size(), 0, "no points: no places (the caller asks elsewhere)")


func test_more_members_than_points_stand_beside() -> void:
	var p := SpawnDeal.places(TOWN, 8)
	check_eq(p.size(), 8, "eight members, eight places")
	check(_nearest_pair(p) >= SpawnDeal.BESIDE - 0.02, "no two within %.1f m (nearest pair %.2f m)" % [SpawnDeal.BESIDE, _nearest_pair(p)])
	var reach := SpawnDeal.BESIDE * SpawnDeal.RINGS + 0.01
	check(p[6] != TOWN[0] and p[6].distance_to(TOWN[0]) < reach, "the seventh beside the first point, not on it")
	check(p[7] != TOWN[1] and p[7].distance_to(TOWN[1]) < reach, "the eighth beside the second")
	check(is_equal_approx(p[6].y, TOWN[0].y) and is_equal_approx(p[7].y, TOWN[1].y), "at their points' height")
	check(SpawnDeal.BESIDE > 1.4, "further apart than a tag's reach (Range.TAG_REACH, 1.4 m)")
	# Twenty on six points: three rounds beside the points, still no two together.
	var crowd := SpawnDeal.places(TOWN, 20)
	check_eq(crowd.size(), 20, "twenty members, twenty places")
	check(_nearest_pair(crowd) >= SpawnDeal.BESIDE - 0.02, "twenty on six points: no two together (nearest pair %.2f m)" % _nearest_pair(crowd))


func test_only_places_the_map_allows() -> void:
	# A wall along the east of every point: only places not east of it can be stood on.
	var west_only := func(pt: Vector3, at: Vector3) -> bool: return at.x <= pt.x + 0.01
	var p := SpawnDeal.places(TOWN, 12, west_only)
	check(_nearest_pair(p) >= SpawnDeal.BESIDE - 0.02, "no two together with half the places shut (nearest pair %.2f m)" % _nearest_pair(p))
	for i in range(6, 12):
		check(p[i].x <= TOWN[i % 6].x + 0.01, "member %d is not east of their point" % i)
	# Nowhere beside a point can be stood on: the point itself, as before (no one left without a place).
	var nowhere := func(_pt: Vector3, _at: Vector3) -> bool: return false
	var q := SpawnDeal.places(TOWN, 8, nowhere)
	check(q[6] == TOWN[0] and q[7] == TOWN[1], "nowhere to stand beside: on the point, as before")


func test_one_point_and_a_crowd() -> void:
	var one := [Vector3(10, 0, 10)]
	var nine := SpawnDeal.places(one, 9)
	check(_nearest_pair(nine) >= SpawnDeal.BESIDE - 0.02, "nine on one point: one on it, eight round it (nearest pair %.2f m)" % _nearest_pair(nine))
	# Past what the rings round a point hold, the point again rather than no place at all.
	var many := SpawnDeal.places(one, 30)
	check_eq(many.size(), 30, "thirty on one point: a place each")
	check(many.count(one[0]) > 1, "the last of them on the point, as before")


func test_the_same_deal_every_time() -> void:
	check(SpawnDeal.places(TOWN, 14) == SpawnDeal.places(TOWN, 14), "the same points and count: the same places (no dice in it)")
