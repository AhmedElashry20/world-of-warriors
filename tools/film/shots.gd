extends RefCounted
## The shots of the opening film (film.gd): each has its setting up (`set_up`: the people, the cars, the
## camera's lens; returns its length in seconds) and what it shows at `t` seconds (`at`).

## Places looked for with a camera in each city: a point on the ground and the way it looks.
const PLACES := {
	"riyadh_avenue": [Vector3(154.3, 0, -159.2), Vector3(-1, 0, 0)],
	"riyadh_sand": [Vector3(-12.5, 0, -194.6), Vector3(0.7071, 0, -0.7071)],
	"baghdad_books": [Vector3(84.7, 0, -52.85), Vector3(-0.7071, 0, 0.7071)],
	"baghdad_avenue": [Vector3(106.7, 0, 121.84), Vector3(-0.5665, 0, 0.8241)],
	"damascus_lane": [Vector3(-237.7, 0, -0.54), Vector3(0, 0, 1)],
	"deira_souq": [Vector3(-248.93, 0, 372.26), Vector3(0.8868, 0, -0.4621)],
	"cairo_market": [Vector3(310.54, 0, -185.49), Vector3(0.95413, 0, 0.299394)],
}

var r: Node
var cam: Camera3D
var stage: Node3D
var env: Environment
var name := ""
var men: Array[Node3D] = []
var cars: Array[Node3D] = []
var _state := {}
var fps := 24.0
## What is heard: [kind, seconds into the shot, left -1 to right 1] (cut.py lays the sounds by it).
var bangs: Array = []
var _now := 0.0
## The lights of the shots fired in this picture (gone in the next).
var _flashes: Array[Node] = []


func set_up(shot: String) -> float:
	name = shot
	return float(await call("_set_" + shot))


func at(t: float, dt: float) -> void:
	_now = t
	for l in _flashes:
		l.queue_free()
	_flashes.clear()
	call("_at_" + name, t, dt)


# --- What the shots are made of ------------------------------------------------------------------

func man(where: Vector3, yaw: float, outfit: String, civilian := false) -> Node3D:
	var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
	stage.add_child(s)
	var o: Dictionary = load("res://scenes/range/outfits.gd").call("of_set", outfit)
	s.call("set_outfit", o)
	s.position = where
	s.rotation.y = yaw
	s.set_meta("yaw", yaw)
	men.append(s)
	if civilian:
		s.call("set_empty_handed", true)
	else:
		s.call("set_weapon", 0)
	return s


## A step of `s` the way he faces at `speed` m/s, his rifle `raised` (0 down, 1 at the shoulder).
func walk(s: Node3D, speed: float, dt: float, raised := 0.0, crouch := 0.0, pitch := 0.0) -> void:
	var ahead := -s.global_basis.z
	s.position += Vector3(ahead.x, 0, ahead.z).normalized() * speed * dt
	s.call("animate", speed, crouch, pitch, 0.0, raised)


func car(where: Vector3, yaw: float, paint: Color, pickup := true, lamps := true) -> Node3D:
	var n := Node3D.new()
	stage.add_child(n)
	load("res://scenes/range/car_model.gd").call("build_real", n, paint, pickup)
	n.position = where
	n.rotation.y = yaw
	if lamps:
		for side in [-0.68, 0.68]:
			var l := SpotLight3D.new()
			l.position = Vector3(side, 0.78, -2.45)
			l.rotation.x = deg_to_rad(-4)
			l.light_color = Color(1.0, 0.9, 0.72)
			l.light_energy = 14.0
			l.spot_range = 42.0
			l.spot_angle = 26.0
			l.spot_attenuation = 1.1
			l.light_cull_mask = 0xfffff
			n.add_child(l)
			_glare(n, Vector3(side, 0.78, -2.56), 1.5, Color(1.0, 0.9, 0.72))
			_glare(n, Vector3(side, 0.86, 2.6), 0.5, Color(1.0, 0.12, 0.06))
	cars.append(n)
	return n


