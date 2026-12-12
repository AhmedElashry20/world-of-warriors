extends TestCase
## Case Run (the sixth mode): the case is picked up by walking over it, carried home for a point,
## dropped where its carrier falls, sent back after lying untouched, and reaches clients intact.


func _run() -> CaseRun:
	return CaseRun.new(Vector2(0, 0), Vector2(-50, 0), Vector2(50, 0))


func test_picked_up_by_walking_over_it() -> void:
	var c := _run()
	check(c.tick(0.1, [[7, 0, Vector3(10, 0, 0), true]]).is_empty(), "nobody near: nothing happens")
	var out := c.tick(0.1, [[7, 0, Vector3(1.0, 0, 0.5), true]])
	check_eq(out.get("picked", 0), 7, "walking over it picks it up")
	check_eq(c.holder, 7, "they carry it")


func test_knocked_down_cannot_pick_up() -> void:
	var c := _run()
	check(c.tick(0.1, [[7, 0, Vector3(0.5, 0, 0), false]]).is_empty(), "a knocked-down soldier does not take it")
	check_eq(c.holder, 0, "still on the ground")


func test_brought_home_scores_and_resets() -> void:
	var c := _run()
	c.tick(0.1, [[7, 1, Vector3(0, 0, 0), true]])
	c.tick(0.1, [[7, 1, Vector3(-48, 0, 0), true]])
	check_eq(c.holder, 7, "the enemy's home does not take it in")
	var out := c.tick(0.1, [[7, 1, Vector3(47, 0, 0), true]])
	check_eq(out.get("home", []), [7, 1], "their own home brings it in")
	check_eq(c.holder, 0, "nobody carries it after")
	check_near(c.pos.x, 0.0, "it is back at the landmark")


func test_dropped_where_carrier_falls_then_returns() -> void:
	var c := _run()
	c.tick(0.1, [[7, 0, Vector3(0, 0, 0), true]])
	c.tick(0.1, [[7, 0, Vector3(20, 0, 5), true]])
	var out := c.tick(0.1, [[7, 0, Vector3(20, 0, 5), false]])
	check_eq(out.get("dropped", 0), 7, "a fallen carrier drops it")
	check_near(c.pos.x, 20.0, "it lies where they fell")
	var back := false
	var t := 0.0
	while t < CaseRun.IDLE_RETURN + 1.0 and not back:
		back = c.tick(0.5, []).has("back")
		t += 0.5
	check(back, "left untouched it goes back")
	check_near(c.pos.x, 0.0, "back at the landmark")


func test_carrier_is_shown_every_few_seconds() -> void:
	var c := _run()
	c.tick(0.1, [[7, 0, Vector3(0, 0, 0), true]])
	var pings := 0
	for i in 40:
		if c.tick(0.25, [[7, 0, Vector3(5, 0, 0), true]]).has("ping"):
			pings += 1
	check(pings >= 2 and pings <= 3, "about one ping per %d s over 10 s (got %d)" % [int(CaseRun.PING_EVERY), pings])


func test_array_round_trip() -> void:
	var c := _run()
	c.tick(0.1, [[9, 0, Vector3(0.3, 0, 0), true]])
	c.tick(0.1, [[9, 0, Vector3(3, 1, 4), true]])
	var d := CaseRun.from_array(c.to_array())
	check_eq(d.holder, 9, "holder")
	check_near(d.pos.z, 4.0, "position")
	check_near(d.homes[1].x, 50.0, "homes")
