class_name Player
extends CharacterBody3D
## Local player: movement, first/third-person camera on the same body, stamina, interaction and
## training strikes. Rule changes (training, stats) go through GameState so they can move to a
## server later. Camera mode is presentation only; hit checks use the body, not the camera.

signal interaction_changed(prompt_key: String)
signal camera_mode_changed(first_person: bool)
signal need_warning(key: String)

const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const EYE_STAND := 1.62
const EYE_CROUCH := 1.08
const TP_DISTANCE := 3.1
const TP_SHOULDER := 0.5
const INTERACT_REACH := 2.4
const FALL_LIMIT := -30.0

## Played on a phone: the on-screen controls stand in for the mouse (attack without a captured
## mouse).
var touch_mode := false
var ch: CharacterData
var cfg: BalanceConfig
var vitals := Vitals.new()
var first_person := false
var crouching := false
var resting := false
var input_enabled := true
## Mouse/stick look. Scripted runs turn it off so a moving desktop mouse cannot steer the player.
var look_enabled := true
var spawn_point := Vector3.ZERO
## Set by the world: (position, collider_surface) -> surface name. Lets roads drawn on top of
## the sand count as road without separate colliders.
var surface_resolver: Callable
## Current ground, slope and combined effort (1.0 = easy going), read by the HUD.
var surface := Terrain.SAND
var grade := 0.0
var effort := 1.0
var wind_along := 0.0

var model: LifeBody
var pivot: Node3D
var arm: SpringArm3D
var camera: Camera3D
var ray: RayCast3D
var _capsule: CapsuleShape3D
var _shape: CollisionShape3D

var _yaw := 0.0
var _pitch := -0.18
var _cam_blend := 0.0
var _crouch_blend := 0.0
var _sit_blend := 0.0
var _walk_phase := 0.0
var _move_amount := 0.0
var _sprint_meter := 0.0
var _march_meter := 0.0
var _strike_t := -1.0
var _strike_hit_done := false
var _sprinting := false
var _interact_target: Node = null
var _prompt := ""
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func setup(character: CharacterData, config: BalanceConfig) -> void:
	ch = character
	cfg = config


func _ready() -> void:
	add_to_group("player")
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.32
	_capsule.height = STAND_HEIGHT
	_shape = CollisionShape3D.new()
	_shape.shape = _capsule
	_shape.position.y = STAND_HEIGHT / 2.0
	add_child(_shape)

	model = LifeBody.new()
	model.run_speed = cfg.run_speed
	add_child(model)
	model.apply_appearance(ch.appearance)

	pivot = Node3D.new()
	pivot.position.y = EYE_STAND
	add_child(pivot)
	arm = SpringArm3D.new()
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	arm.shape = probe
	arm.spring_length = TP_DISTANCE
	arm.margin = 0.1
	arm.add_excluded_object(get_rid())
	pivot.add_child(arm)
	camera = Camera3D.new()
	# Settings.fov is across the width.
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = 0.05
	camera.far = 900.0
	arm.add_child(camera)
	camera.current = true
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -(TP_DISTANCE + INTERACT_REACH + 0.5))
	ray.add_exception(self)
	ray.collide_with_areas = true
	camera.add_child(ray)

	vitals.reset(ch, cfg)
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func restore(state: Dictionary) -> void:
	var p: Variant = state.get("position")
	if p is Array and p.size() == 3 and p.all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) < 1000.0):
		global_position = Vector3(p[0], p[1], p[2])
	else:
		global_position = spawn_point
	var y: Variant = state.get("yaw", 0.0)
	_yaw = float(y) if (y is float or y is int) and is_finite(float(y)) else 0.0
	model.rotation.y = _yaw
	set_first_person(state.get("first_person", false) == true, true)


func snapshot() -> Dictionary:
	var p := global_position
	return {"position": [p.x, p.y, p.z], "yaw": _yaw, "first_person": first_person}


func set_first_person(on: bool, instant: bool = false) -> void:
	first_person = on
	if instant:
		_cam_blend = 1.0 if on else 0.0
	camera_mode_changed.emit(on)


func start_rest(seat: Transform3D) -> void:
	if resting:
		return
	resting = true
	crouching = false
	velocity = Vector3.ZERO
	global_position = seat.origin
	_yaw = seat.basis.get_euler().y
	model.rotation.y = _yaw


