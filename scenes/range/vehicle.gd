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

## A car, or a pickup with a gun in its bed (a "technical": the owner, Nov 2, four in every match,
## three with a heavy machine gun, one with rockets).
enum Kind { CAR, TECHNICAL_MG, TECHNICAL_ROCKETS }
const TECH_HALF_LENGTH := 2.6
const TECH_HALF_WIDTH := 1.0
const TECH_HEIGHT := 1.85
## A technical's seats: the driver, the passenger, the gunner standing in the bed behind the gun,
## and one more in the bed.
const TECH_SEATS := [Vector3(-0.45, 0.62, -0.25), Vector3(0.45, 0.62, -0.25), Vector3(0.0, 0.98, 1.75), Vector3(0.55, 0.98, 2.3)]
const GUNNER_SEAT := 2
## Where the gun turns (in the car's space): on its post over the bed, behind the cab.
const GUN_PIVOT := Vector3(0.0, 2.05, 1.05)
const MG_DATA := "res://data/vehicles/dshk.tres"
const ROCKETS_DATA := "res://data/vehicles/rockets.tres"

var kind := Kind.CAR
## The gun in a technical's bed (null in a car): whoever stands at it holds it (Loadout.mounted).
var gun: WeaponSim
## Clients: the gun's look, turned to its gunner's aim.
var _gun_pivot: Node3D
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
## The car's other sounds (clients; RangeFx.play_3d for the one-offs): a door at each seat taken or
## left, the starter as a driver gets in, the tyres squealing under hard braking at speed, and the
## crunch of a crash (the speed gone at a wall). Worked out from the speed and the seats as they
## change (the server's, or as it sends them), so nothing new goes over the network.
const SKID := "res://assets/audio/world/car_skid.wav"
## A crash: from at least CRASH_SPEED (m/s), the speed cut to CRASH_LEFT of it or less, faster than
## CRASH_DECEL (m/s per s: braking is BRAKE).
const CRASH_SPEED := 6.0
const CRASH_LEFT := 0.35
const CRASH_DECEL := 30.0
## Squealing: slowing faster than SKID_DECEL while above SKID_SPEED; full at SKID_FULL more.
const SKID_DECEL := 9.0
const SKID_SPEED := 4.0
const SKID_FULL := 8.0
var _skid: AudioStreamPlayer3D
var _skid_level := 0.0
var _heard_speed := 0.0
var _heard_at := 0
var _heard_seats: Array = [0, 0, 0, 0]
## Client: where the server last put it, eased towards.
var _target := Transform3D.IDENTITY
var _has_target := false


func _ready() -> void:
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(half_width() * 2.0, height(), half_length() * 2.0)
	col.shape = box
	col.position.y = height() * 0.5 + 0.1
	if is_technical():
		# The cab only (the bed is open: its gunner stands in it).
		box.size = Vector3(half_width() * 2.0, 1.15, half_length() * 2.0)
		col.position.y = 1.15 * 0.5 + 0.1
		gun = WeaponSim.new(load(ROCKETS_DATA if kind == Kind.TECHNICAL_ROCKETS else MG_DATA))
	add_child(col)
	# (Metal: a bullet clinks off it with sparks.)
	set_meta("surface", 4)


## The car's look: CarModel's real sedan in `paint`; a technical, the real pickup with its gun.
func dress(paint: Color) -> void:
	if is_technical():
		CarModel.build_real(self, paint, true)
		_gun_pivot = GunMount.build(self, GUN_PIVOT, kind == Kind.TECHNICAL_ROCKETS)
	else:
		# The real sedan (the owner, Nov 2: "the cars realistic"), its glass clear: the driver and
		# passengers are seen inside.
		CarModel.build_real(self, paint)
	# (Within Quality.car_far on the low tiers.)
	var far := Quality.car_far(Settings.graphics)
	if far > 0.0:
		for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = far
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


## How hard a change of speed from `prev` to `now` over `dt` seconds was a crash (0: none; up to 1).
static func crash_strength(prev: float, now: float, dt: float) -> float:
	var a := absf(prev)
	var b := absf(now)
	if a < CRASH_SPEED or b > a * CRASH_LEFT or (a - b) / maxf(dt, 0.001) < CRASH_DECEL:
		return 0.0
	return clampf((a - b) / TOP_SPEED * 1.2, 0.3, 1.0)


## How loud the tyres squeal (0..1) slowing from `prev` to `now` over `dt` seconds.
static func skid_level(prev: float, now: float, dt: float) -> float:
	var b := absf(now)
	var decel := (absf(prev) - b) / maxf(dt, 0.001)
	if b < SKID_SPEED or decel < SKID_DECEL:
		return 0.0
	return clampf((decel - SKID_DECEL) / SKID_FULL, 0.25, 1.0) * clampf(b / 10.0, 0.3, 1.0)


## The seats from `before` to `after`: [doors (one each seat taken or left), the driver got in].
static func seat_changes(before: Array, after: Array) -> Array:
	var doors := 0
	for i in mini(before.size(), after.size()):
		if int(before[i]) != int(after[i]):
			doors += 1 if int(before[i]) == 0 or int(after[i]) == 0 else 2
	var starts := before.size() > 0 and after.size() > 0 and int(before[0]) == 0 and int(after[0]) != 0
	return [doors, starts]


