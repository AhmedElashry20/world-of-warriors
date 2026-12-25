class_name HavenRoom
extends Node3D
## Where a guest sits (Havens): the house's sitting room, a lamp, the rug, the coffee, and two doors,
## the one he came by and the other, each on the side it really is. Whoever stands outside a door is
## seen by his feet in the light under it, and what goes on in the street is heard from the door,
## dulled. Made for the local player only, far under the city, while he is a guest.

const SIZE := Vector3(4.6, 2.7, 4.6)
const EYE := Vector3(0.0, 1.12, 0.0)
const DEEP := -400.0
## How near a door someone's feet are seen (m).
const FEET_NEAR := 3.2

static var _mesh_of := {}
var camera := Camera3D.new()
var _ears := AudioListener3D.new()
var _mat := ShaderMaterial.new()
var _doors: Array = []


## The room of a house whose doors are `doors` (Havens.houses' [place, way out] each).
func setup(doors: Array, night: bool) -> void:
	_doors = doors
	name = "HavenRoom"
	position = Vector3(0, DEEP, 0)
	var front: Vector2 = doors[0][1]
	var back: Vector2 = doors[1][1]
	# (Its own -z is the front door's way out.)
	rotation.y = atan2(-front.x, -front.y)
	_mat.shader = load("res://scenes/range/haven_room.gdshader")
	_mat.set_shader_parameter("door_tex", load("res://assets/textures/haven/door.png"))
	_mat.set_shader_parameter("band_tex", load("res://assets/textures/haven/band.png"))
	_mat.set_shader_parameter("noise_tex", MapKit.wear_noise())
	_mat.set_shader_parameter("half_room", Vector3(SIZE.x * 0.5, SIZE.y, SIZE.z * 0.5))
	_mat.set_shader_parameter("outside", Color(0.2, 0.26, 0.42) if night else Color(1.0, 0.95, 0.85))
	# (The other door's way out and its own left to right, in the room's own frame.)
	_mat.set_shader_parameter("back", [Vector4(0, 1, -1, 0), Vector4(1, 0, 0, 1), Vector4(-1, 0, 0, -1)][side_of(front, back) - 1])
	var mi := MeshInstance3D.new()
	mi.mesh = room_mesh(side_of(front, back))
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	camera.position = EYE
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 20.0
	add_child(camera)
	add_child(_ears)
	_ears.top_level = true


## The wall the other door is on: 1 behind (+z), 2 to the right (+x), 3 to the left (-x), as one
## stands looking at the front door.
static func side_of(front: Vector2, back: Vector2) -> int:
	var right := Vector2(-front.y, front.x)
	var ahead := front.dot(back)
	var across := right.dot(back)
	if -ahead >= absf(across):
		return 1
	return 2 if across > 0.0 else 3


## Every frame: the guest's head, and who stands at the doors (`others`: everyone in the street).
func show_from(yaw: float, pitch: float, others: PackedVector3Array) -> void:
	camera.global_basis = Basis.from_euler(Vector3(clampf(pitch, -0.9, 0.7), yaw, 0.0))
	var d := faced(yaw)
	var at: Vector2 = _doors[d][0]
	_ears.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, 1.4, at.y))
	var feet := Vector4.ZERO
	for k in 2:
		var door: Vector2 = _doors[k][0]
		var out: Vector2 = _doors[k][1]
		var near := 0.0
		var along := 0.0
		for o in others:
			var off := Vector2(o.x, o.z) - door
			if absf(o.y) > 2.5 or off.dot(out) < 0.0:
				continue
			var how := 1.0 - clampf((off.length() - 0.8) / (FEET_NEAR - 0.8), 0.0, 1.0)
			if how > near:
				near = how
				along = clampf(off.dot(Vector2(-out.y, out.x)) / 0.9, -1.2, 1.2)
		if k == 0:
			feet.x = along
			feet.y = near
		else:
			feet.z = along
			feet.w = near
	_mat.set_shader_parameter("feet", feet)


func faced(yaw: float) -> int:
	var look := Vector2(-sin(yaw), -cos(yaw))
	return 0 if look.dot(_doors[0][1]) > look.dot(_doors[1][1]) else 1


func enter() -> void:
	camera.make_current()
	_ears.make_current()


