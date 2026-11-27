extends Node
## The town that remembers, pictured (docs/IDEAS.md 6), the same view every time:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-no-districts --wow-district-shots=<dir>[,name]
## district_<name>_before.png: Riyadh's first street; _after.png: the same once its quarter has
## turned hostile (three raids' worth) and the one beside it friendly: the HUD's word on it, the
## minimap's colours; _map.png: the whole map open.

const AT := Vector3(-178.9, 0.0, -166.6)
const YAW := -133.0

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("district-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	# (The game lowering its graphics by itself put its own notice where the quarter's should be.)
	Settings.auto_graphics = false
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
	var m: DistrictMemory = r.districts
	m.change(AT, -90.0)
	m.change(AT + Vector3(DistrictMemory.CELL, 0, 0), 45.0)
	m.change(AT + Vector3(0, 0, -DistrictMemory.CELL), -30.0)
	r._hud.set("_quarter", Vector2i(1 << 30, 0))
	r._hud.set("_quarter_t", 0.0)
	# (Soon: the notice stays MESSAGE_TIME seconds, and at a few frames a second 30 frames outlast it.)
	await _shot("after", 6)
	print("DISTRICT here %.0f (%s), east %.0f, north %.0f" % [m.standing_at(AT), DistrictMemory.mood(m.standing_at(AT)), m.standing_at(AT + Vector3(DistrictMemory.CELL, 0, 0)), m.standing_at(AT + Vector3(0, 0, -DistrictMemory.CELL))])
	r._hud.toggle_map()
	await _shot("map")
	get_tree().physics_frame.disconnect(keep)
	get_tree().quit()


func _shot(which: String, frames := 30) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("district_%s_%s.png" % [_name, which]))
	print("DISTRICT shot %s" % which)
