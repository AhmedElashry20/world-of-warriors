extends Node
## Views of a city district for screenshots:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-map=riyadh --wow-city-shots=<dir>
## city_air (the whole district from above, at an angle), city_top (straight down), then from the
## street: the player stands at the street point nearest each named landmark (gates, mosques,
## forts, named buildings; up to six) and looks at it. With --wow-city-canopy, the canopies only.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("city-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	get_window().always_on_top = true
	DisplayServer.window_move_to_foreground()
	var city := r.map as CityMap
	if city == null:
		print("CITY SHOTS: not a city map")
		get_tree().quit()
		return
	# Until the facades are drawn and the player is in (with more models now, both came after the
	# first shots: the player's camera, made current when it came, took the view back).
	var waited := 0.0
	while (city.facades_pending or r.get("local_player") == null) and waited < 90.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	# (Arriving as a player does: the way the game turned the view on spawning, Range.open_facing.)
	var bot := {"yaw": float(r.get("_look_yaw")), "pitch": 0.0}
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = bot["yaw"]
		f.pitch = bot["pitch"]
		return f
	await _wait(2.5)
	# Arriving: the district's name over the view; then the pause panel with the map credits.
	await _shot("arrival")
	var hud: Node = r.get("_hud")
	if hud:
		hud._set_paused(true)
		await _wait(0.4)
		await _shot("pause_credits")
		hud._set_paused(false)
	# The lobby's card (--wow-city-preview): the arrival view again, with no HUD, no touch buttons
	# and no weapon in the hands (a held camera hides the viewmodel), then out.
	if GameState.cli.has("city-preview"):
		var me := r.local_player as NetPlayer
		me.camera_held = true
		for layer in r.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = false
		if hud:
			hud.visible = false
		await _wait(0.6)
		await _shot("preview")
		get_tree().quit()
		return
	# The loading screen's picture (--wow-city-loading): no HUD, a camera 12 to 20 m up at street
	# points near the district's landmarks, looking at them over the roofs, with the world's own air
	# (loading_0.png ... loading_3.png; the best one is kept as assets/ui/art/map_<city>.jpg).
	if GameState.cli.has("city-loading"):
		for layer in r.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = false
		if hud:
			hud.visible = false
		var lc := Camera3D.new()
		lc.far = 3000.0
		lc.near = 0.2
		lc.fov = 62.0
		add_child(lc)
		lc.current = true
		var targets: Array[Vector2] = []
		for b: Dictionary in city.data["buildings"]:
			var kind := String(b["kind"])
			if kind in ["fort", "mosque"] or String(b.get("name", "")) != "":
				targets.append(CityMap._centroid(CityMap._poly(b["poly"])))
		for g: Dictionary in city.data["gates"]:
			targets.append(Vector2(g["at"][0], g["at"][1]))
		if targets.is_empty():
			targets.append(Vector2.ZERO)
		var made := 0
		for k in targets.size():
			if made >= 4:
				break
			var at: Vector2 = targets[(k * 7) % targets.size()]
			var from := Vector3.INF
			for w in city.waypoints:
				var d := Vector2(w.x, w.z).distance_to(at)
				if d > 45.0 and d < 110.0 and (from == Vector3.INF or absf(d - 70.0) < absf(Vector2(from.x, from.z).distance_to(at) - 70.0)):
					from = w
			if from == Vector3.INF:
				continue
			lc.global_position = from + Vector3(0, 12.0 + 3.0 * (made % 3), 0)
			lc.look_at(Vector3(at.x, 7.0, at.y))
			await _wait(1.2)
			await _shot("loading_%d" % made)
			made += 1
		print("CITY SHOTS: %d loading views" % made)
		get_tree().quit()
		return
	await _wait(0.5)
	var size: Array = city.data["size"]
	var half := Vector2(size[0], size[1]) * 0.5
	# From the air: a camera of our own, then back to the player's.
	var cam := Camera3D.new()
	cam.far = 4000.0
	# High up: a near plane at 3 cm would leave no depth precision for the streets 400 m away.
	cam.near = 2.0
	cam.fov = 60.0
	# Without the desert haze: from 400 m up it would wash the whole district out.
	var world_env := get_viewport().world_3d.environment
	if world_env == null:
		var we := r.find_children("*", "WorldEnvironment", true, false)
		world_env = (we[0] as WorldEnvironment).environment if not we.is_empty() else null
	if world_env:
		var clear := world_env.duplicate() as Environment
		clear.fog_enabled = false
		clear.volumetric_fog_enabled = false
		cam.environment = clear
	add_child(cam)
	# --wow-city-canopy: only the canopies ("roof" buildings: a covered souq, a shade), each from
	# 14 m off at eye height (canopy_0.png ...), then quit.
	# --wow-city-signs: the shop signs, three of them from across the street (sign_0.png ...).
	if GameState.cli.has("city-signs"):
		cam.near = 0.05
		cam.environment = null
		var spots: Array = city.sign_spots
		for k in mini(3, spots.size()):
			var sp: Array = spots[(k * spots.size()) / 3]
			var at: Vector3 = sp[0]
			var out: Vector2 = sp[1]
			cam.global_position = Vector3(at.x + out.x * 4.5, 1.7, at.z + out.y * 4.5) + Vector3(out.y, 0, -out.x) * 1.5
			cam.current = true
			cam.look_at(at - Vector3(0, 0.6, 0))
			await _wait(0.8)
			await _shot("sign_%d" % k)
		print("CITY SHOTS: %d shop signs" % spots.size())
		get_tree().quit()
		return
	if GameState.cli.has("city-canopy"):
		cam.near = 0.05
		cam.environment = null
		var n := 0
		for b: Dictionary in city.data["buildings"]:
			if String(b["kind"]) != "roof":
				continue
			var cc := CityMap._centroid(city._poly(b["poly"]))
			cam.global_position = Vector3(cc.x - 10.0, 1.7, cc.y + 10.0)
			cam.current = true
			cam.look_at(Vector3(cc.x, 2.5, cc.y))
			await _wait(0.8)
			await _shot("canopy_%d" % n)
			n += 1
		print("CITY SHOTS: %d canopies" % n)
		get_tree().quit()
		return
	cam.global_position = Vector3(-half.x * 0.9, maxf(half.x, half.y) * 0.75, half.y * 0.9)
	cam.look_at(Vector3(0, 0, 0))
	cam.current = true
	await _wait(1.0)
	await _shot("city_air")
	cam.global_position = Vector3(0, maxf(half.x, half.y) * 1.9, 0.01)
	cam.look_at(Vector3.ZERO, Vector3.FORWARD)
	await _wait(0.6)
	await _shot("city_top")
	# Each walled fort (Al Masmak): from above at an angle, and from in front of its gate (west).
	cam.near = 0.1
	# With the world's own air (haze and all), as a player would see it.
	cam.environment = null
	for k in city.walled_forts.size():
		var fc := CityMap._centroid(city.walled_forts[k])
		cam.global_position = Vector3(fc.x - 55.0, 38.0, fc.y + 55.0)
		cam.look_at(Vector3(fc.x, 4.0, fc.y))
		await _wait(0.6)
		await _shot("fort_%d_air" % k)
		var gm: Vector2 = city.fort_gates[k][0] if k < city.fort_gates.size() else fc + Vector2(-30, 0)
		var go: Vector2 = city.fort_gates[k][1] if k < city.fort_gates.size() else Vector2(-1, 0)
		var gp := gm + go * 18.0 + go.orthogonal() * 4.0
		cam.global_position = Vector3(gp.x, 1.7, gp.y)
		cam.look_at(Vector3(gm.x, 3.5, gm.y))
		await _wait(0.6)
		await _shot("fort_%d_gate" % k)
		# The player in the courtyard too, so the minimap shows the fort round them.
		(r.local_player as NetPlayer).global_position = Vector3(fc.x, 0.1, fc.y)
		cam.global_position = Vector3(fc.x, 2.0, fc.y)
		cam.look_at(Vector3(fc.x - 30.0, 3.0, fc.y))
		await _wait(0.6)
		await _shot("fort_%d_courtyard" % k)
	# Each great mosque (the Umayyad Mosque): from above at an angle, and from the street.
	for k in city.great_mosques.size():
		var mc := CityMap._centroid(city.great_mosques[k])
		cam.global_position = Vector3(mc.x - 110.0, 70.0, mc.y + 110.0)
		cam.look_at(Vector3(mc.x, 10.0, mc.y))
		await _wait(0.6)
		await _shot("mosque_%d_air" % k)
		cam.global_position = Vector3(mc.x + 40.0, 55.0, mc.y - 110.0)
		cam.look_at(Vector3(mc.x, 10.0, mc.y))
		await _wait(0.6)
		await _shot("mosque_%d_north" % k)
	cam.queue_free()
	(r.local_player as NetPlayer).camera.current = true
	var marks: Array = []
	# Forts first (the landmarks people know), then gates, then other named buildings.
	for b: Dictionary in city.data["buildings"]:
		if String(b["kind"]) == "fort":
			marks.append([String(b.get("name", "fort")), CityMap._centroid(CityMap._poly(b["poly"]))])
	for g: Dictionary in city.data["gates"]:
		marks.append([g.get("name", ""), Vector2(g["at"][0], g["at"][1])])
	for b: Dictionary in city.data["buildings"]:
		if (String(b.get("name", "")) != "" or String(b["kind"]) == "mosque") and String(b["kind"]) != "fort":
			marks.append([String(b.get("name", b["kind"])), CityMap._centroid(CityMap._poly(b["poly"]))])
	var n := 0
	for m: Array in marks:
		if n >= 6:
			break
		var at: Vector2 = m[1]
		var best := Vector3.INF
		for w in city.waypoints:
			var d := Vector2(w.x, w.z).distance_to(at)
			if d > 14.0 and d < 70.0 and (best == Vector3.INF or d < Vector2(best.x, best.z).distance_to(at)):
				best = w
		if best == Vector3.INF:
			continue
		var p: NetPlayer = r.local_player
		p.global_position = best + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
		var look := Vector3(at.x, 6.0, at.y) - (best + Vector3(0, 1.62, 0))
		bot["yaw"] = atan2(-look.x, -look.z)
		bot["pitch"] = clampf(asin(look.normalized().y), -0.3, 0.6)
		await _wait(1.2)
		var label := String(m[0]).to_lower().replace(" ", "_").replace("'", "")
		await _shot("street_%d_%s" % [n, label.left(30)])
		n += 1
	# The densest fabric: the street point with the most buildings within 25 m, looking along
	# the street to the next point, then back the other way.
	var centres: Array[Vector2] = []
	for b: Dictionary in city.data["buildings"]:
		centres.append(CityMap._centroid(CityMap._poly(b["poly"])))
	var best_i := 0
	var best_n := -1
	for i in city.waypoints.size():
		var w := Vector2(city.waypoints[i].x, city.waypoints[i].z)
		var count := 0
		for c in centres:
			if c.distance_squared_to(w) < 625.0:
				count += 1
		if count > best_n:
			best_n = count
			best_i = i
	var here: Vector3 = city.waypoints[best_i]
	var next: Vector3 = city.waypoints[best_i + 1] if best_i + 1 < city.waypoints.size() else city.waypoints[best_i - 1]
	var p2: NetPlayer = r.local_player
	p2.global_position = here + Vector3(0, 0.05, 0)
	p2.velocity = Vector3.ZERO
	for k in 2:
		var d := (next - here) * (1.0 if k == 0 else -1.0)
		bot["yaw"] = atan2(-d.x, -d.z)
		bot["pitch"] = 0.05
		await _wait(1.2)
		await _shot("street_dense_%d" % k)
	print("CITY SHOTS densest street point: %d buildings within 25 m" % best_n)
	# The projecting bays (Damascus, Baghdad): the two nearest with clear ground across from them,
	# looked at from 4.5 m out, a little up.
	var bay_list: Array = city.get("bays") if city.get("bays") != null else []
	var bay_order := range(bay_list.size())
	bay_order.sort_custom(func(x: int, y: int) -> bool: return (bay_list[x][0] as Vector2).distance_squared_to(Vector2(here.x, here.z)) < (bay_list[y][0] as Vector2).distance_squared_to(Vector2(here.x, here.z)))
	var bay_n := 0
	for bi: int in bay_order:
		if bay_n >= 2:
			break
		var b_at: Vector2 = bay_list[bi][0]
		var b_out: Vector2 = bay_list[bi][1]
		var b_stand := b_at + b_out * 4.5
		var b_clear := true
		for step in 9:
			if city._in_building(b_at + b_out * (0.6 + 0.5 * step)):
				b_clear = false
		if not b_clear:
			continue
		p2.global_position = Vector3(b_stand.x, 0.05, b_stand.y)
		p2.velocity = Vector3.ZERO
		bot["yaw"] = atan2(b_out.x, b_out.y)
		bot["pitch"] = 0.5
		await _wait(1.2)
		await _shot("bay_%d" % bay_n)
		bay_n += 1
	print("CITY SHOTS bays pictured: %d of %d" % [bay_n, bay_list.size()])
	# The arches across the lanes (Maghrebi towns): the three nearest that can be stood before,
	# from 5 m down the lane.
	var arches: Array = city.get("alley_arches") if city.get("alley_arches") != null else []
	var order := range(arches.size())
	order.sort_custom(func(x: int, y: int) -> bool: return (arches[x] as Vector2).distance_squared_to(Vector2(here.x, here.z)) < (arches[y] as Vector2).distance_squared_to(Vector2(here.x, here.z)))
	var arch_n := 0
	for ai: int in order:
		if arch_n >= 3:
			break
		var am: Vector2 = arches[ai]
		var ad: Vector2 = city.alley_arch_dirs[ai]
		var stand := Vector2.INF
		for sgn: float in [1.0, -1.0]:
			var clear := true
			for step in 11:
				if city._in_building(am + ad * sgn * 0.5 * step):
					clear = false
			if clear:
				stand = am + ad * sgn * 5.0
				break
		if stand == Vector2.INF:
			continue
		p2.global_position = Vector3(stand.x, 0.05, stand.y)
		p2.velocity = Vector3.ZERO
		var look := am - stand
		bot["yaw"] = atan2(-look.x, -look.y)
		bot["pitch"] = 0.22
		await _wait(1.2)
		await _shot("arch_%d" % arch_n)
		# The roofs' line against the sky from the same spot: across the lane and up.
		bot["yaw"] = atan2(-look.x, -look.y) + 0.9
		bot["pitch"] = 0.75
		await _wait(0.8)
		await _shot("roofline_%d" % arch_n)
		arch_n += 1
	print("CITY SHOTS arches pictured: %d of %d" % [arch_n, arches.size()])
	# The people in the streets: stand 6 m from two of them (along the street) and look.
	var folk: Node = r.get("townsfolk")
	if folk:
		var shot_people := 0
		for m: Node3D in folk._models:
			if shot_people >= 2:
				break
			var at3 := m.global_position
			var stand := Vector3.INF
			for w in city.waypoints:
				var d := Vector2(w.x - at3.x, w.z - at3.z).length()
				if d > 4.0 and d < 9.0:
					stand = w
					break
			if stand == Vector3.INF:
				continue
			var pl: NetPlayer = r.local_player
			pl.global_position = stand + Vector3(0, 0.05, 0)
			pl.velocity = Vector3.ZERO
			var lk := (m.global_position + Vector3(0, 1.0, 0)) - (stand + Vector3(0, 1.62, 0))
			bot["yaw"] = atan2(-lk.x, -lk.z)
			bot["pitch"] = asin(lk.normalized().y)
			await _wait(0.6)
			# They keep walking: look again at where they are now.
			lk = (m.global_position + Vector3(0, 1.0, 0)) - (stand + Vector3(0, 1.62, 0))
			bot["yaw"] = atan2(-lk.x, -lk.z)
			await _wait(0.3)
			await _shot("people_%d" % shot_people)
			shot_people += 1
		print("CITY SHOTS people: %d in the streets, %d shot" % [folk._models.size(), shot_people])
	# An open house: from 2.8 m out towards its doorway (the street in front is clear for 3 m), then
	# from inside looking out through it.
	if not city.entered.is_empty():
		var hp: PackedVector2Array = city.entered[0]
		var di: int = city.entered_doors[0]
		var dmid := (hp[di] + hp[(di + 1) % hp.size()]) * 0.5
		var ddir := (hp[(di + 1) % hp.size()] - hp[di]).normalized()
		var dout := Vector2(ddir.y, -ddir.x)
		var pl3: NetPlayer = r.local_player
		for k in 2:
			var stand3 := dmid + dout * (2.8 if k == 0 else -2.2) + ddir * (1.0 if k == 0 else 0.0)
			pl3.global_position = Vector3(stand3.x, 0.1, stand3.y)
			pl3.velocity = Vector3.ZERO
			var look3 := dmid - stand3 if k == 0 else dout
			bot["yaw"] = atan2(-look3.x, -look3.y)
			bot["pitch"] = 0.0
			await _wait(1.0)
			await _shot("house_%s" % ["door", "inside"][k])
	var amb_nodes := r.find_children("*", "Ambience", false, false)
	if not amb_nodes.is_empty():
		var amb: Ambience = amb_nodes[0]
		print("CITY SHOTS ambience: %d crowds playing %d, traffic %s at %.0f dB, place %s" % [amb._crowds.size(), amb._crowds.filter(func(c: AudioStreamPlayer3D) -> bool: return c.playing).size(), amb._traffic != null and amb._traffic.playing, amb._traffic.volume_db if amb._traffic else -80.0, amb.place])
	# The mosque nearest the fight, from a street point 25-70 m off, looking up at it.
	var mosque := Vector2.INF
	for b: Dictionary in city.data["buildings"]:
		if String(b["kind"]) == "mosque":
			var mc := CityMap._centroid(CityMap._poly(b["poly"]))
			if mosque == Vector2.INF or mc.distance_to(city.play_centre()) < mosque.distance_to(city.play_centre()):
				mosque = mc
	if mosque != Vector2.INF:
		var standm := Vector3.INF
		for w in city.waypoints:
			var dm := Vector2(w.x, w.z).distance_to(mosque)
			if dm > 25.0 and dm < 70.0:
				standm = w
				break
		if standm != Vector3.INF:
			var plm: NetPlayer = r.local_player
			plm.global_position = standm + Vector3(0, 0.05, 0)
			plm.velocity = Vector3.ZERO
			var lm := Vector3(mosque.x, 12.0, mosque.y) - (standm + Vector3(0, 1.62, 0))
			bot["yaw"] = atan2(-lm.x, -lm.z)
			bot["pitch"] = clampf(asin(lm.normalized().y), -0.2, 0.5)
			await _wait(1.0)
			await _shot("mosque")
	# A stair inside an open house: from the room looking at it, then from the floor above
	# looking back down the opening.
	if not city.stairs.is_empty():
		var s0: Dictionary = city.stairs[0]
		var sdir: Vector2 = s0["dir"]
		var sin_: Vector2 = s0["in"]
		var sstart: Vector2 = s0["start"]
		var run: float = s0["run"]
		var pls: NetPlayer = r.local_player
		var views := [[sstart + sin_ * 2.6 + sdir * run * 0.5, -sin_ + sdir * 0.3, 0.05, 0.15],
			[sstart + sin_ * 1.6 + sdir * (run + 1.2), -sdir + sin_ * -0.2, float(s0["top"]) + 0.05, -0.45]]
		for k in 2:
			var vw: Array = views[k]
			var at3: Vector2 = vw[0]
			var look3: Vector2 = vw[1]
			pls.global_position = Vector3(at3.x, vw[2], at3.y)
			pls.velocity = Vector3.ZERO
			bot["yaw"] = atan2(-look3.x, -look3.y)
			bot["pitch"] = vw[3]
			await _wait(1.0)
			await _shot("stair_%s" % ["room", "upstairs"][k])
	# Out of an upstairs window: 1.6 m in from it on the upper floor, looking out.
	var window_done := false
	for s1: Dictionary in city.stairs:
		if window_done:
			break
		var hp2: PackedVector2Array = s1["poly"]
		for wi in hp2.size():
			if window_done or wi == CityMap._longest_edge(hp2):
				continue
			var wins := city._upper_windows(hp2, wi, float(s1["h"]), int(s1["levels"]))
			if wins.is_empty():
				continue
			var wa := hp2[wi]
			var wd := (hp2[(wi + 1) % hp2.size()] - wa).normalized()
			var wout := Vector2(wd.y, -wd.x)
			var wc := wa + wd * float(wins[0][0])
			var standw := wc - wout * 1.6
			var plw: NetPlayer = r.local_player
			plw.global_position = Vector3(standw.x, float(s1["top"]) + 0.05, standw.y)
			plw.velocity = Vector3.ZERO
			bot["yaw"] = atan2(-wout.x, -wout.y)
			bot["pitch"] = -0.08
			await _wait(1.0)
			await _shot("window_out")
			window_done = true
	print("CITY SHOTS props: %s, barriers %d, shop signs %d" % [city.props, city.barriers, city.signs_hung])
	# The edge of the fight: 8 m inside from a barrier row, looking at it.
	if not city.barrier_spots.is_empty():
		var bs: Array = city.barrier_spots[0]
		var at2: Vector2 = bs[0]
		var into: Vector2 = (city.play_centre() - at2).normalized()
		var along2: Vector2 = bs[1]
		# Step back along the street towards the middle of the fight.
		var back := along2 if along2.dot(into) > 0.0 else -along2
		var stand2 := at2 + back * 8.0
		var pl2: NetPlayer = r.local_player
		pl2.global_position = Vector3(stand2.x, 0.1, stand2.y)
		pl2.velocity = Vector3.ZERO
		var look2 := at2 - stand2
		bot["yaw"] = atan2(-look2.x, -look2.y)
		bot["pitch"] = -0.12
		await _wait(1.0)
		await _shot("edge")
	print("CITY SHOTS DONE %s: %d buildings, %d landmarks shot" % [city.title(false), city.data["buildings"].size(), n])
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(shot_name: String) -> void:
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_dir.path_join(shot_name + ".png"))
	# A picture for the lobby's city card only (--wow-city-preview): the first street view, then out.
	if GameState.cli.has("city-preview") and shot_name.begins_with("street_0"):
		get_tree().quit()
