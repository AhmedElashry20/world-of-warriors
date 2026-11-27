extends Node
## The player's movement seen in third person on a fixed course, the same every run, for before/
## after clips (the owner, Nov 27: "close them one by one", movement second): 1 s standing, 2 s
## walking ahead, 2 s sprinting, 1.5 s sidestepping right, 1.5 s backing, 1.5 s crouched ahead, a
## running jump, 1 s standing. On Riyadh's open street (the look tool's "street" spot).
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <dir>/f.png -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-move-clip=<dir>
## Writes <dir>/move.txt: the movie frame the course starts on, and per frame the time, the body's
## position and speed.

const AT := Vector3(-178.9, 0.0, -166.6)
const FACE := deg_to_rad(-133.0)
const END := 11.5

var _t := -1.0


func _ready() -> void:
	Settings.auto_graphics = false
	Settings.graphics = Quality.HIGH
	_run.call_deferred()


## [from, to, move, buttons]
const COURSE := [
	[1.0, 3.0, Vector2(0, -1), 0],
	[3.0, 5.0, Vector2(0, -1), NetInput.SPRINT],
	[5.0, 6.5, Vector2(1, 0), 0],
	[6.5, 8.0, Vector2(0, 1), 0],
	[8.0, 9.5, Vector2(0, -1), NetInput.CROUCH],
	[9.5, 10.5, Vector2(0, -1), NetInput.SPRINT],
	[9.9, 10.0, Vector2(0, -1), NetInput.SPRINT | NetInput.JUMP],
]


func _input_at(t: float) -> NetInput:
	var f := NetInput.new()
	f.yaw = FACE
	f.pitch = -0.08
	for leg: Array in COURSE:
		if t >= float(leg[0]) and t < float(leg[1]):
			f.move = leg[2]
			f.buttons |= int(leg[3])
	return f


func _run() -> void:
	var dir := String(GameState.cli.get("move-clip", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var me: NetPlayer = r.local_player
	r.input_source = func() -> NetInput:
		return _input_at(maxf(_t, 0.0))
	var keep := func() -> void:
		if _t < 0.0:
			me.global_position = AT
		me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	await get_tree().create_timer(4.0).timeout
	me.set_third_person(true)
	await get_tree().create_timer(1.0).timeout
	var log := FileAccess.open(dir.path_join("move.txt"), FileAccess.WRITE)
	log.store_line("start_frame %d" % Engine.get_frames_drawn())
	_t = 0.0
	while _t < END:
		await get_tree().process_frame
		_t += get_process_delta_time()
		log.store_line("%.3f pos %s speed %.2f" % [_t, me.global_position.snapped(Vector3.ONE * 0.01), Vector2(me.velocity.x, me.velocity.z).length()])
	log.close()
	print("MOVE clip done")
	get_tree().quit()
