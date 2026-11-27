class_name CamelModel
extends Node3D
## A loaded camel of a caravan (CaravanView): a dromedary built here from smooth lofted shapes,
## each a run of rounded cross-sections (Loft), not balls and rods: the barrel of its body with
## its deep chest, the one hump, the long neck that drops forward from the shoulders and curves up
## to a head held high, a muzzle, small ears, a thin tail; legs long and thin, thick only at the
## thigh, each with its knee (the hind ones their hock), a broad soft pad for a foot. On the hump a
## wooden saddle frame over a blanket, a bag either side. The legs pace (both of a side together),
## the knee folding as each comes forward; the head nods with the step. The lead camel's bells
## ring with its steps; now and then it grunts. Proportions from a dromedary's: withers about
## 1.9 m, hump top 2.25 m, belly 1.15 m, head at 2.3 m. A stand-in until a modelled, rigged camel.

const COAT := Color(0.64, 0.49, 0.32)
const COAT_DARK := Color(0.52, 0.39, 0.26)
const DARK := Color(0.33, 0.25, 0.18)
const WOOD := Color(0.36, 0.24, 0.14)
const CLOTH := Color(0.55, 0.16, 0.12)
const BAG := Color(0.42, 0.33, 0.22)
## Steps a second at its walk, how far its legs swing and its knees fold (radians).
const PACE := 1.1
const SWING := 0.26
const KNEE := 0.42
## Its grunt: once in this many seconds or so.
const GRUNT_EVERY := Vector2(9.0, 22.0)
## Round each cross-section.
const SIDES := 14

var bells := false
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _neck: Node3D
var _walk := 0.0
var _bell: AudioStreamPlayer3D
var _grunt: AudioStreamPlayer3D
var _next_step := 0.5
var _next_grunt := 0.0
var _rng := RandomNumberGenerator.new()
static var _bell_wav: AudioStreamWAV
static var _grunt_wav: AudioStreamWAV
static var _meshes := {}


func _ready() -> void:
	_rng.seed = get_instance_id()
	_next_grunt = _rng.randf_range(2.0, GRUNT_EVERY.y)
	var coat := _mat(COAT)
	if _meshes.is_empty():
		_build_meshes()
	_add(self, _meshes["body"], coat)
	_add(self, _meshes["hump"], coat)
	_add(self, _meshes["tail"], _mat(COAT_DARK))
	# The neck and head turn together at the shoulders (a nod with each step).
	_neck = Node3D.new()
	_neck.position = Vector3(0, 1.72, -0.92)
	add_child(_neck)
	_add(_neck, _meshes["neck"], coat).position = -_neck.position
	_add(_neck, _meshes["head"], coat).position = -_neck.position
	for side: float in [-1.0, 1.0]:
		var ear := _add(_neck, _meshes["ear"], coat)
		ear.position = Vector3(side * 0.07, 2.38, -1.96) - _neck.position
		ear.rotation = Vector3(-0.3, 0, side * 0.5)
		var eye := _add(_neck, _meshes["eye"], _mat(DARK))
		eye.position = Vector3(side * 0.085, 2.33, -2.06) - _neck.position
	# The load.
	# A blanket draped over the hump, a low wooden frame on it (an arch at either end of the
	# hump, a bar either side), and a soft sack hung either side.
	_add(self, _meshes["blanket"], _mat(CLOTH))
	var wood := _mat(WOOD)
	for z: float in [-0.36, 0.46]:
		_add(self, Loft.tube([[Vector3(-0.4, 2.0, z), 0.025, 0.025], [Vector3(-0.22, 2.3, z), 0.025, 0.025], [Vector3(0, 2.36, z), 0.025, 0.025], [Vector3(0.22, 2.3, z), 0.025, 0.025], [Vector3(0.4, 2.0, z), 0.025, 0.025]], 8), wood)
	for side: float in [-0.3, 0.3]:
		_add(self, Loft.rod(Vector3(side, 2.2, -0.4), Vector3(side, 2.2, 0.5), 0.022), wood)
	for side: float in [-1.0, 1.0]:
		var sack := _add(self, _meshes["sack"], _mat(BAG))
		sack.position = Vector3(side * 0.5, 0.0, 0.05)
		sack.scale = Vector3(side, 1.0, 1.0)
	# Legs: front at the shoulders, hind at the hips, each turning at its top and its knee.
	var legs := [[Vector3(0.21, 1.42, -0.6), "front"], [Vector3(-0.21, 1.42, -0.6), "front"],
		[Vector3(0.21, 1.5, 0.62), "hind"], [Vector3(-0.21, 1.5, 0.62), "hind"]]
	for l: Array in legs:
		var hip := Node3D.new()
		hip.position = l[0]
		add_child(hip)
		_add(hip, _meshes[String(l[1]) + "_upper"], coat)
		var knee := Node3D.new()
		knee.position = Vector3(0, -(l[0] as Vector3).y + 0.72, 0)
		hip.add_child(knee)
		_add(knee, _meshes["lower"], _mat(COAT_DARK))
		var pad := _add(knee, _meshes["pad"], _mat(DARK))
		pad.position = Vector3(0, -0.66, -0.03)
		_hips.append(hip)
		_knees.append(knee)
	if _bell_wav == null:
		_bell_wav = bell_stream()
		_grunt_wav = grunt_stream()
	_bell = _sound(_bell_wav, -10.0, 4.0)
	_bell.position = Vector3(0, 1.45, -1.4)
	_grunt = _sound(_grunt_wav, -4.0, 9.0)
	_grunt.position = Vector3(0, 2.25, -2.2)


