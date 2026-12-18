class_name PlaneHold
extends Node3D
## Inside the transport's hold on the way in (the owner, Dec 14: "a while away from the city
## first, bringing the players from inside, the rear door opening and seen as it opens, and the
## player runs and jumps as we come near"): seats down both walls with the riders on them, a jump
## light by the ramp (red while it is shut, green once it is down) and the riders running down the
## hold to the ramp's lip. A child of the PlaneModel, so in the plane's own frame (nose to -Z); only
## the local client's, only while the local player is aboard (Range._show_hold).

const FLOOR := PlaneModel.FLOOR
## The seats: along each wall, from the front of the hold back to the ramp's hinge.
const SEAT_X := 1.62
const SEAT_FROM := -9.4
const SEAT_GAP := 0.86
const SEATS_PER_SIDE := 12
## Bodies drawn on the seats at most (skinned bodies are the costly part on a phone): with more
## riders aboard the seats nearest the eye fill first, the rest of the hold kept to the benches.
const SITTERS_MAX := 14
const RUNNERS_MAX := 4
## The seated bodies' detail-level bias (SoldierModel's is Quality.body_lod_bias), and how near the
## rider's own place (metres) they keep their eyes, lenses and kit.
const SITTER_LOD_BIAS := 0.001
const DETAILED_WITHIN := 6.5

var _sitters: Array[SoldierModel] = []
var _runners: Array[SoldierModel] = []
var _lamp: MeshInstance3D
var _lamp_light: OmniLight3D
var _lamp_mat: StandardMaterial3D
var _green := false


func _ready() -> void:
	_build_benches()
	_build_lights()
	for i in mini(SITTERS_MAX, SEATS_PER_SIDE * 2):
		var m := _soldier()
		m.hold_still = true
		m.set_seated("sit")
		var side := 1.0 if i % 2 == 0 else -1.0
		var row := i / 2
		m.position = Vector3(side * (SEAT_X - 0.38), FLOOR, SEAT_FROM + SEAT_GAP * row + (0.0 if side > 0.0 else SEAT_GAP * 0.5))
		# Facing across the hold (players face -Z: SoldierModel).
		m.rotation.y = PI * 0.5 * side
		# Light on the phone (Dec 14, 10 fps aboard): the bodies at their simplest detail levels
		# (710k triangles for the 14 down to about 190k, no difference to be seen from the seat),
		# and past the nearest rows to the rider's own seat no eyes, lenses or kit (each a draw call
		# of its own).
		_lighten(m, m.position.distance_to(NetPlayer.plane_spot(0.0)) > DETAILED_WITHIN)
		_sitters.append(m)
	for i in RUNNERS_MAX:
		var r := _soldier(false)
		r.visible = false
		r.rotation.y = PI
		_runners.append(r)


func _soldier(armed := true) -> SoldierModel:
	var m := SoldierModel.new()
	m.team = -1
	# (Running down the hold: the unarmed body's own run, arms swinging; the armed one with its
	# hands empty held them out as in the fall.)
	m.armed = armed
	add_child(m)
	if armed:
		m.set_empty_handed(true)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1.0, -0.2, -1.0), Vector3(2.0, 2.2, 2.0))
	return m


func _lighten(m: SoldierModel, bare: bool) -> void:
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "NimrBody":
			mi.lod_bias = SITTER_LOD_BIAS
		elif bare:
			mi.visible = false


## `seated` riders still on the seats, `runs` the run share (0..1) of each running down the hold,
## `ramp_down` the jump light green.
func show_riders(seated: int, runs: Array, ramp_down: bool) -> void:
	for i in _sitters.size():
		_sitters[i].visible = i < seated
	for i in _runners.size():
		var r := _runners[i]
		r.visible = i < runs.size()
		if r.visible:
			var k: float = runs[i]
			r.position = NetPlayer.plane_spot(k * NetPlayer.PLANE_RUN)
			# (At the lip a step down to the ramp's slope: the ramp falls away aft of its hinge.)
			r.act(5.5, "move")
	if ramp_down != _green:
		_green = ramp_down
		var c := Color(0.25, 1.0, 0.35) if ramp_down else Color(1.0, 0.15, 0.1)
		_lamp_mat.albedo_color = c
		_lamp_mat.emission = c
		_lamp_light.light_color = c


