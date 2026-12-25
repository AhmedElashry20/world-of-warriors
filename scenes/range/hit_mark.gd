class_name HitMark
extends RefCounted
## The mark at the crosshair when a round tells: four darts that snap in from outside and settle, by
## what it did. A hit: white. The head: gold and longer. A kill: red, longer again, white hot for its
## first moments, thrown outwards with a ring opening round it. Each on its own dark edge, so it
## reads over sunlit plaster as over a night street. (Until Dec 25 four thin lines, 9 to 13 px long
## whatever the wall behind them, faded from their first frame: against Riyadh's walls at noon a hit
## could not be seen.) Drawn on the HUD's overlay canvas; no node, no picture.

enum { HIT, HEAD, KILL }
## Seconds each stays, and from when it fades.
const LIFE: Array[float] = [0.3, 0.38, 0.6]
const HOLD: Array[float] = [0.15, 0.2, 0.26]
const COLOUR: Array[Color] = [Color(1.0, 1.0, 1.0), Color(1.0, 0.8, 0.22), Color(1.0, 0.2, 0.13)]
## A dart from its point to its tail out from the middle, and its width at the tail (at 720 lines).
const FROM: Array[float] = [6.0, 7.0, 9.0]
const TO: Array[float] = [18.0, 24.0, 31.0]
const WIDE: Array[float] = [3.4, 4.4, 5.6]
## The snap: it starts this much larger and is home at SNAP seconds, a little past and back.
const BIG := 1.65
const SNAP := 0.055
## The kill's ring: from and to (radius), over RING seconds.
const RING := 0.34
const RING_FROM := 14.0
const RING_TO := 54.0
const DARK := Color(0.03, 0.02, 0.02)


static func kind_of(head: bool, killed: bool) -> int:
	return KILL if killed else (HEAD if head else HIT)


## How big the mark is drawn at `age` seconds (1 at rest).
static func size_at(kind: int, age: float) -> float:
	if age < SNAP:
		return lerpf(BIG, 0.92, ease(age / SNAP, 0.6))
	var home := lerpf(0.92, 1.0, clampf((age - SNAP) / 0.05, 0.0, 1.0))
	# A kill's darts drift on outwards as they go.
	return home + (maxf(age - HOLD[KILL], 0.0) * 1.1 if kind == KILL else 0.0)


static func alpha_at(kind: int, age: float) -> float:
	return clampf(1.0 - (age - HOLD[kind]) / (LIFE[kind] - HOLD[kind]), 0.0, 1.0)


## Draws it on `canvas` round `c`, `s` screen pixels to a design pixel.
static func draw(canvas: CanvasItem, c: Vector2, kind: int, age: float, s: float) -> void:
	if age < 0.0 or age >= LIFE[kind]:
		return
	var a := alpha_at(kind, age)
	var k := size_at(kind, age) * s
	var col := COLOUR[kind]
	if kind == KILL:
		col = Color.WHITE.lerp(col, clampf((age - 0.03) / 0.07, 0.0, 1.0))
		if age < RING:
			var t := age / RING
			var r := lerpf(RING_FROM, RING_TO, ease(t, 0.45)) * s
			canvas.draw_arc(c, r, 0.0, TAU, 40, Color(DARK, 0.3 * (1.0 - t)), lerpf(6.0, 2.5, t) * s, true)
			canvas.draw_arc(c, r, 0.0, TAU, 40, Color(col, 0.75 * (1.0 - t)), lerpf(3.4, 1.0, t) * s, true)
	for q in 4:
		var out := Vector2.from_angle(PI * 0.25 + PI * 0.5 * q)
		var side := out.orthogonal() * WIDE[kind] * 0.5 * s
		var p := c + out * FROM[kind] * k
		var e := c + out * TO[kind] * k
		var edge := 1.5 * s
		var wide := side.normalized() * edge
		canvas.draw_colored_polygon(PackedVector2Array([p - out * edge * 1.6, e + side + wide + out * edge * 0.4, e + out * edge * 1.8, e - side - wide + out * edge * 0.4]), Color(DARK, 0.6 * a))
		canvas.draw_colored_polygon(PackedVector2Array([p, e + side, e + out * edge * 0.6, e - side]), Color(col, a))
