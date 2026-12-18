extends TestCase
## The compass reads headings clockwise from north (-Z); the minimap puts north up.


func test_compass_heading() -> void:
	var facing := func(dir: Vector3) -> float: return HudCompass.heading(Basis.looking_at(dir, Vector3.UP))
	check_near(facing.call(Vector3.FORWARD), 0.0, "facing -Z is north (0)")
	check_near(facing.call(Vector3.RIGHT), 90.0, "facing +X is east (90)")
	check_near(facing.call(Vector3.BACK), 180.0, "facing +Z is south (180)")
	check_near(facing.call(Vector3.LEFT), 270.0, "facing -X is west (270)")


func test_minimap_pixels() -> void:
	var c := HudMinimap.to_pixel(Vector3.ZERO)
	var north := HudMinimap.to_pixel(Vector3(0, 0, -10))
	var east := HudMinimap.to_pixel(Vector3(10, 0, 0))
	check(north.y < c.y and is_equal_approx(north.x, c.x), "north is up on the map image")
	check(east.x > c.x and is_equal_approx(east.y, c.y), "east is right")
	check_near((east - c).length() * HudMinimap.PX, 10.0, "ten metres are ten metres")
	check(HudMinimap.shade(5.0).v > HudMinimap.shade(0.0).v, "roofs are drawn lighter than the ground")


## The circle's banner (as PUBG's): when a wait starts, as the wait passes 60, 30 and 10 s, and
## when the circle starts closing; nothing in between.
func test_zone_banner() -> void:
	var W := ShrinkingZone.State.WAITING
	var S := ShrinkingZone.State.SHRINKING
	check_eq(MatchHud.zone_banner(-1, W, INF, 90.0), ["match.zone_banner_wait", 90], "a new wait: closes in 1:30")
	check_eq(MatchHud.zone_banner(W, W, 75.0, 74.9), [], "in between: nothing")
	check_eq(MatchHud.zone_banner(W, W, 60.02, 59.99), ["match.zone_banner_wait", 60], "passing 60 s")
	check_eq(MatchHud.zone_banner(W, W, 10.01, 9.98), ["match.zone_banner_wait", 10], "passing 10 s")
	check_eq(MatchHud.zone_banner(W, S, 0.01, 0.0), ["match.zone_banner_closing", 0], "it starts closing")
	check_eq(MatchHud.zone_banner(S, S, 0.0, 0.0), [], "closing on: nothing new")


## The nearby list: which row a tap at `y` falls on, at 720 px and at twice that.
func test_nearby_rows() -> void:
	check_eq(HudNearby.row_at(1.0, 1.0), -1, "above the first row: none")
	check_eq(HudNearby.row_at(10.0, 1.0), 0, "the first row")
	check_eq(HudNearby.row_at(2.0 + HudNearby.ROW_H * 1.5, 1.0), 1, "the second row")
	check_eq(HudNearby.row_at((2.0 + HudNearby.ROW_H * 2.5) * 2.0, 2.0), 2, "the third row on a screen twice as tall")


## The whole map: zooming keeps the point under the fingers in place, stays between 1 and the
## most, and moving it never shows past its edge.
func test_map_zoom_and_pan() -> void:
	var m := HudMinimap.new()
	var img := Image.create(400, 400, false, Image.FORMAT_RGB8)
	m._tex = ImageTexture.create_from_image(img)
	m.size = Vector2(300, 300)
	var at := Vector2(225, 75)
	var under_before: Vector2 = Vector2(200, 200) + m.map_pan + (at - m.size * 0.5) / (m.size.x / 400.0 * m.map_zoom)
	m.zoom_map(2.0, at)
	var under_after: Vector2 = Vector2(200, 200) + m.map_pan + (at - m.size * 0.5) / (m.size.x / 400.0 * m.map_zoom)
	check(is_equal_approx(m.map_zoom, 2.0) and under_before.distance_to(under_after) < 0.01, "a pinch zooms about the fingers, the point under them kept (%.2f px off)" % under_before.distance_to(under_after))
	m.zoom_map(10.0, at)
	check_eq(m.map_zoom, HudMinimap.MAP_ZOOM_MAX, "no closer than the most")
	m.drag_map(Vector2(-100000, 0))
	var room := 200.0 * (1.0 - 1.0 / m.map_zoom)
	check(is_equal_approx(m.map_pan.x, room), "dragged far, it stops at its edge (%.1f, room %.1f)" % [m.map_pan.x, room])
	m.zoom_map(0.0001, at)
	check(is_equal_approx(m.map_zoom, 1.0) and m.map_pan == Vector2.ZERO, "zoomed all the way out, the whole map, unmoved")
	m.free()


