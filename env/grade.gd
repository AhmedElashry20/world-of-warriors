class_name Grade
extends RefCounted
## The film's colour grade (the owner, against Call of Duty clips: their pictures are graded, ours
## came straight out): a little more contrast, a little less saturation, and per-channel curves
## that cool the shadows towards teal and warm the highlights (a 1D colour correction: each
## channel looked up on its own curve). Cheap: one texture lookup in the tonemap pass.

const MOODS := {
	# What a quarter grey comes out as (darker than 0.25, cooler), what three quarters comes out as
	# (brighter than 0.75, warmer): an S of contrast with the tint in it; contrast, saturation. (The
	# first try had the points the other way round, 0.25 lifted and 0.75 lowered: a flat, grey
	# picture. Then warm highlights took the blue out of the desert sky, grey: the blue at the top
	# is kept, the warmth is in the red.)
	# (Day deeper since Dec 13: the owner rated the look 4/10 on his phone, the pictures flat and
	# washed, the sand near white. Shade a little darker and cooler, the lit side warmer, more
	# contrast and colour.)
	"day": [Color(0.172, 0.186, 0.198), Color(0.815, 0.795, 0.765), 1.1, 1.08],
	"dusk": [Color(0.19, 0.2, 0.225), Color(0.83, 0.78, 0.75), 1.04, 0.98],
	"night": [Color(0.17, 0.21, 0.235), Color(0.76, 0.8, 0.82), 1.02, 0.82],
	# Rain: cool and grey, a little more contrast so the wet ground's shine stands out.
	"rain": [Color(0.18, 0.2, 0.22), Color(0.77, 0.785, 0.8), 1.07, 0.82],
}

static var _luts := {}


static func apply(env: Environment, mood: String) -> void:
	var m: Array = MOODS.get(mood, MOODS["day"])
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = m[2]
	env.adjustment_saturation = m[3]
	env.adjustment_color_correction = lut(mood)


## The curves as a gradient: black stays black and white white; the quarter and three-quarter
## points carry the mood's tints.
static func lut(mood: String) -> GradientTexture1D:
	if _luts.has(mood):
		return _luts[mood]
	var m: Array = MOODS.get(mood, MOODS["day"])
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	g.colors = PackedColorArray([Color.BLACK, m[0], m[1], Color.WHITE])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	_luts[mood] = t
	return t
