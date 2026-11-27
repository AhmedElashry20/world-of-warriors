extends Node
## The weapons as the player sees them, at the hip and aimed (the owner: "the weapon's look, the
## scope's look"), down Riyadh's main street:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-scope-shots=<dir>[,name[,weapons[,more]]]
## scope_<name>_<weapon>_hip.png and _aim.png for the assault rifle (0) and the marksman rifle (2),
## or for the weapons named (their numbers joined by "+": 1 the pistol, 3 the shotgun, "0+3"). With "more" as a
## fourth part also _run (sprinting), _reload_1.._3 (three moments of a reload; of the second
## round's loading for a gun loaded a round at a time), _fire (just after a shot), _pump (a pump
## gun's pump pulled back, or the same moment after a shot for the others) and _wall_85 and
## _wall_60 (the eye that many cm from the wall straight ahead of it: the weapon pulled back and
## turned down for it, Viewmodel.wall_pull).

var _dir := ""
var _name := "now"
var _weapons: Array[int] = [0, 2]
var _more := false


func _ready() -> void:
	var arg := String(GameState.cli.get("scope-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	if arg.size() > 2 and arg[2] != "":
		_weapons.clear()
		for w: String in arg[2].split("+"):
			_weapons.append(int(w))
	_more = arg.size() > 3 and arg[3] == "more"
	DirAccess.make_dir_recursive_absolute(_dir)
	# One graphics tier for every run (left to itself the game lowers it when frames are slow, as
	# they all are in a software renderer, and saves that: the next run starts lower).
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
	var aim := [false]
	# [held buttons, pulsed buttons, frames the pulse has left], and the stick.
	var press := [0, 0, 0]
	var stick := [Vector2.ZERO]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = deg_to_rad(-133.0)
		f.move = stick[0]
		f.buttons = (NetInput.AIM if aim[0] else 0) | int(press[0])
		if press[2] > 0:
			f.buttons |= int(press[1])
			press[2] -= 1
		return f
	for w: int in _weapons:
		me.global_position = Vector3(-178.9, 0.0, -166.6)
		# 1: the pistol, the secondary, drawn while its button is held.
		var base := NetInput.SECONDARY if w == 1 else 0
		if w != 1:
			me.loadout.choose_primary(w)
		me.loadout.refill()
		press[0] = base
		aim[0] = false
		await get_tree().create_timer(1.5).timeout
		await _shot("%d_hip" % w)
		aim[0] = true
		await get_tree().create_timer(1.2).timeout
		await _shot("%d_aim" % w)
		if not _more:
			continue
		aim[0] = false
		stick[0] = Vector2(0, -1)
		press[0] = base | NetInput.SPRINT
		await get_tree().create_timer(1.2).timeout
		await _shot("%d_run" % w)
		stick[0] = Vector2.ZERO
		press[0] = base
		await get_tree().create_timer(1.0).timeout
		# The reload before any shot (a shot's smoke would hang in its pictures). A gun loaded a
		# round at a time is short of two rounds, and the second one's loading is pictured (the gun
		# already turned for it).
		var by_round: bool = me.weapon.data.reload_per_round
		me.weapon.ammo = maxi(me.weapon.ammo - (2 if by_round else 5), 0)
		press[1] = NetInput.RELOAD
		press[2] = 2
		# (Timed from the press by the weapon's own reload time: frames are slow under a software
		# renderer, and a wait of a few of them is a good part of a shell's half second.)
		var total: float = me.weapon.data.reload_time
		var moments: Array = [1.2, 1.55, 1.92] if by_round else [0.2, 0.5, 0.85]
		var at := 0.0
		for m in moments.size():
			await get_tree().create_timer(maxf(total * float(moments[m]) - at, 0.02)).timeout
			at = total * float(moments[m])
			await _shot("%d_reload_%d" % [w, m + 1])
		await get_tree().create_timer(total + 1.0).timeout
		press[1] = NetInput.FIRE
		press[2] = 2
		await get_tree().process_frame
		await _shot("%d_fire" % w)
		# A pump gun's pump is furthest back about half way through the wait for the next shot.
		await get_tree().create_timer(maxf(me.weapon.data.fire_interval() * 0.47 - 0.05, 0.02)).timeout
		await _shot("%d_pump" % w)
		await get_tree().create_timer(1.0).timeout
		# Up to the wall straight ahead of the eye: 0.85 m from it, then 0.6 m.
		var eye: Vector3 = me.camera.global_position
		var ahead: Vector3 = -me.camera.global_basis.z
		ahead.y = 0.0
		ahead = ahead.normalized()
		var hit: Dictionary = me.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + ahead * 300.0, 1))
		if hit.is_empty():
			print("SCOPE no wall ahead")
			continue
		var gap := eye.distance_to(hit["position"])
		for near: float in [0.85, 0.6]:
			me.global_position += ahead * (gap - near)
			gap = near
			await get_tree().create_timer(1.0).timeout
			var now: Vector3 = me.camera.global_position
			var seen: Dictionary = me.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(now, now + ahead * 3.0, 1))
			print("SCOPE wall %d: asked %.2f m, the wall is %.2f m ahead of the eye" % [w, near, now.distance_to(seen["position"]) if not seen.is_empty() else -1.0])
			await _shot("%d_wall_%d" % [w, roundi(near * 100.0)])
	print("SCOPE DONE")
	get_tree().quit()


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("scope_%s_%s.png" % [_name, what]))
