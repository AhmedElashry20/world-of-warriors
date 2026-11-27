extends TestCase

## The parachute's flare (NetPlayer.FLARE_*): the last metres slow the touchdown, higher up
## nothing changes.


## Down from 20 m at `sink` m/s, stepped at 30 Hz: the speed down when the feet touch.
func _touchdown(sink: float) -> float:
	var vy := -sink
	var y := 20.0
	while y > 0.0:
		vy = NetPlayer.chute_down(vy, sink, y, 9.8, 1.0 / 30.0)
		y += vy / 30.0
	return -vy


func test_flare_slows_the_touchdown() -> void:
	for sink: float in [NetPlayer.CHUTE_FALL_SLOW, NetPlayer.CHUTE_FALL, NetPlayer.CHUTE_FALL_FAST]:
		var at := _touchdown(sink)
		check(at < 1.3, "coming down at %.1f m/s, the feet touch at %.2f m/s" % [sink, at])


func test_no_flare_higher_up() -> void:
	check(NetPlayer.flare(NetPlayer.FLARE_HEIGHT + 0.1) == 0.0, "no flare above its height")
	check(NetPlayer.flare(0.0) == 1.0, "the whole flare on the ground")
	for vy: float in [-7.0, -3.5, -1.0]:
		var old := move_toward(vy, -3.5, 4.0 * 0.05) if vy < -3.5 else maxf(vy - 9.8 * 0.05, -3.5)
		check(is_equal_approx(NetPlayer.chute_down(vy, 3.5, 30.0, 9.8, 0.05), old), "30 m up the sink is as before (from %.1f m/s)" % vy)