## The car's sounds for what changed since last heard (see SKID).
func _listen(fx: RangeFx) -> void:
	var now := Time.get_ticks_msec()
	if _heard_at == 0:
		# First seen (a car already driven, or with people in it, as we join): nothing to hear.
		_heard_speed = speed
		_heard_seats = seats.duplicate()
		_heard_at = now
		return
	if speed != _heard_speed:
		# (Over a quarter second at most: a car at a steady speed sends the same one for a while.)
		var dt := clampf(float(now - _heard_at) / 1000.0, 1.0 / 60.0, 0.25)
		var hit := crash_strength(_heard_speed, speed, dt)
		if hit > 0.0:
			fx.play_3d("car_crash_%d" % (randi() % 3 + 1), global_position + Vector3(0, 0.6, 0), lerpf(-8.0, 2.0, hit), 0.06)
		_skid_level = maxf(_skid_level, skid_level(_heard_speed, speed, dt))
		_heard_speed = speed
		_heard_at = now
	if seats != _heard_seats:
		var ch := seat_changes(_heard_seats, seats)
		var at := global_position + Vector3(0, 0.8, 0)
		for i in mini(int(ch[0]), 2):
			# Opened and shut: the latch, then the slam a moment after.
			fx.play_3d("car_door_open", at, -6.0, 0.05)
			get_tree().create_timer(0.45 + 0.15 * i).timeout.connect(func() -> void:
				if is_instance_valid(fx):
					fx.play_3d("car_door_close", at, -3.0, 0.05))
		if ch[1]:
			fx.play_3d("car_start", global_position + Vector3(0.0, 0.6, -HALF_LENGTH * 0.6), -4.0, 0.02)
		_heard_seats = seats.duplicate()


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
	# (Parked: a ray and a moved body sixty times a second, for each of them, for nothing.)
	if speed == 0.0 and throttle == 0.0:
		return
	var out := drive(speed, yaw, throttle, steer, dt)
	speed = out[0]
	yaw = out[1]
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var space := get_world_3d().direct_space_state
	if absf(speed) > 0.01:
		var ahead := fwd * signf(speed)
		var from := global_position + Vector3.UP * 0.7
		var q := PhysicsRayQueryParameters3D.create(from, from + ahead * (half_length() + absf(speed) * dt + 0.3), 1)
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
	return absf(local.x) < half_width() + 0.35 and absf(local.z) < half_length() + 0.35 and local.y > -0.5 and local.y < height() + 0.5


func is_technical() -> bool:
	return kind != Kind.CAR


func half_length() -> float:
	return TECH_HALF_LENGTH if is_technical() else HALF_LENGTH


func half_width() -> float:
	return TECH_HALF_WIDTH if is_technical() else HALF_WIDTH


func height() -> float:
	return TECH_HEIGHT if is_technical() else HEIGHT


func seat_spots() -> Array:
	return TECH_SEATS if is_technical() else SEATS


## The seat at the gun (-1: none).
func gunner_seat() -> int:
	return GUNNER_SEAT if is_technical() else -1


func seat_position(seat := 0) -> Vector3:
	return global_transform * (seat_spots()[seat] as Vector3)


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


## [id, position, yaw, speed, seats, kind] for clients.
func to_array() -> Array:
	return [id, global_position, yaw, speed, seats.duplicate(), kind]


## Client: the server's state; the car eases there (see _process).
func set_state(a: Array) -> void:
	yaw = a[2]
	speed = a[3]
	seats = (a[4] as Array).duplicate()
	_target = Transform3D(Basis(Vector3.UP, yaw), a[1])
	if not _has_target:
		global_transform = _target
		_has_target = true


## Clients: the gun turned to `aim_yaw` and `aim_pitch` (its gunner's), level along the car with
## nobody at it.
func aim_gun(aim_yaw: float, aim_pitch: float) -> void:
	if _gun_pivot:
		_gun_pivot.global_basis = Basis(Vector3.UP, aim_yaw) * Basis(Vector3.RIGHT, clampf(aim_pitch, -0.35, 0.6))


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("vehicles", frame_t0)


func _process_timed(dt: float) -> void:
	if _gun_pivot:
		# Turned to its gunner's aim (players are the range's, this car's parent).
		var everyone: Variant = get_parent().get("players")
		var gunner: Node3D = (everyone as Dictionary).get(seats[GUNNER_SEAT]) if everyone is Dictionary else null
		if gunner and gunner.get("alive"):
			aim_gun(float(gunner.get("yaw")), float(gunner.get("pitch")))
		else:
			aim_gun(yaw, 0.0)
	if _engine:
		var on := driver != 0 or absf(speed) > 0.3
		if on and not _engine.playing:
			_engine.play()
		elif not on and _engine.playing:
			_engine.stop()
		_engine.pitch_scale = engine_pitch(speed)
		_engine.volume_db = engine_db(speed)
		var fx: Variant = get_parent().get("_fx")
		if fx is RangeFx:
			_listen(fx)
		# The squeal held while the car keeps slowing hard, dying away within a quarter second.
		if _skid_level > 0.02:
			if _skid == null:
				_skid = AudioStreamPlayer3D.new()
				_skid.stream = load(SKID)
				_skid.bus = AudioSetup.SFX
				_skid.unit_size = 10.0
				_skid.max_distance = 80.0
				_skid.position = Vector3(0.0, 0.3, HALF_LENGTH * 0.5)
				add_child(_skid)
			if not _skid.playing:
				_skid.play()
			_skid.volume_db = linear_to_db(_skid_level) - 4.0
			_skid.pitch_scale = 0.9 + 0.2 * clampf(absf(speed) / TOP_SPEED, 0.0, 1.0)
		elif _skid and _skid.playing:
			_skid.stop()
		_skid_level = move_toward(_skid_level, 0.0, dt * 4.0)
	# (A client whose server went away keeps a closed peer until it leaves: asking it is_server() raised
	# an engine error every frame for every car, 335 in the NET suite.)
	if _has_target and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED \
			and not multiplayer.is_server():
		var t := 1.0 - exp(-14.0 * dt)
		global_transform = Transform3D(global_basis.slerp(_target.basis, t), global_position.lerp(_target.origin, t))
