class_name Vehicle
extends AnimatableBody3D
## A car to drive (PUBG's vehicles, first step): an arcade model moved by the server from its
## driver's input (the movement stick: forward is the throttle, back brakes then reverses, sideways
## steers), kept on the ground by a ray and stopped by a wall ahead. Solid to walk into and to
## bullets (cover). Clients only draw it where the server says, eased between updates.

## Top speed forward and in reverse (m/s: about 70 and 18 km/h), acceleration, braking, the
## slowing with no throttle, and how fast it turns at full lock (radians per metre driven).
const TOP_SPEED := 19.0
const TOP_REVERSE := 5.0
const ACCEL := 6.5
const BRAKE := 14.0
const COAST := 2.5
const TURN := 0.11
## Half its length and width, and its height (metres): the sedan of CityMap._car_mesh.
const HALF_LENGTH := 2.3
const HALF_WIDTH := 0.9
const HEIGHT := 1.5
## The seats (in the car's space): the driver's, then three passengers' (as PUBG's cars carry a
## squad), and where each gets out (on their own side).
const SEATS := [Vector3(-0.4, 0.55, 0.2), Vector3(0.4, 0.55, 0.2), Vector3(-0.4, 0.55, 1.3), Vector3(0.4, 0.55, 1.3)]
const SEAT := Vector3(-0.4, 0.55, 0.2)
const EXIT := Vector3(-2.0, 0.05, 0.2)
## How near a player must be to get in.
const REACH := 3.0
## Running someone over: above HIT_SPEED (m/s) a body in its way is hit for HIT_DAMAGE per m/s
## and thrown aside; once per HIT_EVERY seconds each.
const HIT_SPEED := 4.0
const HIT_DAMAGE := 6.5
const HIT_EVERY := 1.0

var id := 0
var yaw := 0.0
var speed := 0.0
## Who sits in each seat (peer ids, 0: empty); the first is the driver.
var seats: Array = [0, 0, 0, 0]
var driver: int:
	get:
		return seats[0]
	set(v):
		seats[0] = v
## The engine (clients): our own synthesised loop (tools/audio/make_engine_sound.py), its pitch
## rising with the speed; idling while someone sits at the wheel, silent with nobody.
const ENGINE := "res://assets/audio/world/engine_loop.wav"
var _engine: AudioStreamPlayer3D
## Client: where the server last put it, eased towards.
var _target := Transform3D.IDENTITY
var _has_target := false


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(HALF_WIDTH * 2.0, HEIGHT, HALF_LENGTH * 2.0)
	col.shape = box
	col.position.y = HEIGHT * 0.5 + 0.1
	add_child(col)
	set_meta("surface", 2)


## The car's look: the sedan's mesh in `paint`.
func dress(paint: Color) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = CityMap._car_mesh(false)
	var mat := (mi.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	mat.albedo_color = paint
	mi.material_override = mat
	add_child(mi)
	var wav := (load(ENGINE) as AudioStreamWAV).duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = wav
	_engine.bus = AudioSetup.SFX
	_engine.unit_size = 8.0
	_engine.max_distance = 70.0
	_engine.position = Vector3(0.0, 0.6, -HALF_LENGTH * 0.6)
	add_child(_engine)


## The engine's pitch for a speed (idle at a standstill, about 2.4 times faster flat out) and its
## loudness (dB) for that speed with someone at the wheel.
static func engine_pitch(spd: float) -> float:
	return 0.8 + absf(spd) / TOP_SPEED * 1.6


static func engine_db(spd: float) -> float:
	return lerpf(-12.0, -2.0, clampf(absf(spd) / TOP_SPEED, 0.0, 1.0))


## One step of the arcade model: the new [speed, yaw] for `throttle` (-1..1: forward / back) and
## `steer` (-1..1: left / right) over `dt` seconds.
static func drive(spd: float, yw: float, throttle: float, steer: float, dt: float) -> Array:
	if throttle > 0.05:
		spd = minf(spd + (ACCEL if spd >= 0.0 else BRAKE) * throttle * dt, TOP_SPEED)
	elif throttle < -0.05:
		spd = maxf(spd + (BRAKE if spd > 0.0 else ACCEL * 0.6) * throttle * dt, -TOP_REVERSE)
	else:
		spd = move_toward(spd, 0.0, COAST * dt)
	# Turning with the distance driven (none standing still), the other way in reverse.
	yw -= steer * TURN * spd * dt
	return [spd, wrapf(yw, -PI, PI)]


## Server: one tick: drive (from the driver's `throttle` and `steer`; 0 with nobody), keep to the
## ground and stop at a wall ahead.
func step(throttle: float, steer: float, dt: float) -> void:
	var out := drive(speed, yaw, throttle, steer, dt)
	speed = out[0]
	yaw = out[1]
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var space := get_world_3d().direct_space_state
	if absf(speed) > 0.01:
		var ahead := fwd * signf(speed)
		var from := global_position + Vector3.UP * 0.7
		var q := PhysicsRayQueryParameters3D.create(from, from + ahead * (HALF_LENGTH + absf(speed) * dt + 0.3), 1)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			speed = 0.0
	var pos := global_position + fwd * speed * dt
	pos.y = ground_at(pos, global_position.y)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)


## The ground's height under `at` (a ray down from above it), `fallback` with none.
func ground_at(at: Vector3, fallback: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 6.0, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else fallback


## Whether a body standing at `at` is in the car's way (its box, a little grown).
func in_way(at: Vector3) -> bool:
	var local := global_transform.affine_inverse() * at
	return absf(local.x) < HALF_WIDTH + 0.35 and absf(local.z) < HALF_LENGTH + 0.35 and local.y > -0.5 and local.y < HEIGHT + 0.5


func seat_position(seat := 0) -> Vector3:
	return global_transform * (SEATS[seat] as Vector3)


## The first free seat (the driver's first), -1 when full.
func free_seat() -> int:
	for i in seats.size():
		if seats[i] == 0:
			return i
	return -1


## The seat `peer` sits in, -1 if none.
func seat_of(peer: int) -> int:
	return seats.find(peer) if peer != 0 else -1


func exit_position() -> Vector3:
	return global_transform * EXIT


## [id, position, yaw, speed, seats] for clients.
func to_array() -> Array:
	return [id, global_position, yaw, speed, seats.duplicate()]


## Client: the server's state; the car eases there (see _process).
func set_state(a: Array) -> void:
	yaw = a[2]
	speed = a[3]
	seats = (a[4] as Array).duplicate()
	_target = Transform3D(Basis(Vector3.UP, yaw), a[1])
	if not _has_target:
		global_transform = _target
		_has_target = true


func _process(dt: float) -> void:
	if _engine:
		var on := driver != 0 or absf(speed) > 0.3
		if on and not _engine.playing:
			_engine.play()
		elif not on and _engine.playing:
			_engine.stop()
		_engine.pitch_scale = engine_pitch(speed)
		_engine.volume_db = engine_db(speed)
	if _has_target and not multiplayer.is_server():
		var t := 1.0 - exp(-14.0 * dt)
		global_transform = Transform3D(global_basis.slerp(_target.basis, t), global_position.lerp(_target.origin, t))
