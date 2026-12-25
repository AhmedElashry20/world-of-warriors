extends Control
## The lobby: a match in one tap ("Go": the chosen mode on the chosen map), the warrior's life (new
## game, continue, with a save-slot picker), the full list of online matches, settings, language.

var _content: PanelContainer
var _dim: ColorRect
## Over the lobby while a panel is open.
const DIM := Color(0.0, 0.0, 0.0, 0.55)
var _continue: Button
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
		_show_first_time.call_deferred()
	else:
		_show_news.call_deferred()
		_show_fall.call_deferred()
	var check := UpdateCheck.new()
	check.found.connect(_show_update)
	add_child(check)


## The game had closed by itself in the last match: said once, with a report to send if he likes.
func _show_fall() -> void:
	if ProblemReport.last_fall.is_empty() or not is_inside_tree():
		return
	var words := Loc.fmt("report.fell_body", {"place": _map_name(String(ProblemReport.last_fall.get("map", "")))})
	var card := NoteCard.make(tr("report.fell"), words, "report.copy", func() -> String:
		GameState.copy_report()
		return tr("report.copied_body"))
	card.closed.connect(func() -> void: ProblemReport.last_fall = {})
	add_child(UIKit.full_rect(card))


## A newer version is out (UpdateCheck), said once for each version: its page is opened if he wants.
func _show_update(news: Dictionary) -> void:
	if Settings.told_version == String(news["version"]):
		return
	Settings.set_value("told_version", String(news["version"]))
	var page := String(news["page"])
	var body := String(news["ar" if Settings.language == "ar" else "en"])
	add_child(UIKit.full_rect(NoteCard.make(Loc.fmt("update.title", {"v": news["version"]}),
		body if body != "" else tr("update.body"), "update.get" if page != "" else "", func() -> String:
			OS.shell_open(page)
			return "")))


## The lobby (laid out as the big phone shooters' lobbies are, in our own art): the soldier standing
## in the middle of a lit place; the profile top left, settings and language top right; the
## warrior's life and the side buttons (loadout, squad, challenges, every match) down the left; the
## modes down the right, the chosen map's card and a big Start at the bottom right. Left to right
## in both languages, as theirs are.
const LOBBY_MODES := [["training", "mode.training"], ["story", "mode.story"], ["tdm", "mode.tdm"], ["op", "mode.op"], ["cp", "mode.cp"], ["dom", "mode.dom"], ["kc", "mode.kc"], ["hp", "mode.hp"], ["case", "mode.case"], ["war", "mode.war"]]
## The owner's five modes, as the lobby's cards (id, title, one line under it): training; the
## battle (PUBG's: the plane, the drop, the circle); team against team (its kinds chosen under it:
## TEAM_KINDS); the case run (our sixth: one case, carried home); the war of armies (five chapters a city, WarCampaign); the story.
const LOBBY_CARDS := [["training", "mode.training", "mode.training_line"], ["op", "mode.battle", "mode.battle_line"],
	["team", "mode.team", "mode.team_line"], ["case", "mode.case", "mode.case_line"], ["war", "mode.war", "mode.war_line"], ["story", "mode.story", "mode.story_line"]]
const SQUAD_SIZES := [[1, "lobby.solo"], [2, "lobby.duo"], [4, "lobby.squad4"]]
const TEAM_KINDS := [["tdm", "mode.tdm"], ["dom", "mode.dom"], ["kc", "mode.kc"], ["hp", "mode.hp"], ["cp", "mode.cp"]]
var _chosen: Label
var _go: Button


func _build() -> void:
	_stage = LobbyStage.new()
	_stage.outfit = Settings.outfit
	_stage.places = Settings.lobby_squad - 1
	add_child(UIKit.full_rect(_stage))
	# A shade at the left and the bottom, so the writing reads over the scene.
	var shade := MenuShade.new()
	add_child(UIKit.full_rect(shade))
	# The squad's empty places beside the soldier, a "+" over each (as PUBG's lobby): a press opens
	# the squad screen, to send the code.
	_place_layer = Control.new()
	_place_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(_place_layer))
	for i in LobbyStage.SQUAD_AT.size():
		_place_layer.add_child(place_button(_show_squad))
	var frame := UIKit.full_rect(UIKit.margin(26, 18))
	_frame = frame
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
	var tools := UIKit.hbox(14)
	top.add_child(tools)
	# Round icons with a word under each (the owner, Dec 12: as easy on the eye as PUBG's).
	tools.add_child(RoundIcon.make("help", "menu.how_to_play", show_tutorial))
	tools.add_child(RoundIcon.make("gear", "menu.settings", _show_settings))
	_lang_icon = RoundIcon.make("globe", "", _toggle_language)
	_lang_icon.caption.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tools.add_child(_lang_icon)
	if OS.has_feature("pc"):
		tools.add_child(RoundIcon.make("power", "menu.quit", func() -> void: get_tree().quit()))

	var cols := UIKit.hbox(24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	# The left (as PUBG Mobile's lobby): the game's name and the warrior's life at the top; at the
	# bottom the one card that says what will be played ("mode – city", a tap opens the modes and
	# the cities together: the owner, Dec 12) and the big yellow Start under it, always on screen.
	var left := UIKit.vbox(10)
	left.custom_minimum_size.x = 360
	cols.add_child(left)
	left.add_child(lobby_logo(Loc.is_rtl()))
	var life := UIKit.hbox(8)
	left.add_child(life)
	var new_b := UIKit.button("menu.new_game", func() -> void: _show_slots("new"), &"Small")
	new_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	life.add_child(new_b)
	_continue = UIKit.button("menu.continue", func() -> void: _show_slots("load"), &"Small")
	_continue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	life.add_child(_continue)
	left.add_child(UIKit.spacer())
	# Playing with a friend in the same place, on one Wi-Fi or one phone's hotspot (LanRoom).
	var friend := UIKit.button("lan.play_friend", _show_local, &"Small")
	friend.name = "PlayFriend"
	left.add_child(friend)

	var map_box := PanelContainer.new()
	var frame_sb := UITheme.box(Color(0.1, 0.11, 0.12, 0.9), Color(UITheme.ACCENT, 0.55), 8, 0)
	frame_sb.content_margin_top = 0
	frame_sb.content_margin_bottom = 0
	map_box.add_theme_stylebox_override("panel", frame_sb)
	map_box.custom_minimum_size = Vector2(360, 104)
	map_box.clip_contents = true
	left.add_child(map_box)
	_map_card = TextureRect.new()
	_map_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_map_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := Control.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(art)
	art.add_child(UIKit.full_rect(_map_card))
	art.add_child(OwnerArt.shade(0.9))
	var open := Button.new()
	UIKit.press_feel(open, 0.97)
	open.flat = true
	open.focus_mode = Control.FOCUS_NONE
	open.pressed.connect(_show_picker)
	map_box.add_child(open)
	var on_pad := UIKit.margin(12, 8)
	on_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(on_pad)
	var on_card := UIKit.vbox(0)
	on_card.alignment = BoxContainer.ALIGNMENT_END
	on_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_pad.add_child(on_card)
	# A small "change" mark at the card's top corner, so it reads as a thing to tap.
	var change := UIKit.label("lobby.change", &"Caption")
	change.mouse_filter = Control.MOUSE_FILTER_IGNORE
	change.add_theme_color_override("font_color", UITheme.ACCENT)
	change.size_flags_vertical = Control.SIZE_EXPAND_FILL
	change.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	on_card.add_child(change)
	_chosen = UIKit.label("", &"Body", false)
	_chosen.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_chosen.add_theme_constant_override("outline_size", 6)
	_chosen.add_theme_font_override("font", UITheme.font(true))
	_chosen.add_theme_font_size_override("font_size", 23)
	_chosen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chosen.clip_text = true
	on_card.add_child(_chosen)
	_chosen_sub = UIKit.label("", &"Caption", false)
	_chosen_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_chosen_sub.add_theme_constant_override("outline_size", 5)
	_chosen_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_card.add_child(_chosen_sub)
	# (Arabic: the words at the card's right, where the eye starts.)
	if Loc.is_rtl():
		for l: Label in [change, _chosen, _chosen_sub]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_go = UIKit.button("lobby.go", _go_now, &"Primary")
	_go.custom_minimum_size = Vector2(360, 80)
	_go.add_theme_font_size_override("font_size", 36)
	# Its plate drawn under it (part 43: gold deepening down, a lit top edge, a shine now and then);
	# the button keeps only its word over it.
	var go_box := Control.new()
	go_box.custom_minimum_size = _go.custom_minimum_size
	left.add_child(go_box)
	go_box.add_child(UIKit.full_rect(GoPlate.make(_go)))
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		_go.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	go_box.add_child(UIKit.full_rect(_go))

	# The middle is the soldier.
	cols.add_child(UIKit.spacer())

	# The right: the lobby's icons along the bottom (loadout, wardrobe soon, squad, challenges, every
	# match), as the big phone shooters' row of small icons.
	var right := UIKit.vbox(10)
	cols.add_child(right)
	right.add_child(UIKit.spacer())
	var icons := UIKit.hbox(16)
	right.add_child(icons)
	for row: Array in [["bag", "lobby.loadout", _show_loadout], ["shirt", "wardrobe.title", _show_wardrobe], ["store", "lobby.shop", _open_shop],
			["squad", "lobby.squad", _show_squad], ["trophy", "challenges.title", _show_challenges], ["list", "lobby.all_matches_short", _show_range]]:
		var icon := RoundIcon.make(row[0], row[1], row[2])
		icons.add_child(icon)
		if row[0] == "store":
			_shop_icon = icon
	right.add_child(UIKit.label("v" + str(ProjectSettings.get_setting("application/config/version", "0.1.0")), &"Caption", false))

	# The performance box (Settings.perf_stats) in the lobby too, at the top in the middle over the
	# soldier (the owner, Dec 14: "مفيش ارقام": the numbers to read on his phone from the start).
	var perf := HudPerf.new()
	add_child(perf)
	var centre_perf := func() -> void: perf.position = Vector2(roundf((size.x - perf.size.x) * 0.5), 14.0)
	resized.connect(centre_perf)
	perf.resized.connect(centre_perf)
	centre_perf.call_deferred()

	# The open panel (settings, saves, the full list) over everything, in the middle: in the row it
	# pushed the modes off the screen.
	# The lobby dimmed behind an open panel (PUBG's), and a tap on the dim shuts it (as the phone's
	# Back): it lay on the bright yard with the lobby's buttons lit round it.
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = DIM
	_dim.visible = false
	_dim.gui_input.connect(func(e: InputEvent) -> void:
		if shuts_panel(e):
			_content.visible = false)
	add_child(UIKit.full_rect(_dim))
	var over := CenterContainer.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(over))
	_content = UIKit.panel()
	_content.custom_minimum_size.x = 460
	_content.visible = false
	over.add_child(_content)
	# Every panel opened here comes in softly (fade and a short rise).
	_content.visibility_changed.connect(func() -> void:
		_dim.visible = _content.visible
		if _content.visible:
			UIKit.fade_in(_content, 0.0))
	# A command-line launch can leave this scene before the deferred call runs.
	(func() -> void: if _go.is_inside_tree(): _go.grab_focus()).call_deferred()


