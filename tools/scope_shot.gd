extends Node
## The weapons as the player sees them, at the hip and aimed (the owner: "the weapon's look, the
## scope's look"), down Riyadh's main street:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-scope-shots=<dir>[,name]
## scope_<name>_<weapon>_hip.png and _aim.png for the assault rifle (0) and the marksman rifle (2).

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("scope-shots", "")).split(",")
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
	var aim := [false]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = deg_to_rad(-133.0)
		f.buttons = NetInput.AIM if aim[0] else 0
		return f
	me.global_position = Vector3(-178.9, 0.0, -166.6)
	for w: int in [0, 2]:
		me.loadout.choose_primary(w)
		me.loadout.refill()
		aim[0] = false
		await get_tree().create_timer(1.5).timeout
		await _shot("%d_hip" % w)
		aim[0] = true
		await get_tree().create_timer(1.2).timeout
		await _shot("%d_aim" % w)
	print("SCOPE DONE")
	get_tree().quit()


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("scope_%s_%s.png" % [_name, what]))
