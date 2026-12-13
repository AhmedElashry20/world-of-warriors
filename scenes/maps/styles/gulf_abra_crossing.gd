extends MultiMeshInstance3D
## Abras crossing Dubai Creek between two stations (GulfStyle.crossings): each waits at a
## station, crosses at an abra's pace (round a bend by one turning point), waits, comes back;
## boats on one route spread over the cycle and kept to their own side of the line, so two never
## meet. Bobbing a little. Presentation only, on clients, all in one multimesh.

## [PackedVector2Array of the way across, ...] in the map's x/z, from one station's dock to the
## other's.
var routes: Array = []
var per_route := 3
## The hull's height (the water's surface less the abra's draught).
var surface := 0.0
var boat_mesh: Mesh
## The water's surface (where the wake lies) and the hull's half length (m, where the stern is).
var water := 0.0
var half_length := 5.0

## The pace across (m/s, an abra's few knots), the wait at a station (s), and how far apart the
## boats going each way keep (m, half to each side of the line).
const SPEED := 3.6
const WAIT := 24.0
const LANE := 7.0

## The wake's length behind the stern at full pace (m) and its half width there and at the far
## end (the arms of the V open at about 20 degrees each side).
const WAKE_LONG := 20.0
const WAKE_STERN := 1.1
const WAKE_END := 7.5
## Across the wake (-1 one side, 1 the other) and how much white each line carries: the arms
## brightest, the churn behind the stern a little, clear water in between.
const WAKE_ACROSS := [-1.0, -0.93, -0.84, -0.7, -0.3, -0.12, 0.0, 0.12, 0.3, 0.7, 0.84, 0.93, 1.0]
const WAKE_WHITE := [0.0, 0.9, 0.3, 0.0, 0.0, 0.35, 0.6, 0.35, 0.0, 0.0, 0.3, 0.9, 0.0]
const WAKE_ROWS := 8

var _lengths: Array[float] = []
var _wakes: MultiMeshInstance3D


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = boat_mesh
	mm.instance_count = routes.size() * per_route
	multimesh = mm
	var box := AABB()
	var first := true
	for way: PackedVector2Array in routes:
		var length := 0.0
		for i in way.size() - 1:
			length += way[i].distance_to(way[i + 1])
		_lengths.append(length)
		for p: Vector2 in way:
			if first:
				box = AABB(Vector3(p.x, surface - 2.0, p.y), Vector3.ZERO)
				first = false
			box = box.expand(Vector3(p.x, surface + 4.0, p.y)).expand(Vector3(p.x, surface - 2.0, p.y))
	# (Its bounds the routes', so it is drawn whenever any of them is in view.)
	custom_aabb = box.grow(LANE + 8.0)
	_add_wakes()
	_place(Time.get_ticks_msec() / 1000.0)


## The white water behind each boat: one mesh (the stern at its origin, trailing back along -x),
## one multimesh beside the boats', its length and whiteness following each boat's pace.
func _add_wakes() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = wake_mesh()
	mm.instance_count = routes.size() * per_route
	_wakes = MultiMeshInstance3D.new()
	_wakes.name = "AbraWakes"
	_wakes.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/maps/styles/gulf_wake.gdshader")
	# (After the creek's water, whichever is nearer: a wake sorted behind the water is lost under it.)
	mat.render_priority = 1
	_wakes.material_override = mat
	_wakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wakes.custom_aabb = AABB(custom_aabb.position - position, custom_aabb.size).grow(WAKE_LONG)
	# (The same reach as the boats': a range counts from the middle of all the routes, not each boat.)
	_wakes.visibility_range_end = visibility_range_end
	_wakes.top_level = true
	add_child(_wakes)


