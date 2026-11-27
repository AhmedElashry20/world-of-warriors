class_name CamelModel
extends Node3D
## A loaded camel of a caravan (CaravanView), a dromedary's proportions from shapes made here: a
## barrel of a body 1.9 m long over legs as long again, a deep chest, one hump (its top at 2.3 m),
## a long neck that dips forward then rises to a small head with its muzzle, a thin tail; on the
## hump a wooden saddle frame over a blanket, a bag hung either side. Its legs, each with its
## knee, swing in a camel's pace (both legs of a side together), the knee bending as the leg comes
## forward. Its bells (the lead camel's) ring with its steps; now and then it grunts. A stand-in
## until Unreal's.

const SAND := Color(0.76, 0.6, 0.42)
const LEG := Color(0.62, 0.47, 0.32)
const DARK := Color(0.4, 0.3, 0.2)
const WOOD := Color(0.36, 0.24, 0.14)
const CLOTH := Color(0.55, 0.16, 0.12)
const BAG := Color(0.42, 0.33, 0.22)
## Steps a second at its walk, how far its legs swing and its knees bend (radians).
const PACE := 1.1
const SWING := 0.32
const KNEE := 0.55
## Its grunt: once in this many seconds or so (from a random start), and how loud far off.
const GRUNT_EVERY := Vector2(9.0, 22.0)

var bells := false
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _walk := 0.0
var _bell: AudioStreamPlayer3D
var _grunt: AudioStreamPlayer3D
var _next_step := 0.5
var _next_grunt := 0.0
var _rng := RandomNumberGenerator.new()
static var _bell_wav: AudioStreamWAV
static var _grunt_wav: AudioStreamWAV


func _ready() -> void:
	_rng.seed = get_instance_id()
	_next_grunt = _rng.randf_range(2.0, GRUNT_EVERY.y)
	var sand := _mat(SAND)
	var leg := _mat(LEG)
	# The body: a barrel, a deep chest before it, the hump on top.
	_blob(Vector3(0, 1.55, 0.05), Vector3(0.95, 0.85, 1.9), sand)
	_blob(Vector3(0, 1.45, -0.55), Vector3(0.85, 0.95, 0.9), sand)
	_blob(Vector3(0, 2.02, 0.05), Vector3(0.68, 0.58, 0.95), sand)
	# The neck: forward and down from the chest, then up to the head.
	_limb(self, Vector3(0, 1.62, -0.85), Vector3(0, 1.38, -1.42), 0.17, sand)
	_limb(self, Vector3(0, 1.38, -1.42), Vector3(0, 2.12, -1.72), 0.13, sand)
	# The head, its muzzle forward and a little down; the ears.
	_limb(self, Vector3(0, 2.2, -1.7), Vector3(0, 2.07, -2.12), 0.11, sand)
	_blob(Vector3(0, 2.04, -2.16), Vector3(0.17, 0.15, 0.17), _mat(DARK))
	for side: float in [-1.0, 1.0]:
		_blob(Vector3(side * 0.08, 2.33, -1.68), Vector3(0.05, 0.1, 0.05), sand)
	# The tail.
	_limb(self, Vector3(0, 1.78, 0.98), Vector3(0, 1.12, 1.08), 0.035, _mat(DARK))
	# The load: a blanket over the hump, a wooden frame (an arch either end of the hump, two
	# bars along), a bag hung either side.
	_box(Vector3(0, 2.18, 0.05), Vector3(1.05, 0.06, 1.15), _mat(CLOTH))
	var wood := _mat(WOOD)
	for z: float in [-0.45, 0.55]:
		_limb(self, Vector3(-0.5, 2.0, z), Vector3(0, 2.62, z), 0.035, wood)
		_limb(self, Vector3(0.5, 2.0, z), Vector3(0, 2.62, z), 0.035, wood)
	for side: float in [-0.35, 0.35]:
		_limb(self, Vector3(side, 2.4, -0.5), Vector3(side, 2.4, 0.6), 0.03, wood)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 0.62, 1.82, 0.05), Vector3(0.3, 0.62, 0.75), _mat(BAG))
	# Legs: from the shoulder or hip to the knee, the knee to the foot's broad pad.
	for at: Vector3 in [Vector3(0.26, 1.32, -0.6), Vector3(-0.26, 1.32, -0.6), Vector3(0.26, 1.42, 0.62), Vector3(-0.26, 1.42, 0.62)]:
		var hip := Node3D.new()
		hip.position = at
		add_child(hip)
		var top := at.y - 0.72
		_limb(hip, Vector3.ZERO, Vector3(0, -(at.y - top), 0), 0.1 if at.z > 0.0 else 0.085, leg)
		var knee := Node3D.new()
		knee.position = Vector3(0, -(at.y - top), 0)
		hip.add_child(knee)
		_limb(knee, Vector3.ZERO, Vector3(0, -(top - 0.1), 0), 0.06, leg)
		var pad := _blob(Vector3(0, -(top - 0.05), -0.04), Vector3(0.2, 0.08, 0.26), _mat(DARK))
		pad.reparent(knee, false)
		_hips.append(hip)
		_knees.append(knee)
	if _bell_wav == null:
		_bell_wav = bell_stream()
		_grunt_wav = grunt_stream()
	_bell = _sound(_bell_wav, -10.0, 4.0)
	_bell.position = Vector3(0, 1.4, -1.45)
	_grunt = _sound(_grunt_wav, -4.0, 9.0)
	_grunt.position = Vector3(0, 2.1, -1.9)


