extends Node
## The haboob's pictures (docs/IDEAS.md 2), the same view every time:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-haboob-shots=<dir>[,name]
## On Riyadh's first street looking down it: haboob_<name>_clear.png before; _far.png with one
## coming straight at us, its front FAR m off; _near.png NEAR m off; _inside.png INSIDE m into it;
## _inside2.png there a few seconds later (another moment of its gusts).
## Prints, for each, the view's mean colour, its contrast (the standard deviation of brightness,
## low when the dust hides everything) and the fog's density.

const AT := Vector3(-178.9, 0.0, -166.6)
const YAW := -133.0
const FAR := 700.0
const NEAR := 120.0
const INSIDE := 60.0

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("haboob-shots", "")).split(",")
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
		f.pitch = 0.08
		return f
	var keep := func() -> void:
		me.global_position = AT
		me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	await _shot("clear", r)
	# Coming straight at us: travelling the opposite way to our look.
	var look := Basis(Vector3.UP, deg_to_rad(YAW)) * Vector3.FORWARD
	var travel := -Vector2(look.x, look.z)
	var area: Array = r._haboob_area()
	var h := HaboobSim.across(area[0], area[1], travel)
	var mine := (Vector2(AT.x, AT.z) - h.origin).dot(h.dir)
	for step: Array in [["far", FAR], ["near", NEAR], ["inside", -INSIDE]]:
		var t := (mine - float(step[1])) / HaboobSim.SPEED
		r.start_haboob(travel, t)
		await _shot(step[0], r)
	# Inside again a few seconds on, in another moment of its gusts.
	await get_tree().create_timer(3.5).timeout
	await _shot("inside2", r)
	get_tree().physics_frame.disconnect(keep)
	get_tree().quit()


func _shot(which: String, r: Node) -> void:
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join("haboob_%s_%s.png" % [_name, which]))
	var sum := Vector3.ZERO
	var lum := PackedFloat32Array()
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var c := img.get_pixel(x, y)
			sum += Vector3(c.r, c.g, c.b)
			lum.append(c.get_luminance())
	var n := float(lum.size())
	var mean := 0.0
	for v in lum:
		mean += v / n
	var sd := 0.0
	for v in lum:
		sd += (v - mean) * (v - mean) / n
	var env: Environment = r._env
	var h: HaboobSim = r.haboob
	print("HABOOB %s: mean colour %s, contrast %.3f, fog %.4f, gust %.2f, dust here %.2f, front %s m ahead" % [which, (sum / n * 255.0).round(), sqrt(sd), env.fog_density,
		HaboobSim.gust(h.t) if h else 0.0,
		h.density_at(r.local_player.global_position, h.t) if h else 0.0, ("%.0f" % h.ahead_of_front(r.local_player.global_position, h.t)) if h else "-"])
