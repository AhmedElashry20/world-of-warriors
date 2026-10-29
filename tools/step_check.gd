extends Node
## Footsteps in a house and in the street, heard in a live game:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-step-check=1
## The player walks a few seconds in an open house's room, then in the street; the steps played
## each time are printed (step_tile indoors, step_stone or step_sand outside).

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("map") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var room := Vector3.INF
	for hs: Dictionary in r.map.house_spots:
		if hs.get("room", false):
			room = hs["to"]
			break
	var t := [0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		# Round in a small circle, so the walls are not met.
		t[0] += 1.0 / 60.0
		f.move = Vector2(0, -0.6)
		f.yaw = t[0] * 2.5
		return f
	for place: Array in [["house", room], ["street", r.map.waypoints[0]]]:
		me.global_position = (place[1] as Vector3) + Vector3(0, 0.1, 0)
		me.velocity = Vector3.ZERO
		r._fx.played.clear()
		await get_tree().create_timer(4.0).timeout
		print("STEPS in the %s: %s" % [place[0], r._fx.played])
	print("STEPS DONE")
	get_tree().quit()
