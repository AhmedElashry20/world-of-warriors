extends Control
## The logo shown at launch (as Call of Duty Mobile and PUBG Mobile open on their makers' logos):
## the game's emblem, two crossed swords in a ring, and its name, fading in and out over about two
## seconds; a tap skips it. Straight to the lobby when the game is run by a tool or a test (any
## --wow- argument), so they find the lobby where they expect it.

const SHOW := 2.4
const FADE := 0.6
const FILM := "res://scenes/boot/film.gd"
const SHOW_FILM := true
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
	# The game's logo, cut out (the owner's emblem with WORLD OF WARRIORS, the Arabic name under
	# it: the owner, Dec 14), in the middle, 70% of the screen's height; the drawn one if missing.
	_logo = OwnerArt.cover(OwnerArt.LOGO_GAME)
	if _logo:
		_logo.name = "Logo"
		_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_logo.anchor_top = 0.15
		_logo.anchor_bottom = 0.85
		add_child(_logo)
	else:
		var name_l := UIKit.label("game.title", &"Title")
		name_l.add_theme_font_size_override("font_size", 54)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		name_l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		name_l.offset_top = 90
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
	draw_rect(Rect2(Vector2.ZERO, size), Color("121316"))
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
		# (--wow-boot-map=<city>: that city's; =start: the game opening's, on to the lobby.)
		var city := String(GameState.cli.get("boot-map", "riyadh"))
		if city == "start":
			GameState.go_loading(GameState.MAIN_MENU, {"start": true})
			return
		GameState.net_launch = {"mode": "host", "address": "127.0.0.1", "port": 7777, "map": city, "match": "tdm"}
		var lines := {"mode": tr("mode.tdm"), "map": city, "place": LoadingView.city_place(city)}
		# (--wow-boot-war=<chapter>: that chapter of the war there, with its briefing.)
		if GameState.cli.has("boot-war"):
			var n := clampi(int(GameState.cli["boot-war"]), 1, WarCampaign.CHAPTERS)
			lines["mode"] = tr("mode.war") + " · " + tr(WarCampaign.title_key(n))
			var names: Array = load("res://scenes/main_menu/main_menu.gd").city_names(city)
			lines["brief"] = {"city": String(names[0]), "chapter": n, "won": n - 1}
		GameState.go_loading(GameState.RANGE, lines)
		return
	# On to the lobby through a loading screen of pictures (the owner, Dec 14: no videos anywhere
	# in the game, pictures and a line that fills; the opening video is no longer played).
	# (Dec 25: the opening film, our own, once, the first time the game is opened: docs/FILM.md. It waits for
	# the owner's word: SHOW_FILM = false and the game opens as before.)
	if SHOW_FILM and load(FILM).due():
		get_tree().change_scene_to_file(FILM.replace(".gd", ".tscn"))
		return
	GameState.go_loading(GameState.MAIN_MENU, {"start": true})
