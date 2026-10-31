extends TestCase
## Feet that keep to the ground: at every speed the blended walk / run / sprint clips, at the rate
## SoldierModel.gait gives, travel as fast as the body does, and nothing jumps from one speed to
## the next. (A 2 m/s jog used to move its feet at 1.3 m/s: the body slid over the ground.)


## How fast the clips carry the body at blend `b` and `rate`: between two moving clips, the speed
## between theirs; below the walk, the walk's share of the idle-walk mix.
func _travel(g: Vector2, clips: Array) -> float:
	var speeds := [0.0] + clips
	var i := clampi(floori(g.x), 0, speeds.size() - 2)
	var t := g.x - float(i)
	return lerpf(speeds[i], speeds[i + 1], t) * g.y


func test_feet_keep_to_the_ground() -> void:
	for clips: Array in [[1.4, 3.6, 6.0], [1.3, 3.6]]:
		var worst := 0.0
		var at := 0.0
		var s: float = float(clips[0]) * 0.5
		while s <= float(clips[-1]):
			var g := SoldierModel.gait(s, clips)
			var off := absf(_travel(g, clips) - s)
			if off > worst:
				worst = off
				at = s
			s += 0.05
		check(worst < 0.01, "clips %s: the feet travel as fast as the body from a slow walk to the top speed (worst %.3f m/s off, at %.2f m/s)" % [clips, worst, at])


func test_no_jumps() -> void:
	var clips := [1.4, 3.6, 6.0]
	var prev := SoldierModel.gait(0.0, clips)
	var biggest := Vector2.ZERO
	var s := 0.01
	while s < 7.0:
		var g := SoldierModel.gait(s, clips)
		biggest = biggest.max((g - prev).abs())
		prev = g
		s += 0.01
	check(biggest.x < 0.05 and biggest.y < 0.05, "the blend and the rate move smoothly with the speed (largest steps %.3f, %.3f)" % [biggest.x, biggest.y])
	check(SoldierModel.gait(0.0, clips) == Vector2(0.0, 1.0), "standing: the idle at its own rate")
	check(SoldierModel.gait(7.5, clips).y <= 1.4, "faster than a sprint: the sprint sped up, at most x1.4")


func test_the_soldiers_own_clip_speeds() -> void:
	# Measured from the clips themselves (the root's travel over a loop), not the old fixed numbers.
	for female: bool in [false, true]:
		var sp := SoldierModel.gait_speeds(SoldierModel._load_library(female))
		check(sp[0] < sp[1] and sp[1] < sp[2], "walk < run < sprint (%s)" % [sp])
		check(absf(float(sp[1]) - 2.88) < 0.1 and absf(float(sp[2]) - 5.83) < 0.1, "the run and sprint clips' own speeds (%s)" % [sp])
		check(absf(float(sp[0]) - (1.21 if female else 1.01)) < 0.1, "the walk clip's own speed (%s)" % [sp])