## On the open map, one finger drags it and two pinch it; a tap off the buttons goes to the HUD
## first, and one it takes does not turn the view.
func test_map_fingers_and_hud_taps() -> void:
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	t.map_rect = Rect2(700, 50, 560, 560)
	var drags: Array = []
	var pinches: Array = []
	t.map_drag.connect(func(rel: Vector2) -> void: drags.append(rel))
	t.map_pinch.connect(func(r: float, c: Vector2) -> void: pinches.append(r))
	t._touch(3, Vector2(900, 300), true)
	t._drag(3, Vector2(920, 300), Vector2(20, 0))
	check(drags.size() == 1 and t.take_look() == Vector2.ZERO, "one finger on the map drags it, the view stays")
	t._touch(4, Vector2(1100, 300), true)
	t._drag(4, Vector2(1200, 300), Vector2(100, 0))
	check(pinches.size() == 1 and pinches[0] > 1.0, "two fingers spreading zoom in (%.2f)" % (pinches[0] if pinches.size() > 0 else 0.0))
	t._touch(3, Vector2(920, 300), false)
	t._touch(4, Vector2(1200, 300), false)
	t.map_rect = Rect2()
	var taken := [false]
	t.tap_handler = func(at: Vector2) -> bool:
		taken[0] = true
		return true
	t._touch(5, Vector2(640, 600), true)
	t._drag(5, Vector2(700, 600), Vector2(60, 0))
	check(taken[0] and t.take_look() == Vector2.ZERO, "a tap the HUD takes does not turn the view")
	t.free()


## A short tap on the open map (no drag, no second finger) sets a marker; a drag or a pinch does not.
func test_map_tap() -> void:
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	t.map_rect = Rect2(700, 50, 560, 560)
	var taps: Array = []
	t.map_tap.connect(func(at: Vector2) -> void: taps.append(at))
	t._touch(3, Vector2(900, 300), true)
	t._touch(3, Vector2(903, 302), false)
	check(taps.size() == 1 and taps[0] == Vector2(903, 302), "a tap on the map: one marker where it was let go")
	t._touch(3, Vector2(900, 300), true)
	t._drag(3, Vector2(960, 300), Vector2(60, 0))
	t._touch(3, Vector2(960, 300), false)
	check(taps.size() == 1, "a drag is not a tap")
	t._touch(3, Vector2(900, 300), true)
	t._touch(4, Vector2(1000, 300), true)
	t._touch(4, Vector2(1000, 300), false)
	t._touch(3, Vector2(900, 300), false)
	check(taps.size() == 1, "two fingers (a pinch) are not a tap")
	t.free()


## Enemies heard round the crosshair: a mark's direction is the view's (ahead at 0, right at 90).
func test_sound_mark_direction() -> void:
	check_near(HudCompass.gunfire_offset(0.0, Vector2(0, -10)), 0.0, "ahead (north, facing north)", 0.01)
	check_near(HudCompass.gunfire_offset(0.0, Vector2(10, 0)), 90.0, "to the right (east)", 0.01)
	check_near(HudCompass.gunfire_offset(90.0, Vector2(0, 10)), 90.0, "facing east, a sound south is to the right", 0.01)
	var heard: Dictionary = load("res://scenes/range/range.gd").STEPS_HEARD
	check(float(heard[2.0]) > float(heard[-14.0]), "a sprint is heard further than a crawl")


## The results' stage puts the best in the middle, the next either side (left to right).
func test_stage_order() -> void:
	check_eq(MatchHud.stage_order([1]), [1], "one: alone")
	check_eq(MatchHud.stage_order([1, 2, 3]), [2, 1, 3], "three: the best in the middle")
	check_eq(MatchHud.stage_order([1, 2, 3, 4]), [4, 2, 1, 3], "four: the best in the middle-left, the second beside")


