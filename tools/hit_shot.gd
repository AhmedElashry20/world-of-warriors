extends Node
## A soldier standing hit, seen from the side, at set times after the hit, for a look at the jerk:
##   godot --path . -- --wow-host --wow-bots=0 --wow-hit-shots=<dir>
## hit_<kind>_<ms>.png and hit_<kind>_<ms>_body.png (cut round the body) for kind chest (shot from the
## front), back (from behind) and head, at 0 .. 300 ms. The time since the hit is held by setting the
## body's hit_at back each frame (a frame here takes far longer than on a phone).

const KINDS := ["chest", "back", "head"]
const AT_MS := [0, 40, 90, 150, 220, 320]

var _dir := ""
var _cam: Camera3D


func _ready() -> void:
	_dir = String(GameState.cli.get("hit-shots", ""))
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
	await _shot("still", me, -1)
	var ahead := Basis(Vector3.UP, me.yaw) * Vector3(0.0, 0.0, -1.0)
	for kind: String in KINDS:
		me.hit_dir = ahead if kind == "back" else -ahead
		me.set("hit_in_head", kind == "head")
		for ms: int in AT_MS:
			await _shot("%s_%03d" % [kind, ms], me, ms)
		me.hit_at = 0
		for i in 30:
			await get_tree().process_frame
	print("HIT DONE")
	get_tree().quit()


func _follow(me: NetPlayer) -> void:
	var p := me.global_position
	_cam.global_position = Vector3(p.x - 3.4, p.y + 1.1, p.z)
	_cam.look_at(Vector3(p.x, p.y + 1.0, p.z))


func _shot(name: String, me: NetPlayer, ms: int) -> void:
	for i in 3:
		if ms >= 0:
			me.hit_at = Time.get_ticks_msec() - ms
		_follow(me)
		await get_tree().process_frame
	if ms >= 0:
		me.hit_at = Time.get_ticks_msec() - ms
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join("hit_%s.png" % name))
	var at := _cam.unproject_position(me.global_position + Vector3(0.0, 1.0, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	var side := mini(img.get_height(), 420)
	var x := clampi(int(at.x) - side / 2, 0, img.get_width() - side)
	var y := clampi(int(at.y) - side / 2, 0, img.get_height() - side)
	img.get_region(Rect2i(x, y, side, side)).save_png(_dir.path_join("hit_%s_body.png" % name))
	var body: SoldierModel = me.get("_soldier")
	print("HIT %s: time %.3f back %.2f head %s" % [name, body.get("hit_time") if body.get("hit_time") != null else -9.0, body.get("hit_back") if body.get("hit_back") != null else 0.0, body.get("hit_head")])
