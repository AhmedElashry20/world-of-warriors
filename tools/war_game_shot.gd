extends Node
## The war's dressing (the columns of smoke over the horizon and their fires), the air's dust and
## an airdrop's smoke in the game, on Riyadh:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh [--wow-time=night] --wow-war-shots=<dir>[,name]
## war_<name>_street.png (the usual place on the main street, looking a little up at the column
## over it), war_<name>_far.png (150 m from the nearest column), war_<name>_foot.png (30 m from
## its foot, looking up it), war_<name>_drop_1.png and _5 (an airdrop's smoke 14 m ahead, 1 and
## 5 s after it is called). Prints the wind, where the columns stand, and each picture's eye and
## look (for tools/war_shot.gd, which counts what the columns fill from the same places).
## The graphics tier is fixed at medium for the run and nothing is saved.

var _dir := ""
var _name := "now"
var _yaw := 0.0
var _pitch := 0.0


func _ready() -> void:
	var arg := String(GameState.cli.get("war-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1 and arg[1] != "":
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	Settings.auto_graphics = false
	Settings.graphics = Quality.MEDIUM
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = _yaw
		f.pitch = _pitch
		return f
	var dressing := r.get_node("WarDressing") as WarDressing
	var wind := GameState.wind_vector()
	var street := Vector3(-178.9, 0.0, -166.6)
	var line := ""
	var nearest: Node3D = null
	for p in dressing.plumes:
		line += "  (%.0f, %.0f)" % [p.global_position.x, p.global_position.z]
		if nearest == null or p.global_position.distance_to(street) < nearest.global_position.distance_to(street):
			nearest = p
	print("WAR %s: the wind (%.1f, %.1f) m/s, the scene's darkness %.2f, columns at%s, the nearest to the street %.0f m off" % [_name, wind.x, wind.y, (r._fx as RangeFx).darkness, line, nearest.global_position.distance_to(street)])
	var foot := nearest.global_position
	# The usual place, turned to the nearest column and looking a little up.
	await _look(r, me, street, foot + Vector3.UP * 30.0, "street")
	var inward := (Vector3.ZERO - foot)
	inward.y = 0.0
	inward = inward.normalized()
	await _look(r, me, foot + inward * 150.0, foot + Vector3.UP * 35.0, "far")
	await _look(r, me, foot + inward * 30.0, foot + Vector3.UP * 22.0, "foot")
	# An airdrop's smoke, back on the street.
	_yaw = deg_to_rad(-133.0)
	_pitch = 0.0
	me.global_position = street
	await get_tree().create_timer(1.0).timeout
	var ahead := -Vector3(sin(_yaw), 0.0, cos(_yaw))
	r._show_airdrop(_ground(r, street + ahead * 14.0), 3.0)
	await get_tree().create_timer(1.0).timeout
	await _shot("drop_1")
	await get_tree().create_timer(4.0).timeout
	await _shot("drop_5")
	print("WAR DONE")
	get_tree().quit()


## Stands the player at `at` (on the ground there), looking at `target`, and pictures it.
func _look(r: Node3D, me: NetPlayer, at: Vector3, target: Vector3, what: String) -> void:
	var stand := _ground(r, at)
	me.global_position = stand
	var eye := stand + Vector3.UP * 1.6
	var to := (target - eye).normalized()
	_yaw = atan2(-to.x, -to.z)
	_pitch = asin(clampf(to.y, -1.0, 1.0))
	await get_tree().create_timer(2.0).timeout
	var cam := get_viewport().get_camera_3d()
	print("WAR %s %s: eye (%.1f, %.1f, %.1f) looking (%.3f, %.3f, %.3f), fov %.0f" % [_name, what, cam.global_position.x, cam.global_position.y, cam.global_position.z, -cam.global_basis.z.x, -cam.global_basis.z.y, -cam.global_basis.z.z, cam.fov])
	await _shot(what)


func _ground(r: Node3D, at: Vector3) -> Vector3:
	var hit := r.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 60.0, at + Vector3.DOWN * 20.0, 1))
	return hit["position"] if not hit.is_empty() else at


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("war_%s_%s.png" % [_name, what]))