## The room with its other door on wall `side` (side_of).
static func room_mesh(side: int) -> ArrayMesh:
	if _mesh_of.has(side):
		return _mesh_of[side]
	var st := HavenView.begin()
	var hx := SIZE.x * 0.5
	var hz := SIZE.z * 0.5
	var h := SIZE.y
	var plaster := Color(0.78, 0.6, 0.42, 0.6)
	var wood := Color(0.24, 0.14, 0.08, 0.5)
	# Floor and ceiling.
	HavenView.sheet(st, [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)], Vector3.UP, plaster.darkened(0.35))
	HavenView.sheet(st, [Vector3(-hx, h, -hz), Vector3(hx, h, -hz), Vector3(hx, h, hz), Vector3(-hx, h, hz)], Vector3.DOWN, Color(0.3, 0.19, 0.11, 0.6))
	for k in 6:
		HavenView.box(st, Vector3(0, h - 0.07, -hz + SIZE.z * (k + 0.5) / 6.0), Vector3(SIZE.x, 0.14, 0.13), wood)
	# The four walls, each in its own turn: 0 ahead (-z), 1 behind, 2 to the right, 3 to the left.
	for w in 4:
		var turn := Basis(Vector3.UP, [0.0, PI, -PI * 0.5, PI * 0.5][w])
		var door := w == 0 or w == side
		_wall(st, turn, hx, hz, h, plaster, door, 0.0 if w == 0 else 1.0)
		if not door:
			_cushions(st, turn, hz, side if w == 1 else 1)
	# The rug: three widths of the band sewn together.
	for k in 3:
		var x0 := -0.99 + k * 0.66
		HavenView.sheet(st, [Vector3(x0, 0.012, -1.35), Vector3(x0 + 0.66, 0.012, -1.35), Vector3(x0 + 0.66, 0.012, 1.35), Vector3(x0, 0.012, 1.35)],
			Vector3.UP, Color(0.95, 0.95, 0.95, 0.75), Rect2(0, 0.1 * k, 1, 1.02))
	# The lamp over it, on its chain.
	var lamp := Vector3(0, 1.95, 0)
	var brass := Color(0.72, 0.48, 0.18, 0.45)
	HavenView.box(st, lamp + Vector3(0, 0.55, 0), Vector3(0.015, 0.5, 0.015), wood)
	HavenView.turned(st, lamp, 8, [[-0.2, 0.02], [-0.17, 0.08], [-0.14, 0.12]], brass)
	HavenView.turned(st, lamp, 8, [[-0.14, 0.1], [0.0, 0.14], [0.1, 0.1]], Color(1, 0.8, 0.45, 0.25))
	HavenView.turned(st, lamp, 8, [[0.1, 0.13], [0.14, 0.1], [0.19, 0.045], [0.26, 0.018], [0.3, 0.0]], brass)
	_coffee(st, Vector3(0.62, 0.0, -0.62), brass)
	var mesh := st.commit()
	_mesh_of[side] = mesh
	return mesh


static func _wall(st: SurfaceTool, turn: Basis, hx: float, hz: float, h: float, plaster: Color, door: bool, which: float) -> void:
	var put := func(a: Vector3) -> Vector3: return turn * a
	var face := turn * Vector3(0, 0, 1)
	var quad := func(x0: float, y0: float, x1: float, y1: float, z: float, c: Color, uv: Rect2) -> void:
		HavenView.sheet(st, [put.call(Vector3(x0, y1, z)), put.call(Vector3(x1, y1, z)), put.call(Vector3(x1, y0, z)), put.call(Vector3(x0, y0, z))], face, c, uv)
	var one := Rect2(0, 0, 1, 1)
	quad.call(-hx, 0.0, hx, h, -hz, plaster, one)
	# A painted dado, dark red to the hip with a white line over it.
	var red := Color(0.42, 0.13, 0.09, 0.6)
	var w := HavenView.DOOR.x * 0.5
	var spans := [[-hx, -w - 0.16], [w + 0.16, hx]] if door else [[-hx, hx]]
	for s: Array in spans:
		quad.call(s[0], 0.0, s[1], 0.92, -hz + 0.006, red, one)
		quad.call(s[0], 0.92, s[1], 0.965, -hz + 0.008, Color(0.86, 0.78, 0.64, 0.6), one)
		# (A row of small white triangles over the line, cut in the plaster as Najdi rooms have.)
		var n := maxi(1, int((float(s[1]) - float(s[0])) / 0.2))
		var step := (float(s[1]) - float(s[0])) / n
		for k in n:
			var x := float(s[0]) + step * (k + 0.5)
			for v: Vector3 in [Vector3(x - 0.06, 1.0, -hz + 0.008), Vector3(x, 1.12, -hz + 0.008), Vector3(x + 0.06, 1.0, -hz + 0.008)]:
				st.set_color(Color(0.86, 0.78, 0.64, 0.6))
				st.set_uv(Vector2.ZERO)
				st.set_normal(face)
				st.add_vertex(put.call(v))
	if door:
		var top := 2.1
		quad.call(-w, 0.035, w, top, -hz + 0.05, Color(1, 1, 1, 1), one)
		quad.call(-w, 0.0, w, 0.035, -hz + 0.04, Color(1, 1, 1, 0.1), Rect2(-1, which, 2, 0))
		var beam := Color(0.24, 0.14, 0.08, 0.5)
		for side: float in [-1.0, 1.0]:
			_turned_box(st, turn, Vector3(side * (w + 0.07), top * 0.5, -hz + 0.06), Vector3(0.14, top, 0.12), beam)
		_turned_box(st, turn, Vector3(0, top + 0.07, -hz + 0.06), Vector3(w * 2.0 + 0.3, 0.14, 0.13), beam)
	else:
		# A niche with a small shelf, and a jar on it.
		quad.call(-0.34, 1.3, 0.34, 1.86, -hz + 0.007, plaster.darkened(0.55), one)
		_turned_box(st, turn, Vector3(0, 1.29, -hz + 0.05), Vector3(0.78, 0.035, 0.12), Color(0.24, 0.14, 0.08, 0.5))
		HavenView.turned(st, turn * Vector3(-0.1, 1.31, -hz + 0.1), 10, [[0.0, 0.035], [0.08, 0.07], [0.17, 0.06], [0.22, 0.03], [0.26, 0.045]], Color(0.55, 0.3, 0.18, 0.5), true)


