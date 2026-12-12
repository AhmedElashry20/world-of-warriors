class_name StrafeLegs
extends RefCounted
## Moving sideways or backwards while facing ahead, as others see it (presentation only). There are
## no sidestep or backpedal clips, only walking and running forwards: the legs walked straight ahead
## while the body slid sideways under them (or backwards, the feet stepping the wrong way). Now the
## legs and hips turn towards the way the body is going, up to LEG_MAX, the chest turning back to
## the aim above them (the twist the spine already takes, TurnTwist); going backwards (more than
## BACK_FROM off the facing), the legs face ahead and the clip plays backwards.

## (1.3, 74 degrees, before Dec 12: running straight to the side the run's feet went 16 degrees off
## the way and skidded across at 0.55 to 1.1 m/s, tools/foot_slide.gd -- way=90; at 86 degrees,
## 0.1 to 0.35, the chest still turned back square to the aim.)
const LEG_MAX := 1.5
const BACK_FROM := 1.95


## For a body moving at `move_angle` radians off its facing (0 ahead, + to the left), the legs' turn
## off the facing (radians, + left) and whether the clip plays backwards.
static func legs(move_angle: float) -> Dictionary:
	var a := wrapf(move_angle, -PI, PI)
	if absf(a) <= BACK_FROM:
		return {"turn": clampf(a, -LEG_MAX, LEG_MAX), "backward": false}
	return {"turn": clampf(wrapf(a - PI, -PI, PI), -LEG_MAX, LEG_MAX), "backward": true}