## The weapon in the hands is drawn as at its own field of view whatever the view's: no change at
## the view that matches it, narrower across a wider phone screen, the same look on both.
func test_viewmodel_squeeze() -> void:
	var same := rad_to_deg(2.0 * atan(tan(deg_to_rad(NetPlayer.VIEWMODEL_FOV) * 0.5) * 16.0 / 9.0))
	check_near(NetPlayer.viewmodel_squeeze(same, Vector2(1600, 900)), 1.0, "at the matching view, unchanged", 0.001)
	var phone := NetPlayer.viewmodel_squeeze(100.0, Vector2(2460, 1080))
	check(phone < 1.0 and phone > 0.5, "on a 2.28:1 phone at 100 across, squeezed in (%.2f)" % phone)
	check(NetPlayer.viewmodel_squeeze(110.0, Vector2(2460, 1080)) > phone, "a wider view, squeezed less")


## The free fall (PUBG's): looking level glides, looking down dives; never past straight down.
func test_freefall_steepness() -> void:
	check_eq(NetPlayer.fall_steepness(0.0), 0.0, "level: gliding")
	check_eq(NetPlayer.fall_steepness(0.4), 0.0, "looking up: gliding")
	check_near(NetPlayer.fall_steepness(-NetPlayer.FALL_DIVE_PITCH), 1.0, "looking down: diving", 0.0001)
	check_near(NetPlayer.fall_steepness(-1.5), 1.0, "past it: still at most a dive", 0.0001)
	check(NetPlayer.FALL_FAST > NetPlayer.FALL_SLOW and NetPlayer.FALL_GLIDE > NetPlayer.FALL_GLIDE_DIVING, "diving falls faster and glides less")
	check(NetPlayer.CHUTE_OPEN < NetPlayer.CHUTE_EARLIEST, "it can be opened early, before it opens by itself")


## Moving: the weapon rolls into a sidestep (clockwise to the right), limited, mostly steady aimed;
## it dips landing from a fall, not from a step down, and never more than its limit.
func test_viewmodel_moving() -> void:
	check(Viewmodel.strafe_roll(3.0, 0.0) < 0.0 and Viewmodel.strafe_roll(-3.0, 0.0) > 0.0, "rolls into the sidestep, each way")
	check_near(absf(Viewmodel.strafe_roll(50.0, 0.0)), Viewmodel.STRAFE_ROLL_MAX, "never past its limit", 0.0001)
	check(absf(Viewmodel.strafe_roll(3.0, 1.0)) < absf(Viewmodel.strafe_roll(3.0, 0.0)) * 0.2, "aimed, most of the roll goes")
	check_eq(Viewmodel.land_dip(1.5), 0.0, "a step down: no dip")
	check(Viewmodel.land_dip(6.0) > 0.02, "a jump's landing dips (%.3f m)" % Viewmodel.land_dip(6.0))
	check_near(Viewmodel.land_dip(40.0), Viewmodel.LAND_DIP_MAX, "a long fall: at most its limit", 0.0001)


## Driving: only the use button (to get out), the map, the view and pause are shown and answer.
func test_driving_buttons() -> void:
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	t.driving = true
	check(not t._shows("fire") and not t._shows("aim") and not t._shows("jump"), "no weapon buttons while driving")
	check(t._shows("use") and t._shows("pause"), "get-out and pause stay")
	var was := Settings.touch_more_buttons
	Settings.touch_more_buttons = true
	check(t._shows("map") and t._shows("view"), "with the extra buttons on, the map and view buttons stay too")
	Settings.touch_more_buttons = was
	t.driving = false
	check(t._shows("fire"), "on foot again, the fire button is back")
	t.free()


