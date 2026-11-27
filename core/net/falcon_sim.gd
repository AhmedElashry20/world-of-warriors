class_name FalconSim
extends RefCounted
## The falcon (docs/IDEAS.md, 1; the owner, Nov 27: "a game of imagination with something new"):
## a warrior releases his falcon at a point he looks at, up to REACH metres off; it flies out at
## SPEED, climbs to HEIGHT over the point and circles it CIRCLE metres round, soaring at SOAR, for
## CIRCLE_TIME seconds; every PING seconds the server reports the enemies it sees on the ground within SIGHT
## metres of the point, in the open (a clear line from the bird to their chest: not under a roof,
## not inside), to the owner's team's maps. Then it is gone, and the owner can release it again
## COOLDOWN seconds after he did. Everyone sees it circling (someone is watching) and can shoot it
## down (FALCON_HP).
##
## Engine-neutral rules: the flight is a function of the time since release, so the server and
## every client place the bird alike from one message (who, from where, to where, when).

const REACH := 120.0
const SPEED := 22.0
## Its speed round the circle: a falcon soars slower than it flies out (a lap in 6.9 s; at SPEED
## a 12 m circle asked a 76 degree bank).
const SOAR := 11.0
const HEIGHT := 28.0
const CIRCLE := 12.0
const CIRCLE_TIME := 20.0
const SIGHT := 40.0
const PING := 1.0
const COOLDOWN := 90.0
const FALCON_HP := 1.0
## Where it leaves from: the owner's raised arm.
const ARM_UP := 1.9
## A bullet that passes this close to its middle brings it down (its wings span 1.1 m).
const HIT_RADIUS := 0.6
## The most it banks round the circle, seen (radians).
const MAX_BANK := 0.7

var id := 0
var owner_id := 0
var team := -1
var from := Vector3.ZERO
var target := Vector3.ZERO
## Seconds since release.
var t := 0.0
## The server's tick at release: a client flies it at the time it shows the others (its view
## tick, behind the server's), so that it sees the bird where the server, rewinding a shot to that
## tick, has it (as it sees the players).
var tick := 0
var alive := true


## The point it circles, `aim_hit` (where the owner's look meets the world) brought within REACH
## of `owner_at` along the ground.
static func clamp_target(owner_at: Vector3, aim_hit: Vector3) -> Vector3:
	var flat := Vector2(aim_hit.x - owner_at.x, aim_hit.z - owner_at.z)
	if flat.length() <= REACH:
		return aim_hit
	var k := REACH / flat.length()
	return Vector3(owner_at.x + flat.x * k, aim_hit.y, owner_at.z + flat.y * k)


## Where it circles over the point.
func top() -> Vector3:
	return target + Vector3(0.0, HEIGHT, 0.0)


## Seconds from the arm to the circle (to its first point, on the circle's edge nearest the owner).
func out_time() -> float:
	return maxf(from.distance_to(_entry()), 0.1) / SPEED


func _entry() -> Vector3:
	var away := Vector2(from.x - target.x, from.z - target.z)
	if away.length() < 0.01:
		away = Vector2(1, 0)
	away = away.normalized() * CIRCLE
	return top() + Vector3(away.x, 0.0, away.y)


func circling(at_t := t) -> bool:
	return at_t >= out_time() and at_t < out_time() + CIRCLE_TIME


func done(at_t := t) -> bool:
	return not alive or at_t >= out_time() + CIRCLE_TIME


## Where the bird is `at_t` seconds after release: rising along a line to the circle, then round
## it (counter-clockwise seen from above) at SOAR.
func position_at(at_t: float) -> Vector3:
	var out := out_time()
	if at_t < out:
		return from.lerp(_entry(), clampf(at_t / out, 0.0, 1.0))
	var start := atan2(_entry().z - target.z, _entry().x - target.x)
	var a := start + (at_t - out) * SOAR / CIRCLE
	return top() + Vector3(cos(a) * CIRCLE, 0.0, sin(a) * CIRCLE)


## The way it faces (its heading, radians about up as NetPlayer's yaw) `at_t` seconds after release.
func heading_at(at_t: float) -> float:
	var d := position_at(at_t + 0.05) - position_at(at_t)
	return atan2(-d.x, -d.z)


## How far it leans into the circle (radians, its right wing up): the bank a turn of CIRCLE at
## SOAR takes (tan = v^2 / (r g)), at most MAX_BANK; level while flying out.
func bank_at(at_t: float) -> float:
	if not circling(at_t):
		return 0.0
	return minf(atan(SOAR * SOAR / (CIRCLE * 9.8)), MAX_BANK)


## How far along a ray from `origin` (unit `dir`) it passes within HIT_RADIUS of `center`, the
## bird's middle, within `max_d`; -1 when it misses.
static func hit(origin: Vector3, dir: Vector3, center: Vector3, max_d: float) -> float:
	var along := (center - origin).dot(dir)
	if along < 0.0 or along > max_d:
		return -1.0
	if (origin + dir * along).distance_to(center) > HIT_RADIUS:
		return -1.0
	return along


## Whether a body standing at `feet` is in its watch: within SIGHT of the point on the ground
## (not the bird's own place, which goes round), and `clear` (a callable(from, to) -> bool) has a
## clear line from the bird at `bird` to the body's chest.
static func watches(target_at: Vector3, bird: Vector3, feet: Vector3, clear: Callable) -> bool:
	if Vector2(feet.x - target_at.x, feet.z - target_at.z).length() > SIGHT:
		return false
	return clear.call(bird, feet + Vector3(0.0, 1.2, 0.0))


func to_array() -> Array:
	return [id, owner_id, team, from, target, t, tick]


static func from_array(a: Array) -> FalconSim:
	var f := FalconSim.new()
	if a.size() < 6:
		f.alive = false
		return f
	f.id = int(a[0])
	f.owner_id = int(a[1])
	f.team = int(a[2])
	f.from = a[3] if a[3] is Vector3 else Vector3.ZERO
	f.target = a[4] if a[4] is Vector3 else Vector3.ZERO
	f.t = float(a[5])
	f.tick = int(a[6]) if a.size() > 6 else 0
	return f
