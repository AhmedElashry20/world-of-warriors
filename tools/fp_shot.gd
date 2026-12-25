extends Node
## The first-person view, as a player sees it on the phone: at the hip and aimed in, standing in the
## open, with a post 10 m straight ahead at eye height (the crosshair should sit on it):
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-touch --wow-fp-shots=<dir>
## fp_hip.png, fp_ads.png, and with --wow-fp-tag=<t> fp_<t>_hip.png ...; --wow-fp-top=<choice> in
## that top (the sleeves: ArmSleeves), --wow-fp-gun=<paint> with that paint on the gun. Each prints where the gun's
## muzzle points against the crosshair (degrees off), and the camera's place in the head.

var _dir := ""
var _tag := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("fp-shots", ""))
	_tag = String(GameState.cli.get("fp-tag", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 120:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.set_third_person(false)
	# (--wow-fp-top=<choice>: the arms in that top, Outfits' "top": a colour or a civilian body.)
	if GameState.cli.has("fp-top"):
		me.set_outfit(Outfits.clean({"top": String(GameState.cli["fp-top"])}))
	# (--wow-fp-gun=<paint>: Outfits' "gun".)
	if GameState.cli.has("fp-gun"):
		me.set_outfit(Outfits.clean({"top": String(GameState.cli.get("fp-top", "default")), "gun": String(GameState.cli["fp-gun"])}))
	r._look_pitch = 0.0
	# A post ahead, at eye height.
	var post := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.15, 0.15, 0.15)
	post.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.2, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	post.material_override = mat
	r.add_child(post)
	for i in 60:
		post.global_position = me.camera.global_position - me.camera.global_basis.z * 10.0
		await get_tree().process_frame
	await _shot(me, "hip")
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = r._look_yaw
		f.pitch = r._look_pitch
		f.buttons = NetInput.AIM | NetInput.TOUCH
		return f
	for i in 60:
		await get_tree().process_frame
	await _shot(me, "ads")
	# The weapon put away: the fists up, then a punch thrown (caught near its full reach).
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = r._look_yaw
		f.pitch = r._look_pitch
		f.buttons = NetInput.HOLSTER | NetInput.TOUCH
		return f
	for i in 90:
		await get_tree().process_frame
	await _shot(me, "fists")
	var punch_at := Time.get_ticks_msec()
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = r._look_yaw
		f.pitch = r._look_pitch
		f.buttons = NetInput.HOLSTER | NetInput.TOUCH | (NetInput.FIRE if Time.get_ticks_msec() - punch_at < 60 else 0)
		return f
	while me.loadout.punch_left <= 0.0 or NetPlayer.punch_reach(1.0 - me.loadout.punch_left / Loadout.PUNCH_TIME) < 0.95:
		await get_tree().process_frame
		if Time.get_ticks_msec() - punch_at > 3000:
			break
	await _shot(me, "punch")
	get_tree().quit()


func _shot(me: NetPlayer, name: String) -> void:
	await RenderingServer.frame_post_draw
	var file := "fp_%s.png" % name if _tag.is_empty() else "fp_%s_%s.png" % [_tag, name]
	get_viewport().get_texture().get_image().save_png(_dir.path_join(file))
	var cam := me.camera.global_transform
	var vm: Node3D = me.viewmodel
	var muzzle: Node3D = vm.find_child("Muzzle", true, false) if vm else null
	var off := "?"
	if muzzle:
		var to := cam.affine_inverse() * (muzzle.global_position - muzzle.global_basis.z * 30.0)
		off = "%.1f deg right, %.1f deg up" % [rad_to_deg(atan2(to.x, -to.z)), rad_to_deg(atan2(to.y, -to.z))]
	var head := cam.origin - me.global_position
	print("FPSHOT %s: camera %.2f m up, %.2f m aside, %.2f m ahead of the body; fov %.0f; the muzzle points %s" % [name, head.y,
		(Basis(Vector3.UP, me.yaw).inverse() * head).x, -(Basis(Vector3.UP, me.yaw).inverse() * head).z, me.camera.fov, off])
