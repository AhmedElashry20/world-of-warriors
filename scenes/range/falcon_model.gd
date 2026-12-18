class_name FalconModel
extends Node3D
## The falcon as everyone sees it (FalconSim says where it is): a dark brown bird with long pointed
## wings swept back, its wings beating while it flies out and held still round the circle, leaning
## into the turn, now and then a few beats; dark brown above, pale buff below (what the ground
## sees); and its cry, made here (no recording: a falcon's
## "kek-kek-kek", rising and falling notes with a rasp), when released and every CRY_EVERY seconds
## round the circle, loud enough to be heard from the ground under it.

## Wing beats a second while it flies out, and how far they swing (radians).
const BEAT_RATE := 4.6
const BEAT_SWING := 0.55
## Round the circle: a short burst of beats every GLIDE_BEATS_EVERY seconds.
const GLIDE_BEATS_EVERY := 5.0
const GLIDE_BEATS_TIME := 0.9
const CRY_EVERY := 7.0
## Its parts (metres): half the wingspan beyond the shoulder, the body's length.
const WING := 0.52
const BODY := 0.42
const BROWN := Color(0.32, 0.25, 0.19)
const DARK := Color(0.17, 0.14, 0.12)
const PALE := Color(0.72, 0.64, 0.52)
const BEAK := Color(0.82, 0.68, 0.26)

var sim: FalconSim
var _left: Node3D
var _right: Node3D
var _cry: AudioStreamPlayer3D
var _next_cry := 0.0
var _heading := 0.0
var _roll := 0.0


## Built once and shared by every bird: making the cry (17 thousand samples in script), the
## materials and the flat meshes anew for each release took 6 to 12 ms of the server's tick at
## the moment a bot sent its falcon (Baghdad, 20 players: the match's worst tick, 21 ms).
static var _shared := {}


func _init(bird: FalconSim = null) -> void:
	sim = bird
	_build()


func _build() -> void:
	var brown := _mat(BROWN)
	var body := MeshInstance3D.new()
	body.mesh = _shape("body", func() -> Mesh:
		var cap := CapsuleMesh.new()
		cap.radius = 0.055
		cap.height = BODY
		return cap)
	body.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	body.material_override = brown
	add_child(body)
	var belly := MeshInstance3D.new()
	belly.mesh = _shape("belly", func() -> Mesh:
		var bm := CapsuleMesh.new()
		bm.radius = 0.045
		bm.height = BODY * 0.7
		return bm)
	belly.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	belly.position = Vector3(0.0, -0.018, -0.02)
	belly.material_override = _mat(PALE)
	add_child(belly)
	var head := MeshInstance3D.new()
	head.mesh = _shape("head", func() -> Mesh:
		var hm := SphereMesh.new()
		hm.radius = 0.052
		hm.height = 0.1
		return hm)
	head.position = Vector3(0.0, 0.015, -BODY * 0.5 - 0.01)
	head.material_override = _mat(DARK)
	add_child(head)
	var beak := MeshInstance3D.new()
	beak.mesh = _shape("beak", func() -> Mesh:
		var km := CylinderMesh.new()
		km.top_radius = 0.0
		km.bottom_radius = 0.016
		km.height = 0.04
		return km)
	beak.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	beak.position = Vector3(0.0, 0.005, -BODY * 0.5 - 0.075)
	beak.material_override = _mat(BEAK)
	add_child(beak)
	# The tail: a narrow fan behind.
	var pale := _mat(PALE)
	_two_sided(self, [Vector2(-0.03, 0.14), Vector2(0.03, 0.14), Vector2(0.07, 0.34), Vector2(-0.07, 0.34)], brown, pale)
	# The wings: long, pointed, swept back (a falcon's, not a vulture's broad fingers): a broad
	# arm to the wrist, then the hand tapering to a point behind; each from its shoulder so a
	# beat swings it about the body.
	_left = _wing(-1.0, brown, pale)
	_right = _wing(1.0, brown, pale)
	_cry = AudioStreamPlayer3D.new()
	if not _shared.has("cry"):
		_shared["cry"] = cry_stream()
	_cry.stream = _shared["cry"]
	_cry.unit_size = 18.0
	_cry.max_distance = 180.0
	_cry.volume_db = -4.0
	add_child(_cry)


