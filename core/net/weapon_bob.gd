class_name WeaponBob
extends RefCounted
## How the weapon in the hands moves with the body's steps (the owner, Nov 1: "when the player
## moves with the weapon in his hands, natural, not like a robot"). Presentation only.
##
## It was a sine wave run on time: the same swing every step, at any pace, never quite on the
## footsteps. Now it runs on the steps themselves:
## - One step every STRIDE_BASE + STRIDE_PER_MPS x speed metres walked, the same stride the
##   footsteps' sounds use (range.gd _footsteps), so the weapon dips as a foot is heard landing.
## - Each step its own: a little longer or shorter swing and dip (STEP_VARY), from the step's number
##   (the same on every replay, no randomness in the frame loop).
## - The two feet differ: the weapon side's (right) step a little heavier (FOOT_BIAS).
## - The dip is a landing, sharp in and slow out (the body's weight coming down on the leg), the sway a
##   smooth figure of eight: across the body once per two steps, down once per step.
## - Sprinting: bigger, with the arms' pump (pitch and roll); walking slow: small; aimed: almost none.

const STRIDE_BASE := 0.7
const STRIDE_PER_MPS := 0.08
## Metres (sway across, dip down) and radians (roll, pitch, yaw) at a run (RUN_SPEED m/s).
const RUN_SPEED := 4.6
const SWAY := 0.018
const DIP := 0.014
const ROLL := 0.035
const PITCH := 0.012
const YAW := 0.01
## Sprinting: how much bigger, and the pump's pitch (radians).
const SPRINT_GAIN := 1.7
const SPRINT_PUMP := 0.05
## Aimed: what is left.
const AIM_KEEP := 0.12
## Each step's swing and dip within (1 - STEP_VARY, 1 + STEP_VARY); the right foot's FOOT_BIAS heavier.
const STEP_VARY := 0.18
const FOOT_BIAS := 0.12


## Metres from one foot's landing to the next at `speed` m/s.
static func stride(speed: float) -> float:
	return STRIDE_BASE + STRIDE_PER_MPS * maxf(speed, 0.0)


## How much a step swings: 0 still, 1 at a run, more at a sprint.
static func amount(speed: float, sprinting: bool, ads: float, grounded: bool) -> float:
	var a := clampf(speed / RUN_SPEED, 0.0, 1.6)
	if sprinting:
		a *= SPRINT_GAIN
	a *= lerpf(1.0, AIM_KEEP, clampf(ads, 0.0, 1.0))
	return a if grounded else a * 0.3


## The step `n`'s own size (deterministic): around 1, the right foot's heavier.
static func step_scale(n: int) -> float:
	var h := float(hash(n * 7919 + 13) % 1000) / 1000.0
	var foot := FOOT_BIAS if n % 2 == 0 else -FOOT_BIAS * 0.5
	return 1.0 + (h * 2.0 - 1.0) * STEP_VARY + foot


## The weapon's offset at `steps` steps walked (fractional: 2.5 is half way through the third),
## with swing `amt` (amount): {"pos": Vector3 (x across, y down), "rot": Vector3 (pitch, yaw, roll)}.
static func offset(steps: float, amt: float, sprinting: bool) -> Dictionary:
	if amt <= 0.0:
		return {"pos": Vector3.ZERO, "rot": Vector3.ZERO}
	var n := int(floor(steps))
	var f := steps - float(n)
	# Blend this step's size into the next over the step, so no swing jumps.
	var k := lerpf(step_scale(n), step_scale(n + 1), smoothstep(0.0, 1.0, f))
	# Across: one full swing over two steps (left foot, right foot).
	var across := sin(steps * PI)
	# Down: a landing at each step's start, sharp in, slow out.
	var land := landing(f)
	var pos := Vector3(across * SWAY, -land * DIP, 0.0) * amt * k
	var rot := Vector3(-land * PITCH, across * YAW, across * ROLL) * amt * k
	if sprinting:
		# The arms' pump: the weapon rocks up and down with each stride.
		rot.x += sin(steps * TAU) * SPRINT_PUMP * amt
	return {"pos": pos, "rot": rot}


## The landing's weight through a step (`f` 0..1): 0 at the moment the foot lands, down fast to 1
## by a fifth of the step, back up slowly.
static func landing(f: float) -> float:
	f = clampf(f, 0.0, 1.0)
	if f < 0.2:
		return smoothstep(0.0, 1.0, f / 0.2)
	return 1.0 - smoothstep(0.0, 1.0, (f - 0.2) / 0.8)
