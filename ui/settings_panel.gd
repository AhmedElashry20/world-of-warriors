class_name SettingsPanel
extends VBoxContainer
## Settings form shared by the main menu and the pause menu. Every control writes through
## Settings.set_value, which validates, persists and applies the change.

signal closed


## `panel` in a container that scrolls up and down (a finger drags it on a phone, the wheel on a
## desktop), as tall as `height`. The form outgrew a 720 px screen: its last rows (the touch
## sensitivities, the layout editor and the back button) were cut off with no way to reach them.
static func in_scroll(panel: Control, height: float) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# A finger's drag scrolls it even when it starts on a slider or a button (past 12 px), and the
	# bar is wide enough to take with a thumb.
	sc.scroll_deadzone = 12
	sc.get_v_scroll_bar().custom_minimum_size.x = UITheme.SCROLL_BAR_W
	sc.custom_minimum_size = Vector2(0, height)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(panel)
	return sc

## The width of a row's name and its hint line: 230 wrapped most hints onto a second line (the
## slider took the rest of a wide row).
const NAME_W := 340

## The pages, in the tabs' order (the owner, Dec 12: the settings and their list to look better;
## one long list of 30 rows became four short pages).
const TABS := ["settings.tab_display", "settings.tab_sound", "settings.tab_controls", "settings.tab_general"]
enum { DISPLAY, SOUND, CONTROLS, GENERAL }
## Each tab's picture (thin line icons, as the touch buttons), as PUBG Mobile's settings list.
const TAB_ICONS := ["btn_view", "btn_mic", "btn_aim", "btn_settings"]
## The settings each page's "back to default" puts back (the phone buttons' layout has its own
## reset in its editor; the language is left as chosen).
const PAGE_SETTINGS := [
	["graphics", "auto_graphics", "max_fps", "shadows", "perf_stats", "ping_shown", "render_scale", "fov"],
	["master_volume", "sfx_volume", "ambience_volume", "music_volume", "voice_mic", "sound_marks"],
	["third_person", "mouse_sensitivity", "invert_y", "aim_assist", "touch_look_sensitivity", "touch_aim_sensitivity",
			"touch_scope_sensitivity", "touch_turn_accel", "touch_fire_sensitivity", "touch_fire_mode", "touch_gyro",
			"touch_gyro_sensitivity", "touch_vibration", "touch_size", "touch_opacity", "touch_left_fire", "touch_icon_style", "touch_more_buttons"],
	["screen_shake", "boarding_scene", "bot_difficulty"],
]
## How long the reset button waits for its second press.
const RESET_WAIT := 3.0
## The page last open: the settings open on it again.
static var last_tab := DISPLAY

var _sens: HSlider
var _fov: HSlider
var _scale: HSlider
var _vol: HSlider
## Every slider's value label: setting -> [slider, label].
var _values := {}
var _gfx: Array[Button] = []
var _auto: CheckButton
var _pages: Array[VBoxContainer] = []
## Set before it enters the tree: the categories down the side (the lobby's full-screen settings).
var side_list := false
var _tabs: Array[Button] = []
## The page rows are being added to.
var _page: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_build()
	Settings.changed.connect(_refresh_values)


