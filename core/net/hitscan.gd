class_name Hitscan
extends RefCounted
## Bullet tests against player hitboxes, as plain geometry so the server can test a player at a
## past position (lag compensation) without moving physics bodies. A player is a head sphere on
## top of a body capsule (whose rounded top stops at the shoulders); both drop when crouching.
## Prone, both lie along the facing direction, centred on the body; sliding, they lie back, feet
## first; a lean moves the head and shoulders sideways.

const HEAD_RADIUS := 0.13
const HEAD_STAND := 1.66
## Crouched, the head is lower and ahead of the feet, as the model draws it (NIMR crouched, still or
## walking: his head bone 0.90 m up and 0.31-0.34 m ahead, the head's middle about 0.1 m over its
## bone). It was 1.14 m straight over the feet: a shot at the head seen went under it (2026-10-30).
const HEAD_CROUCH := 1.0
const HEAD_CROUCH_AHEAD := 0.25
const BODY_RADIUS := 0.27
const BODY_BOTTOM := 0.12
const BODY_TOP_STAND := 1.28
const BODY_TOP_CROUCH := 0.8
## Below these heights over the feet a body hit is on the legs (the hips standing; crouched, the
## thighs are about level and the knees lower).
const LEGS_TOP_STAND := 0.82
const LEGS_TOP_CROUCH := 0.45
## Prone: head ahead of the body centre, body from the feet behind to the chest ahead.
const PRONE_HEAD := Vector3(0.0, 0.24, -0.6)
const PRONE_BODY_BACK := Vector3(0.0, 0.18, 0.85)
const PRONE_BODY_FRONT := Vector3(0.0, 0.2, -0.4)
const PRONE_RADIUS := 0.22
## Sliding: lying back, feet first (as SoldierModel's slide draws it: the head bone 0.61 m up and
## 0.31 m behind the player's place, the hips 0.12 m up, the feet up to 0.85 m ahead). In the
## facing's frame (-Z ahead).
const SLIDE_HEAD := Vector3(0.0, 0.68, 0.3)
const SLIDE_BODY_FEET := Vector3(0.0, 0.15, -0.72)
const SLIDE_BODY_BACK := Vector3(0.0, 0.36, 0.12)