## A lamp's glare: a soft disc that faces the eye, added to the picture.
func _glare(parent: Node3D, where: Vector3, size: float, colour: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://tools/film/glare.gdshader")
	m.set_shader_parameter("tint", colour)
	mi.material_override = m
	mi.position = where
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func look(from: Vector3, to: Vector3, fov: float) -> void:
	cam.global_position = from
	cam.look_at(to)
	# (`fov` is a 16 : 9 picture's; one drawn as wide as the film, 1920x804, is its middle.)
	var view := cam.get_viewport().get_visible_rect().size
	cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * minf(1.0, 16.0 / 9.0 / (view.x / view.y))))


## A hand-held camera's small unrest.
func unrest(t: float, amount: float) -> void:
	cam.rotate_object_local(Vector3.RIGHT, sin(t * 2.3) * 0.004 * amount + sin(t * 5.1) * 0.0016 * amount)
	cam.rotate_object_local(Vector3.UP, sin(t * 1.7 + 1.0) * 0.005 * amount + sin(t * 4.3) * 0.0016 * amount)


static func slow(k: float) -> float:
	return smoothstep(0.0, 1.0, clampf(k, 0.0, 1.0))


## A point `dist` metres down the place's view, `side` to its right and `up` over the ground.
func on(place: String, dist: float, side := 0.0, up := 0.0) -> Vector3:
	var d: Vector3 = PLACES[place][1]
	return PLACES[place][0] + d * dist + d.cross(Vector3.UP) * side + Vector3.UP * up


## The turn that faces down the view (`back`: up it, at the camera).
func facing(place: String, back := false) -> float:
	var d: Vector3 = PLACES[place][1] * (-1.0 if back else 1.0)
	return atan2(-d.x, -d.z)


# --- 1. Riyadh asleep: down from over the avenue to the road ---------------------------------------

func _set_wake() -> float:
	return 5.0


func _at_wake(t: float, _dt: float) -> void:
	var k := slow(t / 5.6)
	look(on("riyadh_avenue", -14.0 + 16.0 * k, -1.0, lerpf(15.0, 2.4, k)), on("riyadh_avenue", 90.0, 0.0, lerpf(5.0, 5.5, k)), 38.0)


# --- 2. Baghdad, the booksellers' street: his men come up it under the banners --------------------

func _set_file() -> float:
	for i in 5:
		man(on("baghdad_books", 14.6 + i * 2.2, 0.85 if i % 2 == 0 else -0.85), facing("baghdad_books", true),
			["tactical", "urban_ops", "city_baghdad", "tactical", "urban_ops"][i])
	return 4.2


func _at_file(t: float, dt: float) -> void:
	for i in men.size():
		walk(men[i], 1.75, dt, 0.2, 0.0)
	look(on("baghdad_books", 5.0 - 0.35 * t, 0.2, 0.55 + 0.04 * t), on("baghdad_books", 18.0, 0.0, 1.9), 36.0)
	unrest(t, 1.0)


# --- 3b. Cairo: one behind a bean cart, under the neon --------------------------------------------

func _set_cairo() -> float:
	man(on("cairo_market", 5.5, 1.35), facing("cairo_market", true) - 0.35, "city_cairo")
	man(on("cairo_market", 13.0, -1.2), facing("cairo_market", true), "tactical")
	return 3.4


func _at_cairo(t: float, dt: float) -> void:
	men[0].call("animate", 0.0, 1.0 - 0.95 * slow((t - 0.5) / 1.3), 0.0, 0.0, 0.2)
	walk(men[1], 1.5, dt, 0.15, 0.0)
	look(on("cairo_market", 0.3 + 0.16 * t, -0.35, 1.05), on("cairo_market", 12.0, 0.9, 1.75), 42.0)
	unrest(t, 1.0)


# --- 5. They come: three pickups down the avenue --------------------------------------------------

