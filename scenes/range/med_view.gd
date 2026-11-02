class_name MedView
extends Node3D
## The meds in first person (the owner: "the picture while he takes the syringe, and its sound"):
## while the player injects a syringe, the weapon goes down, the left forearm comes across the
## bottom of the view, the right hand brings the syringe up, flicks the cap off, puts the needle
## into the forearm and pushes the plunger (the red medicine drains), pulls it out and lowers both.
## Taking pills: the bottle comes up and is shaken, the cap pops, it is tipped to the mouth and
## the pills swallowed. Driven by the loadout's healing (kind and time left), so it follows the
## server: stopped healing, gone. Under the viewmodel's holder (the same squeeze of the view).
## Sounds go through on_sound(name) at their moments (assets/audio/world/syringe_*, pills_*).

var on_sound := Callable()

var _arm: Node3D
var _hand: Node3D
var _syringe: Node3D
var _pills: Node3D
var _kind := ""
var _played := {}

const SLEEVE := Color(0.3, 0.31, 0.24)
const GLOVE := Color(0.17, 0.16, 0.14)

## Where the needle goes in (camera space): the left forearm lying across the bottom of the view.
const STAB := Vector3(-0.06, -0.215, -0.46)
## The hands and what they hold are drawn this much smaller than life about where they are put
## (the viewmodel's narrower field of view would show them too big at arm's length).
const SIZE := 0.72


func _ready() -> void:
	# The left forearm: the sleeve from below the left edge, the gloved hand at its end, palm down.
	_arm = Node3D.new()
	add_child(_arm)
	var sleeve := _cyl(_arm, 0.036, 0.042, 0.34, SLEEVE)
	sleeve.rotation.z = PI * 0.5
	sleeve.position.x = -0.17
	var cuff := _cyl(_arm, 0.038, 0.038, 0.03, SLEEVE.darkened(0.25))
	cuff.rotation.z = PI * 0.5
	cuff.position.x = -0.005
	# The gloved hand, rounded: the back of the hand, four fingers lying together, the thumb.
	var back := _capsule(_arm, 0.026, 0.1, GLOVE)
	back.rotation.z = PI * 0.5
	back.scale = Vector3(1.0, 1.0, 0.55)
	back.position = Vector3(0.045, 0.0, 0.0)
	for k in 4:
		var finger := _capsule(_arm, 0.0085, 0.07 - absf(k - 1.5) * 0.008, GLOVE)
		finger.rotation.z = PI * 0.5 - 0.25
		finger.position = Vector3(0.11, -0.012, -0.022 + k * 0.0145)
	var thumb_l := _capsule(_arm, 0.01, 0.055, GLOVE)
	thumb_l.rotation = Vector3(0.0, 0.9, PI * 0.5)
	thumb_l.position = Vector3(0.06, -0.005, -0.035)
	_arm.visible = false
	# The right hand: a gloved fist round the syringe or the bottle (its axis along -Z): the back
	# of the hand on the outer side, four fingers curled round the front, the thumb along the top.
	_hand = Node3D.new()
	add_child(_hand)
	var palm := _capsule(_hand, 0.03, 0.085, GLOVE)
	palm.rotation.x = PI * 0.5
	palm.scale = Vector3(0.75, 1.0, 1.0)
	palm.position = Vector3(0.026, -0.004, 0.0)
	for k in 4:
		var curl := _capsule(_hand, 0.0095, 0.05, GLOVE)
		curl.rotation.z = 0.15
		curl.position = Vector3(0.0, -0.012, -0.026 + k * 0.0175)
		var tip := _capsule(_hand, 0.009, 0.03, GLOVE)
		tip.rotation.z = PI * 0.5
		tip.position = Vector3(-0.018, -0.03, -0.026 + k * 0.0175)
	var thumb := _capsule(_hand, 0.011, 0.055, GLOVE)
	thumb.rotation.x = PI * 0.5
	thumb.position = Vector3(-0.004, 0.02, -0.012)
	var cuff_r := _cyl(_hand, 0.033, 0.033, 0.03, GLOVE.lightened(0.08))
	cuff_r.rotation.z = PI * 0.5
	cuff_r.position = Vector3(0.06, -0.006, 0.0)
	var wrist := _cyl(_hand, 0.034, 0.04, 0.22, SLEEVE)
	wrist.rotation.z = PI * 0.5
	wrist.position = Vector3(0.18, -0.01, 0.0)
	_syringe = GearModel.syringe(_hand)
	# (Held in the fist, the needle forward.)
	_syringe.position = Vector3(0.0, 0.0, -0.02)
	_pills = GearModel.pills(_hand)
	_pills.position = Vector3(-0.005, -0.045, 0.0)
	_hand.visible = false
	_arm.scale = Vector3.ONE * SIZE
	_hand.scale = Vector3.ONE * SIZE
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not _syringe.is_ancestor_of(n) and not _pills.is_ancestor_of(n):
			_built.append(n)


