extends Control
## The logo shown at launch (as Call of Duty Mobile and PUBG Mobile open on their makers' logos):
## the game's emblem, two crossed swords in a ring, and its name, fading in and out over about two
## seconds; a tap skips it. Straight to the lobby when the game is run by a tool or a test (any
## --wow- argument), so they find the lobby where they expect it.

const SHOW := 2.4
const FADE := 0.6
var _t := 0.0
var _done := false
var _logo: TextureRect


func _ready() -> void:
	theme = UITheme.get_theme()
	# (--wow-boot-shots=<dir>: shown as on a plain launch, and photographed.)
	if not GameState.cli.is_empty() and not GameState.cli.has("boot-shots"):
		# A launch straight into a match (--wow-host / --wow-join / --wow-server): GameState is
		# already on its way there; going to the lobby would undo it (it did: no match shots).
		if not GameState.net_launch.is_empty():
			_done = true
			return
		_leave.call_deferred()
		return
	# The owner's emblem (a falcon in a shield over crossed swords); the drawn one if it is missing.
	_logo = OwnerArt.cover(OwnerArt.LOGO)
	if _logo:
		_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_logo.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_logo.custom_minimum_size = Vector2(300, 300)
		_logo.size = Vector2(300, 300)
		_logo.position -= Vector2(150, 190)
		add_child(_logo)
	var name_l := UIKit.label("game.title", &"Title")
	name_l.add_theme_font_size_override("font_size", 54)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	name_l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	name_l.offset_top = 130 if _logo else 90
	add_child(name_l)


func _process(dt: float) -> void:
	var before := _t
	_t += dt
	if GameState.cli.has("boot-shots") and before < 1.2 and _t >= 1.2:
		_shot.call_deferred()
	modulate.a = clampf(minf(_t, SHOW - _t) / FADE, 0.0, 1.0)
	queue_redraw()
	if _t >= SHOW:
		_leave()


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_leave()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0d0f12"))
	if _logo:
		return
	var c := size * 0.5 + Vector2(0, -40)
	var r := minf(size.x, size.y) * 0.13
	var gold := Color("c8963e")
	draw_arc(c, r, 0.0, TAU, 96, gold, 4.0, true)
	draw_arc(c, r * 0.86, 0.0, TAU, 96, Color(gold, 0.5), 1.5, true)
	# Two swords crossed: a blade, a guard and a grip each.
	for k in [-1.0, 1.0]:
		var dir := Vector2.from_angle(deg_to_rad(-90.0 + 38.0 * k))
		var side := dir.orthogonal()
		var tip := c + dir * r * 0.78
		var hilt := c - dir * r * 0.55
		draw_colored_polygon(PackedVector2Array([tip, hilt + side * r * 0.06, hilt - side * r * 0.06]), Color("e6dccb"))
		draw_line(hilt + side * r * 0.2, hilt - side * r * 0.2, gold, 5.0, true)
		draw_line(hilt, hilt - dir * r * 0.22, gold, 6.0, true)


func _shot() -> void:
	await RenderingServer.frame_post_draw
	var dir := String(GameState.cli["boot-shots"])
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join("boot_splash.png"))


func _leave() -> void:
	if _done:
		return
	_done = true
	# --wow-boot-shots: on to the loading screen of a Riyadh team match (it photographs itself).
	if GameState.cli.has("boot-shots"):
		GameState.net_launch = {"mode": "host", "address": "127.0.0.1", "port": 7777, "map": "riyadh", "match": "tdm"}
		GameState.go_loading(GameState.RANGE, {"mode": tr("mode.tdm"), "place": "الرياض — الديرة" if Settings.language == "ar" else "Riyadh — Al-Dirah"})
		return
	# On to the opening scene (the owner's video), which goes on to the lobby.
	GameState.go_to(GameState.INTRO)
