extends Node
## The hands and the hit, picture by picture at fixed time steps, for before and after:
##   godot --path . --fixed-fps 60 --rendering-driver opengl3 --resolution 1230x540 -- --wow-host \
##     --wow-bots=0 --wow-map=riyadh --wow-touch --wow-gfx=0 --wow-feel-shots=<dir>,<tag>[,fire+aim+reload+marks]
## <tag>_hip, <tag>_fire_<frame> (a burst from the hip, frames after the first shot), <tag>_aim,
## <tag>_aimfire_<frame>, <tag>_reload_<k> (k tenths of the way), <tag>_mark_<hit|head|kill>_<frame>.
## With the set "live" and --wow-feel-live=<file.gd>, it stays open and runs that script's
## `func run(shots, range, me)` each time the file changes (a look tried without loading again).
## (Fixed steps: a frame here takes far longer than on a phone, and the springs would be missed.)

var _dir := ""
var _tag := "now"
var _sets: PackedStringArray = ["fire", "aim", "reload", "marks"]
var _buttons := 0
var _yaw := 0.0
var _pitch := 0.0
var _r: Node


func _ready() -> void:
	var a := String(GameState.cli.get("feel-shots", "")).split(",")
	_dir = a[0]
	if a.size() > 1:
		_tag = a[1]
	if a.size() > 2:
		_sets = a[2].split("+")
	DirAccess.make_dir_recursive_absolute(_dir)
	Settings.auto_graphics = false
	_run.call_deferred()


func _run() -> void:
	while _r == null or _r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		_r = cur if cur and cur.has_method("ping_ms") else null
	await _frames(50)
	var me: NetPlayer = _r.local_player
	me.set_third_person(false)
	_yaw = float(GameState.cli.get("feel-yaw", _r._look_yaw))
	_r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = _yaw
		f.pitch = _pitch
		f.buttons = _buttons | NetInput.TOUCH
		return f
	await _frames(30)
	await _shot("hip")
	if "fire" in _sets:
		await _burst("fire", me, 0)
	if "aim" in _sets:
		_buttons = NetInput.AIM
		await _frames(40)
		await _shot("aim")
		await _burst("aimfire", me, NetInput.AIM)
		_buttons = 0
		await _frames(40)
	if "reload" in _sets:
		_buttons = NetInput.FIRE
		await _frames(12)
		_buttons = NetInput.RELOAD
		await _frames(3)
		_buttons = 0
		var total := me.weapon.data.reload_time
		for k in range(1, 10):
			while me.weapon.is_reloading() and 1.0 - me.weapon.reload_left / total < k / 10.0:
				await get_tree().process_frame
			await _shot("reload_%d" % k)
		await _frames(30)
	if "marks" in _sets:
		var hud: Node = _r.get("hud")
		if hud == null:
			hud = _r.find_children("*", "RangeHud", true, false)[0]
		for kind: Array in [["hit", false, false], ["head", true, false], ["kill", false, true]]:
			hud.call("_on_hit", kind[1], kind[2])
			for k in 14:
				await get_tree().process_frame
				if k in [1, 4, 9, 13]:
					await _shot("mark_%s_%02d" % [kind[0], k])
			await _frames(30)
	if "live" in _sets:
		await _live(me)
	print("FEEL SHOTS done")
	get_tree().quit()


func _live(me: NetPlayer) -> void:
	var path := String(GameState.cli.get("feel-live", ""))
	var was := ""
	while true:
		var code := FileAccess.get_file_as_string(path)
		if code != was and code.strip_edges() != "":
			was = code
			if code.begins_with("quit"):
				return
			var script := GDScript.new()
			script.source_code = code
			if script.reload() == OK:
				await script.new().call("run", self, _r, me)
			print("LIVE done")
		OS.delay_msec(100)
		await get_tree().process_frame


func _burst(name: String, me: NetPlayer, hold: int) -> void:
	var had := me.weapon.ammo
	_buttons = hold | NetInput.FIRE
	while me.weapon.ammo == had:
		await get_tree().process_frame
	for k in 26:
		if k in [0, 1, 2, 4, 8, 14, 20, 25]:
			await _shot("%s_%02d" % [name, k])
		await get_tree().process_frame
	_buttons = hold
	await _frames(40)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_dir.path_join("%s_%s.jpg" % [_tag, what]), 0.92)
	print("FEEL SHOT %s %s" % [_tag, what])
