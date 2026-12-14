extends TestCase
## The cover in the Cairene districts' open lanes and lots (scenes/maps/styles/cairene.gd
## lane_cover): there in each of Old Cairo, Downtown and Khartoum, solid, and never where a bot
## walks or a player starts: no box over a street point, a bot's way between two of them, a way
## into a house, a spawn, or before a doorway.

## A player's (and a bot's) capsule radius, and a little.
const BODY := 0.35


func test_lane_cover_keeps_the_bots_way_open() -> void:
	for city: String in ["cairo", "cairo_downtown", "khartoum"]:
		var c := CityMap.new()
		c.build(city, true)
		var life: Dictionary = c.props.get("street_life", {})
		var body := c.get_node_or_null("CaireneLaneCover") as StaticBody3D
		check(body != null, "%s: its lane cover is built" % city)
		if body == null:
			c.free()
			continue
		var boxes: Array = []
		for col: Node in body.get_children():
			var cs := col as CollisionShape3D
			if cs != null and cs.shape is BoxShape3D:
				boxes.append([cs.transform, (cs.shape as BoxShape3D).size * 0.5])
		check(int(life.get("lane_cover", 0)) >= 40 and boxes.size() >= int(life.get("lane_cover", 0)), "%s: cover in the open (%d groups, %d solid pieces)" % [city, int(life.get("lane_cover", 0)), boxes.size()])
		var points: Array = []
		for w: Vector3 in c.waypoints:
			points.append(Vector2(w.x, w.z))
		for hs: Dictionary in c.house_spots:
			for v: Vector3 in (hs["via"] as Array) + [hs["to"]]:
				if v.y < 1.0:
					points.append(Vector2(v.x, v.z))
		var spawns: Array = []
		for i in 8:
			var sp: Vector3 = c.spawn_point(i)
			spawns.append(Vector2(sp.x, sp.z))
		# (The streets' graph and the bots' own, with the open ground's lattice.)
		var edges: Array = []
		for g: AStar3D in [c._graph, c._open_graph]:
			for id in g.get_point_ids():
				var pa := g.get_point_position(id)
				for nb in g.get_point_connections(id):
					if nb > id:
						var pb := g.get_point_position(nb)
						edges.append([Vector2(pa.x, pa.z), Vector2(pb.x, pb.z)])
		var on_points := 0
		var on_ways := 0
		var on_spawns := 0
		var by_door := 0
		for bx: Array in boxes:
			var t: Transform3D = bx[0]
			var hb: Vector3 = bx[1]
			var mid := Vector2(t.origin.x, t.origin.z)
			var reach := Vector2(hb.x, hb.z).length() + BODY
			for p: Vector2 in points:
				on_points += 1 if mid.distance_to(p) < reach and _in_box(t, hb, p, BODY) else 0
			for p: Vector2 in spawns:
				on_spawns += 1 if mid.distance_to(p) < reach and _in_box(t, hb, p, BODY) else 0
			for f: Vector2 in c._door_fronts:
				by_door += 1 if mid.distance_to(f) < reach + 0.6 and _in_box(t, hb, f, BODY + 0.6) else 0
			for e: Array in edges:
				var a: Vector2 = e[0]
				var b: Vector2 = e[1]
				if mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, a, b)) >= reach:
					continue
				# (Along the way in quarter metres: does any step land in the box?)
				var n := maxi(1, ceili(a.distance_to(b) / 0.25))
				for k in n + 1:
					if _in_box(t, hb, a.lerp(b, float(k) / n), BODY):
						on_ways += 1
						break
		check(on_points == 0 and on_ways == 0 and on_spawns == 0 and by_door == 0, "%s: no cover on a street point (%d), a bot's way (%d), a spawn (%d) or before a doorway (%d)" % [city, on_points, on_ways, on_spawns, by_door])
		c.free()


## Whether `p` (on the ground) is in the box `hb` (half sizes) at `t`, grown by `grow` round.
static func _in_box(t: Transform3D, hb: Vector3, p: Vector2, grow: float) -> bool:
	var local := t.affine_inverse() * Vector3(p.x, t.origin.y, p.y)
	return absf(local.x) < hb.x + grow and absf(local.z) < hb.z + grow
