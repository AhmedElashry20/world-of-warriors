extends Control
## The lobby: a match in one tap ("Go": the chosen mode on the chosen map), the warrior's life (new
## game, continue, with a save-slot picker), the full list of online matches, settings, language.

var _content: PanelContainer
var _continue: Button
var _lang: Button
var _mode := ""
var _confirm_slot := 0


## A phone's Back button: out of an open panel, else out of the game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _content and _content.visible:
			_content.visible = false
		else:
			get_tree().quit()


func _ready() -> void:
	GameState.play_music("menu")
	theme = UITheme.get_theme()
	layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.time_running = false
	_build()
	Settings.changed.connect(_refresh)
	_refresh()
	# A new player is shown how to play once, by itself (after that from "How to play").
	if not Settings.tutorial_done and not GameState.cli.has("autoplay") and not GameState.cli.has("menu-shots"):
		show_tutorial.call_deferred()


## The lobby (laid out as the big phone shooters' lobbies are, in our own art): the soldier standing
## in the middle of a lit place; the profile top left, settings and language top right; the
## warrior's life and the side buttons (loadout, squad, challenges, every match) down the left; the
## modes down the right, the chosen map's card and a big Start at the bottom right. Left to right
## in both languages, as theirs are.
const LOBBY_MODES := [["training", "mode.training"], ["story", "mode.story"], ["tdm", "mode.tdm"], ["op", "mode.op"], ["cp", "mode.cp"], ["dom", "mode.dom"], ["kc", "mode.kc"], ["hp", "mode.hp"]]
## The owner's five modes, as the lobby's cards (id, title, one line under it): training; the
## battle (PUBG's: the plane, the drop, the circle); team against team (its kinds chosen under it:
## TEAM_KINDS); the war of armies (not built yet: shown, locked); the story.
const LOBBY_CARDS := [["training", "mode.training", "mode.training_line"], ["op", "mode.battle", "mode.battle_line"],
	["team", "mode.team", "mode.team_line"], ["war", "mode.war", "mode.war_line"], ["story", "mode.story", "mode.story_line"]]
const TEAM_KINDS := [["tdm", "mode.tdm"], ["dom", "mode.dom"], ["kc", "mode.kc"], ["hp", "mode.hp"], ["cp", "mode.cp"]]
var _chosen: Label
var _go: Button


