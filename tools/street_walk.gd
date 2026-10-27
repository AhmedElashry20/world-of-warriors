extends Node
## A walk down a city's streets for a video of how it looks (the owner judges the look by video):
##   godot --path . --resolution 1280x720 --write-movie <file.avi> --fixed-fps 30 -- --wow-host
##     --wow-map=riyadh --wow-street-walk=40
## The player goes at an easy run along the street graph from the street point nearest the middle of
## the fighting area to one about WALK_SPAN metres off, turning smoothly towards each next point
## and looking a little down, with the HUD hidden; quits after the given seconds.

const WALK_SPAN := 110.0
## How fast the view turns towards the way ahead (per second), and how far ahead it looks.
const TURN := 2.2
const LOOK_AHEAD := 4.0

var _seconds := 40.0


func _ready() -> void:
	_seconds = float(GameState.cli.get("street-walk", "40"))
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var city := r.map as CityMap
	if city == null:
		print("STREET WALK: not a city map")
		get_tree().quit()
		return
	var me: NetPlayer = r.local_player
	var hud: Node = r.get("_hud")
	if hud is CanvasLayer:
		(hud as CanvasLayer).visible = false
	var points: PackedVector3Array = city.waypoints
	var mid := city.play_centre()
	var start := points[0]
	for p in points:
		if Vector2(p.x, p.z).distance_to(mid) < Vector2(start.x, start.z).distance_to(mid):
			start = p
	var goal := start
	for p in points:
		if absf(p.distance_to(start) - WALK_SPAN) < absf(goal.distance_to(start) - WALK_SPAN):
			goal = p
	var path: Array = city.route(start, goal)
	print("STREET WALK: %d points, from %s to %s: %s" % [path.size(), start.snapped(Vector3.ONE), goal.snapped(Vector3.ONE), path])
	me.global_position = start + Vector3(0, 0.1, 0)
	var view := {"yaw": me.yaw, "next": 0}
	r.input_source = func() -> NetInput:
		var go := NetInput.new()
		var here := me.global_position
		var i: int = view["next"]
		while i < path.size() - 1 and Vector2(here.x, here.z).distance_to(Vector2((path[i] as Vector3).x, (path[i] as Vector3).z)) < LOOK_AHEAD:
			i += 1
		view["next"] = i
		var to: Vector3 = path[i] - here if i < path.size() else Vector3.ZERO
		var want: float = atan2(-to.x, -to.z) if Vector2(to.x, to.z).length() > 0.5 else float(view["yaw"])
		var dt := get_physics_process_delta_time()
		view["yaw"] = lerp_angle(float(view["yaw"]), want, 1.0 - exp(-TURN * dt))
		go.yaw = view["yaw"]
		go.pitch = -0.06
		go.move = Vector2(0.0, -1.0) if Vector2(to.x, to.z).length() > 0.5 else Vector2.ZERO
		return go
	var t := 0.0
	var told := 0
	while t < _seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		if int(t) > told:
			told = int(t)
			print("  walk %ds at %s, next %d/%d, yaw %.2f me %.2f" % [told, me.global_position.snapped(Vector3.ONE * 0.1), view["next"], path.size(), view["yaw"], me.yaw])
	print("STREET WALK DONE at %s" % me.global_position.snapped(Vector3.ONE))
	get_tree().quit()