## The owner: "too many buttons". By default the phone screen keeps only what a fight needs; the
## map, swap, view, free look and peeks wait for Settings.touch_more_buttons, and the meds, the
## throwable's choice and the falcon show only when they can be used.
func test_fewer_buttons_by_default() -> void:
	var was := Settings.touch_more_buttons
	Settings.touch_more_buttons = false
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	for n in TouchControls.EXTRAS:
		check(not t._shows(n), "%s hidden by default" % n)
	for n in ["fire", "aim", "jump", "crouch", "prone", "reload", "grenade", "pause", "bag"]:
		check(t._shows(n), "%s still there" % n)
	t.can_heal = false
	t.can_boost = false
	t.falcon_rest = 0.5
	check(not t._shows("heal") and not t._shows("boost") and not t._shows("falcon") and not t._shows("smoke"), "nothing to heal, no pills, the falcon resting, no grenade in hand: those four hidden")
	t.can_heal = true
	t.falcon_rest = 0.0
	t.grenade_ready = true
	check(t._shows("heal") and t._shows("falcon") and t._shows("smoke"), "hurt with a bandage, the falcon ready, a grenade in hand: they show")
	var seen := TouchControls.BUTTONS.filter(func(b: Array) -> bool: return t._shows(b[0])).size()
	# (15 since Dec 13: the fists, the weapon put away, as the owner asked.)
	check(seen <= 15, "at most 15 buttons on screen (%d)" % seen)
	t.map_rect = Rect2(0, 0, 400, 400)
	check(not t._shows("map") and not t._shows("pause") and not t._shows("fire"), "no buttons over the open map (its bar has the close button)")
	t.map_rect = Rect2()
	t.editing = true
	t.can_heal = false
	check(t._shows("swap") and t._shows("heal"), "laying them out, every button is there to move")
	Settings.touch_more_buttons = true
	t.editing = false
	check(t._shows("swap") and t._shows("lean_l"), "with the extra buttons on, they are back")
	Settings.touch_more_buttons = was
	t.free()


## The car's engine: idling low at a standstill, higher and louder with speed, the same backwards.
func test_engine_sound() -> void:
	check_near(Vehicle.engine_pitch(0.0), 0.8, "idle pitch at a standstill")
	check(Vehicle.engine_pitch(Vehicle.TOP_SPEED) > 2.0 and Vehicle.engine_db(Vehicle.TOP_SPEED) > Vehicle.engine_db(0.0), "flat out: higher and louder")
	check_near(Vehicle.engine_pitch(-4.0), Vehicle.engine_pitch(4.0), "reversing sounds as going ahead at the speed")
	var wav := load(Vehicle.ENGINE) as AudioStreamWAV
	check(wav != null and absf(wav.get_length() - 1.8) < 0.01, "the engine loop is there, 1.8 s (%.2f)" % (wav.get_length() if wav else 0.0))


## The nearby list shows each thing's picture (the owner: "so I know what I put in the bag"): a
## level's own for the vest, the helmet and the backpack.
func test_nearby_pictures() -> void:
	for kind in [100, 104, 111]:
		var seen := {}
		for lv in [1, 2, 3]:
			var f := HudNearby.picture_file(kind, lv)
			check(f != "" and ResourceLoader.exists(f), "kind %d level %d has a picture (%s)" % [kind, lv, f])
			seen[f] = true
		check_eq(seen.size(), 3, "kind %d: three different pictures" % kind)
	for kind in [101, 106, 107, 108, 109, 110, 112, 113]:
		check(HudNearby.picture_file(kind, 0) != "", "kind %d has a picture" % kind)
	check_eq(HudNearby.picture_file(0, 0), "", "a gun: its own model's picture instead")


## Out of the fight (watching after a fall): only pause, the map and the mic; no stick to take.
func test_out_of_the_fight_buttons() -> void:
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	t.can_talk = true
	t.out = true
	var seen := TouchControls.BUTTONS.filter(func(b: Array) -> bool: return t._shows(b[0])).map(func(b: Array) -> String: return b[0])
	check(not "fire" in seen and not "aim" in seen and not "jump" in seen and not "crouch" in seen, "no weapon or stance buttons while watching (%s)" % [seen])
	check("pause" in seen, "pause stays")
	t._touch(1, Vector2(200, 500), true)
	check(t._stick_finger < 0 and t.move == Vector2.ZERO, "a thumb on the left takes no stick")
	t._touch(1, Vector2(200, 500), false)
	t.editing = true
	check(t._shows("fire"), "laying the buttons out, they are all there")
	t.out = false
	t.editing = false
	check(t._shows("fire"), "back in the fight: the buttons are back")
	t.free()


func test_pause_list_height() -> void:
	check(is_equal_approx(RangeHud.pause_height(300.0, 720.0), 300.0), "the pause list as tall as its buttons")
	check(is_equal_approx(RangeHud.pause_height(900.0, 720.0), 612.0), "up to 85% of the screen, then it scrolls")
	check(RangeHud.PAUSE_DIM.a > 0.4, "the game behind is dimmed")


