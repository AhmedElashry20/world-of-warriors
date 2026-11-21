extends Node
## The owner's list of what must feel real (Nov 16: how the weapon is held, the reload, the player in
## first and third person, the jump, running, crouching, aiming), one picture of each, the same every
## time, for before and after (from his phone: tools/phone_shots.sh):
##   godot --path . -- --wow-host --wow-bots=0 --wow-feel-review=<dir>[,name[,fp]]
## review_<name>_<what>.png: fp_hold, fp_aim, fp_fire, fp_reload_1..3, fp_run, fp_crouch; then seen
## from behind: tp_stand, tp_aim, tp_run, tp_crouch, tp_jump, tp_prone, tp_reload.
## Headless (`--headless --resolution 2460x1080`, the owner's phone's screen) it takes no pictures
## and prints for each first person one where the weapon in the hands falls on the screen (_footprint).

var _dir := ""
var _name := "now"
var _buttons := 0
var _move := Vector2.ZERO
var _pulse := 0
var _pulse_left := 0
## The owner's phone's screen (TECNO KJ6), for the headless measurements.
const PHONE := Vector2i(2460, 1080)
## Only the first person's (a third part "fp" in the argument).
var _first_only := false


func _ready() -> void:
	var arg := String(GameState.cli.get("feel-review", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	_first_only = arg.size() > 2 and arg[2] == "fp"
	DirAccess.make_dir_recursive_absolute(_dir)
	# Headless the window is square whatever --resolution says: the phone's screen set here.
	if DisplayServer.get_name() == "headless":
		get_window().size = PHONE
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(4.0).timeout
	var me: NetPlayer = r.local_player
	var home := me.global_position
	var yaw := me.yaw
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		f.move = _move
		f.buttons = _buttons
		if _pulse_left > 0:
			f.buttons |= _pulse
			_pulse_left -= 1
		return f
	# First person.
	await _hold(1.5)
	await _shot("fp_hold")
	_buttons = NetInput.AIM
	await _hold(1.0)
	await _shot("fp_aim")
	_tap(NetInput.FIRE, 3)
	await _hold(0.06)
	await _shot("fp_fire")
	_buttons = 0
	await _hold(0.8)
	_tap(NetInput.RELOAD, 3)
	for k in 3:
		await _hold(0.55)
		await _shot("fp_reload_%d" % (k + 1))
	await _hold(2.5)
	_move = Vector2(0, -1)
	_buttons = NetInput.SPRINT
	await _hold(1.2)
	await _shot("fp_run")
	# (Headless: three more moments through the sprint's steps.)
	if DisplayServer.get_name() == "headless":
		for k in 3:
			await _hold(0.11)
			await _shot("fp_run_%d" % (k + 2))
	_move = Vector2.ZERO
	_buttons = NetInput.CROUCH
	await _hold(1.0)
	await _shot("fp_crouch")
	if _first_only:
		print("REVIEW %s done" % _name)
		get_tree().quit()
		return
	# Seen from behind.
	_buttons = 0
	me.global_position = home
	me.set_third_person(true)
	await _hold(1.5)
	await _shot("tp_stand")
	_buttons = NetInput.AIM
	await _hold(1.0)
	await _shot("tp_aim")
	_buttons = NetInput.SPRINT
	_move = Vector2(0, -1)
	await _hold(1.3)
	await _shot("tp_run")
	_tap(NetInput.JUMP, 4)
	await _hold(0.3)
	await _shot("tp_jump")
	await _hold(1.0)
	_buttons = NetInput.CROUCH
	await _hold(1.0)
	await _shot("tp_crouch")
	_move = Vector2.ZERO
	_buttons = NetInput.PRONE
	await _hold(1.5)
	await _shot("tp_prone")
	_buttons = 0
	await _hold(1.2)
	_tap(NetInput.FIRE, 20)
	await _hold(0.6)
	_tap(NetInput.RELOAD, 3)
	await _hold(0.9)
	await _shot("tp_reload")
	# From the side, as another player sees the walk and the run (the owner, Nov 16: "the player
	# slides, he does not walk"): a camera 4.5 m to the right keeping pace, four pictures a sixth of
	# a second apart of each, with where the body is (the feet should plant, not drift).
	_buttons = 0
	_move = Vector2.ZERO
	await _hold(1.5)
	me.global_position = home
	var side := Camera3D.new()
	side.fov = 40.0
	add_child(side)
	side.make_current()
	for pace: Array in [["walk", NetInput.WALK], ["jog", 0], ["run", NetInput.SPRINT]]:
		_buttons = pace[1]
		_move = Vector2(0, -1)
		await _hold(1.2)
		for k in 4:
			var right := Basis(Vector3.UP, me.yaw) * Vector3.RIGHT
			side.global_position = me.global_position + right * 4.5 + Vector3(0, 1.0, 0)
			side.look_at(me.global_position + Vector3(0, 0.9, 0))
			await _shot("side_%s_%d" % [pace[0], k + 1])
			print("REVIEW side %s %d: at %.2f m along, %.2f m/s" % [pace[0], k + 1, me.global_position.distance_to(home), Vector2(me.velocity.x, me.velocity.z).length()])
			await _hold(0.16)
		_move = Vector2.ZERO
		await _hold(0.8)
	# Crouched, from the side: still, and walking.
	for crouched: Array in [["crouch_still", Vector2.ZERO], ["crouch_walk", Vector2(0, -1)]]:
		_buttons = NetInput.CROUCH
		_move = crouched[1]
		await _hold(1.4)
		var right_c := Basis(Vector3.UP, me.yaw) * Vector3.RIGHT
		side.global_position = me.global_position + right_c * 3.2 + Vector3(0, 0.8, 0)
		side.look_at(me.global_position + Vector3(0, 0.7, 0))
		await _shot("side_%s" % crouched[0])
	_buttons = 0
	_move = Vector2.ZERO
	await _hold(0.8)
	# A jump from a jog, from the side: five pictures through it (push-off, rising, the top, coming
	# down, landed).
	_buttons = 0
	_move = Vector2(0, -1)
	await _hold(1.0)
	_tap(NetInput.JUMP, 4)
	for k in 5:
		await _hold(0.13)
		var right := Basis(Vector3.UP, me.yaw) * Vector3.RIGHT
		side.global_position = me.global_position + right * 4.5 + Vector3(0, 1.0, 0)
		side.look_at(me.global_position + Vector3(0, 0.9, 0))
		await _shot("side_jump_%d" % (k + 1))
		print("REVIEW side jump %d: %.2f m up, %.1f m/s up" % [k + 1, me.global_position.y - home.y, me.velocity.y])
	_move = Vector2.ZERO
	print("REVIEW %s done" % _name)
	get_tree().quit()


func _tap(button: int, ticks: int) -> void:
	_pulse = button
	_pulse_left = ticks


func _hold(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(what: String) -> void:
	# Headless (no picture to take): where the weapon in the hands falls on the phone's screen.
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		if what.begins_with("fp_"):
			_footprint(what)
		elif what.begins_with("tp_"):
			_body_on_screen(what)
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("review_%s_%s.png" % [_name, what]))
	print("REVIEW %s %s" % [_name, what])


## The weapon in the hands on the screen: of the rifle's points (its meshes' corners and every
## eighth vertex) the share on the screen and the share above the weapon bar's band (the bottom
## BAR of the screen), the screen box they take (fractions, x from the left, y from the top), and
## where the hands are (the arms' hand bones).
const BAR := 0.13
func _footprint(what: String) -> void:
	var me: NetPlayer = get_tree().current_scene.local_player
	var cam := me.camera
	var size := get_viewport().get_visible_rect().size
	var pts := PackedVector3Array()
	for mi: MeshInstance3D in me.viewmodel.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or mi.mesh == null or mi.skin != null:
			continue
		for k in mi.mesh.get_surface_count():
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(k)[Mesh.ARRAY_VERTEX]
			for i in range(0, v.size(), 8):
				pts.append(mi.global_transform * v[i])
	var seen := 0
	var above := 0
	var box := Rect2()
	for p: Vector3 in pts:
		if cam.is_position_behind(p):
			continue
		var s := cam.unproject_position(p) / size
		if s.x < 0.0 or s.x > 1.0 or s.y < 0.0 or s.y > 1.0:
			continue
		box = Rect2(s, Vector2.ZERO) if seen == 0 else box.expand(s)
		seen += 1
		if s.y < 1.0 - BAR:
			above += 1
	var hands := ""
	for sk: Skeleton3D in me.viewmodel.find_children("*", "Skeleton3D", true, false):
		if not sk.is_visible_in_tree():
			continue
		for b in sk.get_bone_count():
			var bone := sk.get_bone_name(b).to_lower()
			if bone.begins_with("hand.l") or bone.begins_with("hand.r"):
				var at := sk.global_transform * sk.get_bone_global_pose(b).origin
				var s2 := cam.unproject_position(at) / size
				hands += " %s (%.2f, %.2f)" % [sk.get_bone_name(b), s2.x, s2.y]
	# The weapon's own spots: the left hand's target, the muzzle, the foregrip, the grip, the sight
	# at the hip (nodes, or points in the view's frame).
	for t: String in ["_left_target", "_muzzle", "_fore", "_grip", "_hip_sight"]:
		var v: Variant = me.viewmodel.get(t)
		var at := Vector3.INF
		if v is Node3D:
			at = (v as Node3D).global_position
		elif v is Vector3:
			at = me.viewmodel.global_transform * (v as Vector3)
		if at == Vector3.INF:
			continue
		if cam.is_position_behind(at):
			hands += " %s behind" % t.trim_prefix("_")
		else:
			var s4 := cam.unproject_position(at) / size
			hands += " %s (%.2f, %.2f)" % [t.trim_prefix("_"), s4.x, s4.y]
	print("FOOTPRINT %s: %d points, %.0f%% on the screen, %.0f%% above the bar; box x %.2f..%.2f, y %.2f..%.2f; hands%s"
			% [what, pts.size(), 100.0 * seen / maxf(pts.size(), 1.0), 100.0 * above / maxf(pts.size(), 1.0),
			box.position.x, box.end.x, box.position.y, box.end.y, hands])


## Third person headless: where the soldier falls on the screen (his bones: the box they take, the
## share above the weapon bar's band, the head and the feet).
func _body_on_screen(what: String) -> void:
	var me: NetPlayer = get_tree().current_scene.local_player
	var cam := me.camera
	var size := get_viewport().get_visible_rect().size
	var body: Node3D = me.get("_soldier")
	if body == null or body.get("nimr") == null:
		print("BODY %s: no soldier" % what)
		return
	var sk: Skeleton3D = (body.get("nimr") as Node3D).find_children("*", "Skeleton3D", true, false)[0]
	var box := Rect2()
	var above := 0
	var on := 0
	for b in sk.get_bone_count():
		var at := sk.global_transform * sk.get_bone_global_pose(b).origin
		if cam.is_position_behind(at):
			continue
		var p := cam.unproject_position(at) / size
		box = Rect2(p, Vector2.ZERO) if on == 0 else box.expand(p)
		on += 1
		if p.y < 1.0 - BAR and p.y >= 0.0 and p.x >= 0.0 and p.x <= 1.0:
			above += 1
	var spot := func(bone: String) -> String:
		var i := sk.find_bone(bone)
		if i < 0:
			return "?"
		var p2 := cam.unproject_position(sk.global_transform * sk.get_bone_global_pose(i).origin) / size
		return "(%.2f, %.2f)" % [p2.x, p2.y]
	print("BODY %s: %d bones, %.0f%% on the screen above the bar; box x %.2f..%.2f, y %.2f..%.2f; head %s, feet %s %s; camera %.2f m from the eyes"
			% [what, sk.get_bone_count(), 100.0 * above / maxf(sk.get_bone_count(), 1.0), box.position.x, box.end.x,
			box.position.y, box.end.y, spot.call("CC_Base_Head"), spot.call("CC_Base_L_Foot"), spot.call("CC_Base_R_Foot"),
			cam.global_position.distance_to(me.global_position + Vector3.UP * me.eye_height())])
