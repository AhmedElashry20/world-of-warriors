class_name AimAssist
extends RefCounted
## Aim assist for touch screens, as mobile shooters give it (Settings.aim_assist, on by default):
## with an enemy under the crosshair the look turns slower, so a thumb's swipe does not carry it off
## them; and aiming down the sights draws the aim part of the way onto an enemy near the crosshair,
## then follows them a little while held. Only this machine's look moves (Range._sample_input): the
## server takes it as any look, so it gives no more than a steady thumb could.

## How far round an enemy the look slows (radians): their body's half-width seen from where the
## player stands, never less than MIN_RADIUS nor more than MAX_RADIUS.
const BODY_HALF := 0.9
const MIN_RADIUS := 0.02
const MAX_RADIUS := 0.12
## The look's share kept inside the radius (0.45: it turns at under half its speed), back to all
## of it at twice the radius.
const SLOW := 0.45
## Aiming down the sights: the share of the way to an enemy within SNAP_WITHIN taken at once.
const SNAP := 0.5
const SNAP_WITHIN := 0.07
## While aimed in, the aim follows an enemy inside the radius at this rate (1/s).
const TRACK := 2.5
## Farther than this (m) no help: a long shot is the player's own.
const REACH := 120.0


static func radius(dist: float) -> float:
	if not is_finite(dist) or dist <= 0.0:
		return MAX_RADIUS
	return clampf(atan(BODY_HALF / dist), MIN_RADIUS, MAX_RADIUS)


## The share of a look kept with an enemy `off` radians from the crosshair, `dist` metres away.
static func slow_factor(off: float, dist: float) -> float:
	if dist > REACH or not is_finite(off):
		return 1.0
	var r := radius(dist)
	if off <= r:
		return SLOW
	if off >= 2.0 * r:
		return 1.0
	return lerpf(SLOW, 1.0, (off - r) / r)


## How much to turn the aim towards an enemy `off` (yaw, pitch radians) away this tick: a part of
## the way when aiming down the sights has just begun, then a slow follow while it is held.
static func pull(off: Vector2, dist: float, ads_began: bool, ads_held: bool, dt: float) -> Vector2:
	if dist > REACH or not ads_held:
		return Vector2.ZERO
	var a := off.length()
	if ads_began and a < SNAP_WITHIN:
		return off * SNAP
	if a < radius(dist):
		return off * (1.0 - exp(-TRACK * maxf(dt, 0.0)))
	return Vector2.ZERO