## The real arms (the viewmodel's, gloved and sleeved as with the weapon) hold the syringe and the
## bottle instead of the built ones (capsules and cylinders, another colour): set by the viewmodel.
## The built hands are hidden and what they hold is life size (REAL_*).
var real_hands := false:
	set(on):
		if on == real_hands:
			return
		real_hands = on
		for n: MeshInstance3D in _built:
			n.visible = not on
		_hand.scale = Vector3.ONE if on else Vector3.ONE * SIZE
		_arm.scale = Vector3.ONE if on else Vector3.ONE * SIZE
var _built: Array[MeshInstance3D] = []
## Real hands, syringe (camera space): held up, out of sight in the thigh, and low before and after.
const REAL_HELD := Vector3(0.11, -0.12, -0.42)
const REAL_LOW := Vector3(0.3, -0.45, -0.4)
const REAL_THIGH := Vector3(0.07, -0.24, -0.4)
## Real hands, pills: held up and then to the mouth, kept lower and further than the built hand
## (the real fist there filled the view).
const REAL_PILLS_HELD := Vector3(0.1, -0.08, -0.4)
const REAL_PILLS_MOUTH := Vector3(0.03, -0.11, -0.3)


## Whether the hands are on a syringe or pills now.
func showing() -> bool:
	return _hand.visible


## The fist (global): where it closes and the line through it from the thumb to the little finger
## (toward the needle; down the bottle).
func fist() -> Dictionary:
	var g := _hand.global_transform
	if _kind == "syringe":
		return {"at": g * Vector3(0.0, 0.0, 0.03), "axis": (-g.basis.z).normalized()}
	return {"at": g * Vector3(0.0, -0.045, 0.0), "axis": (-g.basis.y).normalized()}


## Whether the left forearm lies across the view (a syringe), and its hand (global; +x along the fingers).
func forearm_shown() -> bool:
	return _arm.visible


func forearm_hand() -> Transform3D:
	return _arm.global_transform.orthonormalized()


