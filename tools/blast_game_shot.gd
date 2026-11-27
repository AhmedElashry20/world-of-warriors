extends Node
## The range's bursts in the game, on Riyadh's main street, for a look at them in its light:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh [--wow-time=night] --wow-blast-shots=<dir>[,name[,spawn]]
## The view 0.7 s after the player is in (game_<name>_spawn.png: RangeFx's warm-up draws one of
## each burst before the camera then, meant tiny); a grenade's blast 9 m ahead
## (game_<name>_blast_<ms>.png at 50, 300, 800 and 1500 ms of its own time), three rounds into
## the sand 5 m ahead to the left of the weapon (game_<name>_sand_<ms>.png), and the dust of a
## running foot there (game_<name>_dust_<ms>.png). With `spawn` only the first.
## The game is run ten times slower than the clock while the bursts are pictured (a frame here
## takes tenths of a second); the blast is set off without its grenade, so the view is not shaken.
## The graphics tier is fixed at medium for the run and nothing is saved.

var _dir := ""
var _name := "now"
var _spawn_only := false


func _ready() -> void:
	var arg := String(GameState.cli.get("blast-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1 and arg[1] != "":
		_name = arg[1]
	_spawn_only = arg.size() > 2 and arg[2] == "spawn"
	DirAccess.make_dir_recursive_absolute(_dir)
	# One graphics tier for every run: left to itself the game lowers it when frames are slow (as
	# they all are here) and saves that, and the next run starts lower, without its grass.
	Settings.auto_graphics = false
	Settings.graphics = Quality.MEDIUM
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("game_%s_spawn.png" % _name))
	if _spawn_only:
		print("BLAST DONE")
		get_tree().quit()
		return
	await get_tree().create_timer(5.3).timeout
	var me: NetPlayer = r.local_player
	var yaw := deg_to_rad(-133.0)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		f.pitch = -0.12
		return f
	me.global_position = Vector3(-178.9, 0.0, -166.6)
	# Until the warm-up's particles have died and the blasts have their sizes back.
	await get_tree().create_timer(5.5).timeout
	var ahead := -Vector3(sin(yaw), 0.0, cos(yaw))
	var fx: RangeFx = r._fx
	print("BLAST %s: the wind %.1f m/s, the scene's darkness %.2f, graphics %s" % [_name, fx.wind.length(), fx.darkness, Quality.NAMES[Settings.graphics]])
	Engine.time_scale = 0.1
	fx.explosion(_ground(r, me.global_position + ahead * 9.0))
	await _shots("blast", [0.05, 0.3, 0.8, 1.5])
	await _wait(2.4)
	var left := -ahead.cross(Vector3.UP)
	for k in 3:
		fx.impact(_ground(r, me.global_position + ahead * 5.0 + left * (0.9 + k * 0.5)), Vector3.UP, RangeFx.Surface.SAND)
	await _shots("sand", [0.05, 0.2, 0.45])
	await _wait(0.4)
	var foot := _ground(r, me.global_position + ahead * 4.5 + left * 1.4)
	fx.dust(foot, 0.75, ahead * 6.0, r.dust_light(foot))
	await _shots("dust", [0.3, 0.8])
	Engine.time_scale = 1.0
	print("BLAST DONE")
	get_tree().quit()


## The ground under `at`.
func _ground(r: Node3D, at: Vector3) -> Vector3:
	var hit := r.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 6.0, 1))
	return hit["position"] if not hit.is_empty() else at


## Seconds of the game's own time.
func _wait(s: float) -> void:
	var age := 0.0
	while age < s:
		await get_tree().process_frame
		age += get_process_delta_time()


func _shots(what: String, moments: Array) -> void:
	var age := 0.0
	for m: float in moments:
		while age < m:
			await get_tree().process_frame
			age += get_process_delta_time()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("game_%s_%s_%04d.png" % [_name, what, roundi(m * 1000.0)]))
