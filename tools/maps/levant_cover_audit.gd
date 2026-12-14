extends SceneTree
## Cover audit for the Levant's districts (Damascus, Amman, Beirut), as a dedicated server builds
## them: walks every street's middle line inside the fighting area in COVER_SAMPLE metre steps and
## reports the longest runs with no solid cover (a parked car, a cover group, a solid prop by the
## wall, an edge barrier) within COVER_REACH metres: the open lanes a player crosses with nothing
## to drop behind. Prints the ten longest runs per city and a summary line per city.
##   godot --headless --path . --script res://tools/maps/levant_cover_audit.gd
## WOW_CITY=<id> limits it to one city.

const CITIES := ["damascus", "amman", "beirut"]
const COVER_SAMPLE := 2.0
const COVER_REACH := 5.0
## Streets people walk and fight along (not footways through yards, steps or service lanes).
const KINDS := ["primary", "secondary", "tertiary", "residential", "unclassified", "living_street",
	"pedestrian", "primary_link", "secondary_link", "tertiary_link"]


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
		_audit(name, c)
		c.queue_free()
		await process_frame
	quit(0)


static func cover_points(c: Node3D) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for car: Array in c.cars:
		pts.append(car[0])
	for s: Vector2 in c.cover_spots:
		pts.append(s)
	for cs: Array in c.clutter_spots:
		if bool(cs[1]):
			pts.append(cs[0])
	for b: Array in c.barrier_spots:
		pts.append(b[0])
	for extra: Vector2 in c.get_meta("levant_cover", PackedVector2Array()):
		pts.append(extra)
	return pts


static func runs(c: Node3D) -> Array:
	var pts := cover_points(c)
	var grid := {}
	for p in pts:
		var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
		if not grid.has(k):
			grid[k] = []
		(grid[k] as Array).append(p)
	var area := Rect2(c.play_centre() - c.play_half(), c.play_half() * 2.0)
	var out: Array = []
	for s: Dictionary in c.data["streets"]:
		if not String(s.get("kind", "")) in KINDS:
			continue
		var line: Array = s["pts"]
		var name := String(s.get("name", ""))
		if name == "":
			name = String(s.get("name_ar", ""))
		# (Wide streets' cars stand at the kerb, w/2 - 1.15 m off the middle line: in reach from it.)
		var reach := maxf(COVER_REACH, float(s.get("width", 0.0)) * 0.5 + 1.5)
		var run := 0.0
		var run_from := Vector2.INF
		var last := Vector2.INF
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var d := a.distance_to(b)
			var t := 0.0
			while t < d:
				var p := a.lerp(b, t / d)
				t += COVER_SAMPLE
				if not area.has_point(p) or c._in_building(p):
					if run > 0.0:
						out.append([run, name, String(s.get("kind", "")), float(s.get("width", 0.0)), run_from, last])
					run = 0.0
					continue
				var covered := false
				var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
				for gx in range(-1, 2):
					for gz in range(-1, 2):
						for q: Vector2 in grid.get(k + Vector2i(gx, gz), []):
							if q.distance_to(p) < reach:
								covered = true
								break
				if covered:
					if run > 0.0:
						out.append([run, name, String(s.get("kind", "")), float(s.get("width", 0.0)), run_from, last])
					run = 0.0
				else:
					if run == 0.0:
						run_from = p
					run += COVER_SAMPLE
					last = p
		if run > 0.0:
			out.append([run, name, String(s.get("kind", "")), float(s.get("width", 0.0)), run_from, last])
	out.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	return out


func _audit(city: String, c: Node3D) -> void:
	var all := runs(c)
	var over40 := 0
	var over60 := 0
	var total := 0.0
	for r: Array in all:
		total += r[0]
		if r[0] >= 40.0:
			over40 += 1
		if r[0] >= 60.0:
			over60 += 1
	print("COVER %s: %d cover points, runs %d, open metres %d, runs>=40m %d, runs>=60m %d, longest %.0f m" % [
		city, cover_points(c).size(), all.size(), roundi(total), over40, over60, all[0][0] if not all.is_empty() else 0.0])
	for i in mini(10, all.size()):
		var r: Array = all[i]
		print("COVER %s  %3.0f m  %s (%s, %.0f m wide)  from (%.0f, %.0f) to (%.0f, %.0f)" % [city, r[0], r[1], r[2], r[3],
			(r[4] as Vector2).x, (r[4] as Vector2).y, (r[5] as Vector2).x, (r[5] as Vector2).y])
