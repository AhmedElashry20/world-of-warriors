class_name GrenadeSim
extends RefCounted
## One thrown fragmentation grenade: a small ball under gravity that bounces off the static
## world, rolls to a stop and explodes when its fuse runs out. The server steps it and decides the
## explosion; clients step their own copy from the same throw (same start, same static world) only
## to draw it, and move it to the server's explosion point when told.
##
## `ray` is a Callable(from: Vector3, to: Vector3) -> Dictionary with "position" and "normal" (empty
## when nothing is hit), so the motion is tested without a physics world.

const FUSE := 3.5
## About 33 m at most on flat ground, as a trained thrower.
const THROW_SPEED := 18.0
## Thrown a little above the aim, as a lob.
const THROW_LIFT := 0.12
const RADIUS := 0.05
const RESTITUTION := 0.35
## Share of the speed along the surface kept at each bounce.
const SURFACE_KEEP := 0.6
## Rolling on the ground slows it this much per second.
const ROLL_DRAG := 2.5
## Damage: full within INNER, falling to nothing at OUTER (metres), only with a clear line.
const DAMAGE := 150.0
const INNER := 1.2
const OUTER := 7.0

var position := Vector3.ZERO
var velocity := Vector3.ZERO
var fuse := FUSE
var resting := false
## A smoke grenade's canister lets its smoke out on the ground: with the fuse spent in the air (a
## high lob is up about its whole fuse; one went off 5 m up, hiding nobody), it goes off on first
## touching the ground (at most LAND_WAIT seconds late). Off for the others.
var waits_to_land := false
var landed := false
const LAND_WAIT := 10.0
var _gravity := 9.8


func _init(from: Vector3 = Vector3.ZERO, vel: Vector3 = Vector3.ZERO, fuse_left: float = FUSE, gravity: float = 9.8) -> void:
	position = from
	velocity = vel
	fuse = fuse_left
	_gravity = gravity


## The start velocity of a throw at look angles yaw / pitch (radians) by a body moving at
## `carried` (half of it goes into the throw).
static func throw_velocity(yaw: float, pitch: float, carried: Vector3) -> Vector3:
	return Hitscan.direction(yaw, minf(pitch + THROW_LIFT, 1.4)) * THROW_SPEED + carried * 0.5


## Aim for a throw from `from` to land at `to` (standing still): Vector3(look pitch in radians,
## flight time in seconds, 1) on the low arc (or the high one, a lob over cover), or Vector3.ZERO
## when it is out of reach.
static func aim_to_land(from: Vector3, to: Vector3, gravity: float = 9.8, high := false) -> Vector3:
	var x := Vector2(to.x - from.x, to.z - from.z).length()
	var h := to.y - from.y
	var v2 := THROW_SPEED * THROW_SPEED
	var root := v2 * v2 - gravity * (gravity * x * x + 2.0 * h * v2)
	if root < 0.0 or x < 0.5:
		return Vector3.ZERO
	var angle := atan((v2 + (sqrt(root) if high else -sqrt(root))) / (gravity * x))
	var pitch := angle - THROW_LIFT
	if pitch > 1.4 or pitch < -1.4:
		return Vector3.ZERO
	return Vector3(pitch, x / (THROW_SPEED * cos(angle)), 1.0)


## Points along the flight of a throw at look angles yaw / pitch (radians) from `from`, standing
## still, `n` of them evenly over `seconds` (bounces ignored): for checking the way is clear.
static func flight_points(from: Vector3, yaw: float, pitch: float, seconds: float, n: int, gravity: float = 9.8) -> PackedVector3Array:
	var v := throw_velocity(yaw, pitch, Vector3.ZERO)
	var out := PackedVector3Array()
	for i in n + 1:
		var t := seconds * i / n
		out.append(from + v * t + Vector3.DOWN * 0.5 * gravity * t * t)
	return out


## Damage to a body whose centre is `distance` metres from the blast (line of sight is the
## caller's to check).
static func damage_at(distance: float) -> float:
	if distance >= OUTER:
		return 0.0
	var t := clampf((distance - INNER) / (OUTER - INNER), 0.0, 1.0)
	return DAMAGE * pow(1.0 - t, 1.6)


## Advances by dt. Returns true when the fuse has run out (explode now).
func step(dt: float, ray: Callable) -> bool:
	fuse -= dt
	if not resting:
		velocity.y -= _gravity * dt
		var to := position + velocity * dt
		var hit: Dictionary = ray.call(position, to + velocity.normalized() * RADIUS)
		if hit.is_empty():
			position = to
		else:
			var n: Vector3 = hit["normal"]
			var into := velocity.dot(n)
			var along := velocity - n * into
			velocity = along * SURFACE_KEEP - n * into * RESTITUTION
			position = hit["position"] + n * RADIUS
			if n.y > 0.7:
				landed = true
			# On the ground and slow: it rolls, then stops.
			if n.y > 0.7 and absf(velocity.y) < 1.2:
				velocity.y = 0.0
				if velocity.length() < 0.4:
					resting = true
					velocity = Vector3.ZERO
		if not resting and velocity.y == 0.0:
			velocity = velocity.move_toward(Vector3.ZERO, ROLL_DRAG * dt)
			var down: Dictionary = ray.call(position, position + Vector3.DOWN * (RADIUS + 0.1))
			if down.is_empty():
				# Rolled off an edge: falling again (gravity picks it up next step).
				velocity.y = -0.01
			elif velocity.length() < 0.2:
				resting = true
				velocity = Vector3.ZERO
	if waits_to_land and not landed and not resting and fuse > -LAND_WAIT:
		return false
	return fuse <= 0.0
