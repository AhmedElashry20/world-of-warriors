extends TestCase
## Your own kill under the crosshair (part 47): springs in, stays, fades, then is gone.


func test_look_over_time() -> void:
	check_eq(KillBanner.look_at(-1.0).x, -1.0, "not shown before a kill")
	var start := KillBanner.look_at(0.0)
	check(start.x > 1.2 and start.y == 0.0, "starts big and unseen")
	var held := KillBanner.look_at(KillBanner.POP + 0.5)
	check(held == Vector2(1.0, 1.0), "then its size, fully seen")
	var fading := KillBanner.look_at(KillBanner.POP + KillBanner.HOLD + KillBanner.FADE * 0.5)
	check(fading.x == 1.0 and fading.y > 0.4 and fading.y < 0.6, "fading out")
	check_eq(KillBanner.look_at(KillBanner.POP + KillBanner.HOLD + KillBanner.FADE).x, -1.0, "then over")


func test_show_and_hide() -> void:
	var b := KillBanner.make()
	check(not b.visible, "hidden until a kill")
	b.show_kill("p", 3, true)
	check(b.visible and b.count == 3 and b.head and b.victim == "p", "shows the kill")
	b._process(KillBanner.POP + KillBanner.HOLD + KillBanner.FADE + 0.1)
	check(not b.visible, "gone after its time")
	b.show_kill("q", 4, false)
	check(b.visible and b.victim == "q", "a new kill shows it again")
	b.free()
