class_name Campfire
extends Node3D
## Wood fire with flames, smoke and embers that lean with the wind, a flickering light, and
## cooking: raw food becomes cooked after cook_seconds and burns if left too long.

var light: OmniLight3D
var _flames: CPUParticles3D
var _smoke: CPUParticles3D
var _embers: CPUParticles3D
var _dish := ""
var _t := 0.0
var _day := 1.0


func _ready() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("5f574d")
	stone.roughness = 1.0
	for i in 9:
		var a := TAU * i / 9.0
		var r := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.2
		r.mesh = sm
		r.position = Vector3(cos(a) * 0.62, 0.07, sin(a) * 0.62)
		r.material_override = stone
		add_child(r)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("3b2a1c")
	wood.roughness = 1.0
	for i in 4:
		var stick := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.07
		cm.height = 0.85
		stick.mesh = cm
		stick.rotation = Vector3(deg_to_rad(65.0), TAU * i / 4.0, 0.0)
		stick.position.y = 0.2
		stick.material_override = wood
		add_child(stick)

	_flames = CPUParticles3D.new()
	_flames.amount = 48
	_flames.lifetime = 0.8
	_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_flames.emission_sphere_radius = 0.2
	_flames.direction = Vector3.UP
	_flames.spread = 12.0
	_flames.initial_velocity_min = 0.5
	_flames.initial_velocity_max = 1.1
	_flames.gravity = Vector3(0, 1.0, 0)
	_flames.scale_amount_min = 0.7
	_flames.scale_amount_max = 1.2
	_flames.scale_amount_curve = FX.curve([Vector2(0, 0.6), Vector2(0.3, 1.0), Vector2(1, 0.1)])
	_flames.color_ramp = FX.ramp([Color(1, 0.95, 0.6, 1), Color(1, 0.55, 0.12, 0.9), Color(0.7, 0.12, 0.02, 0.0)])
	_flames.mesh = FX.sprite_mesh(Vector2(0.45, 0.55), true)
	_flames.position.y = 0.22
	_flames.gravity = Vector3(0, 1.0, 0)  # (as _process sets it, for the preprocess)
	_flames.preprocess = _flames.lifetime  # (already burning when the world loads)
	add_child(_flames)

	_smoke = CPUParticles3D.new()
	_smoke.amount = 48  # (many thin puffs make a wisp; few thick ones read as grey blobs on the sky)
	_smoke.lifetime = 4.5
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.15
	_smoke.direction = Vector3.UP
	_smoke.spread = 8.0
	_smoke.initial_velocity_min = 0.5
	_smoke.initial_velocity_max = 0.9
	_smoke.scale_amount_curve = FX.curve([Vector2(0, 0.4), Vector2(1, 2.4)])
	_smoke.color_ramp = FX.ramp([Color(0.42, 0.4, 0.37, 0.0), Color(0.5, 0.48, 0.45, 0.22), Color(0.66, 0.64, 0.61, 0.08), Color(0.72, 0.7, 0.68, 0.0)])
	_smoke.mesh = FX.sprite_mesh(Vector2(0.55, 0.55), false)
	_smoke.position.y = 0.9
	_smoke.local_coords = false
	_smoke.gravity = Vector3(0, 0.35, 0)  # (as _process sets it, for the preprocess)
	_smoke.preprocess = _smoke.lifetime  # (already burning when the world loads)
	add_child(_smoke)

	_embers = CPUParticles3D.new()
	_embers.amount = 14
	_embers.lifetime = 1.6
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_embers.emission_sphere_radius = 0.2
	_embers.direction = Vector3.UP
	_embers.spread = 25.0
	_embers.initial_velocity_min = 1.2
	_embers.initial_velocity_max = 2.4
	_embers.color_ramp = FX.ramp([Color(1, 0.8, 0.3, 1), Color(1, 0.35, 0.05, 0)])
	_embers.mesh = FX.sprite_mesh(Vector2(0.05, 0.05), true)
	_embers.position.y = 0.3
	_embers.local_coords = false
	_embers.gravity = Vector3(0, -1.0, 0)  # (as _process sets it, for the preprocess)
	_embers.preprocess = _embers.lifetime  # (already burning when the world loads)
	add_child(_embers)

	light = OmniLight3D.new()
	light.light_color = Color("ff9a4a")
	light.omni_range = 10.0
	light.position.y = 0.9
	light.shadow_enabled = false
	add_child(light)

	var sphere := SphereShape3D.new()
	sphere.radius = 1.1
	var area := Interactable.make("campfire", sphere, _prompt, _act)
	area.position.y = 0.5
	add_child(area)


## 1 = full daylight, 0 = night; the fire's light matters most after dark.
func set_daylight(day: float) -> void:
	_day = day


func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	light.light_energy = lerpf(2.4, 0.5, _day) * (0.85 + 0.1 * sin(t * 13.0) + 0.05 * sin(t * 29.0 + 1.7))
	var w := GameState.wind_vector()
	_smoke.gravity = Vector3(w.x * 0.22, 0.35, w.y * 0.22)
	_embers.gravity = Vector3(w.x * 0.3, -1.0, w.y * 0.3)
	_flames.gravity = Vector3(w.x * 0.08, 1.0, w.y * 0.08)
	if _dish != "":
		_t += dt
		var cfg := GameState.config
		var def := GameState.items.get_def(_dish)
		if def.get("raw", false) and _t >= cfg.cook_seconds:
			_dish = String(def.get("cooks_to", _dish))
			_t = 0.0
		elif not def.get("raw", false) and _t >= cfg.burn_seconds:
			var burnt := String(def.get("burns_to", ""))
			if burnt != "" and burnt != _dish:
				_dish = burnt
				_t = 0.0


func dish() -> String:
	return _dish


func is_cooking() -> bool:
	return _dish != "" and GameState.items.get_def(_dish).get("raw", false)


func snapshot() -> Dictionary:
	return {"dish": _dish, "t": _t}


func restore(d: Dictionary) -> void:
	var id: Variant = d.get("dish", "")
	if id is String and (id == "" or GameState.items.has(id)):
		_dish = id
		_t = clampf(float(d.get("t", 0.0)) if (d.get("t") is float or d.get("t") is int) else 0.0, 0.0, 600.0)


func _cookable() -> String:
	for id in GameState.character.supplies:
		if GameState.items.get_def(id).has("cooks_to"):
			return id
	return ""


func _prompt() -> String:
	if is_cooking():
		return Loc.fmt("prompt.cooking", {"item": tr(_dish), "pct": int(_t / GameState.config.cook_seconds * 100.0)})
	if _dish != "":
		return Loc.fmt("prompt.take_from_fire", {"item": tr(_dish)})
	var raw := _cookable()
	return Loc.fmt("prompt.cook", {"item": tr(raw)}) if raw != "" else ""


func _act(_player: Node) -> void:
	if is_cooking():
		return
	if _dish != "":
		Needs.add_item(GameState.character, _dish)
		GameState.notify(Loc.fmt("toast.took", {"item": tr(_dish)}))
		_dish = ""
		return
	var raw := _cookable()
	if raw != "" and Needs.take_item(GameState.character, raw):
		_dish = raw
		_t = 0.0