## The shapes, made once for every camel (in the camel's own space: -z forward, y up, the
## ground at 0).
static func _build_meshes() -> void:
	# [centre (y, z), half width, half height] along the body, rump to chest.
	var body := [[1.62, 1.08, 0.08, 0.1], [1.62, 0.95, 0.27, 0.28], [1.6, 0.7, 0.38, 0.36], [1.56, 0.4, 0.43, 0.4],
		[1.55, 0.1, 0.45, 0.41], [1.55, -0.2, 0.44, 0.43], [1.55, -0.5, 0.4, 0.45], [1.6, -0.75, 0.33, 0.4],
		[1.7, -0.92, 0.21, 0.27], [1.76, -1.0, 0.1, 0.12]]
	_meshes["body"] = Loft.tube(body.map(func(r: Array) -> Array: return [Vector3(0, r[0], r[1]), r[2], r[3]]))
	var hump := [[1.86, 0.55, 0.06, 0.03], [1.94, 0.38, 0.24, 0.14], [2.0, 0.15, 0.31, 0.22], [1.99, -0.08, 0.29, 0.21],
		[1.94, -0.28, 0.21, 0.12], [1.88, -0.42, 0.06, 0.03]]
	_meshes["hump"] = Loft.tube(hump.map(func(r: Array) -> Array: return [Vector3(0, r[0], r[1]), r[2], r[3]]))
	# The neck: down and forward from the shoulders, then up to the head.
	var neck := [[1.75, -0.92, 0.19, 0.22], [1.58, -1.2, 0.16, 0.19], [1.47, -1.45, 0.14, 0.16], [1.52, -1.66, 0.125, 0.14],
		[1.75, -1.82, 0.115, 0.125], [2.05, -1.9, 0.105, 0.115], [2.28, -1.93, 0.1, 0.11]]
	_meshes["neck"] = Loft.tube(neck.map(func(r: Array) -> Array: return [Vector3(0, r[0], r[1]), r[2], r[3]]))
	var head := [[2.3, -1.86, 0.06, 0.06], [2.33, -1.94, 0.1, 0.12], [2.32, -2.08, 0.095, 0.11], [2.27, -2.24, 0.075, 0.085],
		[2.22, -2.38, 0.065, 0.07], [2.19, -2.46, 0.05, 0.05], [2.18, -2.5, 0.02, 0.02]]
	_meshes["head"] = Loft.tube(head.map(func(r: Array) -> Array: return [Vector3(0, r[0], r[1]), r[2], r[3]]))
	_meshes["ear"] = Loft.tube([[Vector3(0, 0, 0), 0.03, 0.02], [Vector3(0, 0.05, 0), 0.025, 0.015], [Vector3(0, 0.09, 0), 0.004, 0.004]])
	_meshes["eye"] = Loft.tube([[Vector3(0, 0, 0.012), 0.004, 0.004], [Vector3(0, 0, 0), 0.02, 0.016], [Vector3(0, 0, -0.012), 0.004, 0.004]])
	_meshes["tail"] = Loft.tube([[Vector3(0, 1.66, 1.05), 0.04, 0.04], [Vector3(0, 1.45, 1.12), 0.03, 0.03], [Vector3(0, 1.2, 1.12), 0.025, 0.025], [Vector3(0, 1.08, 1.1), 0.045, 0.045], [Vector3(0, 1.0, 1.09), 0.01, 0.01]])
	# Upper legs from the top (0) to the knee: the front ones slim, the hind thighs broad.
	_meshes["front_upper"] = Loft.tube([[Vector3(0, 0.05, 0), 0.1, 0.14], [Vector3(0, -0.2, 0), 0.095, 0.12], [Vector3(0, -0.45, 0.01), 0.065, 0.075], [Vector3(0, -0.7, 0.0), 0.06, 0.065], [Vector3(0, -0.74, 0.0), 0.045, 0.045]])
	_meshes["hind_upper"] = Loft.tube([[Vector3(0, 0.08, 0), 0.13, 0.2], [Vector3(0, -0.15, 0.03), 0.12, 0.17], [Vector3(0, -0.45, 0.04), 0.07, 0.08], [Vector3(0, -0.76, 0.0), 0.055, 0.06], [Vector3(0, -0.8, 0.0), 0.04, 0.04]])
	# Below the knee: thin, to the fetlock just over the pad.
	_meshes["lower"] = Loft.tube([[Vector3(0, 0.02, 0), 0.05, 0.055], [Vector3(0, -0.3, 0), 0.04, 0.045], [Vector3(0, -0.56, -0.01), 0.038, 0.042], [Vector3(0, -0.64, -0.03), 0.05, 0.05]])
	# The blanket: a cloth over the hump and down the flanks a little.
	_meshes["blanket"] = Loft.tube([[Vector3(0, 1.95, 0.6), 0.47, 0.16], [Vector3(0, 2.04, 0.35), 0.48, 0.2], [Vector3(0, 2.08, 0.05), 0.5, 0.21], [Vector3(0, 2.05, -0.25), 0.48, 0.2], [Vector3(0, 1.96, -0.45), 0.45, 0.16]])
	# A sack: full at the bottom, gathered at its neck where it hangs from the frame (+x out).
	_meshes["sack"] = Loft.tube([[Vector3(0.02, 2.12, 0), 0.04, 0.05], [Vector3(0.06, 2.0, 0), 0.1, 0.18], [Vector3(0.1, 1.78, 0), 0.14, 0.3], [Vector3(0.1, 1.6, 0), 0.13, 0.28], [Vector3(0.07, 1.52, 0), 0.06, 0.12]])
	_meshes["pad"] = Loft.tube([[Vector3(0, 0.0, 0.08), 0.04, 0.02], [Vector3(0, 0.0, 0.03), 0.1, 0.045], [Vector3(0, 0.0, -0.07), 0.09, 0.04], [Vector3(0, 0.0, -0.12), 0.03, 0.015]])