## Whether a touch on the dim behind an open panel shuts it: a press (a finger down or a click),
## not a drag or a finger lifted.
static func shuts_panel(e: InputEvent) -> bool:
	return (e is InputEventMouseButton and (e as InputEventMouseButton).pressed) \
			or (e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed)


## The player's card: a badge with the initial, the name of the latest good save (a new warrior
## without one), and the player's own level over every mode (WarriorLevel) with how far to the
## next. A tap opens the challenges, where the level is told in full.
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
	var at := GameState.warrior_level()
	col.add_child(UIKit.label("%s · %s" % [Loc.fmt("level.short", {"n": int(at["level"])}), tr(WarriorLevel.title_key(int(at["level"])))], &"Caption", false))
	var bar := RewardUI.bar(int(at["into"]) if int(at["need"]) > 0 else 1, maxi(int(at["need"]), 1), RewardUI.GOLD, 5.0)
	bar.custom_minimum_size.x = 130
	col.add_child(bar)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and (e as InputEventMouseButton).pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			_show_challenges())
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


var _shop_icon: RoundIcon
var _stage: LobbyStage
var _place_layer: Control
var _frame: Control
var _wardrobe: Control
var _ward_slot := "top"


## The store (ShopScreen): as the wardrobe, over the soldier, the lobby's buttons aside while open.
func _show_shop(first_tab := "cities") -> void:
	if is_instance_valid(_wardrobe):
		_wardrobe.queue_free()
	var root := ShopScreen.make(_stage, first_tab)
	_wardrobe = root
	add_child(UIKit.full_rect(root))
	UIKit.fade_in(root, 0.0)
	_frame.visible = false
	_stage.close = true
	root.tree_exiting.connect(func() -> void:
		if is_instance_valid(_frame) and (_wardrobe == root or not is_instance_valid(_wardrobe)):
			_frame.visible = true
			_stage.close = false
			_stage.focus = ""
			_mark_icons())