## Builds the form (again after a page's reset, so every control shows the values put back).
func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_values.clear()
	_gfx.clear()
	_pages.clear()
	_tabs.clear()
	_auto = null
	# The title, and the way back at its other end.
	var head := UIKit.hbox(12)
	var title := UIKit.label("settings.title", &"Heading")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := UIKit.button("common.back", func() -> void: closed.emit(), &"Small")
	back.custom_minimum_size.x = 110
	head.add_child(back)
	add_child(head)
	# The tabs: a row on top, or (side_list, the lobby's full screen: as PUBG Mobile's settings) a
	# column of categories down the side with the page beside it, the page alone scrolling.
	var bar: BoxContainer = UIKit.vbox(6) if side_list else UIKit.hbox(8)
	var holder: VBoxContainer = self
	if side_list:
		var body := UIKit.hbox(14)
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(body)
		var list_panel := PanelContainer.new()
		list_panel.add_theme_stylebox_override("panel", UITheme.box(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.06), 8, 8))
		list_panel.custom_minimum_size.x = 200
		body.add_child(list_panel)
		list_panel.add_child(bar)
		holder = UIKit.vbox(0)
		var page_scroll := in_scroll(holder, 0.0)
		page_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(page_scroll)
	else:
		add_child(bar)
	var group := ButtonGroup.new()
	for i in TABS.size():
		var b := UIKit.button(TABS[i], func() -> void: show_tab(i), &"Tab")
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 52 if side_list else 46
		b.icon = UIKit.trimmed(load("res://assets/ui/icons_line/%s.png" % TAB_ICONS[i]))
		b.add_theme_constant_override("icon_max_width", 32 if side_list else 24)
		b.add_theme_constant_override("h_separation", 10)
		bar.add_child(b)
		_tabs.append(b)
		var page := UIKit.vbox(8)
		holder.add_child(page)
		_pages.append(page)

	# The picture: quality, its automatic lowering, frame rate, shadows, sharpness, field of view.
	_page = _pages[DISPLAY]
	# The quality and the frame rate as rows of tiles, every choice in sight (as PUBG Mobile's
	# graphics page), not lists to open.
	_gfx = _tiles("settings.graphics", Quality.NAMES, Settings.graphics, func(i: int) -> void: Settings.set_value("graphics", i))
	_auto = _toggle("settings.gfx_auto", Settings.auto_graphics, "auto_graphics")
	var fps_names: Array = Settings.FPS_CHOICES.map(func(n: int) -> String: return tr("settings.fps_none") if n == 0 else str(n))
	_tiles("settings.max_fps", fps_names, Settings.FPS_CHOICES.find(Settings.max_fps),
			func(i: int) -> void: Settings.set_value("max_fps", Settings.FPS_CHOICES[i]), false)
	_toggle("settings.shadows", Settings.shadows, "shadows")
	_toggle("settings.perf_stats", Settings.perf_stats, "perf_stats")
	_toggle("settings.ping_shown", Settings.ping_shown, "ping_shown")
	_scale = _slider("settings.render_scale", 0.5, 1.0, 0.05, Settings.render_scale, "render_scale")
	_fov = _slider("settings.fov", Settings.FOV_MIN, Settings.FOV_MAX, 1.0, Settings.fov, "fov")

	# The sound, and voice chat's microphone (hold Y: team, U: everyone; turning it on asks the
	# device for leave).
	_page = _pages[SOUND]
	_vol = _slider("settings.volume", 0.0, 1.0, 0.05, Settings.master_volume, "master_volume")
	_slider("settings.sfx_volume", 0.0, 1.0, 0.05, Settings.sfx_volume, "sfx_volume")
	_slider("settings.ambience_volume", 0.0, 1.0, 0.05, Settings.ambience_volume, "ambience_volume")
	_slider("settings.music_volume", 0.0, 1.0, 0.05, Settings.music_volume, "music_volume")
	_toggle("settings.voice_mic", Settings.voice_mic, "voice_mic")
	_toggle("settings.sound_marks", Settings.sound_marks, "sound_marks")

	# The controls: the mouse, and on touch screens the phone's own.
	_page = _pages[CONTROLS]
	# The view a match starts in: over the shoulder (the default) or through the eyes; the
	# in-match view button still flips it, and that choice is kept here too.
	_tiles("settings.view", ["settings.view_third", "settings.view_first"], 0 if Settings.third_person else 1,
			func(i: int) -> void: Settings.set_value("third_person", i == 0))
	_sens = _slider("settings.mouse_sensitivity", 0.05, 1.0, 0.01, Settings.mouse_sensitivity, "mouse_sensitivity")
	_toggle("settings.invert_y", Settings.invert_y, "invert_y")
	if TouchControls.wanted():
		_toggle("settings.aim_assist", Settings.aim_assist, "aim_assist")
		# Sensitivity presets: low / medium / high set the four look sliders below; "custom" when
		# they have been moved by hand.
		var names := ["low", "medium", "high", "custom"]
		var pr := _choice("settings.touch_preset", names.map(func(n: String) -> String: return tr("settings.preset_" + n)), names.find(Settings.touch_preset()),
				func(i: int) -> void:
					Settings.apply_touch_preset(names[i])
					for pair: Array in [["touch_look_sensitivity", Settings.touch_look_sensitivity], ["touch_aim_sensitivity", Settings.touch_aim_sensitivity],
							["touch_turn_accel", Settings.touch_turn_accel], ["touch_fire_sensitivity", Settings.touch_fire_sensitivity]]:
						if _values.has(pair[0]):
							(_values[pair[0]][0] as HSlider).set_value_no_signal(pair[1])
					_refresh_values())
		pr.set_item_disabled(3, true)
		_slider("settings.touch_look", 0.15, 1.5, 0.05, Settings.touch_look_sensitivity, "touch_look_sensitivity")
		_slider("settings.touch_aim_sensitivity", 0.2, 1.0, 0.05, Settings.touch_aim_sensitivity, "touch_aim_sensitivity")
		_slider("settings.touch_scope_sensitivity", 0.1, 1.0, 0.05, Settings.touch_scope_sensitivity, "touch_scope_sensitivity")
		_slider("settings.touch_turn_accel", 0.0, 1.0, 0.05, Settings.touch_turn_accel, "touch_turn_accel")
		_slider("settings.touch_fire_sensitivity", 0.3, 1.5, 0.05, Settings.touch_fire_sensitivity, "touch_fire_sensitivity")
		_choice("settings.touch_fire_mode", ["settings.fire_advanced", "settings.fire_simple", "settings.fire_ads"], Settings.touch_fire_mode,
				func(i: int) -> void: Settings.set_value("touch_fire_mode", i))
		_choice("settings.touch_gyro", ["settings.gyro_off", "settings.gyro_aim", "settings.gyro_always"], Settings.touch_gyro,
				func(i: int) -> void: Settings.set_value("touch_gyro", i))
		_slider("settings.touch_gyro_sensitivity", 0.3, 3.0, 0.1, Settings.touch_gyro_sensitivity, "touch_gyro_sensitivity")
		_choice("settings.touch_vibration", ["settings.vibration_off", "settings.vibration_light", "settings.vibration_full"], Settings.touch_vibration,
				func(i: int) -> void: Settings.set_value("touch_vibration", i))
		_slider("settings.touch_size", 0.7, 1.4, 0.05, Settings.touch_size, "touch_size")
		_slider("settings.touch_opacity", 0.3, 1.0, 0.05, Settings.touch_opacity, "touch_opacity")
		_toggle("settings.touch_left_fire", Settings.touch_left_fire, "touch_left_fire")
		_choice("settings.touch_icon_style", ["settings.icons_line", "settings.icons_flat", "settings.icons_real"], Settings.touch_icon_style,
				func(i: int) -> void: Settings.set_value("touch_icon_style", i))
		_toggle("settings.touch_more_buttons", Settings.touch_more_buttons, "touch_more_buttons")
		var edit := UIKit.button("touch.edit", func() -> void: open_touch_editor())
		edit.custom_minimum_size.y = 54
		_page.add_child(edit)

	# The rest: the language, and the shake of explosions.
	_page = _pages[GENERAL]
	# (Each language in its own words, so it reads whichever is on now.)
	_tiles("settings.language", ["العربية", "English"], 0 if Settings.language == "ar" else 1,
			func(i: int) -> void: Settings.set_value("language", "ar" if i == 0 else "en"), false)
	_toggle("settings.screen_shake", Settings.screen_shake, "screen_shake")
	_toggle("settings.boarding_scene", Settings.boarding_scene, "boarding_scene")
	# How good the bots of a match are (easy by default, as PUBG Mobile's first matches).
	_tiles("settings.bot_difficulty", ["settings.bots_easy", "settings.bots_normal", "settings.bots_hard"],
			Settings.BOT_LEVELS.find(Settings.bot_difficulty),
			func(i: int) -> void: Settings.set_value("bot_difficulty", Settings.BOT_LEVELS[i]))
	# Who made what the game uses (Creative Commons Attribution asks for it where players see it).
	var credits := UIKit.button("settings.credits", func() -> void: open_credits(), &"Small")
	credits.custom_minimum_size.y = 48
	_page.add_child(credits)
	# The opening film again (from the lobby only: in a match it would leave it).
	if side_list and ResourceLoader.exists("res://assets/ui/film/opening.ogv"):
		var film := UIKit.button("settings.film", func() -> void: get_tree().change_scene_to_file("res://scenes/boot/film.tscn"), &"Small")
		film.custom_minimum_size.y = 48
		_page.add_child(film)
	# What to send when something goes wrong: this phone and the game's own log, copied to paste to whoever
	# gave him the game.
	var problem := UIKit.button("report.copy", func() -> void: GameState.copy_report(), &"Small")
	problem.name = "CopyReport"
	problem.custom_minimum_size.y = 48
	problem.pressed.connect(func() -> void: problem.text = "report.copied")
	_page.add_child(problem)

	for k in _pages.size():
		_page = _pages[k]
		_reset_button(k)
	show_tab(last_tab)
	_refresh_values()


