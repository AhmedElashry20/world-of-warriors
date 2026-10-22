class_name NetPlayer
extends CharacterBody3D
## A player body in the online range. On the server it is simulated from the owner's input
## frames. On the owning client it runs the same simulation ahead of the server (prediction) and
## is corrected by snapshots. Other clients only interpolate it between snapshots.

const HEIGHT := 1.8
const RADIUS := 0.35
const EYE_STAND := 1.62
const EYE_CROUCH := 1.1
## Players block the world but not each other for now; bullets use Hitscan, not physics.
const LAYER_PLAYERS := 2
## 80 + 4 x Endurance; range players have the default Endurance 5 (CLAUDE.md section 4).
const MAX_HP := 100.0

## Snapshot layout: [id, px, py, pz, vx, vy, vz, yaw, pitch, grounded, crouch, hp, alive, weapon, ack]
const S_HP := 11
const S_ALIVE := 12
const S_WEAPON := 13
const S_ACK := 14

var peer_id: int = 0
var cfg: BalanceConfig
var weapon: WeaponSim
## True on the client that controls this body (it owns the camera).
var is_local := false
var yaw: float = 0.0
var pitch: float = 0.0
var crouching := false
var sprinting := false
## Floor state from the last simulated step, kept separately so a snapshot can restore it.
var grounded := true
var hp := MAX_HP
var alive := true
## Server only.
var respawn_left := 0.0
## Server: when this body last came back (msec), so bots give a fresh player a moment.
var spawned_at := 0
var history := PoseHistory.new()
var camera: Camera3D
var viewmodel: Viewmodel
## Short visual camera kick in radians (x = up), springs back; does not change the aim.
var punch := Vector2.ZERO
## Client: direction of the last bullet seen hitting this body and when (msec), so a killed
## soldier falls away from the shot.
var hit_dir := Vector3.ZERO
var hit_at := 0

var _visual: Node3D
var _soldier: SoldierModel
var _last_pos := Vector3.ZERO
var _speed := 0.0
var _smooth := Vector3.ZERO
var _eye := EYE_STAND
var _punch_vel := Vector2.ZERO
## Drawn as a ragdoll (killed, not yet respawned).
var _down := false
## Local camera feel (presentation only): step bob phase, landing dip spring, strafe roll,
## sprint widening, and the health seen last frame (a hit makes the view flinch).
var _bob_t := 0.0
var _land := 0.0
var _land_vel := 0.0
var _was_grounded := true
var _fall_speed := 0.0
var _roll := 0.0
var _sprint_fov := 0.0
var _cam_hp := MAX_HP
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func setup(id: int, config: BalanceConfig, weapon_data: WeaponData, local: bool) -> void:
	peer_id = id
	cfg = config
	weapon = WeaponSim.new(weapon_data)
	is_local = local
	name = "P%d" % id


func _ready() -> void:
	collision_layer = 1 << (LAYER_PLAYERS - 1)
	collision_mask = 1
	floor_snap_length = 0.3
	var shape := CapsuleShape3D.new()
	shape.height = HEIGHT
	shape.radius = RADIUS
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = HEIGHT * 0.5
	add_child(col)
	if DisplayServer.get_name() == "headless" and not is_local:
		return
	_build_visual()
	if is_local:
		camera = Camera3D.new()
		camera.fov = Settings.fov
		camera.near = 0.03
		camera.current = true
		add_child(camera)
		viewmodel = Viewmodel.new()
		camera.add_child(viewmodel)
		viewmodel.warm_up.call_deferred()
		_visual.visible = false


## One fixed tick from one input frame: movement, then the weapon. Used by the server and by
## client prediction. Returns the weapon step result (shots are aim angles in radians).
func simulate(input: NetInput, dt: float) -> Dictionary:
	yaw = input.yaw
	pitch = input.pitch
	if not alive:
		velocity = Vector3.ZERO
		sprinting = false
		return {"shots": []}
	crouching = input.has(NetInput.CROUCH)
	sprinting = FpsMovement.is_sprinting(input) and input.move.length() > 0.1
	velocity = FpsMovement.step_velocity(velocity, input, grounded, dt, cfg, _gravity, weapon.data.ads_move_factor)
	move_and_slide()
	grounded = is_on_floor()
	var speed := Vector2(velocity.x, velocity.z).length()
	return weapon.step(input, dt, speed, grounded, sprinting, cfg.run_speed, peer_id * 1000003 + input.seq)


func eye_height() -> float:
	return EYE_CROUCH if crouching else EYE_STAND


## Where bullets start: the eye, as the server sees it.
func eye_position() -> Vector3:
	return global_position + Vector3(0.0, eye_height(), 0.0)


func current_spread() -> float:
	return weapon.spread(Vector2(velocity.x, velocity.z).length(), grounded, crouching, cfg.run_speed)


func snapshot() -> Array:
	var p := global_position
	return [peer_id, p.x, p.y, p.z, velocity.x, velocity.y, velocity.z, yaw, pitch,
		1 if grounded else 0, 1 if crouching else 0, hp, 1 if alive else 0, weapon.to_array()]


## Moves the body to an authoritative state from a snapshot.
func set_state(s: Array) -> void:
	global_position = Vector3(s[1], s[2], s[3])
	velocity = Vector3(s[4], s[5], s[6])
	yaw = s[7]
	pitch = s[8]
	grounded = s[9] == 1
	crouching = s[10] == 1
	hp = s[S_HP]
	alive = s[S_ALIVE] == 1
	weapon.from_array(s[S_WEAPON])


## After a prediction correction the visible model keeps its old place and eases into the new
## one, so small corrections do not show as a jump. Large ones (teleports) snap.
func settle_from(before: Vector3) -> void:
	var err := before - global_position
	_smooth = (_smooth + err) if err.length() < 2.0 else Vector3.ZERO