## The wardrobe (the owner, Dec 12: "اللاعب بيلبس وعنده لبس"; as the big phone shooters' own):
## the soldier stays in the middle, wearing each choice as it is touched; the four slots down
## the left, their choices on the right. Kept as soon as chosen (the settings).
func _show_wardrobe() -> void:
	if is_instance_valid(_wardrobe):
		_wardrobe.queue_free()
	var root := Control.new()
	_wardrobe = root
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(root))
	UIKit.fade_in(root, 0.0)
	# The lobby's own buttons step aside while it is open: only the soldier and the wardrobe.
	_frame.visible = false
	_stage.close = true
	_stage.focus = _ward_slot
	root.tree_exiting.connect(func() -> void:
		ShopPictures.forget()
		if is_instance_valid(_stage):
			_stage.show_chute("")
		if is_instance_valid(_frame) and (_wardrobe == root or not is_instance_valid(_wardrobe)):
			_frame.visible = true
			_stage.close = false
			_stage.focus = "")
	var pad := UIKit.margin(26, 18)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(UIKit.full_rect(pad))
	pad.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var cols := UIKit.hbox(16)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(cols)

	# The left: the title, the slots as round icons, back.
	var left := _glass_panel()
	left.custom_minimum_size.x = 230
	cols.add_child(left)
	var lcol := UIKit.vbox(14)
	left.add_child(lcol)
	lcol.add_child(UIKit.label("wardrobe.title", &"Heading"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 14)
	lcol.add_child(grid)
	var choices := GridContainer.new()
	var slot_title := UIKit.label("", &"Eyebrow")
	var icons: Array[RoundIcon] = []
	for row: Array in [["sets", "outfit"], ["top", "shirt"], ["pants", "pants"], ["shoes", "boot"], ["head", "helmet"], ["face", "scarf"], ["gun", "gun"], ["chute", "chute"]]:
		var slot: String = row[0]
		var icon := RoundIcon.make(row[1], tr("wardrobe.slot_" + slot), func() -> void:
			_ward_slot = slot
			_stage.focus = slot
			for i in icons:
				i.set_selected(i.get_meta("slot") == slot)
			_fill_wardrobe(choices, slot_title))
		icon.set_meta("slot", slot)
		icon.set_selected(slot == _ward_slot)
		icons.append(icon)
		grid.add_child(icon)
	lcol.add_child(UIKit.spacer())
	var reset := UIKit.button("wardrobe.reset", func() -> void:
		Settings.outfit = Outfits.clean({})
		Settings.save_settings()
		_stage.dress(Settings.outfit)
		_fill_wardrobe(choices, slot_title), &"Small")
	lcol.add_child(reset)
	var back := UIKit.button("common.back", func() -> void: root.queue_free(), &"Primary")
	back.custom_minimum_size.y = 64
	lcol.add_child(back)

	# The middle: the soldier, turned by a finger dragged across him; a faint hint under him.
	var mid := UIKit.spacer()
	mid.mouse_filter = Control.MOUSE_FILTER_STOP
	mid.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenDrag:
			_stage.spin((e as InputEventScreenDrag).relative.x)
		elif e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
			_stage.spin((e as InputEventMouseMotion).relative.x))
	cols.add_child(mid)
	var spin_hint := UIKit.label("wardrobe.spin_hint", &"Caption")
	spin_hint.modulate.a = 0.7
	spin_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	spin_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	spin_hint.offset_top = -46
	spin_hint.offset_bottom = -22
	spin_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(spin_hint)

	# The right: the slot's choices, as colour cards.
	var right := _glass_panel()
	right.custom_minimum_size.x = 420
	cols.add_child(right)
	var rcol := UIKit.vbox(10)
	right.add_child(rcol)
	rcol.add_child(slot_title)
	choices.columns = 3
	choices.add_theme_constant_override("h_separation", 10)
	choices.add_theme_constant_override("v_separation", 10)
	rcol.add_child(SettingsPanel.in_scroll(choices, 0.0))
	_fill_wardrobe(choices, slot_title)


func _glass_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.07, 0.82)
	sb.border_color = Color(1, 1, 1, 0.14)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	return p


## The cards of the chosen slot: each choice's picture (ShopPictures) over its name, the worn one ringed.
func _fill_wardrobe(choices: GridContainer, slot_title: Label) -> void:
	slot_title.text = tr("wardrobe.slot_" + _ward_slot)
	# (The parachute shown over him while its colours are chosen, as in the store.)
	_stage.show_chute(String(Settings.outfit.get("chute", "default")) if _ward_slot == "chute" else "")
	if _ward_slot != "chute":
		_stage.close = true
		_stage.focus = _ward_slot
	for c in choices.get_children():
		c.queue_free()
	if _ward_slot == "sets":
		_fill_sets(choices, slot_title)
		return
	var worn := String(Settings.outfit.get(_ward_slot, "default"))
	var shop := GameState.shop_state()
	for choice: String in Outfits.choices(_ward_slot):
		# A store piece not owned: shown locked when something sells it, else left out (it comes
		# with an outfit).
		var locked := not Shop.can_wear(shop, _ward_slot, choice)
		var sold_by := Shop.seller("%s:%s" % [_ward_slot, choice]) if locked else ""
		if locked and sold_by == "":
			continue
		var b := Button.new()
		UIKit.press_feel(b, 0.97)
		b.custom_minimum_size = Vector2(122, 164)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.11, 0.12, 0.9)
		sb.set_corner_radius_all(10)
		sb.border_color = Color("e0b35a") if choice == worn else Color(1, 1, 1, 0.12)
		sb.set_border_width_all(3 if choice == worn else 1)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		var slot := _ward_slot
		b.add_child(ShopScreen.card_picture("%s:%s" % [slot, choice]))
		var name_l := UIKit.label(Outfits.label_key(choice), &"Caption")
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name_l.offset_top = -38.0
		name_l.offset_bottom = -8.0
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(name_l)
		if locked:
			_lock_badge(b, sold_by)
			b.pressed.connect(func() -> void: _show_shop("pass" if sold_by.begins_with("pass:") else ShopScreen.tab_of(sold_by)))
			choices.add_child(b)
			continue
		b.pressed.connect(func() -> void:
			Settings.outfit[slot] = choice
			Settings.outfit = Outfits.clean(Settings.outfit)
			Settings.save_settings()
			_stage.dress(Settings.outfit)
			_fill_wardrobe(choices, slot_title))
		choices.add_child(b)


## The whole outfits (Outfits.SETS) as cards: each one's picture over its name; a press dresses the soldier in all of it.
func _fill_sets(choices: GridContainer, slot_title: Label) -> void:
	var shop := GameState.shop_state()
	for name: String in Outfits.SETS:
		var o := Outfits.with_set(Settings.outfit, name)
		var locked := not Shop.can_wear_set(shop, name)
		var sold_by := Shop.seller("set:" + name) if locked else ""
		if locked and sold_by == "":
			continue
		var b := Button.new()
		UIKit.press_feel(b, 0.97)
		b.custom_minimum_size = Vector2(122, 164)
		b.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.11, 0.12, 0.9)
		sb.set_corner_radius_all(10)
		var on := o == Settings.outfit
		sb.border_color = Color("e0b35a") if on else Color(1, 1, 1, 0.12)
		sb.set_border_width_all(3 if on else 1)
		for st in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_child(ShopScreen.card_picture("set:" + name))
		var name_l := UIKit.label("wardrobe.set_" + name, &"Caption")
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		name_l.offset_top = -38.0
		name_l.offset_bottom = -8.0
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(name_l)
		if locked:
			_lock_badge(b, sold_by)
			b.pressed.connect(func() -> void: _show_shop("pass" if sold_by.begins_with("pass:") else ShopScreen.tab_of(sold_by)))
			choices.add_child(b)
			continue
		b.pressed.connect(func() -> void:
			Settings.outfit = o
			Settings.save_settings()
			_stage.dress(Settings.outfit)
			_fill_wardrobe(choices, slot_title))
		choices.add_child(b)


## A card's lock: dimmed, with where it is sold (its price, or the pass's level) over its colours.
func _lock_badge(b: Button, sold_by: String) -> void:
	b.modulate = Color(1, 1, 1, 0.72)
	var text := ""
	if sold_by.begins_with("pass:"):
		text = Loc.fmt("shop.locked_pass", {"tier": int(sold_by.get_slice(":", 2))})
	else:
		text = ShopScreen.price_text(Shop.catalog()["by_id"][sold_by])
	var tag := UIKit.label(text, &"Caption", false)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	tag.offset_top = 26.0
	tag.offset_bottom = 54.0
	tag.add_theme_color_override("font_color", Color("e0b35a"))
	tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	tag.add_theme_constant_override("outline_size", 6)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tag)


var _map_btn: Button
var _diff_btn: Button
var _map_card: TextureRect
var _chosen_sub: Label
var _picker: Control
var _lang_icon: RoundIcon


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


## The modes and the cities together, on one screen over the lobby (the owner, Dec 12: "the
## cities and the modes in one place you open", as PUBG Mobile's map screen): the modes as tabs
## along the top, under them the cards to pick from, each with its picture: the cities for the
## battle and team against team (with the team kinds as chips), the missions for the story, the
## range for training. Picking a card sets both and goes back to the lobby.
var _pick_tab := ""
var _pick_kind := ""