func _build() -> void:
	add_child(UIKit.full_rect(LobbyStage.new()))
	# A shade at the left and the bottom, so the writing reads over the scene.
	var shade := MenuShade.new()
	add_child(UIKit.full_rect(shade))
	var frame := UIKit.full_rect(UIKit.margin(26, 18))
	frame.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(frame)
	var root := UIKit.vbox(12)
	frame.add_child(root)

	# The top bar (as PUBG Mobile's and Call of Duty Mobile's): the player at the left; how to play,
	# settings, the language at the right.
	var top := UIKit.hbox(10)
	root.add_child(top)
	top.add_child(_profile_card())
	top.add_child(UIKit.spacer())
	var tools := UIKit.hbox(8)
	top.add_child(tools)
	tools.add_child(UIKit.button("menu.how_to_play", show_tutorial, &"Ghost"))
	tools.add_child(UIKit.button("menu.settings", _show_settings, &"Ghost"))
	_lang = UIKit.button("", _toggle_language, &"Ghost")
	_lang.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tools.add_child(_lang)
	if OS.has_feature("pc"):
		tools.add_child(UIKit.button("menu.quit", func() -> void: get_tree().quit(), &"Ghost"))

	var cols := UIKit.hbox(24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	# The left: the game's name, the warrior's life (new / continue), the side buttons.
	var left := UIKit.vbox(10)
	left.custom_minimum_size.x = 300
	cols.add_child(left)
	var title := UIKit.label("game.title", &"Title")
	title.add_theme_font_size_override("font_size", 38)
	left.add_child(title)
	left.add_child(UIKit.label("lobby.life", &"Eyebrow"))
	var life := UIKit.hbox(8)
	left.add_child(life)
	var new_b := UIKit.button("menu.new_game", func() -> void: _show_slots("new"))
	new_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	life.add_child(new_b)
	_continue = UIKit.button("menu.continue", func() -> void: _show_slots("load"))
	_continue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	life.add_child(_continue)
	for pair: Array in [["lobby.loadout", _show_loadout], ["lobby.squad", _show_squad], ["challenges.title", _show_challenges], ["lobby.all_matches", _show_range]]:
		var side := UIKit.button(pair[0], pair[1], &"Ghost")
		side.custom_minimum_size.y = 50
		left.add_child(side)
	left.add_child(UIKit.spacer())
	left.add_child(UIKit.label("v" + str(ProjectSettings.get_setting("application/config/version", "0.1.0")), &"Caption", false))

	# The middle is the soldier.
	cols.add_child(UIKit.spacer())

	# The right: the modes, the chosen map's card and the big Start under it, Start always at the
	# bottom right (the owner, Dec 12: the Start went off the screen under the map's picture; the
	# modes now scroll if a screen is too short for them, never Start).
	var right := UIKit.vbox(10)
	right.custom_minimum_size.x = 390
	cols.add_child(right)
	right.add_child(UIKit.label("lobby.modes", &"Eyebrow"))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 14
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(scroll)
	var modes := UIKit.vbox(6)
	modes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(modes)
	var group := ButtonGroup.new()
	# Team against team: which kind, right under its card while it is chosen.
	_team_kinds = UIKit.hbox(4)
	var kinds := ButtonGroup.new()
	for pair: Array in TEAM_KINDS:
		var kind: String = pair[0]
		var k := UIKit.button(pair[1], func() -> void: Settings.set_value("lobby_mode", kind), &"Ghost")
		k.toggle_mode = true
		k.button_group = kinds
		k.button_pressed = Settings.lobby_mode == kind
		k.add_theme_font_size_override("font_size", 14)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_team_kinds.add_child(k)
	for card: Array in LOBBY_CARDS:
		modes.add_child(_mode_card(card, group))
		if card[0] == "team":
			modes.add_child(_team_kinds)
	_drags_scroll.call_deferred(modes)

	# The chosen map's card (the owner's pictures), its name and the map / difficulty buttons on it.
	var map_box := PanelContainer.new()
	var frame_sb := UITheme.box(Color(0.1, 0.11, 0.12, 0.9), Color(UITheme.ACCENT, 0.55), 8, 0)
	frame_sb.content_margin_top = 0
	frame_sb.content_margin_bottom = 0
	map_box.add_theme_stylebox_override("panel", frame_sb)
	map_box.custom_minimum_size = Vector2(390, 112)
	map_box.clip_contents = true
	right.add_child(map_box)
	_map_card = TextureRect.new()
	_map_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_map_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := Control.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(art)
	art.add_child(UIKit.full_rect(_map_card))
	art.add_child(OwnerArt.shade(0.9))
	# The whole card is a button: it opens the cities to choose from (the owner, Dec 12: the city's
	# name only on the lobby, all of them on their own screen to look through and pick).
	var open := Button.new()
	open.flat = true
	open.focus_mode = Control.FOCUS_NONE
	open.pressed.connect(func() -> void:
		if Settings.lobby_mode == "story":
			_next_map()
		elif Settings.lobby_mode != "training":
			_show_cities())
	map_box.add_child(open)
	var on_pad := UIKit.margin(12, 8)
	on_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(on_pad)
	var on_card := UIKit.vbox(0)
	on_card.alignment = BoxContainer.ALIGNMENT_END
	on_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_pad.add_child(on_card)
	_chosen = UIKit.label("", &"Body", false)
	_chosen.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_chosen.add_theme_constant_override("outline_size", 6)
	_chosen.add_theme_font_override("font", UITheme.font(true))
	_chosen.add_theme_font_size_override("font_size", 24)
	_chosen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_card.add_child(_chosen)
	_chosen_sub = UIKit.label("", &"Caption", false)
	_chosen_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_chosen_sub.add_theme_constant_override("outline_size", 5)
	_chosen_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_card.add_child(_chosen_sub)
	var pick := UIKit.hbox(8)
	pick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# (Arabic: the name and the buttons at the card's right, where the eye starts.)
	if Loc.is_rtl():
		_chosen.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_chosen_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pick.alignment = BoxContainer.ALIGNMENT_END
	on_card.add_child(pick)
	_map_btn = UIKit.button("lobby.map_next", func() -> void:
		if Settings.lobby_mode == "story":
			_next_map()
		else:
			_show_cities(), &"Small")
	pick.add_child(_map_btn)
	# The story's difficulty (data/difficulty.json), remembered in the Settings and sent with Start.
	_diff_btn = UIKit.button("lobby.difficulty", func() -> void: Settings.set_value("story_difficulty", DifficultyLevels.next_id(Settings.story_difficulty)), &"Small")
	_diff_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_diff_btn.text = Loc.fmt("lobby.difficulty", {"level": tr(DifficultyLevels.name_key(Settings.story_difficulty))})
	pick.add_child(_diff_btn)
	_go = UIKit.button("lobby.go", _go_now, &"Primary")
	_go.custom_minimum_size = Vector2(390, 78)
	_go.add_theme_font_size_override("font_size", 34)
	right.add_child(_go)

	# The open panel (settings, saves, the full list) over everything, in the middle: in the row it
	# pushed the modes off the screen.
	var over := CenterContainer.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(over))
	_content = UIKit.panel()
	_content.custom_minimum_size.x = 460
	_content.visible = false
	over.add_child(_content)
	# A command-line launch can leave this scene before the deferred call runs.
	(func() -> void: if _go.is_inside_tree(): _go.grab_focus()).call_deferred()