static func _turned_box(st: SurfaceTool, turn: Basis, mid: Vector3, size: Vector3, c: Color) -> void:
	# (Quarter turns only: the box's sides change places.)
	HavenView.box(st, turn * mid, (turn * size).abs(), c)


## A long seat along a wall with its back cushions, and an arm rest between them.
static func _cushions(st: SurfaceTool, turn: Basis, hz: float, _other: int) -> void:
	var red := Color(0.46, 0.1, 0.09, 0.5)
	_turned_box(st, turn, Vector3(0, 0.1, -hz + 0.38), Vector3(3.5, 0.2, 0.72), red.darkened(0.2))
	var face := turn * Vector3(0, 0, 1)
	for k in 4:
		var x := -1.31 + k * 0.875
		_turned_box(st, turn, Vector3(x, 0.42, -hz + 0.13), Vector3(0.82, 0.46, 0.2), red)
		# The band across each, and along the seat before it.
		var z := -hz + 0.235
		HavenView.sheet(st, [turn * Vector3(x - 0.41, 0.52, z), turn * Vector3(x - 0.41, 0.32, z), turn * Vector3(x + 0.41, 0.32, z), turn * Vector3(x + 0.41, 0.52, z)],
			face, Color(0.95, 0.95, 0.95, 0.75), Rect2(0, 0.25 * k, 1, 0.8))
	HavenView.sheet(st, [turn * Vector3(-1.75, 0.2, -hz + 0.745), turn * Vector3(-1.75, 0.0, -hz + 0.745), turn * Vector3(1.75, 0.0, -hz + 0.745), turn * Vector3(1.75, 0.2, -hz + 0.745)],
		face, Color(0.95, 0.95, 0.95, 0.75), Rect2(0, 0, 1, 3.2))
	_turned_box(st, turn, Vector3(0, 0.34, -hz + 0.42), Vector3(0.28, 0.28, 0.5), red.lightened(0.05))


## The coffee pot, its beak and handle, and three small cups on a brass tray.
static func _coffee(st: SurfaceTool, at: Vector3, brass: Color) -> void:
	HavenView.turned(st, at, 20, [[0.012, 0.0], [0.014, 0.3], [0.03, 0.32], [0.034, 0.31]], brass.darkened(0.15), true)
	var pot := at + Vector3(0.02, 0.02, -0.04)
	HavenView.turned(st, pot, 14, [[0.0, 0.075], [0.03, 0.095], [0.1, 0.1], [0.17, 0.062], [0.215, 0.04], [0.26, 0.055], [0.3, 0.062]], brass, true)
	HavenView.turned(st, pot, 14, [[0.3, 0.066], [0.335, 0.045], [0.38, 0.014], [0.42, 0.018], [0.445, 0.0]], brass, true)
	# The beak: a wide blade curving up and out.
	for k in 4:
		var t := k / 4.0
		HavenView.box(st, pot + Vector3(-0.06 - 0.028 * k - 0.02, 0.22 + 0.03 * t * 4.0 * 0.8, 0), Vector3(0.036, 0.055 - 0.008 * k, 0.05 - 0.009 * k), brass)
	for q: Array in [[Vector3(0.09, 0.27, 0), Vector3(0.09, 0.02, 0.022)], [Vector3(0.13, 0.19, 0), Vector3(0.02, 0.17, 0.022)], [Vector3(0.1, 0.105, 0), Vector3(0.06, 0.02, 0.022)]]:
		HavenView.box(st, pot + q[0], q[1], brass)
	for c: Vector3 in [Vector3(-0.17, 0.02, 0.1), Vector3(-0.06, 0.02, 0.19), Vector3(0.09, 0.02, 0.18)]:
		HavenView.turned(st, at + c, 10, [[0.0, 0.018], [0.012, 0.026], [0.052, 0.036]], Color(0.9, 0.86, 0.78, 0.5), true)
		HavenView.turned(st, at + c, 10, [[0.036, 0.031], [0.0361, 0.0]], Color(0.16, 0.08, 0.03, 0.45), true)
