extends Control
## Title screen: new game, continue, online range, settings, language and quit, with a save-slot picker.

var _content: PanelContainer
var _continue: Button
var _lang: Button
var _mode := ""
var _confirm_slot := 0


func _ready() -> void:
	theme = UITheme.get_theme()
	layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.time_running = false
	_build()
	Settings.changed.connect(_refresh)
	_refresh()


func _build() -> void:
	var backdrop := MenuBackdrop.new()
	add_child(UIKit.full_rect(backdrop))
	Settings.changed.connect(backdrop.queue_redraw)
	var m := UIKit.full_rect(UIKit.margin(64, 56))
	add_child(m)
	var row := UIKit.hbox(40)
	m.add_child(row)

	var col := UIKit.vbox(12)
	col.custom_minimum_size.x = 340
	row.add_child(col)
	col.add_child(UIKit.label("game.eyebrow", &"Eyebrow"))
	var title := UIKit.label("game.title", &"Title")
	title.add_theme_font_size_override("font_size", 64)
	col.add_child(title)
	var tag := UIKit.label("game.tagline", &"Caption")
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tag.custom_minimum_size.x = 340
	col.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	col.add_child(gap)
	col.add_child(UIKit.button("menu.new_game", func() -> void: _show_slots("new"), &"Primary"))
	_continue = UIKit.button("menu.continue", func() -> void: _show_slots("load"))
	col.add_child(_continue)
	col.add_child(UIKit.button("menu.range", _show_range))
	col.add_child(UIKit.button("menu.settings", _show_settings))
	_lang = UIKit.button("", _toggle_language, &"Ghost")
	_lang.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	col.add_child(_lang)
	if OS.has_feature("pc"):
		col.add_child(UIKit.button("menu.quit", func() -> void: get_tree().quit(), &"Ghost"))
	col.add_child(UIKit.spacer())
	col.add_child(UIKit.label("v" + str(ProjectSettings.get_setting("application/config/version", "0.1.0")) + " · Milestone B", &"Caption", false))

	row.add_child(UIKit.spacer())
	_content = UIKit.panel()
	_content.custom_minimum_size.x = 460
	_content.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_content.visible = false
	row.add_child(_content)
	# A command-line launch can leave this scene before the deferred call runs.
	var first := col.get_child(4) as Button
	(func() -> void: if first.is_inside_tree(): first.grab_focus()).call_deferred()


func _refresh() -> void:
	_lang.text = "English" if Settings.language == "ar" else "العربية"
	var any_ok := false
	for s in GameState.saves.list_slots():
		any_ok = any_ok or s["ok"]
	_continue.disabled = not any_ok
	if _content.visible and _mode != "":
		_show_slots(_mode)


func _toggle_language() -> void:
	Settings.set_value("language", "en" if Settings.language == "ar" else "ar")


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
	return box


func _show_settings() -> void:
	_mode = ""
	for c in _content.get_children():
		c.queue_free()
	_content.visible = true
	var s := SettingsPanel.new()
	s.closed.connect(func() -> void: _content.visible = false)
	_content.add_child(s)


func _show_range() -> void:
	_mode = ""
	var box := _clear()
	box.add_child(UIKit.label("range.title", &"Heading"))
	var cap := UIKit.label("range.menu_hint", &"Caption")
	cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(cap)
	box.add_child(UIKit.button("range.host_tdm", func() -> void: _launch_range("host", "", "town", "tdm"), &"Primary"))
	# The town in the other modes too.
	var town_modes := UIKit.hbox(8)
	box.add_child(town_modes)
	for pair: Array in [["op", "range.operation_in"], ["dom", "range.dom_in"], ["kc", "range.kc_in"]]:
		var mode_id: String = pair[0]
		var tb := UIKit.button(Loc.fmt(pair[1], {"place": tr("range.town_name")}), func() -> void: _launch_range("host", "", "town", mode_id), &"Ghost")
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		town_modes.add_child(tb)
	box.add_child(UIKit.button("range.host_town", func() -> void: _launch_range("host", "", "town")))
	box.add_child(UIKit.button("range.host", func() -> void: _launch_range("host", "")))
	# Real Arab city districts: a team match (bots fill the teams) in each one, by its real name.
	box.add_child(UIKit.label("range.cities", &"Caption"))
	var arabic := TranslationServer.get_locale().begins_with("ar")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	for city: String in CityMap.CITIES:
		var data := CityMap.load_data(city)
		if data.is_empty():
			continue
		var label := "%s — %s" % [data["city_ar"], data["district_ar"]] if arabic else "%s — %s" % [data["city"], data["district"]]
		var b := UIKit.button(label, func() -> void: _launch_range("host", "", city, "tdm"))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		# The same district as a combat operation: the safe circle closes in.
		var op := UIKit.button(Loc.fmt("range.operation_in", {"place": data["city_ar"] if arabic else data["city"]}), func() -> void: _launch_range("host", "", city, "op"), &"Ghost")
		op.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(op)
		# And as Domination (Call of Duty): three flags to hold.
		var dm := UIKit.button(Loc.fmt("range.dom_in", {"place": data["city_ar"] if arabic else data["city"]}), func() -> void: _launch_range("host", "", city, "dom"), &"Ghost")
		dm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(dm)
		# And as Kill Confirmed (Call of Duty): pick up the fallen's tags.
		var kc := UIKit.button(Loc.fmt("range.kc_in", {"place": data["city_ar"] if arabic else data["city"]}), func() -> void: _launch_range("host", "", city, "kc"), &"Ghost")
		kc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(kc)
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


func _launch_range(mode: String, address: String, map := "range", match_mode := "ffa") -> void:
	GameState.net_launch = {"mode": mode, "address": address if address != "" else "127.0.0.1", "port": 7777, "map": map, "match": match_mode}
	get_tree().change_scene_to_file(GameState.RANGE)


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
