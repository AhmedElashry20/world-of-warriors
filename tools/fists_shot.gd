extends Node
## A soldier with the weapon put away (fists up), still and throwing punches, from the side and from
## in front at an angle, for a look at how the guard and the punches read:
##   godot --path . -- --wow-host --wow-bots=0 --wow-fists-shots=<dir>
## stow_<0..3>_side.png (putting the weapon away), guard_<view>.png, then punch_<n>_<view>.png at moments through two punches (right, then left),
## each cut round the body (420 px).

const VIEWS := {"side": Vector3(-3.4, 1.4, 0.0), "front": Vector3(-1.7, 1.5, 2.8)}
## Moments through a punch (s from its start; Loadout.PUNCH_TIME 0.5).
const MOMENTS := [0.05, 0.12, 0.2, 0.35]

var _dir := ""
var _fire := false
var _holster := false


func _ready() -> void:
	_dir = String(GameState.cli.get("fists-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.set_third_person(true)
	me.global_position = Vector3(0, 0.1, 20)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = PI
		f.buttons = (NetInput.HOLSTER if _holster else 0) | (NetInput.FIRE if _fire else 0)
		return f
	var cam := Camera3D.new()
	cam.fov = 40.0
	get_tree().current_scene.add_child(cam)
	cam.make_current()
	await get_tree().create_timer(2.0).timeout
	# Putting the weapon away, from the side.
	_holster = true
	var put := Time.get_ticks_msec()
	for i in 4:
		while (Time.get_ticks_msec() - put) / 1000.0 < [0.08, 0.18, 0.28, 0.45][i]:
			await get_tree().process_frame
		await _shoot(cam, me, "stow_%d_side" % i, "side")
		print("FISTS stow at %d ms: %s" % [Time.get_ticks_msec() - put, _hands(me)])
	await get_tree().create_timer(1.0).timeout
	await _shoot(cam, me, "guard")
	print("FISTS guard: holstered %s; %s" % [me.loadout.holstered, _hands(me)])
	for n in 2:
		for v: String in VIEWS:
			while me.loadout.punch_left > 0.0:
				await get_tree().process_frame
			await get_tree().create_timer(0.3).timeout
			_fire = true
			var start := Time.get_ticks_msec()
			while me.loadout.punch_left <= 0.0:
				await get_tree().process_frame
			_fire = false
			for i in MOMENTS.size():
				while (Time.get_ticks_msec() - start) / 1000.0 < MOMENTS[i]:
					await get_tree().process_frame
				await _shoot(cam, me, "punch%d_%d_%s" % [n, i, v], v)
				if v == "side":
					print("FISTS punch %d at %.2f s: %s" % [n, MOMENTS[i], _hands(me)])
			print("FISTS punch %d %s: side %d" % [n, v, me.loadout.punch_side])
	print("FISTS DONE")
	get_tree().quit()


func _shoot(cam: Camera3D, me: Node3D, name: String, only := "") -> void:
	for v: String in VIEWS:
		if only != "" and v != only:
			continue
		var base := me.global_position
		cam.global_position = base + VIEWS[v]
		cam.look_at(base + Vector3(0.0, 1.2, 0.0))
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var at := cam.unproject_position(base + Vector3(0.0, 1.1, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var side := mini(img.get_height(), 520)
		img.get_region(Rect2i(clampi(int(at.x) - side / 2, 0, img.get_width() - side), clampi(int(at.y) - side / 2, 0, img.get_height() - side), side, side)).save_png(_dir.path_join("%s_%s.png" % [name, v] if only == "" else "%s.png" % name))


## The hands and the head (m, from the feet, in the body's frame: x right, y up, z ahead).
func _hands(me: NetPlayer) -> String:
	var sk: Skeleton3D = (me.get("_soldier").nimr as Node).find_children("*", "Skeleton3D", true, false)[0]
	var out := ""
	for b: String in ["CC_Base_R_Hand", "CC_Base_L_Hand", "CC_Base_Head"]:
		var i := sk.find_bone(b)
		if i < 0:
			continue
		var g := (sk.global_transform * sk.get_bone_global_pose(i)).origin - me.global_position
		g = g.rotated(Vector3.UP, -me.global_rotation.y)
		out += "%s (%.2f, %.2f, %.2f) " % [b.trim_prefix("CC_Base_"), -g.x, g.y, -g.z]
	return out