func stop_rest() -> void:
	if resting:
		resting = false
		global_position += -model.global_basis.z * 0.62


func stamina_ratio() -> float:
	return vitals.stamina / maxf(1.0, Vitals.max_stamina(ch, cfg))


## Out of breath (as the online game's NetPlayer.winded): from below BREATH_SHORT of the stamina
## until it is back over BREATH_BACK; meanwhile the player hears their own hard breathing, one
## breath every BREATH_EVERY seconds, and the HUD's stamina bar turns.
const BREATH_SHORT := 0.2
const BREATH_BACK := 0.45
const BREATH_EVERY := 1.35
var winded := false
var _breath_t := 0.0
var _breath: AudioStreamPlayer


## Whether a body `winded` before is winded with the stamina at `ratio` of its most.
static func winded_after(was: bool, ratio: float) -> bool:
	return ratio < BREATH_SHORT or (was and ratio < BREATH_BACK)


func _step_breath(dt: float) -> void:
	winded = winded_after(winded, stamina_ratio())
	if not winded:
		_breath_t = 0.0
		return
	_breath_t -= dt
	if _breath_t > 0.0:
		return
	_breath_t = BREATH_EVERY
	if _breath == null:
		_breath = AudioStreamPlayer.new()
		_breath.bus = AudioSetup.SFX
		add_child(_breath)
	var path := "res://assets/audio/world/breath_heavy_%d.wav" % (randi() % 2 + 1)
	if ResourceLoader.exists(path):
		_breath.stream = load(path)
		_breath.volume_db = -6.0
		_breath.pitch_scale = randf_range(0.95, 1.05)
		_breath.play()


func is_sprinting() -> bool:
	return _sprinting


## Turns the view by `d` radians (x yaw, y pitch), as the phone's look drag does.
func turn_view(d: Vector2) -> void:
	if not input_enabled or not look_enabled:
		return
	_yaw += d.x
	_pitch = clampf(_pitch + d.y * (-1.0 if Settings.invert_y else 1.0), -1.35, 1.25)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and look_enabled:
		var s := Settings.mouse_sensitivity * 0.01
		_yaw -= event.relative.x * s
		_pitch -= event.relative.y * s * (-1.0 if Settings.invert_y else 1.0)
		_pitch = clampf(_pitch, -1.35, 1.25)
	elif event.is_action_pressed("camera_toggle"):
		set_first_person(not first_person)
	elif event.is_action_pressed("crouch"):
		if crouching:
			_try_stand()
		elif not resting:
			_set_crouch(true)