func test_notice_panels() -> void:
	var l := Label.new()
	l.text = "short"
	var box := RangeHud.note_box(l, "warn")
	check(l.get_parent() == box, "the words sit on the panel")
	var sb := box.get_theme_stylebox("panel") as StyleBoxFlat
	check(sb.bg_color.a > 0.4, "dark glass under the words")
	check(sb.border_width_right == RangeHud.NOTE_BAND and sb.border_color == RangeHud.TONES["warn"], "a red band for danger")
	RangeHud._tone_box(box, "good")
	check(sb.border_color == RangeHud.TONES["good"], "a gold band for your own feats")
	var narrow := RangeHud.note_width(l, 300.0)
	check(narrow > 0.0 and narrow < 120.0, "a short notice hugs its words")
	l.text = "a much longer notice than the corner can hold on one line, so it wraps onto a second line and more"
	check(is_equal_approx(RangeHud.note_width(l, 300.0), 300.0), "a long one takes the corner's width and wraps")
	box.free()


func test_drop_buttons() -> void:
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	t.dropping = "plane"
	t.drop_word = "Jump"
	var seen := TouchControls.BUTTONS.filter(func(b: Array) -> bool: return t._shows(b[0])).map(func(b: Array) -> String: return b[0])
	check("jump" in seen and "pause" in seen, "aboard: the jump and the settings (%s)" % [seen])
	check(not "fire" in seen and not "crouch" in seen and not "grenade" in seen and not "reload" in seen, "aboard: no weapon or stance buttons")
	check(t.drop_size("jump") > 1.2 and is_equal_approx(t.drop_size("map"), 1.0), "the jump button big")
	t._touch(1, Vector2(200, 500), true)
	check(t._stick_finger < 0, "aboard: no stick")
	t._touch(1, Vector2(200, 500), false)
	t.dropping = "fall"
	t.drop_word = ""
	check(not t._shows("jump"), "falling too high to open the canopy: no jump button")
	t._touch(2, Vector2(200, 500), true)
	check(t._stick_finger == 2, "falling: the stick steers")
	t._touch(2, Vector2(200, 500), false)
	t.dropping = ""
	check(t._shows("fire") and is_equal_approx(t.drop_size("jump"), 1.0), "on the ground: every button back, the jump its size")
	t.free()
	check(RangeHud.drop_state(null) == "", "no player: no drop")
	check(RangeHud.drop_word("fall", NetPlayer.CHUTE_EARLIEST + 50.0) == "", "too high for the canopy: no word")
	check(RangeHud.drop_word("fall", NetPlayer.CHUTE_EARLIEST - 10.0) != "", "low enough: open the parachute")
	check(RangeHud.drop_word("plane", 0.0) != "" and RangeHud.drop_word("chute", 0.0) == "", "jump aboard, nothing under the canopy")
	check(RangeHud.drop_wait("plane", true, 0.0) == "", "door open: no wait caption")
	check(RangeHud.drop_wait("fall", false, -5.0) == "", "off the plane: no wait caption")
	check(RangeHud.drop_wait("plane", false, -7.2) != "", "door shut: the wait caption")
	var w := TouchControls.new()
	w.size = Vector2(1280, 720)
	w.dropping = "plane"
	w.drop_word = ""
	w.drop_wait = "the door opens in 8"
	check(w._shows("jump"), "door shut: the jump button still shows, with its countdown")
	check(w.drop_size("jump") > 1.2, "door shut: the jump button big already, where it will light")
	w.drop_word = "Jump"
	check(not w._door_wait(), "door open: the gold jump, no countdown")
	w.free()


func test_kill_feed_weapon_pictures() -> void:
	for id in ["rifle", "dmr", "shotgun", "pistol"]:
		check(MatchHud.feed_has_picture(id), "the feed shows the %s's own picture" % id)
	check(not MatchHud.feed_has_picture("grenade") and WeaponIcon.has("grenade"), "a grenade keeps its drawn shape")
	check(not MatchHud.feed_has_picture(""), "nothing known: no picture")
	for d: WeaponData in WeaponCatalog.weapons():
		check(MatchHud.feed_has_picture(d.icon_id()), "every catalogue weapon has a feed picture (%s)" % d.id)