## The player's card: a badge with the initial, the name and the level of the latest good save
## (a new warrior without one).
func _profile_card() -> Control:
	var card := UIKit.panel()
	var row := UIKit.hbox(10)
	card.add_child(row)
	var best := {}
	for s in GameState.saves.list_slots():
		if s["ok"]:
			best = s["summary"]
			break
	var name := str(best.get("name", tr("lobby.new_warrior")))
	var badge := Label.new()
	badge.text = name.substr(0, 1)
	badge.custom_minimum_size = Vector2(46, 46)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 26)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color("c8963e")
	bs.set_corner_radius_all(23)
	badge.add_theme_stylebox_override("normal", bs)
	row.add_child(badge)
	var col := UIKit.vbox(2)
	row.add_child(col)
	col.add_child(UIKit.label(name, &"Body", false))
	col.add_child(UIKit.label(Loc.fmt("lobby.level", {"n": int(best.get("level", 1))}), &"Caption", false))
	return card


## The loadout panel over the lobby (as Call of Duty Mobile's).
func _show_loadout() -> void:
	_mode = ""
	for c in _content.get_children():
		c.queue_free()
	_content.visible = true
	var p := LoadoutPanel.new()
	p.closed.connect(func() -> void: _content.visible = false)
	_content.add_child(p)


var _map_btn: Button
var _diff_btn: Button
var _map_card: TextureRect
var _chosen_sub: Label
var _picker: Control


## A map's picture for its card: the owner's, else our render of it (assets/ui/art/map_<id>.jpg).
static func map_picture(map: String) -> String:
	var own := String(OwnerArt.MAP.get(map, ""))
	if own != "" and ResourceLoader.exists(own):
		return own
	var ours := OwnerArt.DIR + "map_%s.jpg" % map
	return ours if ResourceLoader.exists(ours) else ""


## The maps to play on: the walled town, then the cities.
static func maps() -> Array:
	return ["town"] + CityMap.CITIES


## A map's city and its district, as [city, district] in the language shown ("" for the town's).
static func city_names(map: String) -> Array:
	if map == "town":
		return [TranslationServer.translate("lobby.town"), ""]
	var data := CityMap.load_data(map)
	if data.is_empty():
		return [map, ""]
	var ar := TranslationServer.get_locale().begins_with("ar")
	return [String(data["city_ar" if ar else "city"]), String(data["district_ar" if ar else "district"])]


## The cities to look through and pick from, over the whole lobby: a card for each, its picture,
## its city and district; the one picked lit. Picking one sets the lobby's map and closes it.
func _show_cities() -> void:
	if is_instance_valid(_picker):
		_picker.queue_free()
	var root := Control.new()
	_picker = root
	add_child(UIKit.full_rect(root))
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.045, 0.05, 0.94)
	root.add_child(UIKit.full_rect(dim))
	var pad := UIKit.margin(36, 22)
	root.add_child(UIKit.full_rect(pad))
	var col := UIKit.vbox(14)
	pad.add_child(col)
	var head := UIKit.hbox(12)
	col.add_child(head)
	var title := UIKit.label("lobby.cities", &"Heading")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := UIKit.button("common.back", func() -> void: root.queue_free(), &"Small")
	back.custom_minimum_size.x = 120
	head.add_child(back)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 14
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for map: String in maps():
		grid.add_child(_city_card(map, root))
	_drags_scroll.call_deferred(grid)


