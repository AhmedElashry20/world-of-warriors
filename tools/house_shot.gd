extends Node
## The open houses seen from outside (the owner: "the houses look like glass, you see inside"):
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-match=tdm --wow-house-shots=<dir>
## house_spawn.png where the match put us; house_respawn_<k>_<dir>.png at the 8 places a player
## comes back after dying; house_in_open_*/house_in_shut_*.png standing inside two open houses and
## two shut ones; then for the first open houses, house_<n>_<wall>.png from 7 m out in front of each
## wall, looking at it (where that spot is inside a neighbour, the shot is dark).

var _dir := ""
var _pitch := [0.0]
var _run_jump := [false]


func _ready() -> void:
	_dir = String(GameState.cli.get("house-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	await _shot("spawn")
	print("HOUSE spawn at %s yaw %.0f" % [me.global_position, rad_to_deg(me.yaw)])
	var city: CityMap = r.map as CityMap
	if city == null:
		print("HOUSE no city")
		get_tree().quit()
		return
	var yaw := [0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw[0]
		f.pitch = _pitch[0]
		if _run_jump[0]:
			f.move = Vector2(0, -1)
			f.buttons = NetInput.SPRINT | (NetInput.JUMP if Engine.get_physics_frames() % 20 == 0 else 0)
		return f
	if GameState.cli.has("house-faces"):
		_faces_of(city, String(GameState.cli["house-faces"]))
		await _toggle_shots(me, city, yaw, String(GameState.cli["house-faces"]))
		get_tree().quit()
		return
	if GameState.cli.has("house-kind"):
		await _of_kind(me, city, yaw, String(GameState.cli["house-kind"]))
		print("HOUSE DONE")
		get_tree().quit()
		return
	if GameState.cli.has("house-roofs"):
		await _roofs(me, city, yaw)
		print("HOUSE DONE")
		get_tree().quit()
		return
	# The places a player comes back at after dying (range._spawn_point(randi() % 8)), each
	# looked round in four directions.
	for k in 8:
		var sp: Vector3 = city.spawn_point(k)
		me.global_position = sp
		for d in 4:
			yaw[0] = d * PI * 0.5
			await _shot("respawn_%d_%d" % [k, d])
		print("HOUSE respawn %d at %s: %s, inside a house %s" % [k, sp, city.place_name(Vector2(sp.x, sp.z), true), city.indoors(sp)])
	# Standing inside: an open house (from its middle) and a shut one (a player pushed into one).
	for k in 2:
		var c := Vector2.ZERO
		for v in city.entered[k]:
			c += v
		c /= city.entered[k].size()
		me.global_position = Vector3(c.x, 0.1, c.y)
		for d in 4:
			yaw[0] = d * PI * 0.5
			await _shot("in_open_%d_%d" % [k, d])
	var shut := 0
	for b: Dictionary in city.data["buildings"]:
		if shut >= 2 or b["kind"] != "house":
			continue
		var poly := CityMap._poly(b["poly"])
		var c := Vector2.ZERO
		for v in poly:
			c += v
		c /= poly.size()
		if city.entered.any(func(e: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(c, e)) \
				or absf(c.x - me.global_position.x) > 120.0 or absf(c.y - me.global_position.z) > 120.0 or absf(city._area(poly)) < 60.0:
			continue
		me.global_position = Vector3(c.x, 0.1, c.y)
		for d in 4:
			yaw[0] = d * PI * 0.5
			await _shot("in_shut_%d_%d" % [shut, d])
		shut += 1
	print("HOUSE inside done")
	print("HOUSE open houses: %d" % city.entered.size())
	for k in mini(4, city.entered.size()):
		var poly: PackedVector2Array = city.entered[k]
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			var out := Vector2(dir.y, -dir.x)
			var at := mid + out * 7.0
			me.global_position = Vector3(at.x, 0.1, at.y)
			# Facing the wall: -Z forward, so yaw turns -Z towards (mid - at).
			var to := mid - at
			yaw[0] = atan2(-to.x, -to.y)
			await _shot("%d_%d%s" % [k, i, "_door" if i == city.entered_doors[k] else ""])
	print("HOUSE DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("house_%s.png" % name))


## --wow-house-roofs: standing on the roofs of the shut houses nearest the start, looking round
## (the owner's phone, Oct 31: from a roof, the houses' outer walls not drawn, their windows and
## doors in the air): house_roof_<k>_<dir>.png.
func _roofs(me: NetPlayer, city: CityMap, yaw: Array) -> void:
	var start := Vector2(me.global_position.x, me.global_position.z)
	var houses: Array = []
	var bi := -1
	for b: Dictionary in city.data["buildings"]:
		bi += 1
		if b["kind"] != "house":
			continue
		var poly := CityMap._poly(b["poly"])
		var c := Vector2.ZERO
		for v in poly:
			c += v
		c /= poly.size()
		if absf(city._area(poly)) > 60.0:
			houses.append([c.distance_to(start), c, bi])
	houses.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var space := me.get_world_3d().direct_space_state
	for k in mini(6, houses.size()):
		var c: Vector2 = houses[k][1]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, 80.0, c.y), Vector3(c.x, -1.0, c.y)))
		if hit.is_empty():
			continue
		me.global_position = (hit["position"] as Vector3) + Vector3.UP * 0.1
		for d in 4:
			yaw[0] = d * PI * 0.5
			await _shot("roof_%d_%d" % [k, d])
		# Looking down at the roof underfoot (the owner, Nov 1: "it is empty under me").
		_pitch[0] = -1.2
		await _shot("roof_%d_down" % k)
		_pitch[0] = 0.0
		var stood := me.global_position.y
		# Off the edge: running at the nearest wall and jumping (the owner: "I cannot jump off").
		var poly := CityMap._poly(city.data["buildings"][houses[k][2]]["poly"])
		var best := Vector2.INF
		for i in poly.size():
			var mid := (poly[i] + poly[(i + 1) % poly.size()]) * 0.5
			if best == Vector2.INF or mid.distance_to(c) < best.distance_to(c):
				best = mid
		var to := best - c
		yaw[0] = atan2(-to.x, -to.y)
		_run_jump[0] = true
		for i in 150:
			await get_tree().physics_frame
		_run_jump[0] = false
		print("HOUSE roof %d at %s; floor seen below: %s; ran and jumped at the edge for 2.5 s: from y %.1f to %.1f (%s)" % [k, me.global_position, _floor_under(me, stood), stood, me.global_position.y, "off the roof" if me.global_position.y < stood - 2.0 else "still on it"])


## --wow-house-kind=<kind>: every building of that kind (a fort, a mosque) from 7 m out in front of
## each wall, looking at it, and from 25 m out (house_<kind>_<n>_<wall>[_far].png).
func _of_kind(me: NetPlayer, city: CityMap, yaw: Array, kind: String) -> void:
	var n := 0
	var bi := -1
	for b: Dictionary in city.data["buildings"]:
		bi += 1
		# ("#151": the building with that index in the map's data.)
		if (kind.begins_with("#") and bi != int(kind.substr(1))) or (not kind.begins_with("#") and b["kind"] != kind):
			continue
		var poly := CityMap._poly(b["poly"])
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		for i in poly.size():
			var a := poly[i]
			var c := poly[(i + 1) % poly.size()]
			var mid := (a + c) * 0.5
			var dir := (c - a).normalized()
			var out := Vector2(dir.y, -dir.x)
			for far: float in [7.0, 25.0]:
				var at := mid + out * far
				me.global_position = Vector3(at.x, 0.3, at.y)
				var to := mid - at
				yaw[0] = atan2(-to.x, -to.y)
				await _shot("%s_%d_%d%s" % [kind.replace("#", "n"), n, i, "_far" if far > 10.0 else ""])
		print("HOUSE %s %d: %d walls" % [kind, n, poly.size()])
		n += 1


## --wow-house-faces=<kind>: for each building of that kind, each wall: the drawn triangles lying
## on it (within 0.3 m, between 1 m up and 1 m under its top), and how many face out and in.
func _faces_of(city: CityMap, kind: String) -> void:
	var tris: Array = []
	for mi: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.visible:
			continue
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			var order: PackedInt32Array = idx if idx != null else PackedInt32Array(range(v.size()))
			var xf := mi.global_transform
			var mat := mi.get_active_material(si)
			var what := mat.get_class()
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
				var code := (mat as ShaderMaterial).shader.code
				what = "%s %s" % [(mat as ShaderMaterial).shader.resource_path.get_file(), code.substr(code.find("render_mode"), 60).replace("\n", " ")]
			elif mat is BaseMaterial3D:
				what += " cull %d" % (mat as BaseMaterial3D).cull_mode
			var label := "%s[%d] %s xf.det %.2f" % [mi.name, si, what, xf.basis.determinant()]
			for t in range(0, order.size() - 2, 3):
				tris.append([xf * v[order[t]], xf * v[order[t + 1]], xf * v[order[t + 2]], label])
	var n := 0
	for b: Dictionary in city.data["buildings"]:
		if b["kind"] != kind:
			continue
		var poly := CityMap._poly(b["poly"])
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var h: float = b["height"]
		var cen := Vector2.ZERO
		for q in poly:
			cen += q
		cen /= poly.size()
		# The roof over the middle: its triangles' facing (front = up when seen from above).
		var up := 0
		var down := 0
		for tr: Array in tris:
			var m: Vector3 = (tr[0] + tr[1] + tr[2]) / 3.0
			if not Geometry2D.is_point_in_polygon(Vector2(m.x, m.z), poly) or absf(m.y - h) > 1.0 or absf((tr[0] as Vector3).y - (tr[1] as Vector3).y) > 0.01 or absf((tr[0] as Vector3).y - (tr[2] as Vector3).y) > 0.01:
				continue
			var rn: Vector3 = -((tr[1] as Vector3) - (tr[0] as Vector3)).cross((tr[2] as Vector3) - (tr[0] as Vector3))
			if rn.y > 0.0:
				up += 1
			else:
				down += 1
		print("FACES %s %d: height %.1f, flat triangles inside the outline near the top: %d facing up, %d facing down" % [kind, n, h, up, down])
		for i in poly.size():
			var a := poly[i]
			var c := poly[(i + 1) % poly.size()]
			var dir := (c - a).normalized()
			var out := Vector2(dir.y, -dir.x)
			# (Pointing away from the middle: out of the building.)
			if out.dot((a + c) * 0.5 - cen) < 0.0:
				out = -out
			var on := 0
			var facing_out := 0
			var names := {}
			for tr: Array in tris:
				var m: Vector3 = (tr[0] + tr[1] + tr[2]) / 3.0
				var q := Vector2(m.x, m.z)
				var along := (q - a).dot(dir)
				if absf((q - a).dot(out)) > 0.3 or along < 0.0 or along > a.distance_to(c) or m.y < 1.0 or m.y > h - 1.0:
					continue
				# Godot's front faces wind clockwise seen from the front: the cross product points away.
				var nrm: Vector3 = -((tr[1] as Vector3) - (tr[0] as Vector3)).cross((tr[2] as Vector3) - (tr[0] as Vector3))
				# Only the big ones (the wall itself, not its windows' surrounds).
				if absf(nrm.y) > 0.5 * nrm.length() or nrm.length() * 0.5 < 4.0:
					continue
				on += 1
				if Vector2(nrm.x, nrm.z).dot(out) > 0.0:
					facing_out += 1
				names[tr[3]] = true
			print("FACES %s %d wall %d: %d triangles on it, %d facing out (%s)" % [kind, n, i, on, facing_out, ", ".join(names.keys().slice(0, 3))])
		n += 1
		if n >= 3:
			break


## With --wow-house-faces: the first building of that kind (under 20 m tall) from 25 m out in front of its first wall, as it is,
## then with each mesh that has a face on that wall hidden in turn (house_toggle_<k>.png).
func _toggle_shots(me: NetPlayer, city: CityMap, yaw: Array, kind: String) -> void:
	for b: Dictionary in city.data["buildings"]:
		if b["kind"] != kind or float(b["height"]) > 20.0:
			continue
		var poly := CityMap._poly(b["poly"])
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var a := poly[0]
		var c := poly[1]
		var mid := (a + c) * 0.5
		var dir := (c - a).normalized()
		var out := Vector2(dir.y, -dir.x)
		var at := mid + out * 25.0
		me.global_position = Vector3(at.x, 0.3, at.y)
		var to := mid - at
		yaw[0] = atan2(-to.x, -to.y)
		await _shot("toggle_all")
		var k := 0
		for mi: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or not mi.visible:
				continue
			var box := mi.global_transform * mi.get_aabb()
			if not box.has_point(Vector3(mid.x, 2.0, mid.y)):
				continue
			mi.visible = false
			await _shot("toggle_%d" % k)
			print("TOGGLE %d: hid %s (%d surfaces, %s)" % [k, mi.name, mi.mesh.get_surface_count(), box])
			mi.visible = true
			k += 1
		return


## Whether a ray down from the eyes meets something drawn and solid right under the feet.
func _floor_under(me: NetPlayer, y: float) -> String:
	var q := PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP, me.global_position + Vector3.DOWN * 3.0)
	q.exclude = [me.get_rid()]
	var hit := me.get_world_3d().direct_space_state.intersect_ray(q)
	return "solid at y %.1f" % (hit["position"] as Vector3).y if not hit.is_empty() else "nothing solid"
