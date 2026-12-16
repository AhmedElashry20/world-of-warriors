class_name FarCrowd
extends MultiMeshInstance3D
## The other players far from the camera, all in one draw: a plain soldier's figure each (helmet,
## body with its vest, arms holding a rifle, legs: some 200 triangles) in their team's colour,
## standing, crouched or lying as they are. A client hides a far player's own model (its skeleton,
## its parts, its animation: 99 of them stopped a phone) and shows them here instead, as PUBG's far
## players are. Presentation only: hits are the server's, on the real bodies.

## Each team's tint over the figure's own colours (the uniform's grey olive, measured off the real
## soldier at the swap distance): team 0 as the soldiers are dressed, team 1 the darker grey that
## NimrModel.TEAM_TINT gives the other side in a team match.
const TEAM_COLOURS := [Color(1.0, 1.0, 1.0), Color(0.62, 0.62, 0.64)]
const MAX := 128


func _init() -> void:
	name = "FarCrowd"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _figure()
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	multimesh = mm


## Shows `bodies` ([position, yaw, stance, team], up to MAX of them) this frame.
func show_bodies(bodies: Array) -> void:
	var mm := multimesh
	var n := mini(bodies.size(), MAX)
	for i in n:
		var b: Array = bodies[i]
		var at: Vector3 = b[0]
		var basis := Basis(Vector3.UP, float(b[1]))
		match int(b[2]):
			FpsMovement.CROUCH, FpsMovement.SLIDE:
				basis = basis * Basis.from_scale(Vector3(1.0, 0.68, 1.0))
			FpsMovement.PRONE:
				basis = basis * Basis(Vector3.RIGHT, -PI * 0.5)
				at += Vector3.UP * 0.18
		mm.set_instance_transform(i, Transform3D(basis, at))
		var team := int(b[3])
		mm.set_instance_color(i, TEAM_COLOURS[team] if team >= 0 and team < TEAM_COLOURS.size() else TEAM_COLOURS[0])
	mm.visible_instance_count = n


## The figure, feet at the origin, facing -Z, 1.8 m tall, in the real soldier's colours as seen from
## 35 m (the swap on low: Quality.crowd_from): grey olive uniform, a little lighter vest and helmet,
## the face under its olive mask, brown boots, the black gun.
static func _figure() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	# (Both sides, each face with its own outward normal: right whichever way its corners run.)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var cloth := Color8(57, 56, 47)
	var dark := Color8(63, 62, 54)
	var skin := Color8(52, 54, 44)
	var boots := Color8(60, 51, 41)
	var black := Color8(20, 20, 20)
	# Legs and boots.
	for side: float in [-0.11, 0.11]:
		_box(st, Vector3(side, 0.47, 0.0), Vector3(0.13, 0.82, 0.16), cloth)
		_box(st, Vector3(side, 0.06, -0.03), Vector3(0.14, 0.12, 0.26), boots)
	# Body, the vest over it, the belt.
	_box(st, Vector3(0.0, 1.17, 0.0), Vector3(0.40, 0.58, 0.24), cloth)
	_box(st, Vector3(0.0, 1.2, 0.0), Vector3(0.43, 0.42, 0.28), dark)
	_box(st, Vector3(0.0, 0.9, 0.0), Vector3(0.41, 0.06, 0.25), dark)
	# Head, the face and the helmet.
	_box(st, Vector3(0.0, 1.6, 0.0), Vector3(0.19, 0.22, 0.21), skin)
	_box(st, Vector3(0.0, 1.71, 0.01), Vector3(0.25, 0.12, 0.27), dark)
	# Arms forward, holding the rifle at the shoulder.
	_box(st, Vector3(0.24, 1.3, -0.16), Vector3(0.11, 0.11, 0.38), cloth)
	_box(st, Vector3(-0.2, 1.24, -0.24), Vector3(0.11, 0.11, 0.42), cloth)
	_box(st, Vector3(0.1, 1.33, -0.42), Vector3(0.06, 0.09, 0.8), black)
	return st.commit()


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var corners := [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
		Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]
	var faces := [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]
	var normals := [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]
	st.set_color(col)
	for fi in faces.size():
		var f: Array = faces[fi]
		var q: Array = []
		for k: int in f:
			q.append(c + (corners[k] as Vector3) * h)
		st.set_normal(normals[fi])
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[idx])