func _set_convoy() -> float:
	for i in 3:
		car(on("baghdad_avenue", 60.0 + i * 11.0, -0.6 + (0.8 if i == 1 else 0.0)), facing("baghdad_avenue", true), [Color(0.16, 0.17, 0.16), Color(0.3, 0.27, 0.2), Color(0.12, 0.12, 0.13)][i])
	return 4.0


func _at_convoy(t: float, dt: float) -> void:
	for i in cars.size():
		cars[i].position -= PLACES["baghdad_avenue"][1] * 14.0 * dt
		cars[i].position.y = 0.015 * sin(t * 19.0 + i * 2.0)
	look(on("baghdad_avenue", -1.0, 1.9, 0.42), on("baghdad_avenue", 40.0, -0.6, 2.4), lerpf(19.0, 24.0, slow(t / 4.0)))
	unrest(t, 1.6)


# --- 7. The lights go out, one after another, toward us -------------------------------------------

func _set_blackout() -> float:
	var l: RefCounted = r.call("city_lights")
	var order := []
	var eye := on("riyadh_avenue", -12.0)
	for i in l.get("spots").size():
		var p: Vector3 = l.get("spots")[i]
		order.append([p.distance_to(eye), i])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	_state = {"order": order, "gone": 0, "lights": l, "far": 190.0}
	return 5.0


func _at_blackout(t: float, _dt: float) -> void:
	look(on("riyadh_avenue", -12.0, 0.0, 5.5), on("riyadh_avenue", 90.0, 0.0, 6.5), lerpf(38.0, 34.0, slow(t / 5.0)))
	var l: RefCounted = _state["lights"]
	# The dark comes from the far end, quicker as it nears.
	var k := clampf((t - 0.7) / 2.9, 0.0, 1.0)
	var edge := lerpf(float(_state["far"]), 0.0, pow(k, 1.5))
	if k > 0.0:
		# (A packed array comes as a copy: it has to be handed back.)
		var out: PackedByteArray = l.get("broken")
		while int(_state["gone"]) < _state["order"].size() and float(_state["order"][_state["gone"]][0]) > edge:
			var i: int = _state["order"][_state["gone"]][1]
			out[i] = 1
			_state["gone"] = int(_state["gone"]) + 1
		l.set("broken", out)
		# (The street painted again on its thread: every few pictures.)
		if roundi(t * fps) % 4 == 0:
			(r.get("map") as Node).call("show_lights")
	if k >= 1.0 and not _state.has("off"):
		_state["off"] = true
		for q in 4:
			l.call("set_power", q, false)
		(r.get("map") as Node).call("show_lights")


# --- 4. Dubai: the creek quarter's neon on wet stone, one soldier going past it ------------------

func _set_neon() -> float:
	man(PLACES["deira_souq"][0] + PLACES["deira_souq"][1] * 9.0, facing("deira_souq"), "city_dubai")
	return 3.4


func _at_neon(t: float, dt: float) -> void:
	walk(men[0], 1.5, dt, 0.15, 0.0)
	var at_him := men[0].position
	var d: Vector3 = PLACES["deira_souq"][1]
	look(at_him - d * (2.1 + 0.1 * t) + d.cross(Vector3.UP) * 0.3 + Vector3.UP * 1.4, at_him + d * 6.0 + Vector3.UP * 1.75, 42.0)
	unrest(t, 1.2)


# --- 6. His face, the lamp over him; then the lamp is gone ----------------------------------------

func _set_face() -> float:
	var m := man(on("damascus_lane", 6.0, 0.6), facing("damascus_lane", true) + 0.35, "city_riyadh")
	m.call("lobby_idle", -1.0)
	var l := SpotLight3D.new()
	l.position = m.position + Vector3(-1.7, 3.3, 0.35)
	l.look_at_from_position(l.position, m.position + Vector3.UP * 1.6)
	l.light_color = Color(1.0, 0.76, 0.46)
	l.light_energy = 4.6
	l.spot_range = 6.0
	l.spot_angle = 38.0
	stage.add_child(l)
	_state["lamp"] = l
	return 2.6