func _city_card(map: String, picker: Control) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 160)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	var art := OwnerArt.cover(map_picture(map))
	if art:
		b.add_child(art)
	b.add_child(OwnerArt.shade(0.92))
	if map == Settings.lobby_map:
		var frame := Panel.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = Color("e2b04a")
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(8)
		frame.add_theme_stylebox_override("panel", sb)
		b.add_child(UIKit.full_rect(frame))
	var pad := UIKit.margin(12, 8)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(UIKit.full_rect(pad))
	var box := UIKit.vbox(0)
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(box)
	var names := city_names(map)
	var city := UIKit.label(names[0], &"Body", false)
	city.add_theme_font_override("font", UITheme.font(true))
	city.add_theme_font_size_override("font_size", 22)
	var district := UIKit.label(names[1], &"Caption", false)
	for l: Label in [city, district]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 5)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Loc.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(l)
	district.visible = names[1] != ""
	b.pressed.connect(func() -> void:
		Settings.set_value("lobby_map", map)
		picker.queue_free())
	return b


func _next_map() -> void:
	# A story: the missions open to play (those done and the next) instead of the maps.
	if Settings.lobby_mode == "story":
		var open := StoryMission.open_ids(Settings.story_done.split(",", false))
		Settings.set_value("lobby_story", open[(open.find(_story_choice()) + 1) % open.size()])
		return
	var all := maps()
	Settings.set_value("lobby_map", all[(all.find(Settings.lobby_map) + 1) % all.size()])


func _go_now() -> void:
	if Settings.lobby_mode == "training":
		_launch_range("host", "", "range")
		return
	# Online on the game's own server, when there is one for this; else here, with bots.
	var online := OfficialServers.find(Settings.lobby_map, Settings.lobby_mode)
	if not online.is_empty() and Settings.lobby_mode != "story":
		_launch_range("client", online["address"], online["map"], Settings.lobby_mode, int(online["port"]))
		return
	_launch_range("host", "", Settings.lobby_map, Settings.lobby_mode)


var _team_kinds: HBoxContainer


## The card of mode `card` ([id, title, line]): its title big, its line under it; the war's
## locked ("soon"). Chosen, it sets the lobby's mode (team: its first kind unless one is on).
func _mode_card(card: Array, group: ButtonGroup) -> Button:
	var id: String = card[0]
	var b := Button.new()
	# (The war, not built yet, is not chosen: a tap plays its video, the owner's column entering a
	# city, then comes back to the lobby.)
	b.toggle_mode = id != "war"
	if id != "war":
		b.button_group = group
	b.custom_minimum_size = Vector2(250, 60)
	b.button_pressed = _card_of(Settings.lobby_mode) == id
	b.clip_contents = true
	# The owner's picture for the mode behind its words (its middle band), dimmed unless chosen
	# (greyed for the war, not built yet), with a dark band from the words' side; an amber frame
	# on the chosen one.
	var art := OwnerArt.cover(String(OwnerArt.MODE.get(id, "")))
	if art:
		b.add_child(art)
		var side := OwnerArt.shade(0.85)
		var g := (side.texture as GradientTexture2D)
		g.fill_from = Vector2(0 if Loc.is_rtl() else 1, 0)
		g.fill_to = Vector2(1 if Loc.is_rtl() else 0, 0)
		b.add_child(side)
		var frame := Panel.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = Color("e2b04a")
		sb.set_border_width_all(2)
		frame.add_theme_stylebox_override("panel", sb)
		b.add_child(UIKit.full_rect(frame))
		var look := func(on: bool) -> void:
			art.modulate = Color(0.35, 0.35, 0.35) if id == "war" else (Color.WHITE if on else Color(0.62, 0.62, 0.62))
			frame.visible = on
		look.call(b.button_pressed)
		b.toggled.connect(look)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12 if side in ["left", "right"] else 6)
	b.add_child(UIKit.full_rect(pad))
	var box := UIKit.vbox(0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(box)
	var title := UIKit.label(card[1], &"Body")
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 19)
	var line := UIKit.label(tr("mode.soon") if id == "war" else tr(card[2]), &"Caption", false)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l: Label in [title, line]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Loc.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(l)
	b.pressed.connect(func() -> void:
		if id == "war":
			GameState.intro_clip = "war"
			GameState.after_intro = Callable()
			GameState.go_to(GameState.INTRO)
			return
		if id == "team":
			if not Settings.lobby_mode in TEAM_KINDS.map(func(p: Array) -> String: return p[0]):
				Settings.set_value("lobby_mode", "tdm")
		else:
			Settings.set_value("lobby_mode", id))
	return b


