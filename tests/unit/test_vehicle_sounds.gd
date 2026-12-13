extends TestCase
## The cars' doors, starter, squeal and crashes, and the fists' swish and thump (2026-12-13).


func test_a_wall_at_speed_is_a_crash() -> void:
	check(Vehicle.crash_strength(18.0, 0.0, 0.05) > 0.8, "flat out into a wall: a hard crash")
	check(Vehicle.crash_strength(8.0, 0.0, 0.05) > 0.0, "at 30 km/h: a crash")
	check(Vehicle.crash_strength(8.0, 0.0, 0.05) < Vehicle.crash_strength(18.0, 0.0, 0.05), "softer, slower")
	check_eq(Vehicle.crash_strength(4.0, 0.0, 0.05), 0.0, "a bump at walking pace is none")
	# Braking hard (Vehicle.BRAKE) at the server's rate of updates, and stopping with it.
	check_eq(Vehicle.crash_strength(18.0, 18.0 - Vehicle.BRAKE * 0.05, 0.05), 0.0, "braking is no crash")
	check_eq(Vehicle.crash_strength(1.2, 0.0, 0.05), 0.0, "coming to a stop is no crash")
	# A steady speed sent for a while, then the wall: the gap capped, still a crash.
	check(Vehicle.crash_strength(19.0, 0.0, 0.25) > 0.0, "after a long steady stretch")


func test_hard_braking_squeals() -> void:
	check(Vehicle.skid_level(18.0, 18.0 - Vehicle.BRAKE * 0.05, 0.05) > 0.3, "braking hard at speed")
	check_eq(Vehicle.skid_level(18.0, 18.0 - Vehicle.COAST * 0.05, 0.05), 0.0, "coasting is quiet")
	check_eq(Vehicle.skid_level(3.0, 3.0 - Vehicle.BRAKE * 0.05, 0.05), 0.0, "slow: no squeal")
	check_eq(Vehicle.skid_level(10.0, 11.0, 0.05), 0.0, "speeding up: none")


func test_doors_and_the_starter() -> void:
	var ch := Vehicle.seat_changes([0, 0, 0, 0], [5, 0, 0, 0])
	check(ch[0] == 1 and ch[1], "a driver in: a door and the starter")
	ch = Vehicle.seat_changes([5, 0, 0, 0], [5, 6, 7, 0])
	check(ch[0] == 2 and not ch[1], "two passengers in: two doors, no starter")
	ch = Vehicle.seat_changes([5, 6, 0, 0], [0, 6, 0, 0])
	check(ch[0] == 1 and not ch[1], "the driver out: a door")
	ch = Vehicle.seat_changes([5, 0, 0, 0], [5, 0, 0, 0])
	check(ch[0] == 0 and not ch[1], "nothing changed: nothing")


func test_punches_land_in_reach_and_in_front() -> void:
	var eye := Vector3(0, 1.6, 0)
	var look := Vector3.FORWARD
	check(RangeFx.punch_lands(eye, look, Vector3(0, 1.25, -1.2)), "a body square in front, in reach")
	check(not RangeFx.punch_lands(eye, look, Vector3(0, 1.25, -3.0)), "too far")
	check(not RangeFx.punch_lands(eye, look, Vector3(1.4, 1.25, -0.3)), "beside, not in front")
	check(not RangeFx.punch_lands(eye, look, Vector3(0, 1.25, 1.0)), "behind")


func test_the_sounds_are_there() -> void:
	var sounds := RangeFx.load_sounds()
	for n in ["car_start", "car_skid", "car_door_open", "car_door_close", "car_crash_1", "car_crash_2", "car_crash_3",
			"punch_swish_1", "punch_swish_2", "punch_swish_3", "punch_hit_1", "punch_hit_2", "punch_hit_3", "punch_hit_4"]:
		check(sounds.has(n), n)
	var skid: AudioStreamWAV = load(Vehicle.SKID)
	check(skid != null and skid.loop_mode != AudioStreamWAV.LOOP_DISABLED, "the squeal loops (imported so)")
