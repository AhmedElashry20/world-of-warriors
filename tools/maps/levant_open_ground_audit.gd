extends SceneTree
## Open-ground audit for the Levant's districts (Damascus, Amman, Beirut), as a dedicated server
## builds them: samples the fighting area on a STEP metre grid and counts the places a player stands
## in the open, out of the houses and the fighting-free places, with nothing solid (a parked car, a
## cover group, a solid prop, a barrier, a street cover piece) within REACH metres and no wall within
## WALL metres: the squares, lots and wide crossings with nothing to drop behind. Joins them into
## patches and prints the largest ones per city and a summary line per city.
##   godot --headless --path . --script res://tools/maps/levant_open_ground_audit.gd
## WOW_CITY=<id> limits it to one city.

const Audit := preload("res://tools/maps/levant_cover_audit.gd")
const CITIES := ["damascus", "amman", "beirut"]
const STEP := 4.0
const REACH := 10.0
const WALL := 6.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city_script: GDScript = load("res://scenes/maps/city_map.gd")
	var only := OS.get_environment("WOW_CITY")
	for name: String in CITIES:
		if only != "" and name != only:
			continue
		var c: Node3D = city_script.new()
		root.add_child(c)
		c.build(name, true)
		var patches := open_patches(c)
		var cells := 0
		for p: Array in patches:
			cells += (p[1] as Array).size()
		print("OPEN %s: open cells %d (%d m2), patches %d, largest %d m2" % [name, cells, roundi(cells * STEP * STEP),
			patches.size(), roundi((patches[0][1] as Array).size() * STEP * STEP) if not patches.is_empty() else 0])
		for i in mini(10, patches.size()):
			var cell_list: Array = patches[i][1]
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for q: Vector2 in cell_list:
				lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
				hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
			print("OPEN %s  %5d m2  from (%.0f, %.0f) to (%.0f, %.0f)" % [name, roundi(cell_list.size() * STEP * STEP), lo.x, lo.y, hi.x, hi.y])
		c.queue_free()
		await process_frame
	quit(0)


## A place is open: in the fighting area, out of the houses and the fighting-free places, no solid
## cover point within REACH and no wall within WALL (eight ways round it).
static func is_open(c: Node3D, p: Vector2, grid: Dictionary) -> bool:
	if c._in_building(p) or c.in_no_combat(Vector3(p.x, 0.0, p.y)):
		return false
	var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	for gx in range(-2, 3):
		for gz in range(-2, 3):
			for q: Vector2 in grid.get(k + Vector2i(gx, gz), []):
				if q.distance_to(p) < REACH:
					return false
	for i in 8:
		var a := TAU * float(i) / 8.0
		var o := Vector2(cos(a), sin(a))
		if c._in_building(p + o * WALL * 0.5) or c._in_building(p + o * WALL):
			return false
	return true


static func cover_grid(c: Node3D) -> Dictionary:
	var grid := {}
	for p: Vector2 in Audit.cover_points(c):
		var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
		if not grid.has(k):
			grid[k] = []
		(grid[k] as Array).append(p)
	return grid


## The open places joined into patches (4-neighbours on the grid): [[cells, [Vector2...]], ...], the
## largest first.
static func open_patches(c: Node3D) -> Array:
	var grid := cover_grid(c)
	var lo: Vector2 = c.play_centre() - c.play_half()
	var n := Vector2i(ceili(c.play_half().x * 2.0 / STEP), ceili(c.play_half().y * 2.0 / STEP))
	var open := {}
	for ix in n.x:
		for iz in n.y:
			var p := lo + Vector2(ix + 0.5, iz + 0.5) * STEP
			if is_open(c, p, grid):
				open[Vector2i(ix, iz)] = p
	var seen := {}
	var out: Array = []
	for start: Vector2i in open:
		if seen.has(start):
			continue
		var cells: Array = []
		var todo: Array[Vector2i] = [start]
		seen[start] = true
		while not todo.is_empty():
			var cur: Vector2i = todo.pop_back()
			cells.append(open[cur])
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb: Vector2i = cur + d
				if open.has(nb) and not seen.has(nb):
					seen[nb] = true
					todo.append(nb)
		out.append([cells.size(), cells])
	out.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	return out