func _at_face(t: float, dt: float) -> void:
	men[0].call("lobby_idle", -1.0)
	var gone := t > 1.9
	(_state["lamp"] as SpotLight3D).light_energy = 0.0 if gone else 4.6 * (0.35 if t > 1.66 and t < 1.74 else 1.0)
	var eye := men[0].position + Vector3(0, 1.66, 0)
	look(eye + Vector3(0.3, -0.04, -1.2 + 0.07 * t).rotated(Vector3.UP, men[0].rotation.y), eye + Vector3(0.0, 0.03, 0) + Vector3(-0.1, 0, 0).rotated(Vector3.UP, men[0].rotation.y), 27.0)
	unrest(t, 0.7)


# --- 8. In the dark: only the guns light the lane --------------------------------------------------

func _set_fire() -> float:
	_dark()
	for i in 3:
		man(on("damascus_lane", 5.2 + i * 2.6, [-1.0, 0.75, -0.35][i]), facing("damascus_lane"), ["tactical", "urban_ops", "tactical"][i])
	_state["next"] = [0.3, 0.75, 1.35]
	_state["left"] = [5, 4, 6]
	return 3.0


func _at_fire(t: float, dt: float) -> void:
	for i in men.size():
		walk(men[i], 0.9 if i != 1 else 0.0, dt, 1.0, 0.45 if i == 1 else 0.0)
		if t >= float(_state["next"][i]):
			_state["next"][i] = t + 0.1
			_state["left"][i] = int(_state["left"][i]) - 1
			if int(_state["left"][i]) <= 0:
				_state["next"][i] = t + 0.45 + 0.13 * i
				_state["left"][i] = 4 + i
			shoot(men[i], on("damascus_lane", 70.0, [-1.6, 1.4, 0.3][i], 1.5 + 0.3 * i))
	look(on("damascus_lane", 1.6 + 0.35 * t, 0.2, 1.05), on("damascus_lane", 18.0, 0.0, 1.7), 42.0)
	unrest(t, 2.4)


## Every lamp whole and lit, as the city began.
func light_all() -> void:
	var l: RefCounted = r.call("city_lights")
	if l == null:
		return
	var whole: PackedByteArray = l.get("broken")
	whole.fill(0)
	l.set("broken", whole)
	for q in 4:
		l.call("set_power", q, true)
	(r.get("map") as Node).call("show_lights")


func _dark() -> void:
	var l: RefCounted = r.call("city_lights")
	for q in 4:
		l.call("set_power", q, false)
	(r.get("map") as Node).call("show_lights")


func _soot() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.018, 0.016)
	m.roughness = 1.0
	return m


func shoot(s: Node3D, target: Vector3) -> void:
	var from: Vector3 = s.call("muzzle_global")
	var fx: Node = r.get("_fx")
	fx.call("muzzle_flash", from, (target - from).normalized())
	fx.call("_tracer", from, target, true)
	bangs.append(["rifle", _now, clampf(cam.unproject_position(from).x / 960.0 - 1.0, -0.8, 0.8)])
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.72, 0.36)
	l.light_energy = 3.2
	l.light_cull_mask = 0xfffff
	l.omni_range = 24.0
	l.omni_attenuation = 0.55
	l.position = from + Vector3(0, 0.1, 0)
	stage.add_child(l)
	_flashes.append(l)


# --- 9. The first car goes up ----------------------------------------------------------------------

func _set_blast() -> float:
	_dark()
	for i in 3:
		car(on("baghdad_avenue", 21.0 + i * 11.0, 0.4 + (1.3 if i == 1 else 0.0)), facing("baghdad_avenue", true), [Color(0.16, 0.17, 0.16), Color(0.3, 0.27, 0.2), Color(0.12, 0.12, 0.13)][i])
	for i in 2:
		man(on("baghdad_avenue", 9.0 + i * 2.6, -1.5 + i * 3.6), facing("baghdad_avenue", true) + (0.06 if i == 0 else -0.06), ["tactical", "urban_ops"][i])
	return 2.8