## The card a lobby mode belongs to.
static func _card_of(mode: String) -> String:
	for pair: Array in TEAM_KINDS:
		if pair[0] == mode:
			return "team"
	return mode


## The story mission the lobby's Story plays: the one chosen if it is open, else the next not done.
func _story_choice() -> String:
	var open := StoryMission.open_ids(Settings.story_done.split(",", false))
	if Settings.lobby_story in open:
		return Settings.lobby_story
	return StoryMission.next_id(Settings.story_done.split(",", false))


func _story_title() -> String:
	var sm := StoryMission.load_mission(_story_choice())
	# (The chapter first: "Chapter 2 · Night in Al-Rusafa".)
	return "%s · %s" % [tr("story.chapter_short.%d" % sm.chapter), tr(sm.title_key)] if sm else ""


func _map_name(map: String) -> String:
	if map == "town":
		return tr("lobby.town")
	var data := CityMap.load_data(map)
	if data.is_empty():
		return map
	return "%s — %s" % [data["city_ar"], data["district_ar"]] if TranslationServer.get_locale().begins_with("ar") else "%s — %s" % [data["city"], data["district"]]


func _refresh() -> void:
	_lang.text = "English" if Settings.language == "ar" else "العربية"
	var mode_key := "mode.tdm"
	for pair: Array in LOBBY_MODES:
		if pair[0] == Settings.lobby_mode:
			mode_key = pair[1]
	# A story has its own map (its first mission: Riyadh).
	# The city's name only (and its district under it); the mode is lit in the list above.
	var names := city_names(Settings.lobby_map)
	_chosen.text = _story_title() if Settings.lobby_mode == "story" else String(names[0])
	_chosen_sub.text = tr(mode_key) if Settings.lobby_mode == "story" else String(names[1])
	if _map_btn:
		_map_btn.text = tr("lobby.mission_next") if Settings.lobby_mode == "story" else tr("lobby.map_next")
		# Training is on the range: no map to choose.
		_map_btn.visible = Settings.lobby_mode != "training"
	if _diff_btn:
		_diff_btn.visible = Settings.lobby_mode == "story"
		_diff_btn.text = Loc.fmt("lobby.difficulty", {"level": tr(DifficultyLevels.name_key(Settings.story_difficulty))})
	if Settings.lobby_mode == "training":
		_chosen.text = tr("mode.training")
		_chosen_sub.text = ""
	if _map_card:
		var card_map := Settings.lobby_map
		if Settings.lobby_mode == "story":
			var sm := StoryMission.load_mission(_story_choice())
			card_map = sm.map_name if sm else card_map
		# (A mission's city has its own picture, else the map's card, else the story's.)
		var card := String(OwnerArt.MISSION.get(card_map, OwnerArt.MAP.get(card_map, OwnerArt.MODE["story"]))) if Settings.lobby_mode == "story" else String(OwnerArt.MAP.get(card_map, ""))
		if Settings.lobby_mode == "training":
			card = OwnerArt.MODE["training"]
		_map_card.texture = load(card) if card != "" and ResourceLoader.exists(card) else null
	if _team_kinds:
		_team_kinds.visible = _card_of(Settings.lobby_mode) == "team"
	var any_ok := false
	for s in GameState.saves.list_slots():
		any_ok = any_ok or s["ok"]
	_continue.disabled = not any_ok
	if _content.visible and _mode != "":
		_show_slots(_mode)


func _toggle_language() -> void:
	Settings.set_value("language", "en" if Settings.language == "ar" else "ar")