## The squad's rows top-left read at a glance (PUBG Mobile's): a name size that is easy to read,
## rows that keep apart, and the kill feed under the last row.
func test_squad_rows_readable() -> void:
	check(MatchHud.SQUAD_NAME_FS >= 14, "names at %d px" % MatchHud.SQUAD_NAME_FS)
	var s := 1.5
	var a := MatchHud.squad_row(0, 20.0, s)
	var b := MatchHud.squad_row(1, 20.0, s)
	check(b.position.y > a.end.y, "a gap between two rows")
	check(a.size.y >= 28.0 * s, "a row tall enough for the name and its bar (%s)" % a.size.y)


## The kill feed stops short of the left fire button under it: the oldest rows hide while the
## newest fit, at least one always shows; the button sits low enough for three rows under a full
## squad.
func test_kill_feed_clear_of_left_fire() -> void:
	check(MatchHud.feed_rows_fitting([26.0, 26.0, 26.0], 2.0, 184.0, 400.0) == 3, "all three where there is room")
	check(MatchHud.feed_rows_fitting([26.0, 26.0, 26.0, 26.0, 26.0], 2.0, 184.0, 270.0) == 3, "only the newest three above the button")
	check(MatchHud.feed_rows_fitting([26.0, 26.0], 2.0, 184.0, 190.0) == 1, "the newest always")
	var fire_l: Array = []
	for b: Array in TouchControls.BUTTONS:
		if b[0] == "fire_l":
			fire_l = b
	var top: float = fire_l[1].y * 720.0 - float(fire_l[2])
	var feed_top := MatchHud.SQUAD_TOP + 4 * MatchHud.SQUAD_STEP + 8.0
	check(top - 6.0 >= feed_top + 3 * 26.0 + 2 * 2.0, "three feed rows under a squad of four end above the left fire button (%s vs %s)" % [feed_top + 82.0, top])


## The spectate and killer card sits at the screen's foot (PUBG Mobile's spectate bar), not over
## the middle where the one watched is; the weapon bar is down while fallen so it has the foot.
func test_watch_card_at_the_foot() -> void:
	check(HudWatch.BOTTOM + HudWatch.HEIGHT <= 160.0, "the card within the screen's lowest 160 px (%s)" % (HudWatch.BOTTOM + HudWatch.HEIGHT))
	var w := HudWatch.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(w)
	if not w.is_node_ready():
		w._ready()
	check(is_equal_approx(w.offset_bottom, -HudWatch.BOTTOM) and w.offset_top < w.offset_bottom, "anchored to the foot")
	w.free()


## The big notice (out, knocked, outside the circle, a kill) sits on the notices' panel, its band
## red while down or outside, gold for a kill.
func test_center_notice_tone() -> void:
	var p := NetPlayer.new()
	p.alive = true
	check(RangeHud.center_tone(p, "x", false) == "", "a plain line: plain")
	check(RangeHud.center_tone(p, "x", true) == "warn", "outside the circle: red")
	check(RangeHud.center_tone(p, TranslationServer.translate("range.kill"), false) == "good", "a kill: gold")
	p.alive = false
	check(RangeHud.center_tone(p, "x", false) == "warn", "out: red")
	p.free()


## The map's credits in the pause panel stay (the data's licence asks for them) but small, under
## the caption's size, so the panel is its three buttons.
func test_pause_credits_small() -> void:
	var caption := UITheme.get_theme().get_font_size("font_size", "Caption")
	check(RangeHud.CREDITS_FS < caption and RangeHud.CREDITS_FS >= 10, "credits %d px under the caption's %d, still readable" % [RangeHud.CREDITS_FS, caption])


## The screen's edge (the full-screen vignette) on Low has no dark lens at rest, and is drawn only
## while it shows something: a phone's chip paid for the whole screen's blend every frame.
func test_screen_edge_drawn_only_when_it_shows() -> void:
	check(Quality.lens_edge(Quality.LOW) == 0.0 and Quality.lens_edge(Quality.HIGH) > 0.0, "no lens edge at rest on Low only")
	check(not RangeHud.edge_shown(0.0, 0.0, 0.0, 0.0), "nothing to show, not drawn")
	check(RangeHud.edge_shown(0.3, 0.0, 0.0, 0.0) and RangeHud.edge_shown(0.0, 0.4, 0.0, 0.0), "the lens or low health, drawn")
	check(RangeHud.edge_shown(0.0, 0.0, 0.6, 0.0) and RangeHud.edge_shown(0.0, 0.0, 0.0, 0.2), "a hit or the circle, drawn")
