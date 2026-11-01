class_name ArabWorld
extends RefCounted
## The Arab world's map (the owner's war mode: every city its own map, travel between them along
## the real roads): the 22 countries' borders, their cities and towns, and the main roads, from
## data/world/arab_world.json (tools/maps/world_extract.py and world_merge.py, out of the owner's
## OpenStreetMap extracts). Plain data and a road graph, no nodes: the world server and every client
## read the same. Positions in kilometres on a flat projection round PROJ_CENTRE (east +x, north -y).

const DATA := "res://data/world/arab_world.json"
## (lat, lon) the projection is centred on, about the middle of the Arab world.
const PROJ_CENTRE := Vector2(25.0, 20.0)
const KM_PER_DEG_LAT := 110.57
## A city further than this from every road is reached across country, as the crow flies, at
## OFF_ROAD_FACTOR the distance.
const ROAD_REACH := 40.0
const OFF_ROAD_FACTOR := 1.4
## Travel between cities takes 5 to 15 real minutes (the owner's design): MINUTES_BASE plus a minute
## per MINUTES_KM of road.
const MINUTES_BASE := 5.0
const MINUTES_MOST := 15.0
const MINUTES_KM := 150.0

var countries: Array = []
var places: Array = []
var roads: Array = []
## The borders on land (out at sea they are not drawn), and the land picture's place.
var land_borders: Array = []
var raster := {}
var _nodes: PackedVector2Array = PackedVector2Array()
var _edges: Array = []
var _node_of := {}


static func load_world() -> ArabWorld:
	var w := ArabWorld.new()
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f == null:
		return w
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return w
	w.countries = d["countries"]
	w.places = d["places"]
	w.roads = d["roads"]
	w.land_borders = d.get("land_borders", [])
	w.raster = d.get("raster", {})
	w._build_graph()
	return w


## (lat, lon) to kilometres on the map.
static func project(lat: float, lon: float) -> Vector2:
	var k := cos(deg_to_rad(PROJ_CENTRE.x)) * KM_PER_DEG_LAT
	return Vector2((lon - PROJ_CENTRE.y) * k, -(lat - PROJ_CENTRE.x) * KM_PER_DEG_LAT)


static func at(p: Dictionary) -> Vector2:
	return project(float(p["at"][0]), float(p["at"][1]))


## The place called `name` (English or Arabic), the most populous of that name; {} if none.
func place(name: String) -> Dictionary:
	for p: Dictionary in places:
		if p["name"] == name or p["name_ar"] == name:
			return p
	return {}


func country(iso: String) -> Dictionary:
	for c: Dictionary in countries:
		if c["iso"] == iso:
			return c
	return {}


## The country's capital (tagged so in OpenStreetMap), or its most populous city.
func capital(iso: String) -> Dictionary:
	var best := {}
	for p: Dictionary in places:
		if p["country"] != iso:
			continue
		if p["capital"]:
			return p
		if best.is_empty():
			best = p
	return best


func _build_graph() -> void:
	# Road points that are the same (lat, lon) are one node: the extract keeps junctions exact.
	for r: Dictionary in roads:
		var prev := -1
		for q: Array in r["pts"]:
			var key := "%.5f,%.5f" % [q[0], q[1]]
			var n: int = _node_of.get(key, -1)
			if n < 0:
				n = _nodes.size()
				_node_of[key] = n
				_nodes.append(project(q[0], q[1]))
				_edges.append([])
			if prev >= 0 and prev != n:
				var d := _nodes[prev].distance_to(_nodes[n])
				(_edges[prev] as Array).append([n, d])
				(_edges[n] as Array).append([prev, d])
			prev = n


## The road node nearest to `p` (km), and how far; [-1, INF] with no roads.
func _nearest_node(p: Vector2) -> Array:
	var best := -1
	var dist := INF
	for i in _nodes.size():
		var d := _nodes[i].distance_squared_to(p)
		if d < dist:
			dist = d
			best = i
	return [best, sqrt(dist)]


## Kilometres from place `a` to place `b`: along the main roads where both are near one and the
## roads join them, otherwise across country (OFF_ROAD_FACTOR times the straight line). With
## "by_road" whether the roads did it.
func distance(a: Dictionary, b: Dictionary) -> Dictionary:
	var pa := at(a)
	var pb := at(b)
	var straight := pa.distance_to(pb) * OFF_ROAD_FACTOR
	var na := _nearest_node(pa)
	var nb := _nearest_node(pb)
	if na[0] < 0 or na[1] > ROAD_REACH or nb[1] > ROAD_REACH:
		return {"km": straight, "by_road": false}
	var road := _shortest(na[0], nb[0])
	if road == INF:
		return {"km": straight, "by_road": false}
	return {"km": road + float(na[1]) + float(nb[1]), "by_road": true}


## Real minutes of travel for `km` of road (the owner's 5 to 15).
static func travel_minutes(km: float) -> float:
	return clampf(MINUTES_BASE + km / MINUTES_KM, MINUTES_BASE, MINUTES_MOST)


## The way along the roads from place `a` to place `b`, as points in km (empty when not by road).
func route_points(a: Dictionary, b: Dictionary) -> PackedVector2Array:
	var na := _nearest_node(at(a))
	var nb := _nearest_node(at(b))
	var out := PackedVector2Array()
	if na[0] < 0 or na[1] > ROAD_REACH or nb[1] > ROAD_REACH:
		return out
	var came := {}
	if _shortest(na[0], nb[0], came) == INF:
		return out
	var n: int = nb[0]
	out.append(at(b))
	while true:
		out.append(_nodes[n])
		if n == na[0]:
			break
		n = came[n]
	out.append(at(a))
	out.reverse()
	return out


## Dijkstra over the road graph (a binary heap of [distance, node]); `came` gets each reached node's
## previous one.
func _shortest(from: int, to: int, came := {}) -> float:
	if from == to:
		return 0.0
	var dist := {from: 0.0}
	var heap: Array = [[0.0, from]]
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var d: float = top[0]
		var n: int = top[1]
		if n == to:
			return d
		if d > float(dist.get(n, INF)):
			continue
		for e: Array in _edges[n]:
			var nd: float = d + float(e[1])
			if nd < float(dist.get(e[0], INF)):
				dist[e[0]] = nd
				came[e[0]] = n
				_push(heap, [nd, e[0]])
	return INF


static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if float(heap[parent][0]) <= float(item[0]):
			break
		heap[i] = heap[parent]
		i = parent
	heap[i] = item


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	var i := 0
	var n := heap.size()
	while true:
		var c := i * 2 + 1
		if c >= n:
			break
		if c + 1 < n and float(heap[c + 1][0]) < float(heap[c][0]):
			c += 1
		if float(heap[c][0]) >= float(last[0]):
			break
		heap[i] = heap[c]
		i = c
	heap[i] = last
	return top
