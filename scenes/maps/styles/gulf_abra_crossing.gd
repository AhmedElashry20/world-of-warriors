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

## The pace across (m/s, an abra's few knots), the wait at a station (s), and how far apart the
## boats going each way keep (m, half to each side of the line).
const SPEED := 3.6
const WAIT := 24.0
const LANE := 7.0

var _lengths: Array[float] = []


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
	_place(Time.get_ticks_msec() / 1000.0)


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
			n += 1
