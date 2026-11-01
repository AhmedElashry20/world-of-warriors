class_name ScopeBreath
extends RefCounted
## Breathing through a scope (presentation of the owner's own aim, as the Unreal rules'
## Wow::View: the look moves, the server takes it as any look; no rule changes). Scoped, the aim
## drifts in a slow figure of eight; held breath (the sprint key, standing still) steadies it for
## BREATH seconds; then a gasp sways it wider for GASP seconds, and the breath comes back slowly.

const SWAY := 0.0045     # radians, the drift's size rested
const HELD := 0.12       # of it while the breath is held
const GASP_SWAY := 2.4   # times it while gasping
const BREATH := 4.0      # seconds the breath holds
const GASP := 2.0        # seconds of gasping after
const REFILL := 0.7      # seconds of breath back each second not held

var breath := BREATH
var gasp := 0.0
var t := 0.0
var _size := 1.0
var holding := false
var _let_go := false  # (after a gasp the key must be let go before the breath is held again)


## One frame: `scoped` looking through a scope, `hold` the key held, `winded` 0..1 (tired: wider).
## Returns the aim's offset (yaw, pitch) in radians, to be applied as a change from the last one.
func step(dt: float, scoped: bool, hold: bool, winded: float) -> Vector2:
	t += dt
	if not hold:
		_let_go = false
	holding = scoped and hold and gasp <= 0.0 and breath > 0.0 and not _let_go
	if holding:
		breath = maxf(breath - dt, 0.0)
		if breath <= 0.0:
			gasp = GASP
			_let_go = true
	else:
		breath = minf(breath + dt * REFILL, BREATH)
	gasp = maxf(gasp - dt, 0.0)
	var want := 0.0
	if scoped:
		want = HELD if holding else (GASP_SWAY if gasp > 0.0 else 1.0)
	_size = move_toward(_size, want, dt * 3.0)
	var amp := SWAY * _size * (1.0 + clampf(winded, 0.0, 1.0))
	return Vector2(sin(t * 0.9) * amp, sin(t * 1.8 + 0.6) * amp * 0.55)


## What the scope says: "" rested, "hold" steadied, "gasp" out of breath.
func state() -> String:
	if gasp > 0.0:
		return "gasp"
	return "hold" if holding else ""
