extends Node
## A vault over a wall seen from the side, at set points through it, for a look at the legs:
##   godot --path . -- --wow-host --wow-bots=0 --wow-vault-shots=<dir>
## vault_<pct>.png and vault_<pct>_body.png (cut round the body). No wall: the body is put on a vault
## over one (FpsMovement.VAULT_OVER_TIME, its top 1 m up) and held at each point by setting what is
## left of it each frame.

const AT := [10, 25, 40, 55, 70, 85]

var _dir := ""
var _cam: Camera3D


func _ready() -> void:
	_dir = String(GameState.cli.get("vault-shots", ""))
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
		return f
	_cam = Camera3D.new()
	_cam.fov = 40.0
	get_tree().current_scene.add_child(_cam)
	_cam.make_current()
	await get_tree().create_timer(1.5).timeout
	var base := me.global_position
	var fwd := Basis(Vector3.UP, me.yaw) * Vector3.FORWARD
	for pct: int in AT:
		for i in 4:
			_hold(me, base, fwd, pct)
			_follow(base)
			await get_tree().process_frame
		_hold(me, base, fwd, pct)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join("vault_%02d.png" % pct))
		var at := _cam.unproject_position(me.global_position + Vector3(0.0, 0.8, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var side := mini(img.get_height(), 420)
		var x := clampi(int(at.x) - side / 2, 0, img.get_width() - side)
		var y := clampi(int(at.y) - side / 2, 0, img.get_height() - side)
		img.get_region(Rect2i(x, y, side, side)).save_png(_dir.path_join("vault_%02d_body.png" % pct))
		var body: SoldierModel = me.get("_soldier")
		print("VAULT %d: at %s w %s" % [pct, body.get("vault_at"), body.get("vault_weight")])
	print("VAULT DONE")
	get_tree().quit()


func _hold(me: NetPlayer, base: Vector3, fwd: Vector3, pct: int) -> void:
	me.vault_from = base
	me.vault_to = base + fwd * 1.1 + Vector3(0.0, 1.1, 0.0)
	me.vault_total = FpsMovement.VAULT_OVER_TIME
	me.vault_left = FpsMovement.VAULT_OVER_TIME * (1.0 - pct / 100.0)
	me.vault_peak = 0.15
	me.vault_dive = false


func _follow(base: Vector3) -> void:
	_cam.global_position = Vector3(base.x - 5.0, base.y + 1.9, base.z + 0.6)
	_cam.look_at(Vector3(base.x, base.y + 1.5, base.z + 0.6))
