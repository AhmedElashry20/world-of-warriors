extends SceneTree
## A district's fighting area, its landmark and whether water lies in the area:
##   godot --headless --path . --script res://tools/district_probe.gd -- <city>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city: String = OS.get_cmdline_user_args()[0]
	var c := CityMap.new()
	c.server_only = true
	root.add_child(c)
	c.build(city, true)
	var area := Rect2(c.play_centre() - c.play_half(), c.play_half() * 2.0)
	print("PROBE %s: fighting area %s, landmark %s" % [city, area, c.landmark()])
	for w: Dictionary in c.data["water"]:
		var poly := c._poly(w["poly"])
		var inside := 0
		for p in poly:
			inside += 1 if area.has_point(p) else 0
		var hit := Geometry2D.intersect_polygons(poly, PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]))
		var a := 0.0
		for h: PackedVector2Array in hit:
			a += absf(CityMap._area(h))
		print("PROBE water: %d of %d corners in the area, %.0f m² of it inside" % [inside, poly.size(), a])
	# `-- <city> x,z x,z ...`: what a ray straight down from 2 m over each point meets first.
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		for i in 3:
			await physics_frame
		var space := c.get_world_3d().direct_space_state
		for k in range(1, args.size()):
			var xz := args[k].split(",")
			var pt := Vector3(float(xz[0]), 0.1, float(xz[1]))
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(pt + Vector3.UP * 2.0, pt + Vector3.DOWN * 3.0, 1))
			print("PROBE down at %s: %s on %s (%s), in a building %s, depth %.2f" % [pt, down.get("position", "nothing"), down.get("collider", "none"), (down["collider"] as Node).get_meta_list() if down.has("collider") else [], c._in_building(Vector2(pt.x, pt.z)), c.inside_depth(Vector2(pt.x, pt.z))])
	c.free()
	quit()