func _show_picker() -> void:
	if is_instance_valid(_picker):
		_picker.queue_free()
	_pick_tab = _card_of(Settings.lobby_mode)
	_pick_kind = Settings.lobby_mode if _pick_tab == "team" else "tdm"
	var root := Control.new()
	_picker = root
	add_child(UIKit.full_rect(root))
	_cover_stage(root)
	UIKit.fade_in(root, 0.0)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.045, 0.05, 0.97)
	root.add_child(UIKit.full_rect(dim))
	var pad := UIKit.margin(30, 18)
	root.add_child(UIKit.full_rect(pad))
	var col := UIKit.vbox(10)
	pad.add_child(col)
	var head := UIKit.hbox(12)
	col.add_child(head)
	var title := UIKit.label("lobby.pick_title", &"Heading")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	# The time of day, a press for the next (a story has its own, the training range is by day).
	var time := UIKit.button("", func() -> void: pass, &"Small")
	time.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	time.custom_minimum_size.x = 190
	var show_time := func() -> void:
		time.text = Loc.fmt("lobby.time", {"time": tr(MatchTime.name_key(Settings.lobby_time))})
	show_time.call()
	time.pressed.connect(func() -> void:
		Settings.set_value("lobby_time", MatchTime.next(Settings.lobby_time))
		show_time.call()
		_refresh())
	time.visible = not _pick_tab in ["story", "training"]
	head.add_child(time)
	var back := UIKit.button("common.back", func() -> void: root.queue_free(), &"Small")
	back.custom_minimum_size.x = 120
	head.add_child(back)
	# The modes, as tabs.
	var tabs := UIKit.hbox(6)
	col.add_child(tabs)
	var group := ButtonGroup.new()
	var body := UIKit.vbox(8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for card: Array in LOBBY_CARDS:
		var id: String = card[0]
		var t := UIKit.button(card[1], func() -> void:
			_pick_tab = id
			time.visible = not id in ["story", "training"]
			_fill_picker(body, root), &"Tab")
		t.toggle_mode = true
		t.button_group = group
		t.button_pressed = id == _pick_tab
		t.custom_minimum_size = Vector2(150, 46)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(t)
	col.add_child(body)
	_fill_picker(body, root)


## The picker's cards for its tab.
func _fill_picker(body: VBoxContainer, root: Control) -> void:
	for c in body.get_children():
		c.queue_free()
	var line_key := ""
	for card: Array in LOBBY_CARDS:
		if card[0] == _pick_tab:
			line_key = card[2]
	var line := UIKit.label(tr(line_key), &"Caption", false)
	body.add_child(line)
	# The war: the chosen city's next chapter, its title and its story, before the cities.
	if _pick_tab == "war":
		body.add_child(_war_brief(Settings.lobby_map if Settings.lobby_map in CityMap.CITIES else String(CityMap.CITIES[0])))
	# Team against team: which kind (chips), before the city.
	if _pick_tab == "team":
		var kinds := UIKit.hbox(6)
		body.add_child(kinds)
		var kg := ButtonGroup.new()
		for pair: Array in TEAM_KINDS:
			var kind: String = pair[0]
			var k := UIKit.button(pair[1], func() -> void: _pick_kind = kind, &"Tab")
			k.toggle_mode = true
			k.button_group = kg
			k.button_pressed = _pick_kind == kind
			k.add_theme_font_size_override("font_size", 15)
			kinds.add_child(k)
	# The battle: alone, a pair or a squad of four (the owner, Dec 12), before the city.
	if _pick_tab == "op":
		var sizes := UIKit.hbox(6)
		body.add_child(sizes)
		var sg := ButtonGroup.new()
		for pair: Array in SQUAD_SIZES:
			var n: int = pair[0]
			var k := UIKit.button(pair[1], func() -> void: Settings.set_value("lobby_squad", n), &"Tab")
			k.toggle_mode = true
			k.button_group = sg
			k.button_pressed = Settings.lobby_squad == n
			k.add_theme_font_size_override("font_size", 15)
			sizes.add_child(k)
	# The story: its difficulty, before the mission.
	if _pick_tab == "story":
		var diff := UIKit.button("", func() -> void: pass, &"Small")
		diff.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var show_diff := func() -> void:
			diff.text = Loc.fmt("lobby.difficulty", {"level": tr(DifficultyLevels.name_key(Settings.story_difficulty))})
		show_diff.call()
		diff.pressed.connect(func() -> void:
			Settings.set_value("story_difficulty", DifficultyLevels.next_id(Settings.story_difficulty))
			show_diff.call())
		diff.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		body.add_child(diff)
	# The battle and team against team: the cities on a map of the region (the owner, Dec 12).
	if _pick_tab in ["op", "team"]:
		_fill_region(body, root)
		return
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 14
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	match _pick_tab:
		"training":
			grid.add_child(_pick_card(String(OwnerArt.MODE.get("training", "")), tr("mode.training"), tr("lobby.range"),
				Settings.lobby_mode == "training", func() -> void:
					Settings.set_value("lobby_mode", "training")
					root.queue_free()))
		"war":
			# Each city a campaign: its picture, and how far its liberation has gone.
			for map: String in CityMap.CITIES:
				var names := city_names(map)
				var won := WarCampaign.won_in(Settings.war_progress, map)
				var sub := tr("war.liberated") if won >= WarCampaign.CHAPTERS else Loc.fmt("war.chapter_of", {"n": won + 1, "all": WarCampaign.CHAPTERS})
				# (Two Riyadhs, two Jeddahs: the district tells them apart.)
				if String(names[1]) != "":
					sub = String(names[1]) + " · " + sub
				var on := Settings.lobby_map == map and Settings.lobby_mode == "war"
				grid.add_child(_pick_card(map_picture(map), String(names[0]), sub, on, func() -> void:
					Settings.set_value("lobby_map", map)
					Settings.set_value("lobby_mode", "war")
					root.queue_free(), false, ChapterPips.make(won, WarCampaign.CHAPTERS)))
		"story":
			for id: String in StoryMission.open_ids(Settings.story_done.split(",", false)):
				var sm := StoryMission.load_mission(id)
				if sm == null:
					continue
				var pic := String(OwnerArt.MISSION.get(sm.map_name, map_picture(sm.map_name)))
				if pic == "":
					pic = String(OwnerArt.MODE["story"])
				grid.add_child(_pick_card(pic, tr(sm.title_key), tr("story.chapter_short.%d" % sm.chapter),
					Settings.lobby_mode == "story" and id == _story_choice(), func() -> void:
						Settings.set_value("lobby_story", id)
						Settings.set_value("lobby_mode", "story")
						root.queue_free()))
		_:
			for map: String in maps():
				var names := city_names(map)
				var on := Settings.lobby_map == map and _card_of(Settings.lobby_mode) == _pick_tab
				grid.add_child(_pick_card(map_picture(map), String(names[0]), String(names[1]), on, func() -> void:
					Settings.set_value("lobby_map", map)
					Settings.set_value("lobby_mode", _pick_kind if _pick_tab == "team" else _pick_tab)
					root.queue_free()))
	_drags_scroll.call_deferred(grid)


## The cities as a map of the region (the owner, Dec 12: "instead of the cities as squares, a
## map, and he picks the place"): the map with a pin per city; beside it the chosen city's
## districts as cards with their pictures, a tap on one plays there.
func _fill_region(body: VBoxContainer, root: Control) -> void:
	var row := UIKit.hbox(12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var map := RegionMap.new()
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var frame := PanelContainer.new()
	var frame_sb := UITheme.box(Color(0.03, 0.04, 0.05, 1.0), Color(1, 1, 1, 0.14), 8, 0)
	frame.add_theme_stylebox_override("panel", frame_sb)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio = 2.6
	frame.clip_contents = true
	frame.add_child(map)
	row.add_child(frame)
	var side := UIKit.vbox(6)
	side.custom_minimum_size.x = 330
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(side)
	map.set_maps(maps(), city_names)
	map.city_picked.connect(func(city: String) -> void: _fill_districts(side, map, city, root))
	var now := RegionMap.city_of(Settings.lobby_map)
	if not map.cities.has(now):
		now = String(map.cities.keys()[0]) if not map.cities.is_empty() else ""
	map.pick(now, false)


## The districts of `city` beside the map.
func _fill_districts(side: VBoxContainer, map: RegionMap, city: String, root: Control) -> void:
	for c in side.get_children():
		c.queue_free()
	if not map.cities.has(city):
		side.add_child(UIKit.label("lobby.map_hint", &"Caption"))
		return
	var ids: Array = map.cities[city]["maps"]
	var title := UIKit.label(String(map.cities[city]["name"]), &"Heading", false)
	side.add_child(title)
	var n := ids.size()
	var count := tr("lobby.districts_1") if n == 1 else (tr("lobby.districts_2") if n == 2 else Loc.fmt("lobby.districts_n", {"n": n}))
	var sub := UIKit.label(count + "  ·  " + tr("lobby.map_hint"), &"Caption", false)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	side.add_child(sub)
	if Loc.is_rtl():
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 14
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(scroll)
	var list := UIKit.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for map_id: String in ids:
		var names := city_names(map_id)
		var on := Settings.lobby_map == map_id and _card_of(Settings.lobby_mode) == _pick_tab
		var card := _pick_card(map_picture(map_id), String(names[1]) if String(names[1]) != "" else String(names[0]), String(names[0]) if String(names[1]) != "" else "", on, func() -> void:
			Settings.set_value("lobby_map", map_id)
			Settings.set_value("lobby_mode", _pick_kind if _pick_tab == "team" else _pick_tab)
			root.queue_free())
		card.custom_minimum_size.y = 128 if n > 2 else 160
		list.add_child(card)
	UIKit.fade_in(list, 8.0)
	_drags_scroll.call_deferred(list)


## The lobby's 3D scene stops drawing while a full screen (the picker, the settings) covers it,
## and comes back when that closes: every draw call it saves is the phone's.
func _cover_stage(screen: Control) -> void:
	# (The lobby's own buttons and words too: they only showed faintly through.)
	var under: Array[CanvasItem] = []
	for c: CanvasItem in [_stage, _frame]:
		if is_instance_valid(c):
			c.visible = false
			under.append(c)
	screen.tree_exiting.connect(func() -> void:
		if is_instance_valid(_picker) and _picker != screen and not _picker.is_queued_for_deletion():
			return
		for c: CanvasItem in under:
			if is_instance_valid(c):
				c.visible = true)


## (The tools' and old callers' name for the picker.)
func _show_cities() -> void:
	_show_picker()


## A card in the picker: its picture, its name big and a line under it; a gold frame on the one
## chosen now; greyed when `locked`.
## The war's next chapter in `city`: its title, its story (the Grey Legion holds the city; the
## Shield Force takes it back) and how many chapters are won, as a panel over the cities.
func _war_brief(city: String) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(0, 0, 0, 0.45), Color(0.886, 0.69, 0.29, 0.35), 8, 12))
	var col := UIKit.vbox(4)
	panel.add_child(col)
	var won := WarCampaign.won_in(Settings.war_progress, city)
	var chapter := WarCampaign.next_chapter(Settings.war_progress, city)
	var name := String(city_names(city)[0])
	var title := UIKit.label(Loc.fmt("war.city_free", {"city": name}) if won >= WarCampaign.CHAPTERS else tr(WarCampaign.title_key(chapter)), &"Body", false)
	title.add_theme_color_override("font_color", UITheme.ACCENT)
	title.add_theme_font_size_override("font_size", 19)
	col.add_child(title)
	var story := UIKit.label(Loc.fmt(WarCampaign.story_key(chapter), {"city": name}), &"Caption", false)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(story)
	for l: Label in [title, story]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Loc.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
	return panel


