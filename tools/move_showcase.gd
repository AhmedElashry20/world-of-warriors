extends Node
## The soldier's movement seen from outside, as frames for a short film (the owner, Nov 24: "I need
## fantastic graphics and movement"; pictures from his phone):
##   ... -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-move-shots=<dir>[,old]
## The local player in third person, driven: standing, walking ahead and back, aimed jogging ahead and
## back, then turned across the street: sidestepping (aimed, walking), walking and aimed jogging to each
## side; then running ahead and back and sprinting; a camera of its own 4.5 m off his front-right
## quarter follows him. About 12 frames a second (move_<nn>_<step>_<nnn>.jpg, half the screen's size),
## and per step the speed measured and the clip shown ("MOVE" lines). ",old": the walks before the
## tactical clips (SoldierModel.tactical_default off), for a before/after.

## [name, move, buttons, seconds, facing]: facing 0 along the street the player arrives looking down
## (Range.open_facing), 1 across it, so the sidesteps go along the street and not into a wall; to the
## right first (down the open street: to the left first he sometimes walked into what was behind him).
const STEPS := [
	["stand", Vector2.ZERO, 0, 2.0, 0],
	["walk_ahead", Vector2(0, -1), NetInput.WALK, 2.5, 0],
	["walk_back", Vector2(0, 1), NetInput.WALK, 2.5, 0],
	["aim_ahead", Vector2(0, -1), NetInput.AIM, 2.5, 0],
	["aim_back", Vector2(0, 1), NetInput.AIM, 2.5, 0],
	["aim_still", Vector2.ZERO, NetInput.AIM, 1.5, 0],
	["turn", Vector2.ZERO, 0, 1.5, 1],
	["sidestep_right", Vector2(1, 0), NetInput.AIM | NetInput.WALK, 2.5, 1],
	["sidestep_left", Vector2(-1, 0), NetInput.AIM | NetInput.WALK, 2.5, 1],
	["walk_right", Vector2(1, 0), NetInput.WALK, 2.5, 1],
	["walk_left", Vector2(-1, 0), NetInput.WALK, 2.5, 1],
	["aim_right", Vector2(1, 0), NetInput.AIM, 2.5, 1],
	["aim_left", Vector2(-1, 0), NetInput.AIM, 2.5, 1],
	["turn_back", Vector2.ZERO, 0, 1.5, 0],
	["run_ahead", Vector2(0, -1), 0, 2.5, 0],
	["run_back", Vector2(0, 1), 0, 2.5, 0],
	["sprint", Vector2(0, -1), NetInput.SPRINT, 2.5, 0],
]
const EVERY := 1.0 / 12.0

var _dir := ""


func _ready() -> void:
	var arg := String(GameState.cli.get("move-shots", "")).split(",")
	_dir = arg[0]
	if arg.has("old"):
		SoldierModel.tactical_default = false
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var city := r.get("map") as CityMap
	var waited := 0.0
	while city and city.facades_pending and waited < 90.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	var me: NetPlayer = r.local_player
	me.set_third_person(true)
	var yaw := float(r.get("_look_yaw"))
	var step := [Vector2.ZERO, 0, 0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw + float(step[2])
		f.pitch = 0.0
		f.move = step[0]
		f.buttons = step[1]
		return f
	await get_tree().create_timer(2.0).timeout
	var cam := Camera3D.new()
	cam.fov = 50.0
	get_tree().current_scene.add_child(cam)
	cam.current = true
	# Off the soldier's front-right quarter, a little above his chest, turned with his first facing.
	var face := Basis(Vector3.UP, yaw)
	var off := face * Vector3(3.2, 1.5, -3.2)
	for i in STEPS.size():
		var s: Array = STEPS[i]
		step[0] = s[1]
		step[1] = s[2]
		step[2] = PI * 0.5 * float(s[4])
		var p0 := me.global_position
		var t0 := Time.get_ticks_msec()
		var next := 0.0
		var n := 0
		var top := 0.0
		var sm0: SoldierModel = me.get("_soldier")
		while Time.get_ticks_msec() - t0 < float(s[3]) * 1000.0:
			var at := me.global_position
			cam.global_position = at + off
			cam.look_at(at + Vector3(0.0, 1.0, 0.0))
			await get_tree().process_frame
			if sm0:
				top = maxf(top, sm0._gait_x)
			var t := (Time.get_ticks_msec() - t0) / 1000.0
			# (Headless, nothing is drawn: the steps and their numbers only.)
			if t >= next and DisplayServer.get_name() != "headless":
				next += EVERY
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
				img.save_jpg(_dir.path_join("move_%02d_%s_%03d.jpg" % [i, s[0], n]), 0.85)
				n += 1
		var moved := Vector2(me.global_position.x - p0.x, me.global_position.z - p0.z).length() / float(s[3])
		var sm: SoldierModel = me.get("_soldier")
		print("MOVE %s: %.2f m/s, gait %.2f (at most %.2f), legs turned %.0f deg, way off the legs %.0f deg, tactical %s, %d frames" % [s[0], moved,
			sm._gait_x if sm else -1.0, top, rad_to_deg(wrapf(float(me.get("_leg_yaw")) - yaw - float(step[2]), -PI, PI)) if sm else 0.0, rad_to_deg(sm.move_off) if sm else 0.0,
			sm._tactical if sm else false, n])
	get_tree().quit()