func _build_benches() -> void:
	# (The owner's v28 picture, Dec 17: the backs a flat bright red wall and the legs white posts
	# under the hold's lamps. Now woven straps, a deep faded red with the dark wall between them,
	# and the tubes dull painted metal.)
	var seat := _mat(Color(0.2, 0.22, 0.2), 0.8)
	seat.albedo_texture = webbing()
	seat.albedo_color = Color(0.8, 0.8, 0.8)
	seat.uv1_triplanar = true
	seat.uv1_scale = Vector3(4.0, 4.0, 4.0)
	var web := _mat(Color(1.0, 1.0, 1.0), 0.95)
	web.albedo_texture = webbing()
	web.uv1_triplanar = true
	web.uv1_scale = Vector3(4.0, 4.0, 4.0)
	var frame := _mat(Color(0.13, 0.14, 0.14), 0.65)
	frame.metallic = 0.5
	var length := SEAT_GAP * SEATS_PER_SIDE + 0.4
	var mid := SEAT_FROM + length * 0.5 - 0.4
	for side in [-1.0, 1.0]:
		# The seat pan (canvas on a rail), the red webbing of the back against the wall, its rail.
		_box(Vector3(side * SEAT_X, FLOOR + 0.43, mid), Vector3(0.46, 0.05, length), seat)
		_box(Vector3(side * (SEAT_X + 0.25), FLOOR + 0.85, mid), Vector3(0.03, 0.62, length), web)
		_box(Vector3(side * (SEAT_X + 0.24), FLOOR + 1.18, mid), Vector3(0.05, 0.05, length), frame)
		for i in SEATS_PER_SIDE + 1:
			_box(Vector3(side * (SEAT_X - 0.2), FLOOR + 0.21, SEAT_FROM - 0.4 + SEAT_GAP * i), Vector3(0.04, 0.42, 0.04), frame)
	# Cargo straps hanging along the roof and a tie-down rail down the floor's middle.
	_box(Vector3(0.0, FLOOR + 0.02, mid), Vector3(0.12, 0.04, length), frame)


func _build_lights() -> void:
	# Dim working light down the hold (the cabin of a transport at altitude: low, warm).
	for z in [-7.0, -1.5]:
		var o := OmniLight3D.new()
		o.position = Vector3(0.0, FLOOR + 2.4, z)
		o.light_color = Color(1.0, 0.86, 0.7)
		o.light_energy = 0.9
		o.omni_range = 6.5
		o.shadow_enabled = false
		add_child(o)
	# The jump light over the ramp's hinge.
	_lamp_mat = _mat(Color(1.0, 0.15, 0.1), 0.4)
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.15, 0.1)
	_lamp_mat.emission_energy_multiplier = 3.0
	_lamp = _box(Vector3(0.0, FLOOR + 2.55, 3.1), Vector3(0.34, 0.14, 0.1), _lamp_mat)
	_lamp_light = OmniLight3D.new()
	_lamp_light.position = Vector3(0.0, FLOOR + 2.35, 2.9)
	_lamp_light.light_color = Color(1.0, 0.15, 0.1)
	_lamp_light.light_energy = 1.4
	_lamp_light.omni_range = 4.5
	add_child(_lamp_light)


## The seats' webbing: nylon straps woven across and down, a quarter metre to a tile at the scale
## above, faded red with the wall's dark showing between them. Made once (64 x 64, no file).
static var _webbing: ImageTexture
static func webbing() -> ImageTexture:
	if _webbing == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
		var gap := Color(0.035, 0.035, 0.04)
		for y in 64:
			for x in 64:
				# Straps 24 px wide down (u) and across (v), 8 px gaps between them.
				var down := (x % 32) < 24
				var across := (y % 32) < 24
				var c := gap
				if down or across:
					# The weave: the strap on top shades lighter; a faint stitch line each 6 px.
					var top_down := down and (not across or ((x / 32 + y / 32) % 2 == 0))
					var k := 0.92 if top_down else 0.78
					if (y if top_down else x) % 6 == 0:
						k *= 0.85
					# Edges of a strap a little darker.
					var e := x % 32 if top_down else y % 32
					if e == 0 or e == 23:
						k *= 0.7
					c = Color(0.36, 0.085, 0.07) * k
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		_webbing = ImageTexture.create_from_image(img)
	return _webbing


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _box(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	mi.mesh = b
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