## Server: back to full health and ammo at a spawn point.
func respawn(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	hp = MAX_HP
	alive = true
	respawn_left = 0.0
	spawned_at = Time.get_ticks_msec()
	weapon.refill()
	history.clear()


## Client: visual kick for one of our own shots.
func kick(strength: float) -> void:
	_punch_vel += Vector2(strength * 1.0, randf_range(-0.5, 0.5) * strength) * 9.0


func _process(dt: float) -> void:
	if _visual == null:
		return
	_smooth = _smooth.lerp(Vector3.ZERO, 1.0 - exp(-15.0 * dt))
	_eye = move_toward(_eye, eye_height(), dt * 4.0)
	if _soldier and alive == _down:
		_set_down(not alive)
	_visual.visible = (alive or _down) and not is_local
	if _down:
		# The bodies fall in world space; the model's own transform stays where it died.
		return
	_visual.position = _smooth
	_visual.rotation.y = yaw
	if _soldier:
		# Remote bodies are moved by interpolation, so take the speed from the motion itself.
		var moved := global_position - _last_pos
		_last_pos = global_position
		var inst := Vector2(moved.x, moved.z).length() / maxf(dt, 0.001)
		_speed = lerpf(_speed, minf(inst, 12.0), 1.0 - exp(-10.0 * dt))
		var crouch := clampf(remap(_eye, EYE_STAND, EYE_CROUCH, 0.0, 1.0), 0.0, 1.0)
		_soldier.animate(_speed, crouch, pitch)
	if viewmodel:
		viewmodel.visible = alive
		viewmodel.update_pose(self, dt)
	if camera:
		# Spring for the camera punch: fast out, settles in about 0.15 s. Small steps keep it
		# stable through a long frame.
		var left := minf(dt, 0.1)
		while left > 0.0:
			var h := minf(left, Viewmodel.SPRING_STEP)
			_punch_vel += (-punch * 420.0 - _punch_vel * 34.0) * h
			punch += _punch_vel * h
			left -= h
		var r := weapon.recoil
		var feel := _camera_feel(dt)
		camera.position = _smooth + Vector3(0.0, _eye, 0.0) + Basis(Vector3.UP, yaw) * feel["offset"]
		camera.rotation = Vector3(pitch + deg_to_rad(r.x) + punch.x, yaw + deg_to_rad(r.y) + punch.y, punch.y * 0.5 + _roll)
		camera.fov = Settings.fov * lerpf(1.0 + 0.07 * _sprint_fov, weapon.data.ads_fov_factor, ease(weapon.ads, -1.8))


## Head bob with the steps, a dip on landing, a lean into strafes, a wider view when sprinting
## and a flinch when hit. Returns {"offset": camera offset in the body's yaw frame}.
func _camera_feel(dt: float) -> Dictionary:
	var flat := Vector2(velocity.x, velocity.z).length()
	var steady := 1.0 - weapon.ads * 0.85
	if grounded and flat > 0.3:
		# About two steps a second walking, three running.
		_bob_t += dt * lerpf(6.5, 10.0, clampf((flat - 1.5) / 4.5, 0.0, 1.0))
	var amp := clampf(flat / maxf(cfg.run_speed, 0.1), 0.0, 1.5) * 0.022 * steady
	var offset := Vector3(cos(_bob_t) * amp * 0.5, sin(_bob_t * 2.0) * amp, 0.0)
	# Landing: the harder the fall, the deeper the dip; it springs back.
	if not grounded:
		_fall_speed = maxf(-velocity.y, 0.0)
	elif not _was_grounded and _fall_speed > 2.0:
		_land_vel -= clampf(_fall_speed * 0.12, 0.0, 1.2)
	_was_grounded = grounded
	var left := minf(dt, 0.1)
	while left > 0.0:
		var h := minf(left, Viewmodel.SPRING_STEP)
		_land_vel += (-_land * 140.0 - _land_vel * 18.0) * h
		_land += _land_vel * h
		left -= h
	offset.y += _land
	# Lean a little into a strafe.
	var side := velocity.dot(Basis(Vector3.UP, yaw) * Vector3.RIGHT)
	_roll = lerpf(_roll, clampf(-side * 0.006, -0.03, 0.03) * steady, 1.0 - exp(-8.0 * dt))
	_sprint_fov = move_toward(_sprint_fov, 1.0 if sprinting else 0.0, dt * 4.0)
	if hp < _cam_hp - 0.5 and alive:
		_punch_vel += Vector2(randf_range(0.6, 1.0), randf_range(-1.0, 1.0)) * 5.0
	_cam_hp = hp
	return {"offset": offset}


func _set_down(down: bool) -> void:
	_down = down
	if not down:
		_soldier.revive()
		return
	# Away from the killing shot if one was seen just now, else backwards.
	var push := Basis(Vector3.UP, yaw) * Vector3.BACK * 1.5
	if Time.get_ticks_msec() - hit_at < 600:
		push = hit_dir.normalized() * 3.0
	var moving := Vector3(velocity.x, 0.0, velocity.z)
	if moving.length() < 0.2:
		moving = (global_position - _last_pos) / maxf(get_process_delta_time(), 0.001)
	_soldier.die(moving.limit_length(6.0), push)


func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	# The local player sees only the first-person rifle; others see a soldier.
	if not is_local:
		_soldier = SoldierModel.new()
		_visual.add_child(_soldier)


## World position of the third-person muzzle, for other players' muzzle flashes.
func muzzle_position() -> Vector3:
	if _soldier:
		return _soldier.muzzle_global()
	return eye_position()
