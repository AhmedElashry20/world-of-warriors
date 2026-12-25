class_name CoachView
extends Control
## The lessons (Lessons) on screen: a line over the weapons, and a ring of light round the button it is
## about; for "find a gun", an arrow over the nearest one lying about. What has been learnt is kept in
## the settings, so a player who knows the game sees none of it.

const GOLD := Color(1.0, 0.8, 0.3)
const DONE := Color(0.55, 0.85, 0.45)
const GUNS_WITHIN := 150.0

var session: Node
var lessons: Lessons
var _pill: PanelContainer
var _line: Label
var _shown := ""
var _yaw := INF
var _turned := 0.0
var _from := Vector3.INF
var _gone := 0.0
var _gun := Vector3.INF
var _gun_left := 0.0
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	lessons = Lessons.new(Settings.learnt)
	_pill = PanelContainer.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.add_theme_stylebox_override("panel", UITheme.box(Color(0.04, 0.045, 0.05, 0.8), Color(GOLD, 0.7), 10, 12, 2))
	_pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_pill)
	_line = UIKit.label("", &"", false)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.add_theme_font_size_override("font_size", 21)
	_pill.add_child(_line)
	_pill.visible = false


func _process(dt: float) -> void:
	var p: NetPlayer = session.get("local_player")
	if p == null or String(session.get("match_mode")) == "story" and session.get("story_view") != null and (session.get("story_view") as StoryMission).state != StoryMission.State.PLAYING:
		_pill.visible = false
		return
	_t += dt
	var got := lessons.tick(dt, _state(p, dt))
	if got != "":
		Settings.set_value("learnt", lessons.known())
		if lessons.praise > 0.0:
			session.ui_sound("confirm", -8.0)
	_pill.visible = lessons.now != "" and p.alive
	if _pill.visible:
		_pill.offset_bottom = -size.y * 0.2
		var touch := TouchControls.wanted()
		var key := "lesson.%s" % lessons.now
		_line.text = ("✓  " + tr("lesson.done")) if lessons.praise > 0.0 else tr(key + ("_touch" if touch else "_keys"))
		_line.add_theme_color_override("font_color", DONE if lessons.praise > 0.0 else Color.WHITE)
	queue_redraw()


func _state(p: NetPlayer, dt: float) -> Dictionary:
	var out := {}
	if _yaw != INF:
		_turned += absf(angle_difference(_yaw, p.yaw))
	_yaw = p.yaw
	if _from != Vector3.INF:
		_gone += minf(Vector2(p.global_position.x - _from.x, p.global_position.z - _from.z).length(), 1.0)
	_from = p.global_position
	var drill: DrillPlay = session.get("drill")
	if drill:
		out["warming"] = drill.drill.phase == TrainingDrill.Phase.FREE
		out["round_on"] = drill.drill.phase != TrainingDrill.Phase.FREE
		out["breath"] = drill.drill.phase == TrainingDrill.Phase.BREATH
	out["looked"] = _turned > 1.2
	out["moved"] = _gone > 5.0
	out["in_plane"] = p.in_plane and p.ramp_down
	out["falling"] = p.freefall or p.chute
	out["crouched"] = p.stance() != 0
	var down := not (p.in_plane or p.freefall or p.chute) and p.alive and not p.knocked
	var lo := p.loadout
	var gun: WeaponSim = lo.weapons[lo.primary]
	var armed := gun.ammo + gun.reserve > 0
	out["armed"] = armed
	out["no_gun"] = String(session.get("match_mode")) == "op" and down and not armed
	out["hurt"] = down and p.hp < 65.0 and lo.heal_choice() != ""
	out["healing"] = lo.heal_left > 0.0
	var held := p.weapon
	out["gun_low"] = down and held != null and held.reserve > 0 and held.ammo <= held.magazine() * 0.25
	out["reloading"] = held != null and held.is_reloading()
	var z: ShrinkingZone = session.get("zone")
	if z != null and down:
		var on := Vector2(p.global_position.x, p.global_position.z)
		out["inside"] = z.contains(on)
		out["outside"] = not z.contains(on)
	_gun_left -= dt
	if lessons.now in ["gun", "shoot"] and _gun_left <= 0.0:
		_gun_left = 0.5
		_gun = _nearest_gun(p.global_position) if lessons.now == "gun" else _nearest_target(p.global_position)
	return out