## The wake's shape: a fan of strips from the stern back, the white in UV.x.
static func wake_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := WAKE_ACROSS.size()
	var pts: Array = []
	for r in WAKE_ROWS + 1:
		var f := float(r) / float(WAKE_ROWS)
		var half := lerpf(WAKE_STERN, WAKE_END, f)
		var fade := pow(1.0 - f, 1.4) * smoothstep(0.0, 0.08, f + 0.02)
		var row: Array = []
		for c in cols:
			var w: float = WAKE_WHITE[c]
			# (The churn behind the stern dies sooner than the arms.)
			if absf(float(WAKE_ACROSS[c])) < 0.5:
				w *= pow(1.0 - f, 2.0)
			row.append([Vector3(-f * WAKE_LONG, 0.0, float(WAKE_ACROSS[c]) * half), w * fade])
		pts.append(row)
	for r in WAKE_ROWS:
		for c in cols - 1:
			var quad := [pts[r][c], pts[r][c + 1], pts[r + 1][c + 1], pts[r + 1][c]]
			for k: int in [0, 1, 2, 0, 2, 3]:
				# (The white in UV.x, not the colour: a multimesh's colour replaces it on the phone.)
				st.set_uv(Vector2(quad[k][1], 0.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[k][0])
	return st.commit()


## How fast boat `k` is going at `t`, as a share of the full pace (0 waiting, about 1 mid-creek).
static func pace(t: float, length: float, k: int, per: int) -> float:
	var dt := 0.25
	var a := along(t, length, k, per).x
	var b := along(t + dt, length, k, per).x
	return clampf(absf(b - a) * length / dt / SPEED, 0.0, 1.2)


func _process(_delta: float) -> void:
	_place(Time.get_ticks_msec() / 1000.0)


## Where boat `k` of `per` on a route `length` long is at time `t`: x its share of the way from
## the first station (0) to the other (1), y 1 on its way back.
static func along(t: float, length: float, k: int, per: int) -> Vector2:
	var cross := length / SPEED
	var cycle := 2.0 * (cross + WAIT)
	var u := fposmod(t + cycle * float(k) / float(per), cycle)
	if u < WAIT:
		return Vector2(0.0, 0.0)
	u -= WAIT
	if u < cross:
		return Vector2(_ease(u / cross), 0.0)
	u -= cross
	if u < WAIT:
		return Vector2(1.0, 1.0)
	u -= WAIT
	return Vector2(1.0 - _ease(u / cross), 1.0)


## Slow off and slow in, never stopped mid-creek.
static func _ease(f: float) -> float:
	return smoothstep(0.0, 1.0, f) * 0.85 + f * 0.15


## The point `f` of the way along `way` (total `length`), and the way's heading there.
static func at_share(way: PackedVector2Array, length: float, f: float) -> Array:
	var left := clampf(f, 0.0, 1.0) * length
	for i in way.size() - 1:
		var seg := way[i].distance_to(way[i + 1])
		if left <= seg or i == way.size() - 2:
			var d := (way[i + 1] - way[i]) / maxf(seg, 0.001)
			return [way[i] + d * minf(left, seg), d]
		left -= seg
	return [way[0], Vector2.RIGHT]


func _place(t: float) -> void:
	if multimesh == null:
		return
	var n := 0
	for i in routes.size():
		var way: PackedVector2Array = routes[i]
		for k in per_route:
			var f := along(t, _lengths[i], k, per_route)
			var back := f.y > 0.5
			var p: Array = at_share(way, _lengths[i], f.x)
			var d: Vector2 = p[1]
			# (Off the line to its own side mid-creek, onto it at the stations.)
			var off := sin(f.x * PI) * LANE * 0.5 * (-1.0 if back else 1.0)
			var at: Vector2 = p[0] + d.orthogonal() * off
			var dir := -d if back else d
			var bob := sin(t * 1.3 + float(n) * 2.1) * 0.05
			var roll := sin(t * 0.9 + float(n)) * 0.02
			var basis := Basis(Vector3.UP, atan2(-dir.y, dir.x)) * Basis(Vector3.RIGHT, roll)
			multimesh.set_instance_transform(n, Transform3D(basis, Vector3(at.x, surface + bob, at.y)))
			if _wakes:
				var go := pace(t, _lengths[i], k, per_route)
				var stern := at - dir * (half_length - 0.4)
				var shape := Basis(Vector3.UP, atan2(-dir.y, dir.x)) * Basis.from_scale(Vector3(maxf(go, 0.02), 1.0, lerpf(0.55, 1.0, minf(go, 1.0))))
				_wakes.multimesh.set_instance_transform(n, Transform3D(shape, Vector3(stern.x, water + 0.05, stern.y)))
				_wakes.multimesh.set_instance_custom_data(n, Color(minf(go, 1.0), 0, 0, 0))
			n += 1
