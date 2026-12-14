extends Node
## The lobby's soldier through his idle (LobbyStage.beat), for the owner's before/after look:
##   godot --path . --resolution 1280x720 -- --wow-lobby-idle-shots=<dir>
## lobby_<n>.png at moments through the cycle: at ease, checking the rifle, looking round, arms
## folded with the rifle on his back, talking with a hand.

const MOMENTS := {"ease": 3.5, "check": 8.8, "look": 13.0, "fold": 18.5, "talk": 21.3}

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("lobby-idle-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var stage: Node = null
	while stage == null:
		await get_tree().process_frame
		var found := get_tree().root.find_children("*", "LobbyStage", true, false)
		stage = found[0] if not found.is_empty() else null
	await get_tree().create_timer(3.0).timeout
	for name: String in MOMENTS:
		stage.set("_idle_t", float(MOMENTS[name]) - 1.2)
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		# The stage's own view (the lobby's panels left out).
		(stage.get("_view") as SubViewport).get_texture().get_image().save_png(_dir.path_join("lobby_%s.png" % name))
	# The squad side by side (PUBG's end screen and squad lobby): four places, out of step.
	var squad := LobbyStage.new()
	squad.count = 4
	squad.size = Vector2(1280, 720)
	get_tree().root.add_child(squad)
	for name: String in {"squad_a": 6.0, "squad_b": 18.0}:
		await get_tree().process_frame
		squad.set("_idle_t", float({"squad_a": 6.0, "squad_b": 18.0}[name]) - 1.2)
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		(squad.get("_view") as SubViewport).get_texture().get_image().save_png(_dir.path_join("lobby_%s.png" % name))
	var rs := RenderingServer
	print("LOBBY draws %d prims %d" % [rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	print("LOBBY DONE")
	get_tree().quit()