func _pick_card(picture: String, name_text: String, sub: String, selected: bool, on_press: Callable, locked := false, extra: Control = null) -> Button:
	var b := Button.new()
	UIKit.press_feel(b, 0.97)
	b.custom_minimum_size = Vector2(0, 150)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_contents = true
	b.focus_mode = Control.FOCUS_NONE
	var art := OwnerArt.cover(picture) if picture != "" else null
	if art:
		if locked:
			art.modulate = Color(0.4, 0.4, 0.4)
		b.add_child(art)
	b.add_child(OwnerArt.shade(0.92))
	if selected:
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
	var big := UIKit.label(name_text, &"Body", false)
	big.add_theme_font_override("font", UITheme.font(true))
	big.add_theme_font_size_override("font_size", 21)
	var small := UIKit.label(sub, &"Caption", false)
	for l: Label in [big, small]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.clip_text = true
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 5)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Loc.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(l)
	small.visible = sub != ""
	if extra:
		extra.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(extra)
	b.pressed.connect(on_press)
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
	# The war: its city's next chapter, a control-point fight at that chapter's landmark.
	if Settings.lobby_mode == "war":
		var city := Settings.lobby_map if Settings.lobby_map in CityMap.CITIES else String(CityMap.CITIES[0])
		_launch_range("host", "", city, "cp", 7777, WarCampaign.next_chapter(Settings.war_progress, city))
		return
	_launch_range("host", "", Settings.lobby_map, Settings.lobby_mode)


var _team_kinds: HBoxContainer


