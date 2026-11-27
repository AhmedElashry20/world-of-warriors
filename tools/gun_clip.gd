extends Node
## The gunplay's feel on a fixed course, the same every run, for before/after clips (the owner,
## Nov 27: "close them one by one", gunplay first): in Riyadh's lane, facing a house's wall a few
## metres off, the rifle: 0.6 s still, a 1.2 s full-auto burst from the hip, a pause, aimed (0.6 s
## to come up), three aimed shots 0.4 s apart, down again, a reload watched to its end.
## Run under Godot's movie maker (fixed time steps, every frame kept):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <dir>/f.png -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-gun-clip=<dir>
## Writes <dir>/gun.txt: the movie frame the course starts on, and per frame the time, the view's
## pitch and yaw (the recoil), the rounds in the magazine.

const END := 7.5
const AT := Vector3(-130.4, 0.1, -351.4)
const FACE := PI * 0.5 - 0.3

var _t := -1.0


func _ready() -> void:
	Settings.auto_graphics = false
	Settings.graphics = Quality.HIGH
	_run.call_deferred()


func _buttons(t: float) -> int:
	var b := 0
	if t > 0.6 and t < 1.8:
		b |= NetInput.FIRE
	if t > 2.4 and t < 4.2:
		b |= NetInput.AIM
	for s in [3.0, 3.4, 3.8]:
		if t > s and t < s + 0.1:
			b |= NetInput.FIRE
	if t > 4.6 and t < 4.7:
		b |= NetInput.RELOAD
	return b


func _run() -> void:
	var arg := String(GameState.cli.get("gun-clip", "")).split(",")
	var dir := arg[0]
	# ",still[,name[,seconds]]": no movie, one picture that far in (1.0 s: mid-burst), for a quick look.
	var still := arg.size() > 1 and arg[1] == "still"
	var still_name := arg[2] if arg.size() > 2 else "now"
	var still_t := float(arg[3]) if arg.size() > 3 else 1.0
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var me: NetPlayer = r.local_player
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = FACE
		f.pitch = 0.02
		f.buttons = _buttons(maxf(_t, 0.0))
		return f
	var keep := func() -> void:
		if _t < 0.0:
			me.global_position = AT
		me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	await get_tree().create_timer(5.0).timeout
	var log := FileAccess.open(dir.path_join("gun.txt"), FileAccess.WRITE)
	log.store_line("start_frame %d" % Engine.get_frames_drawn())
	_t = 0.0
	while _t < END:
		await get_tree().process_frame
		_t += get_process_delta_time()
		log.store_line("%.3f pitch %.4f yaw %.4f ammo %s" % [_t, me.pitch, me.yaw, str(me.weapon.ammo if me.weapon else -1)])
		if still and _t >= still_t:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(dir.path_join("gun_%s.png" % still_name))
			break
	log.close()
	print("GUN clip done")
	get_tree().quit()
