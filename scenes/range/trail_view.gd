class_name TrailView
extends MultiMeshInstance3D
## The prints in the sand drawn (Trail): those round the eye, in one draw. Each square's prints are kept
## as the bytes the graphics card takes, so that walking on only puts the near squares' together again.

## How far they are seen (m), and at most so many, by the graphics tier.
const FAR: Array[float] = [26.0, 34.0, 44.0, 55.0]
const MOST: Array[int] = [1024, 2048, 4096, 4096]
const EVERY := 0.25
const FLOATS := 16
## Width and length of each gait's picture on the ground.
const SIZES: Array[Vector2] = [Vector2(0.28, 0.42), Vector2(0.28, 0.42), Vector2(0.28, 0.42), Vector2(0.72, 0.82), Vector2(0.36, 0.95)]
## Its place in the picture, and how deep it is.
const PICTURE: Array[int] = [0, 0, 1, 2, 3]
const DEPTH: Array[float] = [0.75, 1.0, 0.5, 0.7, 0.9]

var trail: Trail
var _cells := {}
var _dirty := true
var _left := 0.0
var _centre := Vector2i(1 << 20, 0)
var _numbers := {}
var _mat := ShaderMaterial.new()
## The followed prints' gold: drawn only while there are some.
var _gold := ShaderMaterial.new()
var _far := 34.0
var _most := 2048


func setup(of: Trail, tier: int) -> void:
	trail = of
	_far = FAR[clampi(tier, 0, 3)]
	_most = MOST[clampi(tier, 0, 3)]
	name = "Trail"
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	_mat.shader = load("res://scenes/range/trail.gdshader")
	_gold.shader = load("res://scenes/range/trail_follow.gdshader")
	for m: ShaderMaterial in [_mat, _gold]:
		m.set_shader_parameter("prints", load("res://assets/textures/trail/prints.png"))
		m.set_shader_parameter("life", Trail.LIFE)
		m.set_shader_parameter("far", _far)
	# (Over the ground's own patches of worn earth, laid on it as sheets at -4, under all else that is
	# seen through: smoke, dust, leaves.)
	_mat.render_priority = -3
	_gold.render_priority = -2
	q.material = _mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = q
	multimesh.instance_count = _most
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 600, 8000))


## A number for whose print it is, small enough for the picture's floats.
func number(who: int) -> int:
	if not _numbers.has(who):
		_numbers[who] = _numbers.size() + 1
	return _numbers[who]


static func floats(p: Array, no: int) -> PackedFloat32Array:
	var gait: int = p[Trail.GAIT]
	var at: Vector3 = p[Trail.AT]
	var size := SIZES[gait]
	var s := sin(p[Trail.YAW])
	var c := cos(p[Trail.YAW])
	# (A left boot is a right one's mirror.)
	var w := size.x * (-1.0 if int(p[Trail.SIDE]) < 0 else 1.0)
	return PackedFloat32Array([c * w, 0.0, s * size.y, at.x, 0.0, 1.0, 0.0, at.y, -s * w, 0.0, c * size.y, at.z,
		p[Trail.WORN], PICTURE[gait], no, DEPTH[gait]])


func put(p: Array) -> void:
	var c := Trail.cell_of(p[Trail.AT])
	var a: PackedFloat32Array = _cells.get(c, PackedFloat32Array())
	a.append_array(floats(p, number(p[Trail.WHO])))
	_cells[c] = a
	if absi(c.x - _centre.x) <= 5 and absi(c.y - _centre.y) <= 5:
		_dirty = true


## A square whose oldest prints are gone.
func thin(c: Vector2i) -> void:
	if not trail.cells.has(c):
		_cells.erase(c)
	else:
		var a: PackedFloat32Array = _cells.get(c, PackedFloat32Array())
		_cells[c] = a.slice(maxi(a.size() - (trail.cells[c] as Array).size() * FLOATS, 0))
	_dirty = true


func clear() -> void:
	_cells.clear()
	_dirty = true


## Whose prints are shown plainly (0: no one's), `share` how plainly.
func show_followed(who: int, share: float) -> void:
	_mat.next_pass = _gold if who != 0 and share > 0.0 else null
	_gold.set_shader_parameter("followed", float(number(who)) if who != 0 else -1.0)
	_gold.set_shader_parameter("follow", share if who != 0 else 0.0)


func step(dt: float, eye: Vector3) -> void:
	_mat.set_shader_parameter("wear_now", trail.wear)
	_gold.set_shader_parameter("wear_now", trail.wear)
	_left -= dt
	var c := Trail.cell_of(eye)
	if _left > 0.0 or (not _dirty and c == _centre):
		return
	_left = EVERY
	_dirty = false
	_centre = c
	# The near squares first, so that what does not fit is the farthest.
	var r := ceili(_far / Trail.CELL)
	var near: Array[Vector2i] = []
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if _cells.has(c + Vector2i(x, y)):
				near.append(c + Vector2i(x, y))
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() < (b - c).length_squared())
	var all := PackedFloat32Array()
	for k in near:
		all.append_array(_cells[k])
		if all.size() >= _most * FLOATS:
			break
	var n := mini(all.size() / FLOATS, _most)
	multimesh.visible_instance_count = n
	if n > 0:
		all.resize(_most * FLOATS)
		multimesh.buffer = all