func _at_blast(t: float, dt: float) -> void:
	for s in men:
		walk(s, 5.2, dt, 0.1, 0.0)
	if t >= 0.6 and not _state.has("gone"):
		_state["gone"] = true
		bangs.append(["blast", t, 0.0])
		var c := cars[0].position
		for k in 4:
			(r.get("_fx") as Node).call("explosion", c + Vector3(randf_range(-0.8, 0.8), 0.5 + 0.5 * k, randf_range(-0.8, 0.8)))
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.6, 0.26)
		l.light_energy = 42.0
		l.omni_range = 70.0
		l.omni_attenuation = 0.7
		l.position = c + Vector3.UP * 3.0
		stage.add_child(l)
		_state["glow"] = l
		# Its lamps are gone, and it is black from here on.
		for n in cars[0].find_children("*", "SpotLight3D", true, false):
			(n as SpotLight3D).visible = false
		for n in cars[0].find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.material_override is ShaderMaterial and mi.mesh is QuadMesh:
				mi.visible = false
			else:
				mi.material_override = _soot()
		_state["again"] = t + 0.35
	if _state.has("glow"):
		var since := t - 0.6
		if t >= float(_state["again"]):
			_state["again"] = t + 0.3
			(r.get("_fx") as Node).call("explosion", cars[0].position + Vector3(randf_range(-0.6, 0.6), 0.9, randf_range(-1.2, 1.2)))
		(_state["glow"] as OmniLight3D).light_energy = 42.0 * exp(-since * 2.2) + 6.5 * (1.0 + 0.25 * sin(t * 31.0) + 0.2 * sin(t * 17.0))
		cars[0].position.y = maxf(0.0, 3.4 * since - 4.9 * since * since)
		cars[0].rotation.x = minf(since * 0.5, 0.22)
	look(on("baghdad_avenue", -0.5 - 0.5 * t, 0.6, 0.75), on("baghdad_avenue", 26.0, 0.0, 2.6), 36.0)
	unrest(t, 1.5 + (6.0 * exp(-(t - 0.6) * 2.5) if t > 0.6 else 0.0))


# --- 10. The lantern: a hurt man knocks, and the house opens ---------------------------------------

func _set_door() -> float:
	var h: RefCounted = r.call("havens")
	var best := 0
	var door: Array = h.get("houses")[int(OS.get_environment("FILM_DOOR")) if OS.get_environment("FILM_DOOR") != "" else best][0]
	_state["at"] = Vector3(door[0].x, 0, door[0].y)
	_state["out"] = Vector3(door[1].x, 0, door[1].y)
	var side: Vector3 = (_state["out"] as Vector3).cross(Vector3.UP)
	_state["side"] = side
	var way := -side
	var m := man(_state["at"] + _state["out"] * 1.15 + side * 4.6, atan2(-way.x, -way.z), "city_cairo")
	m.call("set_empty_handed", false, false, true)
	return 4.6


func _at_door(t: float, dt: float) -> void:
	var m := men[0]
	var goal: Vector3 = _state["at"] + _state["out"] * 0.95
	if m.position.distance_to(goal) > 0.25 and t < 3.4:
		var ahead: Vector3 = goal - m.position
		m.rotation.y = lerp_angle(m.rotation.y, atan2(-ahead.x, -ahead.z), 0.12)
		walk(m, 1.45, dt, 0.0, 0.18)
	else:
		var inward: Vector3 = -_state["out"]
		m.rotation.y = lerp_angle(m.rotation.y, atan2(-inward.x, -inward.z), 0.2)
		m.call("set_action", "punch", 0.5 + 0.5 * sin(t * 16.0))
		m.call("animate", 0.0, 0.1, 0.0, 0.0, 0.0)
	look(_state["at"] + _state["out"] * (6.4 - 0.35 * t) + _state["side"] * -2.4 + Vector3.UP * 1.5, _state["at"] + _state["side"] * 0.6 + Vector3.UP * 1.55, 40.0)
	unrest(t, 0.9)


