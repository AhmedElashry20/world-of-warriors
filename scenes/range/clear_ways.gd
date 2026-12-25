class_name ClearWays
extends RefCounted
## Server: the bots' ways (CityMap._open_graph: the streets and the open ground) walked once with a
## body's width before anyone is sent along them. The map lays them out from its drawing, where a
## house's corner, a kiosk or a barrier may stand across one: of the ways round the landmarks 20 in
## Riyadh, 22 in Dubai, 56 in Cairo and 79 in Baghdad ran into something, and bots stood pushing at
## it for minutes (2026-12-25, tools/mode_probe.gd). A blocked way is bent round what stands in it,
## or left out where there is another. The townspeople's own ways are not touched.

## A way is walked twice as wide as a body first (a bot turns a corner up to a metre off its point,
## and a way that shaved a house's corner in Cairo left it in the nook behind), then as wide as one.
const WIDE := 0.9
const BODY := 0.35
const HEIGHT := 0.95
const TALL := 1.0
## How far to the side a bend is tried, and how far along either side of the thing.
const ASIDE: Array[float] = [2.0, 4.0, 7.0, 11.0]
const ALONG: Array[float] = [0.0, 3.0]
const LEAST := 0.4
const STEP := 1.0
## Without a bend, and with no other way or only one this much longer: a way between the two is felt
## out a metre at a time, over at most CELLS metres of ground (in Baghdad the only street from one
## side's start to the landmark was drawn through a house; the street itself is 3 m to the side).
const ROUND := 40.0
const CELLS := 7000
const FEEL_WITHIN := 260.0
const START_WITHIN := 60.0
const JOIN_WITHIN := 50.0
const JOIN_TRIES := 24

var bent := 0
var left_out := 0
var kept := 0
var felt := 0
var graph: AStar3D
var _space: PhysicsDirectSpaceState3D
var _wide := PhysicsShapeQueryParameters3D.new()
var _body := PhysicsShapeQueryParameters3D.new()
## As _body, with the cars in the way too (start).
var _now := PhysicsShapeQueryParameters3D.new()
## The ways still to be walked, as pairs of the graph's points.
var _left: Array[Vector2i] = []
var _centre := Vector2.ZERO
## The one being felt out: its two points, the cells reached (and from where), and the edge of them
## by how far they still are, in metres.
var _feel := Vector2i(-1, -1)
var _from := {}
var _edge: Array = []
var _nearest := 0


## Every way of `g` with an end within `reach` m of `centre`; `skip`: bodies that move (the cars).
func _init(g: AStar3D, space: PhysicsDirectSpaceState3D, centre: Vector2, reach: float, skip: Array[RID] = []) -> void:
	graph = g
	_space = space
	_centre = centre
	for q: PhysicsShapeQueryParameters3D in [_wide, _body, _now]:
		var shape := CylinderShape3D.new()
		shape.radius = WIDE if q == _wide else BODY
		shape.height = TALL
		q.shape = shape
		q.collision_mask = 1
		if q != _now:
			q.exclude = skip
	for i in graph.get_point_ids():
		var a := graph.get_point_position(i)
		var d := Vector2(a.x, a.z).distance_to(centre)
		if d > reach:
			continue
		for j in graph.get_point_connections(i):
			var b := graph.get_point_position(j)
			if j > i or Vector2(b.x, b.z).distance_to(centre) > reach:
				_left.append(Vector2i(i, j))
	# (The nearest to the middle first: taken from the end.)
	_left.sort_custom(func(x: Vector2i, y: Vector2i) -> bool: return _off(x) > _off(y))


func _off(way: Vector2i) -> float:
	var a := graph.get_point_position(way.x)
	var b := graph.get_point_position(way.y)
	return Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5).distance_to(_centre)


## Walks ways for `usec` microseconds; true once all are done.
func step(usec: int) -> bool:
	var until := Time.get_ticks_usec() + usec
	while not done():
		if _feel.x >= 0:
			_feel_on()
		else:
			_mend(_left.pop_back())
		if Time.get_ticks_usec() > until:
			break
	return done()


func done() -> bool:
	return _left.is_empty() and _feel.x < 0


func _mend(way: Vector2i) -> void:
	var a := graph.get_point_position(way.x)
	var b := graph.get_point_position(way.y)
	var got := _walk(_wide, a, b)
	if got >= 1.0:
		return
	var bend := _bend(_wide, a, b, got) if got * a.distance_to(b) > LEAST else Vector3.INF
	if bend == Vector3.INF:
		got = _walk(_body, a, b)
		if got * a.distance_to(b) <= LEAST:
			# (The point itself in a doorway or at a kerb: looked at from a step on.)
			got = _walk(_body, a + (b - a).normalized() * STEP, b)
		if got >= 1.0:
			return
		bend = _bend(_body, a, b, got)
	graph.disconnect_points(way.x, way.y)
	if bend != Vector3.INF:
		var id := graph.get_available_point_id()
		graph.add_point(id, bend)
		graph.connect_points(way.x, id)
		graph.connect_points(id, way.y)
		bent += 1
		return
	var path := graph.get_point_path(way.x, way.y)
	var length := 0.0
	for k in range(1, path.size()):
		length += path[k].distance_to(path[k - 1])
	if (path.is_empty() or length > a.distance_to(b) + ROUND) and Vector2(a.x, a.z).distance_to(_centre) < FEEL_WITHIN:
		_feel = way
		_from = {_cell(a): _cell(a)}
		_edge = []
		_nearest = 0
		_reach_out(_cell(a), _cell(b))
	else:
		_settle(way)