## A row of buttons, one per match mode, hosting map `map` in it (team match first; then the
## combat operation and Call of Duty's Domination, Kill Confirmed and Hardpoint).
func _mode_row(map: String) -> HBoxContainer:
	var row := UIKit.hbox(6)
	for pair: Array in [["tdm", "mode.tdm"], ["op", "mode.op"], ["dom", "mode.dom"], ["kc", "mode.kc"], ["hp", "mode.hp"], ["cp", "mode.cp"]]:
		var mode_id: String = pair[0]
		var b := UIKit.button(pair[1], func() -> void: _launch_range("host", "", map, mode_id), &"Ghost" if mode_id != "tdm" else &"")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	return row


func _clear() -> VBoxContainer:
	for c in _content.get_children():
		c.queue_free()
	_content.visible = true
	# Scrolls when it is taller than the screen (the range menu, with every mode for every
	# district, is).
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(get_viewport().get_visible_rect().size.y * 0.82, 640.0)
	_content.add_child(scroll)
	var box := UIKit.vbox(10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	# A finger dragged over its buttons scrolls it (they kept the drag: on the owner's phone only the
	# thin bar moved it, and the server address at the bottom could not be reached); a tap that
	# moves less than the dead zone still presses.
	scroll.scroll_deadzone = 14
	_drags_scroll.call_deferred(box)
	return box


func _drags_scroll(root: Control) -> void:
	if not is_instance_valid(root):
		return
	for c: Node in root.find_children("*", "Control", true, false):
		if not c is LineEdit and (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS


## The how-to-play pages over the lobby.
func show_tutorial() -> void:
	var t := TutorialPanel.new()
	add_child(UIKit.full_rect(t))


func _show_settings() -> void:
	_mode = ""
	for c in _content.get_children():
		c.queue_free()
	_content.visible = true
	var s := SettingsPanel.new()
	s.closed.connect(func() -> void: _content.visible = false)
	_content.add_child(SettingsPanel.in_scroll(s, get_viewport().get_visible_rect().size.y - 140.0))


## The squad (Squads), as the shooters' "team up": make a code and send it to friends, or type a
## friend's. Everyone with the same code who joins the same team match lands on one team (up to
## the team's size); the code stays in the Settings until the player leaves the squad.
func _show_squad() -> void:
	_mode = ""
	var box := _clear()
	box.add_child(UIKit.label("squad.title", &"Heading"))
	var hint := UIKit.label("squad.hint", &"Caption")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var have := Settings.squad_code != ""
	var code := UIKit.label(Settings.squad_code if have else tr("squad.none"), &"Title", false)
	code.layout_direction = Control.LAYOUT_DIRECTION_LTR
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(code)
	if have:
		box.add_child(UIKit.button("squad.copy", _squad_copy))
	var make_style: StringName = &"" if have else &"Primary"
	box.add_child(UIKit.button("squad.make", _squad_make, make_style))
	var row := UIKit.hbox(8)
	box.add_child(row)
	_squad_field = LineEdit.new()
	_squad_field.placeholder_text = "squad.code_hint"
	_squad_field.max_length = Squads.LENGTH + 3
	_squad_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_squad_field.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_squad_field.text_submitted.connect(_on_squad_submitted)
	row.add_child(_squad_field)
	row.add_child(UIKit.button("squad.join", _squad_join))
	_squad_bad = UIKit.label("squad.bad_code", &"Caption")
	_squad_bad.visible = false
	box.add_child(_squad_bad)
	if have:
		box.add_child(UIKit.button("squad.leave", _squad_leave, &"Ghost"))
	box.add_child(UIKit.button("common.back", func() -> void: _content.visible = false, &"Ghost"))


## Daily and weekly challenges (GameState.challenges_view): the stars, each challenge with its
## progress and reward, one free change of a daily one, and the time to the next sets.
func _show_challenges() -> void:
	_mode = ""
	var view := GameState.challenges_view()
	var box := _clear()
	box.add_child(UIKit.label("challenges.title", &"Heading"))
	box.add_child(UIKit.label(tr("challenges.stars") % int(view["stars"]), &"Value", false))
	for kind: String in Challenges.KINDS:
		var head := UIKit.hbox(8)
		head.add_child(UIKit.label("challenges.%s" % kind, &"Eyebrow"))
		var left := UIKit.label(tr("challenges.resets_in") % _challenge_time(int(view["%s_left" % kind])), &"Caption", false)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		head.add_child(left)
		box.add_child(head)
		var rows: Array = view[kind]
		for i in rows.size():
			box.add_child(_challenge_row(rows[i], i if kind == "daily" and int(view["rerolls_left"]) > 0 else -1))
	box.add_child(UIKit.button("common.back", func() -> void: _content.visible = false, &"Ghost"))


## One challenge: its words, a bar of its progress, the count and its stars (or Done); with a
## change button when `reroll` is its index and it can still be changed.
func _challenge_row(row: Dictionary, reroll: int) -> Control:
	var panel := UIKit.panel()
	var col := UIKit.vbox(4)
	panel.add_child(col)
	var top := UIKit.hbox(8)
	col.add_child(top)
	var words := UIKit.label(Challenges.words(row["text"], int(row["count"])), &"Body", false)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	var done: bool = row["done"]
	top.add_child(UIKit.label(tr("challenges.done") if done else tr("challenges.reward") % int(row["reward"]), &"Caption", false))
	var bottom := UIKit.hbox(8)
	col.add_child(bottom)
	var bar := UIKit.bar(Color("e8b84a"), 8.0, float(row["count"]))
	bar.value = float(row["progress"])
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(bar)
	var count := UIKit.label("%d / %d" % [int(row["progress"]), int(row["count"])], &"Caption", false)
	count.text_direction = Control.TEXT_DIRECTION_LTR
	bottom.add_child(count)
	if reroll >= 0 and not done and int(row["progress"]) == 0:
		bottom.add_child(UIKit.button("challenges.reroll", func() -> void: _challenge_reroll(reroll), &"Ghost"))
	return panel


func _challenge_reroll(index: int) -> void:
	GameState.challenge_reroll(index)
	_show_challenges()


## Seconds as "2 days 5 h" or "5 h 12 min".
func _challenge_time(sec: int) -> String:
	var h := sec / 3600
	if h >= 24:
		return tr("challenges.days") % [h / 24, h % 24]
	return tr("challenges.hours") % [h, (sec % 3600) / 60]


var _squad_field: LineEdit
var _squad_bad: Label


func _squad_make() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	Settings.set_value("squad_code", Squads.make_code(rng))
	_show_squad()


func _squad_join() -> void:
	var code := Squads.clean(_squad_field.text)
	if code == "":
		_squad_bad.visible = true
		return
	Settings.set_value("squad_code", code)
	_show_squad()


func _on_squad_submitted(_t: String) -> void:
	_squad_join()


func _squad_leave() -> void:
	Settings.set_value("squad_code", "")
	_show_squad()


func _squad_copy() -> void:
	DisplayServer.clipboard_set(Settings.squad_code)


func _show_range() -> void:
	_mode = ""
	var box := _clear()
	box.add_child(UIKit.label("range.title", &"Heading"))
	var cap := UIKit.label("range.menu_hint", &"Caption")
	cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(cap)
	box.add_child(UIKit.button("range.host_tdm", func() -> void: _launch_range("host", "", "town", "tdm"), &"Primary"))
	# The town in the other modes too.
	box.add_child(_mode_row("town"))
	box.add_child(UIKit.button("range.host_town", func() -> void: _launch_range("host", "", "town")))
	box.add_child(UIKit.button("range.host", func() -> void: _launch_range("host", "")))
	# Real Arab city districts: a team match (bots fill the teams) in each one, by its real name.
	box.add_child(UIKit.label("range.cities", &"Caption"))
	var arabic := TranslationServer.get_locale().begins_with("ar")
	# Each district by its real name, then a row with every mode in it.
	for city: String in CityMap.CITIES:
		var data := CityMap.load_data(city)
		if data.is_empty():
			continue
		var label := "%s — %s" % [data["city_ar"], data["district_ar"]] if arabic else "%s — %s" % [data["city"], data["district"]]
		box.add_child(UIKit.label(label, &"Body", false))
		box.add_child(_mode_row(city))
	var row := UIKit.hbox(8)
	box.add_child(row)
	var addr := LineEdit.new()
	addr.text = "127.0.0.1"
	addr.placeholder_text = "range.address"
	addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr.layout_direction = Control.LAYOUT_DIRECTION_LTR
	row.add_child(addr)
	row.add_child(UIKit.button("range.join", func() -> void: _launch_range("client", addr.text.strip_edges())))
	box.add_child(UIKit.button("common.back", func() -> void: _content.visible = false, &"Ghost"))


func _launch_range(mode: String, address: String, map := "range", match_mode := "ffa", port := 7777) -> void:
	GameState.net_launch = {"mode": mode, "address": address if address != "" else "127.0.0.1", "port": port, "map": map, "match": match_mode, "official": port != 7777}
	var mode_key := "mode.tdm" if match_mode == "tdm" else ""
	for pair: Array in LOBBY_MODES:
		if pair[0] == match_mode:
			mode_key = pair[1]
	var place := _map_name(map) if map != "range" else tr("range.title")
	if match_mode == "story":
		var sm := StoryMission.load_mission(_story_choice())
		place = _map_name(sm.map_name) if sm else _map_name("riyadh")
		GameState.net_launch["story"] = sm.id if sm else ""
		GameState.net_launch["map"] = sm.map_name if sm else map
	# The loading picture: a story mission's city, the map's own card, training's card, else the
	# owner's loading picture.
	var art := String(OwnerArt.MAP.get(map, OwnerArt.LOADING))
	if match_mode == "story":
		art = String(OwnerArt.MISSION.get(String(GameState.net_launch["map"]), art))
	elif map == "range":
		art = OwnerArt.MODE["training"]
	var lines := {"mode": tr(mode_key) if mode_key != "" else "", "place": place, "art": art}
	# A battle royale opens with the owner's video of the drop, a team mode with his lane fight, a
	# story mission with his rooftop radio (each skippable), then loads.
	var clip: String = {"op": "battle", "tdm": "tdm", "dom": "tdm", "kc": "tdm", "hp": "tdm", "cp": "tdm", "story": "story"}.get(match_mode, "")
	if clip != "" and map != "range":
		GameState.intro_clip = clip
		GameState.after_intro = func() -> void: GameState.go_loading(GameState.RANGE, lines)
		GameState.go_to(GameState.INTRO)
		return
	GameState.go_loading(GameState.RANGE, lines)


func _show_slots(mode: String) -> void:
	_mode = mode
	var box := _clear()
	box.add_child(UIKit.label("menu.slots_new" if mode == "new" else "menu.slots_load", &"Heading"))
	box.add_child(UIKit.label("menu.slots_hint_new" if mode == "new" else "menu.slots_hint_load", &"Caption"))
	for s in GameState.saves.list_slots():
		var slot: int = s["slot"]
		var text := Loc.fmt("menu.slot", {"n": slot}) + "  —  "
		if not s["exists"]:
			text += tr("menu.slot_empty")
		elif not s["ok"]:
			text += tr(s["error"])
		else:
			var sm: Dictionary = s["summary"]
			text += Loc.fmt("menu.slot_summary", {"name": str(sm.get("name", "?")), "level": int(sm.get("level", 1)), "age": int(sm.get("age", 18))})
		var b := UIKit.button(text, _on_slot.bind(slot, s))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if mode == "load" and not s["ok"]:
			b.disabled = true
		box.add_child(b)
		if mode == "new" and _confirm_slot == slot:
			var warn := UIKit.label("menu.overwrite_warn", &"Error")
			warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(warn)
			var r := UIKit.hbox(8)
			r.add_child(UIKit.button("menu.overwrite", func() -> void: _begin_new(slot), &"Primary"))
			r.add_child(UIKit.button("common.cancel", func() -> void:
				_confirm_slot = 0
				_show_slots("new"), &"Ghost"))
			box.add_child(r)
	box.add_child(UIKit.button("common.back", func() -> void:
		_confirm_slot = 0
		_content.visible = false, &"Ghost"))


func _on_slot(slot: int, info: Dictionary) -> void:
	if _mode == "new":
		if info["exists"] and _confirm_slot != slot:
			_confirm_slot = slot
			_show_slots("new")
		else:
			_begin_new(slot)
		return
	var err := GameState.load_game(slot)
	if err == "":
		GameState.go_to(GameState.WORLD)
	else:
		var box := _clear()
		box.add_child(UIKit.label(err, &"Error"))
		box.add_child(UIKit.button("common.back", func() -> void: _show_slots("load"), &"Ghost"))


func _begin_new(slot: int) -> void:
	_confirm_slot = 0
	GameState.active_slot = slot
	GameState.go_to(GameState.CREATION)
