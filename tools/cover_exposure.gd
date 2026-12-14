extends SceneTree
## How exposed the fighting area's open ground is: on a 4 m grid over the area, every point outside
## the buildings and the water measured to its nearest cover (a building's wall, a parked car, a
## cover group, sampled every metre out to 40 m in 16 directions). Prints the share of the open
## ground more than 8, 12 and 20 m from cover (a sprint of over a second, two, three in the open),
## the worst point and the cover groups made; and the sightlines down the wide streets (sightlines()).
## For comparing districts and before/after changes:
##   godot --headless --path . --script res://tools/cover_exposure.gd -- abudhabi riyadh_olaya

const STEP := 4.0
const DIRS := 16
const REACH := 40.0


func _init() -> void:
	var cities := OS.get_cmdline_user_args()
	if cities.is_empty():
		cities = PackedStringArray(["abudhabi", "riyadh_olaya", "jeddah_hamra"])
	for city: String in cities:
		var c := CityMap.new()
		c.build(city, false)
		print("COVER %s %s" % [city, JSON.stringify(measure(c))])
		print("SIGHT %s %s" % [city, JSON.stringify(sightlines(c))])
		# (What if: a wrecked car stopped in a lane every N metres down the wide streets, the lanes
		# taken in turn; WOW_WHATIF_WRECK=N. Measured only: nothing is put in the map.)
		var every := float(OS.get_environment("WOW_WHATIF_WRECK"))
		if every > 0.0:
			var wrecks := whatif_wrecks(c, every)
			print("WHATIF %s wrecks=%d %s" % [city, wrecks.size(), JSON.stringify(sightlines(c, wrecks))])
		if c.get("_facade_task") != null and int(c._facade_task) >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c.free()
	quit()


static func near_cover(c: Node, p: Vector2) -> float:
	for q: Vector2 in c.cover_spots:
		if q.distance_to(p) < 2.0:
			return 0.0
	var r := 1.0
	while r <= REACH:
		for k in DIRS:
			var q := p + Vector2.from_angle(k * TAU / DIRS) * r
			if c._in_building(q) or c._in_a_car(q, 0.5):
				return r
		for s: Vector2 in c.cover_spots:
			if s.distance_to(p) <= r + 1.0:
				return r
		r += 1.0
	return REACH + 1.0


static func measure(c: Node) -> Dictionary:
	var half: Vector2 = c.play_half()
	var centre: Vector2 = c._play_centre
	var open := 0
	var over := {8: 0, 12: 0, 20: 0}
	var worst := 0.0
	var worst_at := Vector2.ZERO
	var x := centre.x - half.x + STEP * 0.5
	while x < centre.x + half.x:
		var z := centre.y - half.y + STEP * 0.5
		while z < centre.y + half.y:
			var p := Vector2(x, z)
			z += STEP
			if c._in_building(p) or c._in_water(p) or c.in_no_combat(Vector3(p.x, 0.0, p.y)):
				continue
			open += 1
			var d := near_cover(c, p)
			for k: int in over:
				if d > k:
					over[k] += 1
			if d > worst:
				worst = d
				worst_at = p
		x += STEP
	var out := {"open_points": open, "cover_groups": c.cover_spots.size(), "worst_m": worst, "worst_at": [snappedf(worst_at.x, 1.0), snappedf(worst_at.y, 1.0)]}
	for k: int in over:
		out["over_%d_m" % k] = snappedf(100.0 * over[k] / maxf(open, 1), 0.1)
	return out


## The open sightlines down the fighting area's wide streets (SIGHT_WIDE or more): every
## SIGHT_STEP metres along each, from either lane (a quarter of the width off the line), how far
## one sees along the street each way before a wall, a parked car or a cover group stands in the
## line (sampled every metre to SIGHT_REACH). Prints the share of looks past 100 and 200 m, the
## median and the longest. A sniper's street is one with many long looks.
const SIGHT_WIDE := 10.0
const SIGHT_STEP := 20.0
const SIGHT_REACH := 400.0


static func sightlines(c: Node, extra: Array[Vector2] = []) -> Dictionary:
	var half: Vector2 = c.play_half()
	var area := Rect2(c._play_centre - half, half * 2.0)
	var looks: Array[float] = []
	for st: Dictionary in c.data["streets"]:
		var w := float(st.get("width", 0.0))
		if w < SIGHT_WIDE:
			continue
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var length := a.distance_to(b)
			if length < 1.0:
				continue
			var along := (b - a) / length
			var across := Vector2(-along.y, along.x)
			var t := SIGHT_STEP * 0.5
			while t < length:
				for lane: float in [-0.25, 0.25]:
					var p := a + along * t + across * w * lane
					if not area.has_point(p) or c._in_building(p):
						continue
					for dir: Vector2 in [along, -along]:
						looks.append(_look(c, p, dir, extra))
				t += SIGHT_STEP
	looks.sort()
	var n := looks.size()
	var over := func(d: float) -> float: return snappedf(100.0 * looks.filter(func(x: float) -> bool: return x > d).size() / maxf(n, 1), 0.1)
	return {"looks": n, "over_100_m": over.call(100.0), "over_200_m": over.call(200.0),
		"median_m": looks[n / 2] if n > 0 else 0.0, "longest_m": looks[n - 1] if n > 0 else 0.0}


static func _look(c: Node, p: Vector2, dir: Vector2, extra: Array[Vector2] = []) -> float:
	var d := 2.0
	while d <= SIGHT_REACH:
		var q := p + dir * d
		if c._in_building(q) or c._in_a_car(q, 0.2):
			return d
		for s: Vector2 in c.cover_spots:
			if s.distance_squared_to(q) < 1.6:
				return d
		for s: Vector2 in extra:
			if s.distance_squared_to(q) < 4.0:
				return d
		d += 1.0
	return SIGHT_REACH


static func whatif_wrecks(c: Node, every: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for st: Dictionary in c.data["streets"]:
		var w := float(st.get("width", 0.0))
		if w < SIGHT_WIDE:
			continue
		var pts: Array = st["pts"]
		var lane := 0.25
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var length := a.distance_to(b)
			if length < every * 0.5:
				continue
			var along := (b - a) / length
			var t := every * 0.5
			while t < length:
				out.append(a + along * t + Vector2(-along.y, along.x) * w * lane)
				lane = -lane
				t += every
	return out