## The page's "back to default" at its foot: the first press asks (the label turns to "sure?"), a
## second within RESET_WAIT puts the page's settings back.
func _reset_button(k: int) -> Button:
	var b := UIKit.button("settings.reset_page", func() -> void: pass, &"Small")
	b.name = "Reset"
	b.custom_minimum_size = Vector2(220, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END if is_layout_rtl() else Control.SIZE_SHRINK_BEGIN
	var armed := [0.0]
	b.pressed.connect(func() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		if armed[0] > 0.0 and now - armed[0] <= RESET_WAIT:
			reset_page(k)
			return
		armed[0] = now
		b.text = "settings.reset_sure"
		if not b.is_inside_tree():
			return
		b.get_tree().create_timer(RESET_WAIT).timeout.connect(func() -> void:
			if is_instance_valid(b):
				b.text = "settings.reset_page"))
	_page.add_child(b)
	return b


## Puts page `k`'s settings back to how the game ships them, and builds the form again.
func reset_page(k: int) -> void:
	var fresh: Node = (Settings.get_script() as GDScript).new()
	for key: String in PAGE_SETTINGS[k]:
		if key in fresh:
			Settings.set_value(key, fresh.get(key))
	fresh.free()
	_build()


## The setting's help line, when the strings have one ("settings.x_hint").
static func hint_key(key: String) -> String:
	var h := key + "_hint"
	return h if String(TranslationServer.translate(h)) != h else ""


## Shows page `i` and lights its tab.
func show_tab(i: int) -> void:
	last_tab = clampi(i, 0, _pages.size() - 1)
	for k in _pages.size():
		_pages[k].visible = k == last_tab
		_tabs[k].set_pressed_no_signal(k == last_tab)


## One setting's card on the page being built: its name at the start, an HBox to put its control
## in after it.
func _row(key: String) -> HBoxContainer:
	var card := UIKit.panel(&"SettingRow")
	card.custom_minimum_size.y = 58
	_page.add_child(card)
	var row := UIKit.hbox(14)
	card.add_child(row)
	var l := UIKit.label(key)
	l.custom_minimum_size.x = NAME_W
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	# A short line under the name on what it does (as PUBG Mobile's settings), muted.
	var h := hint_key(key)
	if h != "":
		var names := UIKit.vbox(2)
		names.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.remove_child(l)
		names.add_child(l)
		var hl := UIKit.label(h, &"Caption")
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		names.add_child(hl)
		row.add_child(names)
		names.custom_minimum_size.x = NAME_W
		l.custom_minimum_size.x = 0
		row.set_meta("name_box", names)
	return row


## An on/off setting: its name, the switch at the row's end.
func _toggle(key: String, value: bool, setting: String) -> CheckButton:
	var row := _row(key)
	(row.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cb := CheckButton.new()
	cb.button_pressed = value
	cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cb.toggled.connect(func(on: bool) -> void: Settings.set_value(setting, on))
	row.add_child(cb)
	return cb


## A setting of a few choices: its name, the list at the row's end.
func _choice(key: String, items: Array, selected: int, on_pick: Callable, translate := true) -> OptionButton:
	var row := _row(key)
	(row.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ob := OptionButton.new()
	if not translate:
		ob.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	for it: String in items:
		ob.add_item(it)
	ob.selected = selected
	ob.custom_minimum_size.x = 200
	ob.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ob.item_selected.connect(on_pick)
	row.add_child(ob)
	return ob


## A setting of a few choices as a row of tiles under its name, the chosen one lit.
func _tiles(key: String, items: Array, selected: int, on_pick: Callable, translate := true) -> Array[Button]:
	var card := UIKit.panel(&"SettingRow")
	_page.add_child(card)
	var col := UIKit.vbox(8)
	card.add_child(col)
	col.add_child(UIKit.label(key))
	if hint_key(key) != "":
		var hl := UIKit.label(hint_key(key), &"Caption")
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(hl)
	var row := UIKit.hbox(8)
	col.add_child(row)
	var group := ButtonGroup.new()
	var out: Array[Button] = []
	for i in items.size():
		var b := UIKit.button(String(items[i]), func() -> void: on_pick.call(i), &"Tab")
		if not translate:
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == selected
		b.custom_minimum_size = Vector2(120, 50)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		out.append(b)
	return out


func _slider(key: String, lo: float, hi: float, step: float, value: float, setting: String) -> HSlider:
	var row := _row(key)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(180, 30)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.drag_ended.connect(func(_changed: bool) -> void: Settings.set_value(setting, s.value))
	s.value_changed.connect(func(_v: float) -> void: _refresh_values())
	row.add_child(s)
	var v := UIKit.label("", &"ValuePill", false)
	v.custom_minimum_size.x = 72
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(v)
	# (Each label its own: one shared by every volume slider showed the master volume beside the
	# last one added.)
	_values[setting] = [s, v]
	return s


func _refresh_values() -> void:
	# The tier and the auto box can change from a match (AutoQuality lowers the tier).
	for k in _gfx.size():
		_gfx[k].set_pressed_no_signal(k == Settings.graphics)
	if _auto:
		_auto.set_pressed_no_signal(Settings.auto_graphics)
	for setting: String in _values:
		var sl: HSlider = _values[setting][0]
		var lb: Label = _values[setting][1]
		match setting:
			"mouse_sensitivity":
				lb.text = Loc.num(sl.value * 100.0)
			"fov":
				lb.text = Loc.num(sl.value) + "°"
			_:
				lb.text = Loc.pct(sl.value * 100.0, 0)


## The phone buttons' layout editor, over everything on screen (the menu or the match), as a screen
## of its own: the menu or pause screen that holds these settings is hidden while the editor is up,
## so only the buttons show over the game (or the lobby) behind, and comes back when it closes.
func open_touch_editor() -> TouchLayoutEditor:
	var ed := TouchLayoutEditor.new()
	var layer := CanvasLayer.new()
	layer.layer = 120
	get_tree().root.add_child(layer)
	layer.add_child(ed)
	# Everything on that screen but a 3D view (the lobby's scene stays behind, as the match does).
	var hidden: Array[CanvasItem] = []
	for part in _screen_root().get_children():
		if part is CanvasItem and not part is SubViewportContainer and (part as CanvasItem).visible:
			(part as CanvasItem).visible = false
			hidden.append(part)
	ed.closed.connect(func() -> void:
		for part in hidden:
			if is_instance_valid(part):
				part.visible = true
		layer.queue_free())
	return ed


## The credits screen, over everything on screen, as the layout editor.
func open_credits() -> CreditsView:
	var view := CreditsView.new()
	var layer := CanvasLayer.new()
	layer.layer = 120
	get_tree().root.add_child(layer)
	layer.add_child(view)
	view.closed.connect(layer.queue_free)
	return view


## The whole screen these settings sit on: the top Control under a CanvasLayer (or the window).
func _screen_root() -> CanvasItem:
	var node: Node = self
	while node.get_parent() != null and not (node.get_parent() is CanvasLayer) \
			and node.get_parent() != get_tree().root and node.get_parent() is CanvasItem:
		node = node.get_parent()
	return node as CanvasItem