func _physics_process(dt: float) -> void:
	var input := Vector2.ZERO
	if input_enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down") if look_enabled else Vector2.ZERO
		_yaw -= look.x * Settings.stick_sensitivity * dt
		_pitch = clampf(_pitch - look.y * Settings.stick_sensitivity * dt * (-1.0 if Settings.invert_y else 1.0), -1.35, 1.25)
	if resting and (input.length() > 0.2 or (input_enabled and Input.is_action_just_pressed("jump"))):
		stop_rest()
	var dir := Basis(Vector3.UP, _yaw) * Vector3(input.x, 0.0, input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var moving := dir.length() > 0.05 and not resting

	var speed := cfg.run_speed
	if input_enabled and Input.is_action_pressed("walk"):
		speed = cfg.walk_speed
	if crouching:
		speed = cfg.crouch_speed
	_sprinting = false
	var overloaded := Vitals.is_overloaded(ch, cfg, GameState.items)
	var sprint_cost := cfg.sprint_stamina_per_sec * Vitals.sprint_cost_factor(ch)
	if moving and not crouching and not overloaded and not Vitals.is_injured(ch, cfg) and input_enabled and Input.is_action_pressed("sprint") and is_on_floor() and vitals.stamina > 0.5:
		_sprinting = vitals.drain(ch, sprint_cost * dt, cfg)
		speed = cfg.sprint_speed
	_update_ground(dir)
	var wind := GameState.wind_vector()
	wind_along = Wind.along(dir, wind) if moving else 0.0
	effort = 1.0
	if moving:
		effort = Terrain.effort(surface, grade, cfg) * Wind.effort(dir, wind, cfg)
		speed *= Terrain.speed_factor(surface, grade, cfg) * Wind.move_factor(dir, wind, cfg)
	if _sprinting:
		# Hard going costs extra stamina on top of the base sprint drain.
		vitals.drain(ch, sprint_cost * (effort - 1.0) * dt, cfg)
	speed *= Vitals.speed_factor(ch, cfg) * (1.0 - cfg.overload_speed_penalty if overloaded else 1.0)

	var target := dir * speed if moving else Vector3.ZERO
	var k := 1.0 - exp(-(12.0 if is_on_floor() else 2.5) * dt)
	velocity.x = lerpf(velocity.x, target.x, k)
	velocity.z = lerpf(velocity.z, target.z, k)
	if resting:
		velocity = Vector3.ZERO
	elif not is_on_floor():
		velocity.y -= _gravity * dt
	if input_enabled and not resting and not crouching and is_on_floor() and Input.is_action_just_pressed("jump"):
		if vitals.spend(ch, cfg.jump_stamina_cost, cfg):
			velocity.y = cfg.jump_velocity * Vitals.jump_factor(ch, cfg)
			ch.stats["jumps"] = float(ch.stats.get("jumps", 0.0)) + 1.0
			GameState.train("jump")
	if not resting:
		move_and_slide()

	var travelled := Vector2(velocity.x, velocity.z).length() * dt
	if is_on_floor() and travelled > 0.0:
		ch.stats["distance_walked"] = float(ch.stats.get("distance_walked", 0.0)) + travelled
		if _sprinting:
			ch.stats["distance_sprinted"] = float(ch.stats.get("distance_sprinted", 0.0)) + travelled
			_sprint_meter += travelled * effort
			if _sprint_meter >= cfg.sprint_training_meters:
				_sprint_meter -= cfg.sprint_training_meters
				GameState.train("sprint")
		elif effort > 1.05:
			_march_meter += travelled * (effort - 1.0) * 4.0
			if _march_meter >= cfg.march_training_units:
				_march_meter -= cfg.march_training_units
				GameState.train("march")

	_update_strike(dt)
	if moving and is_on_floor():
		vitals.strain(ch, effort, dt, cfg)
	vitals.tick(ch, dt, resting, cfg, Needs.regen_factor(ch, cfg) / effort)
	_step_breath(dt)
	_update_needs(dt)
	_update_facing(dir, moving, dt)
	_update_camera(dt)
	_update_interaction()

	_walk_phase += travelled * 2.7
	_move_amount = lerpf(_move_amount, clampf(Vector2(velocity.x, velocity.z).length() / cfg.run_speed, 0.0, 1.3) if is_on_floor() else 0.3, 1.0 - exp(-10.0 * dt))
	_crouch_blend = move_toward(_crouch_blend, 1.0 if crouching else 0.0, dt * 6.0)
	_sit_blend = move_toward(_sit_blend, 1.0 if resting else 0.0, dt * 4.0)
	var strike_p := clampf(_strike_t / cfg.strike_duration, 0.0, 1.0) if _strike_t >= 0.0 else 0.0
	model.animate(_walk_phase, _move_amount, _crouch_blend, _sit_blend, strike_p)

	if global_position.y < FALL_LIMIT:
		global_position = spawn_point
		velocity = Vector3.ZERO


func _update_needs(dt: float) -> void:
	if not GameState.time_running:
		return
	var hours := dt * cfg.game_seconds_per_real_second * GameState.time_scale / 3600.0
	var before := Vector2(ch.hunger, ch.thirst)
	Needs.tick(ch, hours, cfg.sprint_needs_multiplier if _sprinting else 1.0, GameState.calendar.hour(), false, cfg)
	Needs.tick_health(ch, dt, cfg)
	_warn_crossing(before.x, ch.hunger, cfg.needs_low_threshold, "toast.hungry")
	_warn_crossing(before.y, ch.thirst, cfg.needs_low_threshold, "toast.thirsty")
	_warn_crossing(before.x, ch.hunger, cfg.needs_critical_threshold, "toast.starving")
	_warn_crossing(before.y, ch.thirst, cfg.needs_critical_threshold, "toast.dehydrated")
	if input_enabled and Input.is_action_just_pressed("drink") and not resting:
		GameState.drink_flask()


func _warn_crossing(before: float, now: float, threshold: float, key: String) -> void:
	if before >= threshold and now < threshold:
		need_warning.emit(key)


func _update_ground(dir: Vector3) -> void:
	if not is_on_floor():
		return
	var base := Terrain.SAND
	var col := get_last_slide_collision()
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.5:
			col = c
			break
	if col and col.get_collider() and col.get_collider().has_meta("surface"):
		base = String(col.get_collider().get_meta("surface"))
	surface = surface_resolver.call(global_position, base) if surface_resolver.is_valid() else base
	grade = Terrain.grade(dir, get_floor_normal())


func _update_strike(dt: float) -> void:
	var duration := cfg.strike_duration * Vitals.strike_time_factor(ch, cfg)
	if _strike_t >= 0.0:
		_strike_t += dt * cfg.strike_duration / duration
		if not _strike_hit_done and _strike_t >= cfg.strike_duration * 0.5:
			_strike_hit_done = true
			_resolve_strike()
		if _strike_t >= cfg.strike_duration:
			_strike_t = -1.0
	elif input_enabled and not resting and Input.is_action_just_pressed("attack") and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or touch_mode):
		if vitals.spend(ch, cfg.strike_stamina_cost, cfg):
			_strike_t = 0.0
			_strike_hit_done = false
			model.rotation.y = _yaw


