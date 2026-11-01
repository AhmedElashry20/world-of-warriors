class_name ProneDrop
extends RefCounted
## Going down to lie prone and getting up again, as the eye sees it (the owner, Nov 1: "natural,
## not like a robot"). Presentation only: the server's stance changes at once (where the body can
## be hit, how fast it moves); this is the view catching up.
##
## The eye used to slide straight down from standing to the ground in a fifth of a second, level,
## like a lift. A body goes down in two moves: onto the knees (DOWN_KNEES of the way, the first
## KNEES_AT of the time), then forward onto the chest, the eye coming forward over the hands as it
## goes; the head dips forward as it falls onto its front and rolls a little to the side it goes
## down on; the weapon is held out of the way on the way. Getting up is the same backwards, the head
## lifting instead of dipping. `p` 0 upright .. 1 lying.

const DOWN_TIME := 0.8
const UP_TIME := 0.7
const KNEES_AT := 0.45
const DOWN_KNEES := 0.55
const DIP := 0.2
const LIFT := 0.08
const ROLL := 0.05
const AWAY := 0.8


## How far down the eye is from its upright height to lying (0..1).
static func height(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return DOWN_KNEES * smoothstep(0.0, KNEES_AT, p) + (1.0 - DOWN_KNEES) * smoothstep(KNEES_AT, 1.0, p)


## How far the eye has come forward over the hands (0..1 of the lying eye's reach ahead).
static func ahead(p: float) -> float:
	return smoothstep(KNEES_AT - 0.05, 1.0, clampf(p, 0.0, 1.0))


## A rise and fall over the part of the move from `a` to `b`.
static func _bump(p: float, a: float, b: float) -> float:
	return sin(PI * clampf((p - a) / (b - a), 0.0, 1.0))


## The view's pitch (radians): dipping forward going down, lifting getting up.
static func pitch(p: float, going_down: bool) -> float:
	return -DIP * _bump(p, KNEES_AT - 0.05, 1.0) if going_down else LIFT * _bump(p, 0.3, 0.95)


## The view's roll (radians).
static func roll(p: float) -> float:
	return ROLL * _bump(p, 0.0, 1.0)


## How far the weapon is put out of the way (the viewmodel's draw, 0..1).
static func away(p: float) -> float:
	return AWAY * _bump(p, 0.0, 1.0)


## The body seen by others (third person): how far it is tipped forward from kneeling to lying
## (0..1), only on the second move: it used to fall straight over from standing like a plank.
static func tip(p: float) -> float:
	return smoothstep(KNEES_AT - 0.05, 1.0, clampf(p, 0.0, 1.0))


## How far down onto the knees it is (the crouch, 0..1): in on the first move, out as it lies flat.
static func kneel(p: float) -> float:
	p = clampf(p, 0.0, 1.0)
	return smoothstep(0.05, KNEES_AT, p) * (1.0 - smoothstep(0.8, 1.0, p))


## The left hand put down on the ground ahead to take the body's weight as it tips forward (and to
## push off getting up), back on the weapon once flat (0..1): down before the chest, up after it.
const BRACE_FROM := 0.3
static func brace(p: float) -> float:
	return _bump(p, BRACE_FROM, 1.0)