## The card of mode `card` ([id, title, line]): its title big, its line under it; the war's
## locked ("soon"). Chosen, it sets the lobby's mode (team: its first kind unless one is on).
func _mode_card(card: Array, group: ButtonGroup) -> Button:
	var id: String = card[0]
	var b := Button.new()
	UIKit.press_feel(b, 0.97)
	# (The war, not built yet, is not chosen: a tap plays its video, the owner's column entering a
	# city, then comes back to the lobby.)
	b.toggle_mode = true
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
			art.modulate = Color.WHITE if on else Color(0.62, 0.62, 0.62)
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
	var line := UIKit.label(tr(card[2]), &"Caption", false)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l: Label in [title, line]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Loc.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(l)
	b.pressed.connect(func() -> void:
		if id == "team":
			if not Settings.lobby_mode in TEAM_KINDS.map(func(p: Array) -> String: return p[0]):
				Settings.set_value("lobby_mode", "tdm")
		else:
			if id == "war" and not Settings.lobby_map in CityMap.CITIES:
				Settings.set_value("lobby_map", CityMap.CITIES[0])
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
	_mark_icons()
	# Under the globe: the other language, in its own words.
	_lang_icon.caption.text = "English" if Settings.language == "ar" else "العربية"
	var mode_key := "mode.tdm"
	for pair: Array in LOBBY_MODES:
		if pair[0] == Settings.lobby_mode:
			mode_key = pair[1]
	# The card says what Start will play: "mode – city" (the owner, Dec 12), the district under it;
	# a story: its mission, with the difficulty under it; training: the range.
	var names := city_names(Settings.lobby_map)
	var dash := " – "
	if Settings.lobby_mode == "story":
		_chosen.text = tr("mode.story") + dash + _story_title()
		_chosen_sub.text = Loc.fmt("lobby.difficulty", {"level": tr(DifficultyLevels.name_key(Settings.story_difficulty))})
	elif Settings.lobby_mode == "training":
		_chosen.text = tr("mode.training") + dash + tr("lobby.range")
		_chosen_sub.text = ""
	elif Settings.lobby_mode == "war":
		var chapter := WarCampaign.next_chapter(Settings.war_progress, Settings.lobby_map)
		_chosen.text = tr("mode.war") + dash + String(names[0])
		_chosen_sub.text = tr(WarCampaign.title_key(chapter))
	else:
		var mode_name := tr("mode.battle") if Settings.lobby_mode == "op" else tr(mode_key)
		_chosen.text = mode_name + dash + String(names[0])
		_chosen_sub.text = String(names[1])
	if Settings.lobby_time != "any" and _chosen_sub.text != "" and Settings.lobby_mode != "story":
		_chosen_sub.text += " · " + tr(MatchTime.name_key(Settings.lobby_time))
	if _map_card:
		var card_map := Settings.lobby_map
		if Settings.lobby_mode == "story":
			var sm := StoryMission.load_mission(_story_choice())
			card_map = sm.map_name if sm else card_map
		# (A mission's city has its own picture, else the map's card, else the story's.)
		var card := String(OwnerArt.MISSION.get(card_map, OwnerArt.MAP.get(card_map, OwnerArt.MODE["story"]))) if Settings.lobby_mode == "story" else map_picture(card_map)
		if Settings.lobby_mode == "training":
			card = OwnerArt.MODE["training"]
		_map_card.texture = load(card) if card != "" and ResourceLoader.exists(card) else null
	if _team_kinds:
		_team_kinds.visible = _card_of(Settings.lobby_mode) == "team"
	var any_ok := false
	for s in GameState.saves.list_slots():
		any_ok = any_ok or s["ok"]
	# (Away with no save to go on with, the new game across the row: a dead grey button only
	# said "not yet".)
	_continue.disabled = not any_ok
	_continue.visible = any_ok
	if _content.visible and _mode != "":
		_show_slots(_mode)


func _toggle_language() -> void:
	Settings.set_value("language", "en" if Settings.language == "ar" else "ar")


## A row of buttons, one per match mode, hosting map `map` in it (team match first; then the
## combat operation and Call of Duty's Domination, Kill Confirmed and Hardpoint).
func _mode_row(map: String) -> HBoxContainer:
	var row := UIKit.hbox(6)
	for pair: Array in [["tdm", "mode.tdm"], ["op", "mode.op"], ["dom", "mode.dom"], ["kc", "mode.kc"], ["hp", "mode.hp"], ["cp", "mode.cp"], ["case", "mode.case"]]:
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
	# (Ending above the round buttons along the lobby's foot: at 82% it ran over them.)
	scroll.custom_minimum_size.y = minf(get_viewport().get_visible_rect().size.y * 0.7, 640.0)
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


## The first time of all: a minute on the training ground, or into the lobby (FirstTimeCard).
func _show_first_time() -> void:
	var c := FirstTimeCard.new()
	c.chosen.connect(func(train: bool) -> void:
		if train:
			_launch_range("host", "", "range", "ffa", 7777, 0, {"first": true}))
	add_child(UIKit.full_rect(c))


## The how-to-play pages over the lobby.
func show_tutorial() -> void:
	var t := TutorialPanel.new()
	add_child(UIKit.full_rect(t))


func _show_settings() -> void:
	# Over the whole lobby (as the big phone shooters' settings): a dark glass panel, the categories
	# down the side, the page of rows beside them.
	if is_instance_valid(_picker):
		_picker.queue_free()
	var root := Control.new()
	_picker = root
	add_child(UIKit.full_rect(root))
	_cover_stage(root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.035, 0.04, 0.97)
	root.add_child(UIKit.full_rect(dim))
	var pad := UIKit.margin(30, 18)
	root.add_child(UIKit.full_rect(pad))
	var s := SettingsPanel.new()
	s.side_list = true
	s.closed.connect(func() -> void: root.queue_free())
	pad.add_child(s)


## The squad (Squads), as the shooters' "team up": make a code and send it to friends, or type a
## friend's. Everyone with the same code who joins the same team match lands on one team (up to
## the team's size); the code stays in the Settings until the player leaves the squad.
func _show_squad() -> void:
	# (A code finds friends on a server. With none, they play from one Wi-Fi or hotspot.)
	if not OfficialServers.any():
		_show_local()
		return
	_mode = ""
	var box := _clear()
	box.add_child(UIKit.label("squad.title", &"Heading"))
	box.add_child(UIKit.button("lan.play_friend", _show_local, &"Primary"))
	var hint := UIKit.label("squad.hint", &"Caption")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var have := Settings.squad_code != ""
	# The squad's four places (PUBG's lobby): you in the first, an open place with a "+" in the
	# others that makes (or copies) the code to send. It was "No squad" in big letters alone.
	box.add_child(squad_slots(_player_name(), func() -> void:
		if Settings.squad_code != "":
			_squad_copy()
		else:
			_squad_make()))
	var code := UIKit.label(Settings.squad_code if have else tr("squad.none"), &"ValuePill" if have else &"Caption", false)
	code.name = "Code"
	code.layout_direction = Control.LAYOUT_DIRECTION_LTR
	code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if have:
		code.add_theme_font_size_override("font_size", 24)
		code.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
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


## A friend's room (LanRoom): the place and kind a room plays (the lobby's when it is a battle or a
## team match on a city, else the battle in the first city), and the squad size it plays at (at
## least two: the friend is on the host's team).
static func local_match(lobby_map: String, lobby_mode: String, squad: int) -> Dictionary:
	var kinds := ["op", "tdm", "dom", "kc", "hp", "cp", "case"]
	var m := lobby_mode if lobby_mode in kinds else "op"
	var where := lobby_map if lobby_map in CityMap.CITIES else String(CityMap.CITIES[0])
	return {"map": where, "match": m, "squad": maxi(squad, 2)}


var _local_list: VBoxContainer
var _local_listen: LanRoom


## Playing with a friend in the same place (the owner, Dec 17: on one Wi-Fi, or one phone's hotspot
## with no internet): open a room on this phone, or join one heard on the network (each with its
## place and players), or type the address the host's screen shows.
func _show_local() -> void:
	_mode = ""
	var box := _clear()
	box.add_child(UIKit.label("lan.play_friend", &"Heading"))
	var hint := UIKit.label("lan.hint", &"Caption")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var lm := local_match(Settings.lobby_map, Settings.lobby_mode, Settings.lobby_squad)
	var open := UIKit.button(Loc.fmt("lan.open_room", {"what": _local_title(lm["map"], lm["match"])}), _host_local, &"Primary")
	open.name = "OpenRoom"
	box.add_child(open)
	var ip := LanRoom.own_address()
	var mine := UIKit.label(Loc.fmt("lan.your_address", {"ip": ip}) if ip != "" else tr("lan.no_network"), &"Caption", false)
	mine.layout_direction = Control.LAYOUT_DIRECTION_LTR if ip != "" else Control.LAYOUT_DIRECTION_INHERITED
	box.add_child(mine)
	box.add_child(UIKit.label("lan.rooms_near", &"Eyebrow"))
	_local_list = UIKit.vbox(8)
	_local_list.name = "Rooms"
	box.add_child(_local_list)
	# The listening lives under the panel: freed with it when the panel changes or shuts.
	_local_listen = LanRoom.new()
	_local_listen.name = "Listen"
	box.add_child(_local_listen)
	var heard := _local_listen.start_listen()
	_local_listen.rooms_changed.connect(_fill_rooms)
	_fill_rooms(heard)
	box.add_child(UIKit.label("lan.by_address", &"Eyebrow"))
	var row := UIKit.hbox(8)
	box.add_child(row)
	var addr := LineEdit.new()
	addr.name = "Address"
	addr.placeholder_text = "192.168.1.5"
	addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr.layout_direction = Control.LAYOUT_DIRECTION_LTR
	addr.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	row.add_child(addr)
	var bad := UIKit.label("lan.bad_address", &"Caption")
	bad.visible = false
	row.add_child(UIKit.button("range.join", func() -> void:
		var typed := addr.text.strip_edges()
		bad.visible = not LanRoom.is_lan(typed) and typed != "127.0.0.1"
		if not bad.visible:
			_join_local(typed, {})))
	box.add_child(bad)
	box.add_child(UIKit.button("common.back", func() -> void: _content.visible = false, &"Ghost"))


## A room's place and kind as words ("الرياض · المعركة").
func _local_title(map: String, match_mode: String) -> String:
	var kind := ""
	for pair: Array in LOBBY_MODES:
		if pair[0] == match_mode:
			kind = tr(pair[1])
	if match_mode == "op":
		kind = tr("mode.battle")
	return _map_name(map) + (" · " + kind if kind != "" else "")


## The rooms heard now, each with its Join; "looking" while there are none (or that the listening
## could not start: another copy of the game on this device has the port).
func _fill_rooms(listening := true) -> void:
	if _local_list == null or not is_instance_valid(_local_list):
		return
	for c in _local_list.get_children():
		c.queue_free()
	var rooms: Dictionary = _local_listen.rooms if _local_listen and is_instance_valid(_local_listen) else {}
	if rooms.is_empty():
		var looking := UIKit.label("lan.looking" if listening else "lan.cant_listen", &"Caption")
		looking.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_local_list.add_child(looking)
		return
	for at: String in rooms:
		var room: Dictionary = rooms[at]
		var card := UIKit.panel(&"SettingRow")
		var line := UIKit.hbox(8)
		card.add_child(line)
		var words := UIKit.label(Loc.fmt("lan.room_line", {"what": _local_title(room["map"], room["match"]), "n": room["n"], "name": room["name"]}), &"Body", false)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		words.clip_text = true
		line.add_child(words)
		if int(room["v"]) != LanRoom.protocol():
			line.add_child(UIKit.label("lan.other_version", &"Caption"))
		else:
			line.add_child(UIKit.button("range.join", _join_local.bind(at, room), &"Primary"))
		_local_list.add_child(card)


## Opens a room on this phone: hosts the match (and plays in it) and says so on the network.
func _host_local() -> void:
	var lm := local_match(Settings.lobby_map, Settings.lobby_mode, Settings.lobby_squad)
	var code := Squads.clean(Settings.squad_code)
	if code == "":
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		code = Squads.make_code(rng)
	_launch_range("host", "", lm["map"], lm["match"], 7777, 0, {"lan": true, "squad_code": code, "squad": lm["squad"]})


## Joins the room at `at` (heard: `room`, with its port and squad code; typed: {}, the game's port
## and the squad code the host gives at the hello is not known, so the lobby's own).
func _join_local(at: String, room: Dictionary) -> void:
	var extra := {"lan": true}
	if String(room.get("code", "")) != "":
		extra["squad_code"] = room["code"]
	_launch_range("client", at, String(room.get("map", "range")), String(room.get("match", "ffa")), int(room.get("port", 7777)), 0, extra)


## A squad's places (up to four land on one team: Squads), and one place's size (px).
const SQUAD_PLACES := 4
const SLOT_SIZE := Vector2(96, 112)


## The squad's four places side by side: `name` in the first (a gold badge with its first letter),
## an open place with a "+" in each of the others; a press on an open one runs `on_open`.
static func squad_slots(name: String, on_open: Callable) -> HBoxContainer:
	var row := UIKit.hbox(10)
	row.name = "Slots"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in SQUAD_PLACES:
		var slot := UIKit.panel(&"SettingRow")
		slot.name = "Slot%d" % i
		slot.custom_minimum_size = SLOT_SIZE
		var col := UIKit.vbox(6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_child(col)
		var mark := Label.new()
		mark.custom_minimum_size = Vector2(52, 52)
		mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var ring := StyleBoxFlat.new()
		ring.set_corner_radius_all(26)
		ring.anti_aliasing = true
		var words: Label
		if i == 0:
			mark.text = name.substr(0, 1)
			mark.add_theme_font_size_override("font_size", 26)
			ring.bg_color = UITheme.ACCENT
			mark.add_theme_color_override("font_color", Color(0.1, 0.08, 0.05))
			words = UIKit.label(name, &"Body", false)
		else:
			mark.text = "+"
			mark.add_theme_font_size_override("font_size", 30)
			ring.bg_color = Color(1, 1, 1, 0.04)
			ring.set_border_width_all(1)
			ring.border_color = Color(1, 1, 1, 0.22)
			mark.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
			words = UIKit.label("squad.open", &"Caption")
			slot.mouse_filter = Control.MOUSE_FILTER_STOP
			slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			slot.gui_input.connect(func(e: InputEvent) -> void:
				if shuts_panel(e):
					on_open.call())
		mark.add_theme_stylebox_override("normal", ring)
		col.add_child(mark)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.clip_text = true
		words.custom_minimum_size.x = SLOT_SIZE.x - 16.0
		col.add_child(words)
		row.add_child(slot)
	return row


## The player's name, from the latest good save ("New warrior" without one).
## Who boards the plane (the boarding scene's `start(squad)`): you first with your outfit, then a
## place for each mate the lobby's squad size holds.
func boarding_squad() -> Array:
	var out: Array = [{"name": _player_name(), "me": true, "outfit": Settings.outfit}]
	for i in maxi(Settings.lobby_squad - 1, 0):
		out.append({"name": "", "me": false, "outfit": {}})
	return out


func _player_name() -> String:
	if GameState.saves:
		for s in GameState.saves.list_slots():
			if s["ok"]:
				return str(s["summary"].get("name", tr("lobby.new_warrior")))
	return tr("lobby.new_warrior")


## Daily and weekly challenges, the player's level and the days of play (ChallengesScreen), over the
## lobby as the store is.
func _show_challenges() -> void:
	_mode = ""
	_content.visible = false
	if is_instance_valid(_wardrobe):
		_wardrobe.queue_free()
	var root := ChallengesScreen.new()
	_wardrobe = root
	root.wants_shop.connect(_show_shop)
	# (The city of the day: the lobby's card set to it, ready to start in the mode chosen there.)
	root.wants_city.connect(func(map: String) -> void:
		Settings.lobby_map = map
		if Settings.lobby_mode in ["story", "training"]:
			Settings.lobby_mode = "op"
		Settings.save_settings()
		_refresh()
		root.queue_free())
	add_child(UIKit.full_rect(root))
	UIKit.fade_in(root, 0.0)
	_frame.visible = false
	root.tree_exiting.connect(func() -> void:
		if is_instance_valid(_frame) and (_wardrobe == root or not is_instance_valid(_wardrobe)):
			_frame.visible = true)


## The levels reached since the lobby was last seen, once (LevelCard), and the marks on the icons
## with something ready to take.
func _show_news() -> void:
	if not is_inside_tree():
		return
	var news := GameState.take_level_news()
	if not news.is_empty():
		add_child(UIKit.full_rect(LevelCard.make(news)))
		GameState.ui_sound("confirm")


## The store from its icon: at the season when a reward waits there, else at the cities.
func _open_shop() -> void:
	_show_shop("pass" if GameState.shop_waiting() > 0 else "cities")


func _mark_icons() -> void:
	if is_instance_valid(_shop_icon):
		RewardUI.mark(_shop_icon._button, GameState.shop_waiting())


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
	# Every place as a card with its picture and its modes under it (PUBG Mobile's mode screen):
	# it was a test page, the address of this computer on top and a bare line of text a city.
	box.add_child(UIKit.label("lobby.all_matches", &"Heading"))
	box.add_child(match_card("town", tr("lobby.town")))
	for city: String in CityMap.CITIES:
		if CityMap.load_data(city).is_empty():
			continue
		box.add_child(match_card(city, _map_name(city)))
	# (On a phone, the way to a friend beside him; the bare address box is for trying the game on a computer.)
	if Quality.is_phone():
		box.add_child(UIKit.button("lan.play_friend", _show_local, &"Primary"))
		box.add_child(UIKit.button("common.back", func() -> void: _content.visible = false, &"Ghost"))
		return
	# Playing over this computer's network (two windows, or two devices at home) at the foot.
	box.add_child(UIKit.label("range.lan", &"Eyebrow"))
	var cap := UIKit.label("range.menu_hint", &"Caption")
	cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(cap)
	var hosts := UIKit.hbox(8)
	box.add_child(hosts)
	for b: Button in [UIKit.button("range.host_town", func() -> void: _launch_range("host", "", "town"), &"Ghost"),
			UIKit.button("range.host", func() -> void: _launch_range("host", ""), &"Ghost")]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hosts.add_child(b)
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


## The picture band's height on a place's card (px).
const CARD_ART_H := 70.0


## A place's card in the match list: its picture (the owner's, else a dark band) with its name over
## the foot of it, and a button a mode under it (the team match lit).
func match_card(map: String, title: String) -> PanelContainer:
	var card := UIKit.panel(&"SettingRow")
	card.name = "Card_" + map
	var col := UIKit.vbox(8)
	card.add_child(col)
	var band := Control.new()
	band.custom_minimum_size.y = CARD_ART_H
	band.clip_contents = true
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(band)
	var art := OwnerArt.cover(String(OwnerArt.MAP.get(map, OwnerArt.LOADING if map == "town" else "")))
	if art:
		band.add_child(art)
	else:
		var plain := ColorRect.new()
		plain.color = Color(0.16, 0.13, 0.09)
		plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.add_child(UIKit.full_rect(plain))
	band.add_child(OwnerArt.shade(0.85))
	var name_l := UIKit.label(title, &"Heading", false)
	name_l.add_theme_font_size_override("font_size", 20)
	name_l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	name_l.offset_top = -32.0
	name_l.offset_left = 12.0
	name_l.offset_right = -12.0
	name_l.offset_bottom = -4.0
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	band.add_child(name_l)
	col.add_child(_mode_row(map))
	return card


## The lobby's corner logo (the owner, Dec 14: the game's name as a good logo, cut out): the
## emblem, and beside it the name (the gold Arabic name in Arabic; in English the emblem carries
## the name, with the title beside it in gold).
static func lobby_logo(arabic: bool) -> HBoxContainer:
	var row := UIKit.hbox(10)
	row.name = "Logo"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var emblem := TextureRect.new()
	emblem.name = "Emblem"
	emblem.texture = load(OwnerArt.LOGO_CUT) if ResourceLoader.exists(OwnerArt.LOGO_CUT) else null
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.custom_minimum_size = Vector2(78, 76)
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(emblem)
	if arabic and ResourceLoader.exists(OwnerArt.LOGO_NAME_AR):
		var name_t := TextureRect.new()
		name_t.name = "Name"
		name_t.texture = load(OwnerArt.LOGO_NAME_AR)
		name_t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		name_t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		name_t.custom_minimum_size = Vector2(200, 52)
		name_t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_t)
	else:
		var title := UIKit.label("game.title", &"Title")
		title.name = "Name"
		title.add_theme_font_size_override("font_size", 30)
		title.add_theme_color_override("font_color", UITheme.ACCENT)
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(title)
	return row


## A squad place's "+" (as PUBG's lobby marks an empty place beside you): a round dark button with a
## gold rim, 52 px, that opens the squad screen.
static func place_button(on_press: Callable) -> Button:
	var b := Button.new()
	b.name = "Place"
	b.text = "+"
	b.custom_minimum_size = Vector2(52, 52)
	b.size = Vector2(52, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 30)
	b.add_theme_color_override("font_color", UITheme.ACCENT)
	b.add_theme_color_override("font_hover_color", Color(1, 0.9, 0.6))
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := UITheme.box(Color(0.05, 0.055, 0.06, 0.62 if st == "normal" else 0.8), Color(UITheme.ACCENT, 0.85), 26, 0, 2)
		b.add_theme_stylebox_override(st, sb)
	b.tooltip_text = "squad.open"
	b.pressed.connect(on_press)
	b.visible = false
	return b


## Keeps each "+" over its place as the camera drifts, and the places as many as the squad's size.
func _process(_dt: float) -> void:
	if _stage == null or _place_layer == null:
		return
	var want := Settings.lobby_squad - 1
	if _stage.places != want:
		_stage.show_places(want)
	var shown := _stage.is_visible_in_tree()
	for i in _place_layer.get_child_count():
		var b := _place_layer.get_child(i) as Control
		var at := _stage.place_on_screen(i) if shown else Vector2.INF
		b.visible = at != Vector2.INF
		if b.visible:
			b.position = at - b.size * 0.5


func _launch_range(mode: String, address: String, map := "range", match_mode := "ffa", port := 7777, war_chapter := 0, extra := {}) -> void:
	GameState.net_launch = {"mode": mode, "address": address if address != "" else "127.0.0.1", "port": port, "map": map, "match": match_mode, "official": port != 7777, "squad": Settings.lobby_squad}
	# (A friend's room, LanRoom: never official, so a failed join is not turned into a match here.)
	GameState.net_launch.merge(extra, true)
	if extra.get("lan", false):
		GameState.net_launch["official"] = false
	if war_chapter > 0:
		GameState.net_launch["war_chapter"] = war_chapter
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
	# The city's time of day (MatchTime): the host's choice; a client is told by the server.
	if mode == "host" and match_mode != "story" and map in CityMap.CITIES:
		var time := MatchTime.pick(Settings.lobby_time, Settings.lobby_time_last)
		GameState.net_launch["time"] = time
		Settings.set_value("lobby_time_last", time)
	# The loading picture (LoadingView.picture_for): a story mission's own, training's card, else
	# the city's (the owner's picture, else our render of it). Straight to the loading screen: no
	# video before a match any more (the owner, Dec 14: "no videos; pictures and a loading line").
	var played := String(GameState.net_launch["map"])
	var art := ""
	if match_mode == "story":
		art = String(OwnerArt.MISSION.get(played, ""))
	elif map == "range":
		art = OwnerArt.MODE["training"]
	var lines := {"mode": tr(mode_key) if mode_key != "" else "", "place": place, "map": played if played in CityMap.CITIES else "", "art": art}
	if war_chapter > 0:
		lines["mode"] = tr("mode.war") + " · " + tr(WarCampaign.title_key(war_chapter))
		# The chapter's briefing on the loading screen (WarBriefCard): its story and objective.
		lines["brief"] = {"city": String(city_names(map)[0]), "chapter": war_chapter, "won": WarCampaign.won_in(Settings.war_progress, map)}
	# The battle (the plane, the drop): the squad boards the plane first, then the loading screen
	# (GameState.go_boarding; straight to it while there is no boarding scene).
	if match_mode == "op":
		GameState.go_boarding(GameState.RANGE, lines, boarding_squad())
	else:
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