## Walks it `metres` on: legs and knees with the ground covered, its bells on each step, a grunt
## now and then (`dt`: the time since the last frame).
func walk(metres: float, dt := 0.0) -> void:
	_walk += metres
	var ph := _walk / CaravanSim.SPEED * PACE * TAU
	# A camel paces: both legs of one side forward together; the knee bends as its leg swings
	# forward (the first half of its swing), straight while it bears the weight.
	for i in _hips.size():
		var p := ph + (0.0 if i % 2 == 0 else PI)
		_hips[i].rotation.x = sin(p) * SWING
		var front := i < 2
		_knees[i].rotation.x = maxf(cos(p), 0.0) * KNEE * (-1.0 if front else 1.0)
	if metres > 0.0 and bells and _walk >= _next_step:
		_next_step = _walk + CaravanSim.SPEED / PACE * 0.5
		if is_inside_tree():
			_bell.pitch_scale = _rng.randf_range(0.94, 1.06)
			_bell.play()
	_next_grunt -= dt
	if _next_grunt <= 0.0:
		_next_grunt = _rng.randf_range(GRUNT_EVERY.x, GRUNT_EVERY.y)
		if is_inside_tree():
			_grunt.pitch_scale = _rng.randf_range(0.85, 1.1)
			_grunt.play()


## Its bells: a small cluster struck at a step, bright partials dying away (made here, nothing
## recorded). 16-bit mono 22050 Hz, 0.6 s.
static func bell_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.6)
	var data := PackedByteArray()
	data.resize(n * 2)
	# Two little bells a few cents apart, each with its inharmonic partials.
	var partials := [[1870.0, 1.0, 9.0], [2410.0, 0.5, 12.0], [4180.0, 0.35, 16.0], [1915.0, 0.7, 8.0], [5230.0, 0.2, 20.0]]
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		for pr: Array in partials:
			v += sin(TAU * float(pr[0]) * t) * float(pr[1]) * exp(-t * float(pr[2]))
		v *= minf(t / 0.002, 1.0) * 0.32
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	return _wav(data, rate)


## Its grunt: a low rumbling gurgle, rising then falling (a buzz near 90 Hz through a throat of
## rough noise), 16-bit mono 22050 Hz, 1.1 s.
static func grunt_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 1.1)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var ph := 0.0
	var rough := 0.0
	for i in n:
		var t := float(i) / rate
		var f := 82.0 + 30.0 * sin(PI * t / 1.1) + 6.0 * sin(TAU * 7.0 * t)
		ph += TAU * f / rate
		rough = rough * 0.92 + rng.randf_range(-1.0, 1.0) * 0.08
		var buzz := sin(ph) * 0.6 + sin(ph * 2.0) * 0.3 + sin(ph * 3.0) * 0.15
		# Gurgles: the sound broken up a dozen times a second.
		var gurgle := 0.6 + 0.4 * absf(sin(TAU * 11.0 * t + sin(TAU * 3.0 * t)))
		var env := minf(t / 0.08, 1.0) * clampf((1.1 - t) / 0.25, 0.0, 1.0)
		var v := (buzz * gurgle + rough * 2.5) * env * 0.55
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	return _wav(data, rate)


static func _wav(data: PackedByteArray, rate: int) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	return s


func _sound(stream: AudioStream, db: float, unit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = 90.0
	p.bus = AudioSetup.SFX
	add_child(p)
	return p


## An ellipsoid: a unit sphere scaled to `size` (its width, height and length).
func _blob(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 16
	s.rings = 8
	m.mesh = s
	m.position = at
	m.scale = size
	m.material_override = mat
	add_child(m)
	return m


func _box(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = at
	m.material_override = mat
	add_child(m)
	return m


## A round limb from `a` to `b` (in `parent`'s space), `r` thick.
func _limb(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	var len := a.distance_to(b)
	c.radius = r
	c.height = len + 2.0 * r
	c.radial_segments = 10
	c.rings = 2
	m.mesh = c
	m.position = (a + b) * 0.5
	var up := (b - a) / maxf(len, 0.0001)
	var side := up.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	m.basis = Basis(side, up, side.cross(up))
	m.material_override = mat
	parent.add_child(m)
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m
