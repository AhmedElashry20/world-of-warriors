class_name HaboobSim
extends RefCounted
## The haboob (docs/IDEAS.md 2; the owner, Nov 27: "a game of imagination with something new"):
## once a match a wall of sand rolls across the map. Its front is a straight line moving along
## `dir` at SPEED from where it stood at the start (`origin`, on the upwind side); behind it the
## air is dust (thickening over SOFT metres), sight down to SIGHT_IN metres, sound muffled. It is
## seen and heard WARN seconds before it arrives (its front starts that far out); once it has
## crossed `span` metres it stays STAY seconds and then clears over CLEAR seconds.
##
## Engine-neutral rules, a function of the time since its start: the server and every client
## place the front alike from one message (where, which way, how far, the server's tick).

## Its front's speed (m/s): a real haboob comes at 30-50 km/h.
const SPEED := 10.0
## How far behind the front the dust is at its thickest (m).
const SOFT := 40.0
## Seconds it is seen coming before it reaches the first of the map.
const WARN := 60.0
## Seconds the whole map stays in it after the front has crossed, and seconds it takes to clear.
const STAY := 60.0
const CLEAR := 30.0
## How far one sees in the thick of it (m), and how loud the world stays (its footsteps, its shots:
## a share of their range; the roar of the wind covers them).
const SIGHT_IN := 15.0
const HEARING_IN := 0.3
## Its height (m), drawn: a wall of dust a few hundred metres up.
const HEIGHT := 350.0
## Its gusts: every few seconds the wind thins the dust by up to this share (sight opens to some
## 35 m, then closes), the same moment for everyone (a function of its time).
const GUST_THIN := 0.4

## The way a new haboob travels: with the wind (`wind` points the way it blows to, Wind.vector), so
## it comes from the windward side; in a calm (under 0.5 m/s) any way, `angle` radians.
static func travel_dir(wind: Vector2, angle: float) -> Vector2:
	return wind.normalized() if wind.length() >= 0.5 else Vector2.from_angle(angle)


## The way it travels (unit, on the ground: x and z).
var dir := Vector2(1, 0)
## A point its front passes through at the start (WARN seconds of travel before the map's edge).
var origin := Vector2.ZERO
## How far its front goes before it stops (across the map, from `origin`).
var span := 1000.0
## Seconds since it started.
var t := 0.0
## The server's tick at its start (a client places it at the time it shows the players).
var tick := 0


## A haboob for a map `half` metres either side of `centre`, travelling `dir`: the front starts
## WARN seconds out from the upwind edge and crosses to the far edge.
static func across(centre: Vector2, half: float, travel: Vector2) -> HaboobSim:
	var h := HaboobSim.new()
	h.dir = travel.normalized() if travel.length() > 0.001 else Vector2(1, 0)
	h.origin = centre - h.dir * (half + WARN * SPEED)
	h.span = 2.0 * half + WARN * SPEED + SOFT
	return h


## How far (m) the front has come from `origin` `at_t` seconds after the start.
func front(at_t: float) -> float:
	return clampf(at_t, 0.0, span / SPEED) * SPEED


## Seconds until it is over: across, its stay, its clearing.
func duration() -> float:
	return span / SPEED + STAY + CLEAR


func done(at_t := t) -> bool:
	return at_t >= duration()


## How thick the dust is at `p` `at_t` seconds after the start: 0 clear air .. 1 the thick of it.
func density_at(p: Vector3, at_t: float) -> float:
	if at_t < 0.0 or done(at_t):
		return 0.0
	var behind := front(at_t) - (Vector2(p.x, p.z) - origin).dot(dir)
	var d := smoothstep(0.0, SOFT, behind)
	var clearing := (at_t - span / SPEED - STAY) / CLEAR
	return d * (1.0 - clampf(clearing, 0.0, 1.0)) * (1.0 - GUST_THIN * gust(at_t))


## How hard a gust is thinning it `at_t` seconds after the start: 0 .. 1, rising and falling over
## a few seconds (two slow waves, so no two gusts alike).
static func gust(at_t: float) -> float:
	return clampf(0.45 + 0.35 * sin(at_t * TAU / 7.3) + 0.3 * sin(at_t * TAU / 3.1 + 1.7), 0.0, 1.0)


## How far one sees through dust of `density` (m), out of `clear` metres in clean air.
static func sight(density: float, clear: float) -> float:
	return lerpf(clear, minf(SIGHT_IN, clear), clampf(density, 0.0, 1.0))


## How far a sound carries through it: a share of its usual range.
static func hearing(density: float) -> float:
	return lerpf(1.0, HEARING_IN, clampf(density, 0.0, 1.0))


## How far `p` is from the front, in metres ahead of it (positive: not reached yet), `at_t`.
func ahead_of_front(p: Vector3, at_t: float) -> float:
	return (Vector2(p.x, p.z) - origin).dot(dir) - front(at_t)


func to_array() -> Array:
	return [dir, origin, span, t, tick]


static func from_array(a: Array) -> HaboobSim:
	if a.size() < 5 or not a[0] is Vector2 or not a[1] is Vector2:
		return null
	var h := HaboobSim.new()
	h.dir = (a[0] as Vector2).normalized() if (a[0] as Vector2).length() > 0.001 else Vector2(1, 0)
	h.origin = a[1]
	h.span = clampf(float(a[2]), 0.0, 20000.0)
	h.t = float(a[3])
	h.tick = int(a[4])
	return h
