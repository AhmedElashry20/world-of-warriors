extends TestCase
## Firing that feels strong (the owner, Dec 13: the fire button felt weak on his phone): a quick tap
## fires, the first shot out of a run comes at once, the flash shows on a slow phone, the shot has
## weight under it, the view kicks, a wall throws bits out; and the bots kick as
## the player they fight ("a bot's strength is my strength").

const RangeScript := preload("res://scenes/range/range.gd")


func _fire_button(tc: TouchControls) -> Vector2:
	for b: Array in TouchControls.BUTTONS:
		if b[0] == "fire":
			return tc._centre(b)
	return Vector2.INF


func test_a_quick_tap_fires_once() -> void:
	var tc := TouchControls.new()
	tc.size = Vector2(1280, 720)
	var at := _fire_button(tc)
	check(at != Vector2.INF and tc._button_at(at) == "fire", "the fire button is where it is drawn")
	# Down and up again before the next input is read (a tap shorter than a tick).
	tc._touch(0, at, true)
	tc._touch(0, at, false)
	check(not tc.firing, "the finger is off the button")
	check(tc.buttons() & NetInput.FIRE != 0, "the tap still fires")
	check(tc.buttons() & NetInput.FIRE == 0, "once: the next tick holds no trigger")
	# Held: it fires every tick until let go.
	tc._touch(1, at, true)
	check(tc.buttons() & NetInput.FIRE != 0 and tc.buttons() & NetInput.FIRE != 0, "held: firing on")
	tc._touch(1, at, false)
	check(tc.buttons() & NetInput.FIRE == 0, "let go: stopped")
	tc.free()


func test_out_of_a_run_the_first_shot_comes_quickly() -> void:
	# A rifle out of a sprint: the trigger pulled on the tick the run stops.
	var w := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	var run := NetInput.new()
	run.buttons = NetInput.SPRINT
	run.move = Vector2(0, -1)
	w.step(run, 1.0 / 60.0, 5.0, true, true, 4.0, 1)
	var fire := NetInput.new()
	fire.buttons = NetInput.FIRE
	var ticks := 0
	while ticks < 60:
		ticks += 1
		var out: Dictionary = w.step(fire, 1.0 / 60.0, 0.0, true, false, 4.0, 1)
		if out["fired"] > 0:
			break
	check(ticks <= 3, "the rifle's first shot out of a run: %d ticks (%.0f ms)" % [ticks, ticks * 1000.0 / 60.0])


func test_the_flash_shows_on_a_slow_phone() -> void:
	# A frame of 0.05 s (20 fps): it was counted down first and never drawn.
	var fl := Viewmodel.flash_step(Viewmodel.FLASH_TIME, 0.05)
	check(fl[0], "drawn on the frame after the shot at 20 fps")
	fl = Viewmodel.flash_step(fl[1], 0.05)
	fl = Viewmodel.flash_step(fl[1], 0.05)
	check(not fl[0], "gone within three frames")
	var frames := 0
	var left := Viewmodel.FLASH_TIME
	while true:
		var f := Viewmodel.flash_step(left, 1.0 / 30.0)
		if not f[0]:
			break
		frames += 1
		left = f[1]
	check_eq(frames, 2, "two frames at 30 fps")
	check(not Viewmodel.flash_step(0.0, 0.016)[0], "suppressed: none")
	check(Viewmodel.FLASH_SIZE.x >= 0.9, "bigger than it was (0.8-1.25)")


func test_own_shots_have_weight() -> void:
	check_eq(RangeFx.body_sound("pistol"), "shot_body_light", "a pistol's: light")
	check_eq(RangeFx.body_sound("rifle"), "shot_body", "a rifle's")
	check_eq(RangeFx.body_sound("ak"), "shot_body", "the other rifles' too")
	check_eq(RangeFx.body_sound("shotgun"), "shot_body_heavy", "a shotgun's: heavy")
	for n in ["shot_body_light", "shot_body", "shot_body_heavy"]:
		check(ResourceLoader.exists("res://assets/audio/weapons/%s.wav" % n), n + " is there")
	AudioSetup.ensure()
	var fx := RangeFx.new()
	var root := Node.new()
	Engine.get_main_loop().root.add_child(root)
	root.add_child(fx)
	# (The tests run before the tree's first frame: nothing added gets its _ready by itself.)
	if not fx.is_node_ready():
		fx._ready()
	fx.gunshot("rifle", Vector3.ZERO, true)
	check(fx.played.get("rifle_close", 0) == 1 and fx.played.get("shot_body", 0) == 1, "an own shot: its recording and its weight")
	check(fx._own_shot.bus == AudioSetup.WEAPONS and fx._own_body.bus == AudioSetup.WEAPONS, "through the weapons' compressor")
	check(fx._own_shot.max_polyphony == RangeFx.OWN_SHOT_VOICES, "a burst overlaps on its own voices")
	root.queue_free()


func test_the_view_kicks() -> void:
	# The camera's spring (NetPlayer: 420 and 34) pushed by a rifle's shot.
	var d: WeaponData = load("res://data/weapons/rifle.tres")
	var v := deg_to_rad(d.camera_punch) * NetPlayer.SHOT_KICK
	var p := 0.0
	var peak := 0.0
	var h := Viewmodel.SPRING_STEP
	for i in int(0.3 / h):
		v += (-p * 420.0 - v * 34.0) * h
		p += v * h
		peak = maxf(peak, p)
	check(rad_to_deg(peak) > 0.25, "a rifle's shot kicks the view %.2f degrees" % rad_to_deg(peak))
	check(rad_to_deg(peak) < 0.6, "not so far it shakes the aim off")


func test_walls() -> void:
	check(RangeFx.WALL_CHIPS > 0 and RangeFx.WALL_DUST_SIZE > 0.28, "a wall throws dust and bits")


func test_bots_kick_as_the_player() -> void:
	var f := NetInput.new()
	f.buttons = NetInput.FIRE
	check(RangeScript.bot_input(f, {1: true}).has(NetInput.TOUCH), "against a phone player: a thumb's kick")
	check(not RangeScript.bot_input(f, {1: false}).has(NetInput.TOUCH), "against a mouse: a mouse's")
	check(not RangeScript.bot_input(f, {}).has(NetInput.TOUCH), "no player: a mouse's")
	check(RangeScript.bot_input(f, {1: false, 2: true}).has(NetInput.FIRE), "the rest of its input kept")