## Strikes land on training dummies in front of the body within reach. Future combat damage
## will be validated by the server using the same body-based check.
func _resolve_strike() -> void:
	var forward := -model.global_basis.z
	var origin := global_position + Vector3.UP
	for node in get_tree().get_nodes_in_group("training_dummy"):
		var d: Node3D = node
		var to := d.global_position + Vector3.UP - origin
		to.y = 0.0
		if to.length() <= cfg.strike_reach + 0.35 and forward.dot(to.normalized()) > 0.55:
			d.call("take_hit", forward)
			ch.stats["training_hits"] = float(ch.stats.get("training_hits", 0.0)) + 1.0
			GameState.train("strike")
			return


func _update_facing(dir: Vector3, moving: bool, dt: float) -> void:
	if resting:
		return
	var target := model.rotation.y
	if first_person or _strike_t >= 0.0:
		target = _yaw
	elif moving:
		target = atan2(-dir.x, -dir.z)
	model.rotation.y = lerp_angle(model.rotation.y, target, 1.0 - exp(-14.0 * dt))


func _update_camera(dt: float) -> void:
	_cam_blend = move_toward(_cam_blend, 1.0 if first_person else 0.0, dt * 4.0)
	var b := smoothstep(0.0, 1.0, _cam_blend)
	var eye := lerpf(EYE_STAND, EYE_CROUCH, _crouch_blend) - _sit_blend * 0.45
	pivot.position.y = eye
	pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	arm.spring_length = lerpf(TP_DISTANCE, 0.0, b)
	arm.position.x = lerpf(TP_SHOULDER, 0.0, b)
	# Place the first-person eye slightly in front of the face so the head never clips.
	arm.position.z = lerpf(0.0, -0.12, b)
	camera.set_cull_mask_value(CharacterModel.HEAD_LAYER, b < 0.8)


func _update_interaction() -> void:
	var found: Node = null
	if ray.is_colliding() and not resting:
		var n: Node = ray.get_collider()
		while n and not n.has_method("get_interaction_key"):
			n = n.get_parent()
		if n and ray.get_collision_point().distance_to(global_position + Vector3.UP) <= INTERACT_REACH and String(n.call("get_interaction_key")) != "":
			found = n
	_interact_target = found
	var prompt := ""
	if resting:
		prompt = "prompt.stand_up"
	elif found:
		prompt = found.call("get_interaction_key")
	if prompt != _prompt:
		_prompt = prompt
		interaction_changed.emit(prompt)
	if input_enabled and Input.is_action_just_pressed("interact"):
		if resting:
			stop_rest()
		elif found:
			found.call("interact", self)


func _set_crouch(on: bool) -> void:
	crouching = on
	var h := CROUCH_HEIGHT if on else STAND_HEIGHT
	_capsule.height = h
	_shape.position.y = h / 2.0


func _try_stand() -> void:
	var params := PhysicsShapeQueryParameters3D.new()
	var probe := CapsuleShape3D.new()
	probe.radius = _capsule.radius - 0.02
	probe.height = STAND_HEIGHT
	params.shape = probe
	params.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (STAND_HEIGHT / 2.0 + 0.02))
	params.exclude = [get_rid()]
	if get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty():
		_set_crouch(false)


func _apply_settings() -> void:
	camera.fov = Settings.fov
