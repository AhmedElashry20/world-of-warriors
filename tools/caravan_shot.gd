extends Node
## The caravan's picture (docs/IDEAS.md 5), the same view every time:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-caravan-shots=<dir>[,name]
## caravan_<name>_before.png: Riyadh's first street; _after.png: a caravan crossing it 22 m ahead,
## its guards beside it (the minimap: its road and its camels).

const AT := Vector3(-178.9, 0.0, -166.6)
const YAW := -133.0

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("caravan-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = deg_to_rad(YAW)
		f.pitch = -0.05
		return f
	var keep := func() -> void:
		me.global_position = AT
		me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	await _shot("before")
	var b := Basis(Vector3.UP, deg_to_rad(YAW))
	var ahead := b * Vector3(0, 0, -22.0)
	var side := b * Vector3(1, 0, 0)
	r.start_caravan([AT + ahead - side * 28.0, AT + ahead + side * 40.0])
	r.caravan.distance = 30.0
	await get_tree().create_timer(5.0).timeout
	await _shot("after")
	print("CARAVAN lead %s, %d guards, route %.0f m" % [r.caravan.lead().snapped(Vector3.ONE * 0.1), r._caravan_guards.size(), r.caravan.length()])
	get_tree().physics_frame.disconnect(keep)
	get_tree().quit()


func _shot(which: String) -> void:
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("caravan_%s_%s.png" % [_name, which]))
	print("CARAVAN shot %s" % which)
