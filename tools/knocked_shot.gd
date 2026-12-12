extends Node
## A knocked-down soldier next to one lying down to shoot, from the side and from in front at an
## angle, still and crawling, for a look at how a knocked body reads:
##   godot --path . -- --wow-host --wow-bots=0 --wow-knocked-shots=<dir>
## <state>_<view>.png and <state>_<view>_body.png (cut round the body); states prone, knocked,
## crawl (knocked, moving forward), views side, front, back; then stroke_<0..3>_body.png, the crawl
## from the side 0.35 s apart.

const STATES := ["prone", "knocked", "crawl"]
const VIEWS := {"side": Vector3(-3.2, 1.2, 0.0), "front": Vector3(-1.8, 1.4, -2.6), "back": Vector3(1.6, 1.8, 2.6)}

var _dir := ""
var _state := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("knocked-shots", ""))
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
		f.buttons = NetInput.PRONE if _state == "prone" else 0
		f.move = Vector2(0.0, 1.0) if _state == "crawl" else Vector2.ZERO
		return f
	var cam := Camera3D.new()
	cam.fov = 40.0
	get_tree().current_scene.add_child(cam)
	cam.make_current()
	for st: String in STATES:
		_state = st
		me.knocked = st != "prone"
		me.hp = maxf(me.hp, 50.0)
		me.revive = 0.0
		await get_tree().create_timer(2.0).timeout
		for v: String in VIEWS:
			var base := me.global_position
			cam.global_position = base + VIEWS[v]
			cam.look_at(base + Vector3(0.0, 0.25, 0.0))
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png(_dir.path_join("%s_%s.png" % [st, v]))
			var at := cam.unproject_position(base + Vector3(0.0, 0.25, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
			var side := mini(img.get_height(), 460)
			var x := clampi(int(at.x) - side / 2, 0, img.get_width() - side)
			var y := clampi(int(at.y) - side / 2, 0, img.get_height() - side)
			img.get_region(Rect2i(x, y, side, side)).save_png(_dir.path_join("%s_%s_body.png" % [st, v]))
		print("KNOCKED %s: knocked %s prone %s alive %s" % [st, me.knocked, me.prone, me.alive])
	# The crawl from the side, four moments 0.35 s apart (the hand's stroke).
	_state = "crawl"
	for i in 4:
		await get_tree().create_timer(0.35).timeout
		var base := me.global_position
		cam.global_position = base + VIEWS["side"]
		cam.look_at(base + Vector3(0.0, 0.25, 0.0))
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var at := cam.unproject_position(base + Vector3(0.0, 0.25, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var side := mini(img.get_height(), 460)
		img.get_region(Rect2i(clampi(int(at.x) - side / 2, 0, img.get_width() - side), clampi(int(at.y) - side / 2, 0, img.get_height() - side), side, side)).save_png(_dir.path_join("stroke_%d_body.png" % i))
	print("KNOCKED DONE")
	get_tree().quit()
