extends SceneTree
## How exposed the fighting area's open ground is: on a 4 m grid over the area, every point outside
## the buildings and the water measured to its nearest cover (a building's wall, a parked car, a
## cover group, sampled every metre out to 40 m in 16 directions). Prints the share of the open
## ground more than 8, 12 and 20 m from cover (a sprint of over a second, two, three in the open),
## the worst point and the cover groups made. For comparing districts and before/after changes:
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