func _nearest_gun(at: Vector3) -> Vector3:
	var best := Vector3.INF
	var far := GUNS_WITHIN
	for g: Vector3 in session.guns_near(at, GUNS_WITHIN):
		var d := at.distance_to(g)
		if d < far:
			far = d
			best = g
	return best


## The nearest steel target standing (a head above it, for the arrow).
func _nearest_target(at: Vector3) -> Vector3:
	var best := Vector3.INF
	for t: Array in session.get("_targets"):
		if t[2] and (best == Vector3.INF or at.distance_to(t[0]) < at.distance_to(best)):
			best = t[0]
	return best + Vector3(0, 1.1, 0) if best != Vector3.INF else best


func _draw() -> void:
	if lessons == null or lessons.now == "" or lessons.praise > 0.0 or not _pill.visible:
		return
	var s := size.y / 720.0
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	var touch: TouchControls = session.get("touch")
	if touch and touch.is_visible_in_tree():
		for name: String in lessons.about():
			var at := Vector2.ZERO
			var r := 0.0
			if name == "stick":
				at = touch.size * TouchControls.STICK_HOME
				r = TouchControls.STICK_RADIUS * s
			elif name == "right":
				# A finger's way across the right of the screen.
				var c := Vector2(size.x * 0.66, size.y * 0.42)
				var way := 90.0 * s
				var x := sin(_t * 2.2) * way
				draw_line(c - Vector2(way, 0), c + Vector2(way, 0), Color(GOLD, 0.35), 4.0 * s, true)
				draw_circle(c + Vector2(x, 0), 17.0 * s, Color(GOLD, 0.75))
				continue
			else:
				var rect := touch.button_rect(name)
				if not rect.has_area():
					continue
				at = rect.get_center()
				r = rect.size.x * 0.5
			draw_arc(at, r + (5.0 + 7.0 * pulse) * s, 0.0, TAU, 48, Color(GOLD, 0.95 - 0.5 * pulse), 4.0 * s, true)
	if lessons.now in ["gun", "shoot"] and _gun != Vector3.INF:
		_draw_gun(s, pulse)


## Over the gun (or the target) when it is before the eye, at the screen's side when it is not.
func _draw_gun(s: float, pulse: float) -> void:
	var p: NetPlayer = session.get("local_player")
	if p == null or p.camera == null:
		return
	var up := _gun + Vector3(0, 1.0, 0)
	var at := p.camera.unproject_position(up)
	var behind := p.camera.is_position_behind(up)
	var left := size.x * 0.28
	var right := size.x * 0.7
	if behind or at.x < left or at.x > right:
		# Off to a side: an arrow that way (the shorter way round when it is behind).
		var to := p.camera.to_local(up)
		var way := 1.0 if to.x > 0.0 else -1.0
		at = Vector2(right if way > 0.0 else left, size.y * 0.42) + Vector2(way * 7.0 * pulse * s, 0)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-way * 20.0, -14) * s, at + Vector2(-way * 20.0, 14) * s, at + Vector2(way * 4.0, 0) * s]), GOLD)
		at.y -= 2.0 * s
	else:
		at.y = clampf(at.y, size.y * 0.2, size.y * 0.66) - 6.0 * pulse * s
		draw_colored_polygon(PackedVector2Array([at + Vector2(-11, -16) * s, at + Vector2(11, -16) * s, at]), GOLD)
	var font := UITheme.font(true)
	var word := Loc.fmt("lesson.metres", {"n": roundi(p.global_position.distance_to(_gun))})
	var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * s)).x
	var o := at + Vector2(-w * 0.5, -22.0 * s)
	draw_string_outline(font, o, word, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * s), int(5 * s), Color(0, 0, 0, 0.85))
	draw_string(font, o, word, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * s), GOLD)
