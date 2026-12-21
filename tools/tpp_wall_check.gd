extends SceneTree
## Where the third-person camera lands beside a city's walls: a player standing on the street
## against a house (0.45 m out from its walls, the edges' middles and quarters), turned eight ways
## and looking level or a little down; the camera placed as NetPlayer._place_tpp_camera places it
## (NetPlayer.tpp_reach; WOW_TPP_OLD=1: its rays alone, as before Dec 13). Counts the views whose camera stands inside a house's
## footprint while the player is outside it (the owner's phone, Dec 13: "you see the houses from
## inside").
##   WOW_CITY=riyadh godot --headless --path . -s res://tools/tpp_wall_check.gd
## Prints one TPP line per city; exits 1 when any camera stood in a house.

const WALL_OUT := 0.45
var MOST := int(OS.get_environment("WOW_TPP_MOST")) if OS.get_environment("WOW_TPP_MOST") != "" else 120

var _bad_total := 0
## (WOW_TPP_NEAR_R: the radius of the camera's near-plane check, m.)
var NEAR_R := float(OS.get_environment("WOW_TPP_NEAR_R")) if OS.get_environment("WOW_TPP_NEAR_R") != "" else 0.2


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city_script: GDScript = load("res://scenes/maps/city_map.gd")
	var np: GDScript = load("res://scenes/range/net_player.gd")
	var only := OS.get_environment("WOW_CITY")
	for name: String in city_script.CITIES:
		if only != "" and name != only:
			continue
		if (city_script.load_data(name) as Dictionary).is_empty():
			continue
		var c: Node3D = city_script.new()
		root.add_child(c)
		c.build(name, true)
		await physics_frame
		await physics_frame
		var space := c.get_world_3d().direct_space_state
		var views := 0
		var bad := 0
		var head := 0
		var first := 0
		var shown := 0
		var tried := 0
		var fp_views := 0
		var fp_bad := 0
		var near_hit := 0
		var near_open_hit := 0
		var open_views := 0
		var cut_new := 0
		var cut_old := 0
		for b: Dictionary in c.data["buildings"]:
			if tried >= MOST:
				break
			var poly: PackedVector2Array = city_script._poly(b["poly"])
			if poly.size() < 4 or String(b["kind"]) == "roof":
				continue
			var mid: Vector2 = city_script._centroid(poly)
			if mid.distance_to(c._play_centre) > c.area_half:
				continue
			tried += 1
			for i in poly.size():
				var a := poly[i]
				var e := poly[(i + 1) % poly.size()]
				if a.distance_to(e) < 3.0:
					continue
				var along := (e - a).normalized()
				var out := Vector2(along.y, -along.x)
				if Geometry2D.is_point_in_polygon(a.lerp(e, 0.5) + out * 0.2, poly):
					out = -out
				for t: float in [0.25, 0.5, 0.75]:
					# First person against the wall (the body touching it): lying face to it (the
					# eye PRONE_EYE_AHEAD in front) and standing leaning into it (LEAN_OFFSET aside).
					var touch: Vector2 = a.lerp(e, t) + out * (np.RADIUS + 0.02)
					if not c._in_building(touch):
						var into := Vector3(-out.x, 0.0, -out.y)
						for fp: Array in [[np.EYE_PRONE, into * np.PRONE_EYE_AHEAD], [np.EYE_STAND, into * FpsMovement.LEAN_OFFSET]]:
							var centre := Vector3(touch.x, float(fp[0]), touch.y)
							var none2: Array[RID] = []
							var off: Vector3 = fp[1] if OS.get_environment("WOW_TPP_OLD") != "" else np.eye_out(space, centre, fp[1], none2, c._in_building)
							var at := centre + off
							fp_views += 1
							if c._in_building(Vector2(at.x, at.z)):
								fp_bad += 1
					var feet2 := a.lerp(e, t) + out * WALL_OUT
					if c._in_building(feet2):
						continue
					var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(feet2.x, 3.0, feet2.y), Vector3(feet2.x, -3.0, feet2.y), 1))
					var fy: float = (ground["position"] as Vector3).y if not ground.is_empty() else 0.0
					var eye := Vector3(feet2.x, fy + np.EYE_STAND, feet2.y)
					# Nothing over the eye (not under an arcade or in a doorway's depth).
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + Vector3.UP * 2.5, 1)).is_empty():
						continue
					for k in 8:
						for pitch: float in [0.0, -0.3]:
							var yaw := k * TAU / 8.0
							var swing := Basis.from_euler(Vector3(minf(pitch, np.TPP_UP_SWING), yaw, 0.0))
							var want: Vector3 = swing * np.TPP_OFFSET + Vector3.UP * np.tpp_lift(0.0)
							var reach := want.length()
							var dir := want / reach
							var none: Array[RID] = []
							var got: float = np.clear_reach(space, eye, dir, reach, none) if OS.get_environment("WOW_TPP_OLD") != "" else np.tpp_reach(space, eye, dir, reach, none, c._in_building)
							var cam := eye + dir * got
							var side_w: Vector3 = swing * Vector3(np.TPP_OFFSET.x, np.TPP_OFFSET.y, 0.0) + Vector3.UP * np.tpp_lift(0.0)
							var back_w: Vector3 = swing * Vector3(0.0, 0.0, np.TPP_OFFSET.z)
							if OS.get_environment("WOW_TPP_OLD") == "":
								var side: Vector3 = swing * Vector3(np.TPP_OFFSET.x, np.TPP_OFFSET.y, 0.0) + Vector3.UP * np.tpp_lift(0.0)
								var back: Vector3 = swing * Vector3(0.0, 0.0, np.TPP_OFFSET.z)
								cam = eye + np.tpp_place(space, eye, side, back, none, c._in_building)
							# The head in the middle of the screen, near: the camera close behind it and
							# little to one side of the line of sight (the tester's "helmet fills the
							# screen", Dec 19). Not counted where the first-person view takes over.
							var fwd := swing * Vector3.FORWARD
							var v := eye - cam
							var lateral := (v - fwd * v.dot(fwd)).length()
							if (OS.get_environment("WOW_TPP_OLD") == "" and np.tpp_too_close(cam - eye, fwd, false)) \
									or (OS.get_environment("WOW_TPP_OLD") != "" and (cam - eye).length() < 0.6):
								first += 1
								if first <= 6 and OS.get_environment("WOW_TPP_SHOW") != "":
									print("FIRST yaw %d pitch %.1f moved %s fwd %s" % [k * 45, pitch, str(cam - eye), str(fwd)])
							elif v.length() >= 0.6 and v.length() < 1.6 and lateral < 0.3:
								head += 1
							views += 1
							# Anything within the near plane's reach of the camera (its corners, for a
							# near clip of NEAR_R / 1.6 m at the third-person field of view): a wall cut open.
							if not np.tpp_too_close(cam - eye, fwd, false):
								var sq := PhysicsShapeQueryParameters3D.new()
								var ball := SphereShape3D.new()
								ball.radius = NEAR_R
								sq.shape = ball
								sq.transform = Transform3D(Basis(), cam)
								sq.collision_mask = 1
								var full := OS.get_environment("WOW_TPP_OLD") == "" and (cam - eye).length() >= (side_w + back_w).length() - 0.05
								if not space.intersect_shape(sq, 1).is_empty():
									near_hit += 1
									if full:
										near_open_hit += 1
								if full:
									open_views += 1
									# The near plane's own box (third-person field of view, kept by width, 16:9):
									# what a near clip of TPP_NEAR would actually cut, and of the eye's NEAR.
									for k_near: int in 2:
										var n: float = np.TPP_NEAR if k_near == 0 else np.NEAR
										var bq := PhysicsShapeQueryParameters3D.new()
										var bx := BoxShape3D.new()
										var hw := n * tan(deg_to_rad(90.0 * np.TPP_FOV) * 0.5)
										bx.size = Vector3(hw * 2.0, hw * 2.0 * 9.0 / 16.0, n)
										bq.shape = bx
										bq.transform = Transform3D(swing, cam + fwd * n * 0.5)
										bq.collision_mask = 1
										if not space.intersect_shape(bq, 1).is_empty():
											if k_near == 0:
												cut_new += 1
											else:
												cut_old += 1
							if c._in_building(Vector2(cam.x, cam.z)) and cam.y < 12.0:
								bad += 1
								if shown < 4:
									shown += 1
									print("TPP %s: camera in a house at (%.1f, %.1f, %.1f), feet (%.1f, %.1f), yaw %d, pitch %.1f, %.2f of %.2f m out" % [name, cam.x, cam.y, cam.z, feet2.x, feet2.y, k * 45, pitch, got, reach])
		print("TPP %s: %d of %d third-person views had the camera inside a house (%d buildings), %d had the head filling the middle, %d went to first person" % [name, bad, views, tried, head, first])
		print("NEAR %s: %d of %d third-person views had something within %.2f m of the camera; of the %d not pulled in, %d" % [name, near_hit, views, NEAR_R, open_views, near_open_hit])
		print("CUT %s: of %d clear views, the near plane's box met a wall in %d at TPP_NEAR, %d at NEAR" % [name, open_views, cut_new, cut_old])
		print("FP %s: %d of %d first-person eyes (lying at a wall, leaning into one) were inside a house" % [name, fp_bad, fp_views])
		_bad_total += bad + fp_bad
		c.queue_free()
		await process_frame
	quit(1 if _bad_total > 0 else 0)