# --- 11. Dawn: their prints in the sand, the wind already at them ----------------------------------

const DAWN_SIDE: Array[float] = [-1.9, 0.05, 0.95]


func _set_dawn() -> float:
	var trail: RefCounted = load("res://core/match/trail.gd").new()
	var view: Node3D = load("res://scenes/range/trail_view.gd").new()
	stage.add_child(view)
	view.call("setup", trail, 3)
	_state["trail"] = trail
	_state["view"] = view
	_state["steps"] = []
	for i in 3:
		man(on("riyadh_sand", 13.5 + i * 2.4, DAWN_SIDE[i]), facing("riyadh_sand"), ["city_riyadh", "city_cairo", "city_dubai"][i])
		_state["steps"].append([7.5 + i * 0.3, 1])
		_print_to(i, 13.5 + i * 2.4)
	return 5.2


## The prints of the `i`th man, up to `dist` m down the sand.
func _print_to(i: int, dist: float) -> void:
	var d: Vector3 = PLACES["riyadh_sand"][1]
	while float(_state["steps"][i][0]) < dist:
		var side: int = _state["steps"][i][1]
		var at := on("riyadh_sand", _state["steps"][i][0], DAWN_SIDE[i] + 0.11 * side + 0.03 * sin(float(_state["steps"][i][0]) * 2.7), 0.02)
		_state["view"].call("put", _state["trail"].call("add", at, atan2(-d.x, -d.z) - 0.09 * side, 0, i + 1, side))
		_state["steps"][i] = [float(_state["steps"][i][0]) + 0.74, -side]


func _at_dawn(t: float, dt: float) -> void:
	for i in men.size():
		walk(men[i], 1.35, dt, 0.0, 0.0)
		_print_to(i, 13.5 + i * 2.4 + 1.35 * t)
	var k := slow(t / 5.6)
	look(on("riyadh_sand", 7.4 + 0.25 * t, 0.35, 0.42 + 1.1 * k), on("riyadh_sand", 14.0 + 10.0 * k, 0.1, 0.45 + 1.5 * k), 38.0)
	unrest(t, 0.6)
	_state["view"].call("step", dt, cam.global_position)


# --- To look for a place: the streets with the most neon near them, one picture each (FILM_FROM: how many to
# pass over). Not in the film. ------------------------------------------------------------------------------

func _set_scout() -> float:
	var g: AStar3D = (r.get("map") as Node).get("_graph")
	var spots := []
	for a in g.get_point_ids():
		var pa := g.get_point_position(a)
		for b in g.get_point_connections(a):
			var pb := g.get_point_position(b)
			var d := Vector3(pb.x - pa.x, 0, pb.z - pa.z)
			if d.length() < 9.0 or d.length() > 60.0:
				continue
			d = d.normalized()
			var near := 0
			for l in _neon_places():
				var to: Vector3 = l - pa
				var on_way := to.dot(d)
				if on_way > 2.0 and on_way < 45.0 and absf(to.cross(d).y) < 6.0:
					near += 1
			var q := PhysicsRayQueryParameters3D.create(pa + Vector3.UP * 1.2, pa + Vector3.UP * 1.2 + d * 9.0)
			if near > 0 and (r as Node3D).get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				spots.append([near, pa, d])
	spots.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	_state["spots"] = spots.slice(int(OS.get_environment("FILM_FROM")))
	return 16.0 / fps


func _neon_places() -> Array:
	if not _state.has("neon"):
		var all := []
		for g: Array in (r.get("map") as Node).get("neon")["lights"]:
			all.append(Vector3(g[0].x, 0, g[0].y))
		_state["neon"] = all
	return _state["neon"]


func _at_scout(t: float, _dt: float) -> void:
	var i := mini(roundi(t * fps), _state["spots"].size() - 1)
	var s: Array = _state["spots"][i]
	print("SCOUT ", i, " ", s)
	look(s[1] + Vector3.UP * 1.2, s[1] + s[2] * 20.0 + Vector3.UP * 2.2, 46.0)
