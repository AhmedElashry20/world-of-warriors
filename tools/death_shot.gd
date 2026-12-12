extends Node
## A soldier killed standing, shot from the front, seen from the side as it falls, for a look at
## the ragdoll (SoldierModel.die):
##   godot --path . -- --wow-host --wow-bots=0 --wow-death-shots=<dir>[,run]
## death_<ms>_body.png at TIMES after the shot; "run": killed running ahead at a sprint.

const TIMES := [0, 150, 300, 500, 800, 1300, 2500]

var _dir := ""
var _run_ahead := false


func _ready() -> void:
	var arg := String(GameState.cli.get("death-shots", "")).split(",")
	_dir = arg[0]
	_run_ahead = arg.size() > 1 and arg[1] == "run"
	DirAccess.make_dir_recursive_absolute(_dir)
	_go.call_deferred()


func _go() -> void:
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
		return f
	var cam := Camera3D.new()
	cam.fov = 40.0
	get_tree().current_scene.add_child(cam)
	cam.make_current()
	await get_tree().create_timer(1.5).timeout
	var body: SoldierModel = me.get("_soldier")
	var base := body.global_position
	var fwd := -body.global_basis.z
	cam.global_position = base + fwd.cross(Vector3.UP).normalized() * 5.0 + Vector3(0.0, 1.3, 0.0)
	cam.look_at(base + Vector3(0.0, 0.8, 0.0))
	var vel := fwd * 5.5 if _run_ahead else Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	body.die(vel, -fwd * 2.5)
	for ms: int in TIMES:
		while Time.get_ticks_msec() - t0 < ms:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var at := cam.unproject_position(base + Vector3(0.0, 0.7, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var side := mini(img.get_height(), 480)
		img.get_region(Rect2i(clampi(int(at.x) - side / 2, 0, img.get_width() - side), clampi(int(at.y) - side / 2, 0, img.get_height() - side), side, side)).save_png(_dir.path_join("death_%04d_body.png" % ms))
	print("DEATH DONE")
	get_tree().quit()