## A way with nothing found in its place: left out if there is another, however long (it gets
## there); kept as it was drawn where there is none.
func _settle(way: Vector2i) -> void:
	if graph.get_id_path(way.x, way.y).is_empty():
		graph.connect_points(way.x, way.y)
		kept += 1
	else:
		left_out += 1


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x), roundi(p.z))


## One more cell of the ground between the two points, the nearest to the far one first.
func _feel_on() -> void:
	var a := graph.get_point_position(_feel.x)
	var b := graph.get_point_position(_feel.y)
	var goal := _cell(b)
	while _nearest < _edge.size() and (_edge[_nearest] as Array).is_empty():
		_nearest += 1
	if _nearest >= _edge.size() or _from.size() > CELLS:
		_settle(_feel)
		_feel = Vector2i(-1, -1)
		return
	var c: Vector2i = (_edge[_nearest] as Array).pop_front()
	if Vector2(c - goal).length() > 2.5 or _walk(_body, Vector3(c.x, a.y, c.y), b) < 1.0:
		_reach_out(c, goal)
		return
	# There: back along the cells, a point kept only where the straight walk ends.
	var cells: Array[Vector3] = [b]
	while _from[c] != c:
		cells.append(Vector3(c.x, a.y, c.y))
		c = _from[c]
	cells.append(a)
	cells.reverse()
	var last := _feel.x
	var at := 0
	while at < cells.size() - 1:
		var next := at + 1
		for k in range(mini(cells.size() - 1, at + 60), at + 1, -1):
			if _walk(_wide, cells[at], cells[k]) >= 1.0 or k < at + 8 and _walk(_body, cells[at], cells[k]) >= 1.0:
				next = k
				break
		var id := _feel.y
		if next < cells.size() - 1:
			id = graph.get_available_point_id()
			graph.add_point(id, cells[next])
		graph.connect_points(last, id)
		last = id
		at = next
	felt += 1
	_feel = Vector2i(-1, -1)


func _reach_out(c: Vector2i, goal: Vector2i) -> void:
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := c + d
		if _from.has(n) or _walk(_body, Vector3(c.x, 0.1, c.y), Vector3(n.x, 0.1, n.y)) < 1.0:
			continue
		_from[n] = c
		var far := roundi(Vector2(n - goal).length())
		while _edge.size() <= far:
			_edge.append([])
		(_edge[far] as Array).append(n)
		_nearest = mini(_nearest, far)


## `way`, as it can be started from where a bot stands: the map joins its ways at the nearest point
## with no house between, and knows nothing of a parked car, a kiosk or a yard's wall. The point after
## it when that one is in plain walk, else round what stands before the first; `on`: the map's way
## from another point to the same place.
func start(from: Vector3, way: Array, on: Callable) -> Array:
	if way.is_empty() or Vector2(way[0].x - from.x, way[0].z - from.z).length() > START_WITHIN:
		return way
	var me := Vector3(from.x, way[0].y, from.z)
	if absf(from.y - way[0].y) > 1.0:
		return way
	var got := _walk(_now, me, way[0])
	if got >= 1.0:
		return way
	if way.size() > 1 and _walk(_now, me, way[1]) >= 1.0:
		return way.slice(1)
	var bend := _bend(_now, me, way[0], got)
	if bend != Vector3.INF:
		return [bend] + way
	# Behind a wall from it: on from the nearest street point there is a plain walk to.
	var near: Array = []
	for id in graph.get_point_ids():
		var d := graph.get_point_position(id).distance_squared_to(me)
		if d < JOIN_WITHIN * JOIN_WITHIN and d > 1.0:
			near.append([d, id])
	near.sort()
	for k in mini(near.size(), JOIN_TRIES):
		var at := graph.get_point_position(near[k][1])
		if _walk(_now, me, at) >= 1.0:
			return [at] + on.call(at)
	return way


## How much of the way from `a` to `b` is walked before something stands in it (1: all of it).
func _walk(q: PhysicsShapeQueryParameters3D, a: Vector3, b: Vector3) -> float:
	while true:
		q.transform.origin = a + Vector3(0.0, HEIGHT, 0.0)
		q.motion = b - a
		var got := _space.cast_motion(q)
		if got.is_empty() or got[1] >= 1.0:
			return 1.0
		if q == _now:
			return got[1]
		# (What moves is not looked at when the map's ways are mended: a door, a cart, a camel.)
		q.transform.origin += q.motion * got[1]
		var moving := false
		var skip := q.exclude
		for hit: Dictionary in _space.intersect_shape(q, 8):
			if PhysicsServer3D.body_get_mode(hit["rid"]) != PhysicsServer3D.BODY_MODE_STATIC:
				skip.append(hit["rid"])
				moving = true
		if not moving:
			return got[1]
		_wide.exclude = skip
		_body.exclude = skip
	return 1.0


## The nearest point beside what stands `got` of the way from `a` to `b` that can be walked to from
## both; INF: none.
func _bend(q: PhysicsShapeQueryParameters3D, a: Vector3, b: Vector3, got: float) -> Vector3:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var at := a + (b - a) * got
	for off in ASIDE:
		for along in ALONG:
			for s: float in [1.0, -1.0]:
				var m := at + side * off * s + dir * along
				if _walk(q, a, m) >= 1.0 and _walk(q, m, b) >= 1.0:
					return m
	return Vector3.INF
