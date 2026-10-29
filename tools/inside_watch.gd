extends Node
## Does anything put a player inside a shut building? A team match with bots, nobody touching
## anything (as the phone's measuring runs): every 2 s each player's place, whether it is in a
## building's footprint (and in an open house or a shut one); a shot when the local one is.
##   godot --path . -- --wow-host --wow-map=riyadh --wow-match=tdm --wow-inside-watch=<dir>

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("inside-watch", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var city: CityMap = r.map as CityMap
	var shots := 0
	for t in 45:
		await get_tree().create_timer(2.0).timeout
		for id: int in r.players:
			var p: NetPlayer = r.players[id]
			var at := Vector2(p.global_position.x, p.global_position.z)
			if not city._in_building(at):
				continue
			var open := city.entered.any(func(e: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, e))
			print("INSIDE t=%d id %d at %s %s alive %s y %.2f" % [t * 2, id, p.global_position, "open house" if open else "SHUT", p.alive, p.global_position.y])
			if p == r.local_player and not open and shots < 3:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_dir.path_join("inside_%d.png" % t))
				shots += 1
	print("INSIDE DONE")
	get_tree().quit()