func _capsule(parent: Node3D, radius: float, height: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = maxf(height, radius * 2.0)
	cm.radial_segments = 12
	cm.rings = 4
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.8
	mi.material_override = m
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	mi.material_override = m
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r_top: float, r_bottom: float, h: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = 14
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	mi.material_override = m
	parent.add_child(mi)
	return mi


func _sound(name: String, at: float, t: float) -> void:
	if t >= at and not _played.has(name) and on_sound.is_valid():
		_played[name] = true
		on_sound.call(name)


## Places everything for the healing of `kind` with `left` seconds of it to go (none: hidden).
func update_med(kind: String, left: float) -> void:
	if kind != _kind:
		_kind = kind
		_played.clear()
	var on := (kind == "syringe" or kind == "pills") and left > 0.0
	_hand.visible = on
	_arm.visible = on and kind == "syringe" and not real_hands
	if not on:
		return
	var t := Loadout.use_time(kind) - left
	_syringe.visible = kind == "syringe"
	_pills.visible = kind == "pills"
	if kind == "syringe":
		_place_syringe(t, Loadout.SYRINGE_TIME)
	else:
		_place_pills(t, Loadout.PILL_TIME)


## The syringe's moments, in seconds from the start (of `total`).
func _place_syringe(t: float, total: float) -> void:
	if real_hands:
		_place_syringe_real(t, total)
		return
	var out := clampf((total - t) / 0.5, 0.0, 1.0)
	var come := ease(clampf(t / 0.5, 0.0, 1.0), -2.0) * out
	# The forearm comes up across the bottom of the view and stays.
	_arm.position = Vector3(-0.03, -0.25 - (1.0 - come) * 0.2, -0.47)
	_arm.rotation = Vector3(0.15, 0.35, 0.12)
	var held := Vector3(0.11, -0.13, -0.4)
	var low := Vector3(0.26, -0.48, -0.42)
	var above := STAB + Vector3(0.06, 0.085, 0.04)
	var pos := low.lerp(held, come)
	# Needle up and forward while it is held; turned down toward the forearm to go in.
	var aim := Vector3(-0.35, 0.25, -1.0).normalized()
	_sound("syringe_cap", 0.5, t)
	GearModel.set_syringe_cap(_syringe, t < 0.55)
	if t > 1.0:
		var k := ease(clampf((t - 1.0) / 0.4, 0.0, 1.0), -2.0)
		pos = held.lerp(above, k)
		aim = aim.lerp((STAB - above).normalized(), k).normalized()
	if t > 1.4:
		# In: the needle's tip to the forearm.
		var k := ease(clampf((t - 1.4) / 0.15, 0.0, 1.0), -2.0)
		pos = above.lerp(above + (STAB - above).normalized() * 0.035, k)
		aim = (STAB - above).normalized()
		_sound("syringe_inject", 1.42, t)
	var push := clampf((t - 1.6) / 2.4, 0.0, 1.0)
	GearModel.set_syringe(_syringe, push)
	if t > 4.1:
		# Out and away.
		var k := ease(clampf((t - 4.1) / 0.35, 0.0, 1.0), -2.0)
		pos = pos.lerp(held + Vector3(0.02, -0.04, 0.0), k)
	if t > total - 0.5:
		pos = pos.lerp(low, 1.0 - out)
	_hand.position = pos
	_hand.basis = Basis.looking_at(aim, Vector3.UP)
	# (A small shake of the pushing hand.)
	if push > 0.0 and push < 1.0:
		_hand.position += Vector3(sin(t * 41.0), cos(t * 37.0), 0.0) * 0.0012


## The syringe in the real hands, the same moments as _place_syringe: brought up and the cap off,
## then down into the thigh out of sight (an auto-injector's place; across the forearm, the real right
## arm hid the left), held there while it empties, and up again empty before it goes.
func _place_syringe_real(t: float, total: float) -> void:
	var out := clampf((total - t) / 0.5, 0.0, 1.0)
	var come := ease(clampf(t / 0.5, 0.0, 1.0), -2.0) * out
	var held_aim := Vector3(-0.5, 0.45, -0.75).normalized()
	var down_aim := Vector3(-0.1, -1.0, -0.25).normalized()
	var pos := REAL_LOW.lerp(REAL_HELD, come)
	var dir := held_aim
	_sound("syringe_cap", 0.5, t)
	GearModel.set_syringe_cap(_syringe, t < 0.55)
	if t > 1.0:
		var k := ease(clampf((t - 1.0) / 0.4, 0.0, 1.0), -2.0)
		pos = pos.lerp(REAL_THIGH, k)
		dir = held_aim.slerp(down_aim, k)
	if t > 1.4:
		_sound("syringe_inject", 1.42, t)
	var push := clampf((t - 1.6) / 2.4, 0.0, 1.0)
	GearModel.set_syringe(_syringe, push)
	if t > 4.1:
		var k := ease(clampf((t - 4.1) / 0.35, 0.0, 1.0), -2.0)
		pos = REAL_THIGH.lerp(REAL_HELD, k)
		dir = down_aim.slerp(held_aim, k)
	if t > total - 0.5:
		pos = pos.lerp(REAL_LOW, 1.0 - out)
	_hand.position = pos
	_hand.basis = Basis.looking_at(dir, Vector3.UP)
	if push > 0.0 and push < 1.0:
		_hand.position += Vector3(sin(t * 41.0), cos(t * 37.0), 0.0) * 0.0012


## The pills' moments, in seconds from the start (of `total`).
func _place_pills(t: float, total: float) -> void:
	var out := clampf((total - t) / 0.35, 0.0, 1.0)
	var come := ease(clampf(t / 0.3, 0.0, 1.0), -2.0) * out
	var low := Vector3(0.2, -0.46, -0.38)
	var held := REAL_PILLS_HELD if real_hands else Vector3(0.09, -0.1, -0.36)
	var mouth := REAL_PILLS_MOUTH if real_hands else Vector3(0.02, -0.07, -0.22)
	var pos := low.lerp(held, come)
	var tilt := 0.0
	_sound("pills_shake", 0.05, t)
	# Shaken twice.
	if t < 0.7:
		pos.y += sin(clampf(t / 0.6, 0.0, 1.0) * PI * 4.0) * 0.012
	# The cap off (the shake's sound ends on its pop).
	var cap := _pills.get_node_or_null("Cap") as Node3D
	if cap:
		cap.visible = t < 0.8
	if t > 0.85:
		var k := ease(clampf((t - 0.85) / 0.35, 0.0, 1.0), -2.0) * out
		pos = pos.lerp(mouth, k)
		tilt = k * 1.5
		_sound("pills_swallow", 1.05, t)
	_hand.position = pos
	_hand.basis = Basis(Vector3.FORWARD, 0.25) * Basis(Vector3.RIGHT, -tilt)
