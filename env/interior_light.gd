class_name InteriorLight
extends RefCounted
## The light from the sky inside a building or under a roof, on Forward+. That renderer lights every
## surface with the whole open sky, so a room came out as bright and even as the street outside,
## its walls flat pink and nothing to show where the light comes in (2026-12-12, the town's open
## houses and covered souq). A reflection probe over the space gives it its own, dimmer, ambient
## light: the sun through the door and windows, and its bounce (SSIL), then stand out of it.
## The compatibility renderer (phones) draws no probes and is left as it is.

## The probe's colour comes in far weaker than the sky's own: an energy of 1 left the souq's shade
## black, 12 put it near 70 of 255 under the sun's 150 (the compatibility renderer: 81 and 192).
const ENERGY := 12.0
## Sky-blue, so mud plaster in the shade doesn't turn orange.
const SKY := Color(0.27, 0.31, 0.37)


## The share of the painted-in bounce light (building.gdshader and cloth.gdshader `bounce`,
## NajdiHouse.lit_inside) kept on Forward+, which traces its own (SSIL): at full share it lit the
## rooms' walls evenly from within, flat and pink, whatever came in at the door.
const PAINTED_BOUNCE := 0.2


## `amount` of painted-in bounce light, less on Forward+.
static func bounce(amount: float) -> float:
	return amount * (PAINTED_BOUNCE if on() else 1.0)


## The share of the open sky's light on the walls inside an open house on Forward+
## (building.gdshader `inside_sky`). A probe over each house did the same for the souq but needs
## rendering first, one after another: with 45 houses the rooms stayed lit by the full sky.
const INSIDE_SKY := 0.4


static func inside_sky() -> float:
	return INSIDE_SKY if on() else 1.0


static func on() -> bool:
	# (Quality.rich(), written out: Quality names the Settings autoload, which a test that loads a
	# map from its own script cannot compile against.)
	return not OS.has_feature("mobile") and RenderingServer.get_current_rendering_method() == "forward_plus"


## A probe over the box `size` centred at `xform` (axis-aligned round it), under `parent`; `share`
## of the sky's light reaches inside (1: an open-sided roof, less: a room lit by its door and
## windows). Nothing when Forward+ is off.
static func add(parent: Node3D, xform: Transform3D, size: Vector3, share := 1.0) -> ReflectionProbe:
	if not on():
		return null
	var probe := ReflectionProbe.new()
	# Axis-aligned, round the turned box (a turned probe lit nothing inside the town's houses,
	# 2026-12-12; the souq's, unturned, did).
	var b := xform.basis.orthonormalized()
	probe.position = xform.origin
	probe.size = (b.x * size.x).abs() + (b.y * size.y).abs() + (b.z * size.z).abs()
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = SKY
	probe.ambient_color_energy = ENERGY * share
	probe.intensity = 0.6
	probe.blend_distance = 0.6
	parent.add_child(probe)
	return probe