## Distance along the unit ray to the sphere, or -1.
static func ray_sphere(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var oc := o - c
	var b := oc.dot(d)
	var cc := oc.dot(oc) - r * r
	var h := b * b - cc
	if h < 0.0:
		return -1.0
	h = sqrt(h)
	var t := -b - h
	if t < 0.0:
		t = -b + h
	return t if t >= 0.0 else -1.0


## Distance along the unit ray to the capsule from a to b, or -1.
static func ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ba := b - a
	var oa := o - a
	var baba := ba.dot(ba)
	var bard := ba.dot(d)
	var baoa := ba.dot(oa)
	var rdoa := d.dot(oa)
	var oaoa := oa.dot(oa)
	var qa := baba - bard * bard
	var qb := baba * rdoa - baoa * bard
	var qc := baba * oaoa - baoa * baoa - r * r * baba
	if absf(qa) > 1e-9:
		var h := qb * qb - qa * qc
		if h >= 0.0:
			var t := (-qb - sqrt(h)) / qa
			var y := baoa + t * bard
			if t >= 0.0 and y > 0.0 and y < baba:
				return t
	# Caps (also covers a ray parallel to the axis).
	var best := -1.0
	for c in [a, b]:
		var tc := ray_sphere(o, d, c, r)
		if tc >= 0.0 and (best < 0.0 or tc < best):
			best = tc
	return best


## Nearest hit on a player standing at `feet`: {"dist", "head"} or an empty dictionary.
static func hit_player(o: Vector3, d: Vector3, feet: Vector3, crouching: bool, max_dist: float) -> Dictionary:
	return hit_pose(o, d, feet, FpsMovement.CROUCH if crouching else FpsMovement.STAND, 0.0, 0.0, max_dist)


## Nearest hit on a player at `feet` in a stance (FpsMovement.STAND/CROUCH/PRONE), facing `yaw`
## (prone lies that way), leaning `lean` (-1..1).
## Every part of a body that can be hit, in any stance and lean, lies within POSE_BOUND m of its
## middle, POSE_MIDDLE over its feet (the furthest: a lying body's back, 1.3 m).
const POSE_MIDDLE := 0.85
const POSE_BOUND := 1.5


## Whether the unit ray from `o` along `d`, within `max_dist`, passes within POSE_BOUND of a body
## standing at `feet` (else it misses it in any pose). (Dec 18: a shot tried every body in the
## match in full, 0.16 ms a shot; nearly all are nowhere near the line.)
static func near_pose(o: Vector3, d: Vector3, feet: Vector3, max_dist: float) -> bool:
	var c := feet + Vector3(0.0, POSE_MIDDLE, 0.0)
	var t := clampf((c - o).dot(d), 0.0, max_dist)
	return (o + d * t).distance_squared_to(c) <= POSE_BOUND * POSE_BOUND


static func hit_pose(o: Vector3, d: Vector3, feet: Vector3, stance: int, yaw: float, lean: float, max_dist: float) -> Dictionary:
	if not near_pose(o, d, feet, max_dist):
		return {}
	return hit_pose_full(o, d, feet, stance, yaw, lean, max_dist)


static func hit_pose_full(o: Vector3, d: Vector3, feet: Vector3, stance: int, yaw: float, lean: float, max_dist: float) -> Dictionary:
	var head_c: Vector3
	var bottom: Vector3
	var top: Vector3
	var radius := BODY_RADIUS
	if stance == FpsMovement.PRONE:
		var b := Basis(Vector3.UP, yaw)
		head_c = feet + b * PRONE_HEAD
		bottom = feet + b * PRONE_BODY_BACK
		top = feet + b * PRONE_BODY_FRONT
		radius = PRONE_RADIUS
	elif stance == FpsMovement.SLIDE:
		var b := Basis(Vector3.UP, yaw)
		head_c = feet + b * SLIDE_HEAD
		bottom = feet + b * SLIDE_BODY_FEET
		top = feet + b * SLIDE_BODY_BACK
		radius = PRONE_RADIUS
	else:
		var crouched := stance == FpsMovement.CROUCH
		var side := FpsMovement.lean_offset(yaw, lean)
		head_c = feet + Vector3(0.0, HEAD_CROUCH if crouched else HEAD_STAND, 0.0) + side
		if crouched:
			head_c += Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -HEAD_CROUCH_AHEAD)
		bottom = feet + Vector3(0.0, BODY_BOTTOM, 0.0)
		top = feet + Vector3(0.0, BODY_TOP_CROUCH if crouched else BODY_TOP_STAND, 0.0) + side * 0.7
	var th := ray_sphere(o, d, head_c, HEAD_RADIUS)
	var tb := ray_capsule(o, d, bottom, top, radius)
	var best := {}
	if th >= 0.0 and th <= max_dist:
		best = {"dist": th, "head": true}
	if tb >= 0.0 and tb <= max_dist and (best.is_empty() or tb < best["dist"]):
		best = {"dist": tb, "head": false, "legs": false}
		# Standing or crouched, a hit low on the body is on the legs (lying or sliding, none).
		if stance == FpsMovement.STAND or stance == FpsMovement.CROUCH:
			var at := o + d * tb
			var height := at.y - feet.y
			best["legs"] = height < (LEGS_TOP_CROUCH if stance == FpsMovement.CROUCH else LEGS_TOP_STAND)
			best["arm"] = not best["legs"] and on_arm(at, feet, stance == FpsMovement.CROUCH, yaw, lean)
	return best


## Whether a hit at `at` on the body (above the legs) is on an arm (Wow::Wounds::ZoneOf, the same
## test): the arms hang at the sides, so round the body's axis (leaning with it: none at the hips,
## 0.7 of the lean at the shoulders) within ARM_ANGLE of the side. Seen from the front that is the
## outer edges; from the side most of what shows, as on a real body.
const ARM_ANGLE := 35.0
static func on_arm(at: Vector3, feet: Vector3, crouched: bool, yaw: float, lean: float) -> bool:
	var forward := Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -1.0)
	var right := Basis(Vector3.UP, yaw) * Vector3(1.0, 0.0, 0.0)
	var top := BODY_TOP_CROUCH if crouched else BODY_TOP_STAND
	var up := clampf((at.y - feet.y - BODY_BOTTOM) / maxf(0.1, top - BODY_BOTTOM), 0.0, 1.0)
	var axis := feet + FpsMovement.lean_offset(yaw, lean) * (0.7 * up)
	var off := at - axis
	var side := absf(off.dot(right))
	var front := absf(off.dot(forward))
	return side > 0.05 and atan2(front, side) < deg_to_rad(ARM_ANGLE)


static func direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
