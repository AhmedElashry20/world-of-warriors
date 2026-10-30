extends TestCase
## Free-for-all spawns (the range's `farthest`): of the places a body could start at, the one
## whose nearest other living body is farthest.

const RANGE := preload("res://scenes/range/range.gd")


func test_farthest_from_the_nearest() -> void:
	var places := PackedVector3Array([Vector3(0, 0, 0), Vector3(50, 0, 0), Vector3(20, 0, 0)])
	var others := PackedVector3Array([Vector3(2, 0, 0)])
	check_eq(RANGE.farthest(places, others), Vector3(50, 0, 0), "the place farthest from the one enemy")
	# Two enemies: 50 is 8 m from the one at 42, 20 is 18 m from both: 20 is safer.
	others.append(Vector3(42, 0, 0))
	check_eq(RANGE.farthest(places, others), Vector3(20, 0, 0), "the nearest enemy decides, not the average")
	check_eq(RANGE.farthest(places, PackedVector3Array()), Vector3(0, 0, 0), "nobody else: the first place")
