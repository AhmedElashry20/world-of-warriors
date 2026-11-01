class_name RecoilFeel
extends RefCounted
## How the weapon in the hands kicks and comes back (presentation only: the server's spread and
## recoil decide where shots go; this is what the eye sees).
##
## It was one spring with the same kick every shot: a long burst looked like the first shot ten
## times over, the gun never climbing or the arms working against it. Now:
## - Heat: each shot adds one, gone again over HEAT_FADE seconds. A burst builds it, so the kick and
##   the slow climb grow through the burst (up to HEAT_GAIN more), and settle once the trigger is let go.
## - The kick snaps back fast (a stiff spring, a little overshoot forward: the shoulder pushing the gun
##   back into place); the climb comes back slowly, slower the hotter (the arms pulling it down).

const KICK_STIFF := 480.0
const KICK_DAMP := 34.0
const CLIMB_STIFF := 140.0
const CLIMB_DAMP := 15.0
## Hot: the climb's spring this much softer (slower to come back).
const CLIMB_SOFTEN := 0.45
const HEAT_FADE := 0.3
const HEAT_FULL := 5.0
const HEAT_GAIN := 0.6
## Aimed, the heat matters this much (a braced, aimed weapon fights back better).
const AIM_HEAT := 0.5


## The heat after `dt` seconds without a shot.
static func cool(heat: float, dt: float) -> float:
	return heat * exp(-dt / HEAT_FADE)


## How much bigger a shot's kick is at `heat` (1 cold, up to 1 + HEAT_GAIN).
static func gain(heat: float, ads: float) -> float:
	return 1.0 + HEAT_GAIN * clampf(heat / HEAT_FULL, 0.0, 1.0) * lerpf(1.0, AIM_HEAT, clampf(ads, 0.0, 1.0))


## The climb spring's stiffness at `heat`.
static func climb_stiff(heat: float) -> float:
	return CLIMB_STIFF * (1.0 - CLIMB_SOFTEN * clampf(heat / HEAT_FULL, 0.0, 1.0))


## One step of a damped spring pulling `x` (velocity `v`) home: [x, v].
static func spring(x: Vector3, v: Vector3, stiff: float, damp: float, h: float) -> Array:
	v += (-x * stiff - v * damp) * h
	return [x + v * h, v]