## Walks it `metres` on: legs and knees with the ground covered, the head's nod, its bells on
## each step, a grunt now and then (`dt`: the time since the last frame).
func walk(metres: float, dt := 0.0) -> void:
	_walk += metres
	var ph := _walk / CaravanSim.SPEED * PACE * TAU
	# A camel paces: both legs of one side forward together; the knee folds as its leg comes
	# forward (the first half of its swing: the front knee forward, the hind hock back), straight
	# while it bears the weight.
	for i in _hips.size():
		var p := ph + (0.0 if i % 2 == 0 else PI)
		_hips[i].rotation.x = sin(p) * SWING
		var front := i < 2
		_knees[i].rotation.x = maxf(cos(p), 0.0) * KNEE * (-1.0 if front else 1.0)
	if _neck:
		_neck.rotation.x = sin(ph * 2.0) * 0.05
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
	var partials := [[1870.0, 1.0, 9.0], [2410.0, 0.5, 12.0], [4180.0, 0.35, 16.0], [1915.0, 0.7, 8.0], [5230.0, 0.2, 20.0]]
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		for pr: Array in partials:
			v += sin(TAU * float(pr[0]) * t) * float(pr[1]) * exp(-t * float(pr[2]))
		v *= minf(t / 0.002, 1.0) * 0.32
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	return _wav(data, rate)


## Its grunt: a low rumbling gurgle, rising then falling, 16-bit mono 22050 Hz, 1.1 s.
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


func _add(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	parent.add_child(m)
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


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.92
	return m
