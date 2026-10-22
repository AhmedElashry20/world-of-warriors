extends Node
## A scripted fight against the range bots, for screenshots and a quick look at their behaviour:
##   godot --path . -- --wow-host --wow-fight-shots=<dir> [--wow-bots=N]
## The local player stands south of the cover, turns towards the nearest bot it can see and fires
## in bursts. A screenshot every 1.5 s (fight_00.png ...), and a log of hits, kills and deaths.

const SHOTS := 16
const EVERY := 1.5

var _dir := ""
var _aim := Vector2.ZERO
var _fire_left := 0.0
var _pause := 0.0


func _ready() -> void:
	_dir = String(GameState.cli.get("fight-shots", ""))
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
	var me: NetPlayer = r.local_player
	me.global_position = Vector3(0, 0.1, 12)
	r.hit_confirmed.connect(func(head: bool, killed: bool) -> void:
		print("  FIGHT hit%s%s" % [" (head)" if head else "", ", kill" if killed else ""]))
	r.input_source = func() -> NetInput: return _decide(r, me)
	var was_alive := true
	var t := 0.0
	var shot := 0
	while shot < SHOTS:
		await get_tree().process_frame
		t += get_process_delta_time()
		if was_alive != me.alive:
			print("  FIGHT player %s (hp %.0f)" % ["died" if was_alive else "back", me.hp])
			was_alive = me.alive
		if t >= EVERY * (shot + 1):
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("fight_%02d.png" % shot))
			var cover := 0
			var hiding := 0
			for id in r._bots:
				cover += 1 if r._bots[id]._cover != Vector3.INF else 0
				hiding += 1 if r._bots[id]._hiding else 0
			print("  FIGHT shot %d  hp %.0f  bots in cover %d, hiding %d" % [shot, me.hp, cover, hiding])
			shot += 1
	print("  FIGHT sounds played: %s" % r._fx.played)
	print("  FIGHT memory: static %.0f MB, video %.0f MB, textures %.0f MB, objects %d, nodes %d" % [
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	print("  FIGHT draw calls %d, primitives %.0fk" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0])
	print("FIGHT DONE")
	r.leave()
	get_tree().quit()


## Turns towards the nearest bot in sight and fires in bursts; otherwise looks north.
func _decide(r: Node, me: NetPlayer) -> NetInput:
	var f := NetInput.new()
	var dt := get_physics_process_delta_time()
	var eye := me.eye_position()
	var best: Vector3 = eye + Vector3(0, 0, -30)
	var best_d := INF
	for id in r.players:
		var p: NetPlayer = r.players[id]
		if id >= 0 or not p.alive:
			continue
		var chest := p.global_position + Vector3(0, 1.3, 0)
		var q := PhysicsRayQueryParameters3D.create(eye, chest, 1)
		if eye.distance_to(chest) < best_d and me.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			best = chest
			best_d = eye.distance_to(chest)
	var to := best - eye
	var want := Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	_aim.x += clampf(wrapf(want.x - _aim.x, -PI, PI), -4.0 * dt, 4.0 * dt)
	_aim.y += clampf(want.y - _aim.y, -4.0 * dt, 4.0 * dt)
	f.yaw = _aim.x - deg_to_rad(me.weapon.recoil.y) * 0.8
	f.pitch = _aim.y - deg_to_rad(me.weapon.recoil.x) * 0.8
	if best_d < 70.0:
		f.buttons |= NetInput.AIM
		if _pause > 0.0:
			_pause -= dt
		elif absf(wrapf(want.x - _aim.x, -PI, PI)) < 0.04:
			_fire_left = _fire_left if _fire_left > 0.0 else 0.4
			_fire_left -= dt
			f.buttons |= NetInput.FIRE
			if _fire_left <= 0.0:
				_pause = 0.5
	if me.weapon.ammo == 0:
		f.buttons = NetInput.RELOAD
	return f