func _shape(key: String, make: Callable) -> Mesh:
	if not _shared.has(key):
		_shared[key] = make.call()
	return _shared[key]


func _wing(side: float, top: Material, under: Material) -> Node3D:
	var shoulder := Node3D.new()
	shoulder.position = Vector3(side * 0.045, 0.02, -0.06)
	add_child(shoulder)
	var outline := [Vector2(0.0, -0.07), Vector2(0.16, -0.1), Vector2(0.3, -0.06), Vector2(WING, 0.07),
		Vector2(0.4, 0.08), Vector2(0.26, 0.1), Vector2(0.12, 0.14), Vector2(0.0, 0.12)]
	var pts: Array = []
	for v: Vector2 in outline:
		pts.append(Vector2(v.x * side, v.y))
	_two_sided(shoulder, pts, top, under)
	return shoulder


## A flat part: `top` seen from above, `under` from below (two sheets a few millimetres apart).
func _two_sided(parent: Node3D, pts: Array, top: Material, under: Material) -> void:
	for k: Array in [[top, 0.003], [under, -0.003]]:
		var m := MeshInstance3D.new()
		var key := str(pts)
		if not _shared.has(key):
			_shared[key] = _flat(pts)
		m.mesh = _shared[key]
		m.material_override = k[0]
		m.position.y = k[1]
		parent.add_child(m)


func _mat(c: Color) -> StandardMaterial3D:
	if _shared.has(c):
		return _shared[c]
	var m := StandardMaterial3D.new()
	_shared[c] = m
	m.albedo_color = c
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A flat shape in the bird's level plane (x across, z back), as a fan from its first corner.
func _flat(pts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in range(1, pts.size() - 1):
		for v: Vector2 in [pts[0], pts[i], pts[i + 1]]:
			st.add_vertex(Vector3(v.x, 0.0, v.y))
	return st.commit()


## How far the wings stand up from level (radians) `t` seconds after release: beating on the way
## out, held a little up (the soaring dihedral) round the circle with a burst now and then.
static func wing_lift(t: float, circling: bool) -> float:
	if not circling:
		return sin(t * TAU * BEAT_RATE) * BEAT_SWING
	var into := fmod(t, GLIDE_BEATS_EVERY)
	if into < GLIDE_BEATS_TIME:
		return 0.12 + sin(into * TAU * BEAT_RATE) * BEAT_SWING * 0.7
	return 0.12


## Places it `t` seconds after release (its sim's flight), its wings and its lean.
func place(t: float, dt: float) -> void:
	if sim == null:
		return
	position = sim.position_at(t)
	var heading := sim.heading_at(t)
	# Leaning into the turn: the way its heading turns says which wing is down.
	var turn := wrapf(heading - _heading, -PI, PI)
	_heading = heading
	var want := sim.bank_at(t) * (signf(turn) if absf(turn) > 0.0001 else 0.0)
	_roll = lerpf(_roll, want, clampf(dt * 3.0, 0.0, 1.0))
	rotation = Vector3(0.0, heading, _roll)
	var lift := wing_lift(t, sim.circling(t))
	_left.rotation = Vector3(0.0, 0.0, -lift)
	_right.rotation = Vector3(0.0, 0.0, lift)
	if t >= _next_cry and is_inside_tree():
		_cry.play()
		_next_cry = t + (CRY_EVERY if t > 0.5 else sim.out_time() + 1.0)


## Its cry: three to four sharp notes, each falling from about 3.2 kHz with a rasp (the second
## harmonic and some noise), as 16-bit mono at 22050 Hz.
static func cry_stream() -> AudioStreamWAV:
	var rate := 22050
	var notes := 4
	var note := 0.13
	var gap := 0.06
	var n := int((note + gap) * notes * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 27
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		var k := int(t / (note + gap))
		var into := t - k * (note + gap)
		var v := 0.0
		if into < note:
			var f := lerpf(3300.0, 2500.0, into / note) * (1.0 - 0.04 * k)
			phase += TAU * f / rate
			var env := minf(into / 0.012, 1.0) * pow(1.0 - into / note, 1.6)
			v = (sin(phase) * 0.7 + sin(phase * 2.0) * 0.22 + rng.randf_range(-1.0, 1.0) * 0.12) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	return s
