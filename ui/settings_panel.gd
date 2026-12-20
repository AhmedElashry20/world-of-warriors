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
	sc.get_v_scroll_bar().custom_minimum_size.x = 18
	sc.custom_minimum_size = Vector2(0, height)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(panel)
	return sc

var _sens: HSlider
var _fov: HSlider
var _scale: HSlider
var _vol: HSlider
## Every slider's value label: setting -> [slider, label].
var _values := {}
var _gfx: OptionButton
var _auto: CheckBox


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	add_child(UIKit.label("settings.title", &"Heading"))

	var lang_row := _row("settings.language")
	var lang := OptionButton.new()
	lang.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lang.add_item("العربية", 0)
	lang.add_item("English", 1)
	lang.selected = 0 if Settings.language == "ar" else 1
	lang.item_selected.connect(func(i: int) -> void: Settings.set_value("language", "ar" if i == 0 else "en"))
	lang_row.add_child(lang)

	var gfx_row := _row("settings.graphics")
	var gfx := OptionButton.new()
	for i in Quality.NAMES.size():
		if i == Quality.CINEMATIC and not Quality.cinematic_available():
			break
		gfx.add_item(Quality.NAMES[i])
	gfx.selected = Settings.graphics
	gfx_row.add_child(gfx)
	_gfx = gfx
	# Cinematic changes the renderer, which only happens at launch; and a device that could not
	# start it has been put back on Ultra. Both said under the row.
	var gfx_note := Label.new()
	gfx_note.add_theme_color_override("font_color", Color(1.0, 0.82, 0.45))
	gfx_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(gfx_note)
	var show_note := func() -> void:
		gfx_note.text = tr("settings.gfx_restart") if Settings.renderer_restart else (tr("settings.gfx_fell_back") if Settings.renderer_fell_back else "")
		gfx_note.visible = not gfx_note.text.is_empty()
	show_note.call()
	gfx.item_selected.connect(func(i: int) -> void:
		Settings.set_value("graphics", i)
		show_note.call())
	# Frame-rate cap, shadows and explosion shake (as Call of Duty Mobile's graphics page).
	var fps_row := _row("settings.max_fps")
	var fps := OptionButton.new()
	for n: int in Settings.FPS_CHOICES:
		fps.add_item(tr("settings.fps_none") if n == 0 else str(n))
	fps.selected = Settings.FPS_CHOICES.find(Settings.max_fps)
	fps.item_selected.connect(func(i: int) -> void: Settings.set_value("max_fps", Settings.FPS_CHOICES[i]))
	fps_row.add_child(fps)
	for pair: Array in [["settings.shadows", "shadows", Settings.shadows], ["settings.screen_shake", "screen_shake", Settings.screen_shake]]:
		var cb := CheckButton.new()
		cb.text = tr(pair[0])
		cb.button_pressed = pair[2]
		var key: String = pair[1]
		cb.toggled.connect(func(on: bool) -> void: Settings.set_value(key, on))
		add_child(cb)

	_sens = _slider("settings.mouse_sensitivity", 0.05, 1.0, 0.01, Settings.mouse_sensitivity, "mouse_sensitivity")
	_fov = _slider("settings.fov", Settings.FOV_MIN, Settings.FOV_MAX, 1.0, Settings.fov, "fov")
	_scale = _slider("settings.render_scale", 0.5, 1.0, 0.05, Settings.render_scale, "render_scale")
	_vol = _slider("settings.volume", 0.0, 1.0, 0.05, Settings.master_volume, "master_volume")
	_slider("settings.sfx_volume", 0.0, 1.0, 0.05, Settings.sfx_volume, "sfx_volume")
	_slider("settings.ambience_volume", 0.0, 1.0, 0.05, Settings.ambience_volume, "ambience_volume")
	_slider("settings.music_volume", 0.0, 1.0, 0.05, Settings.music_volume, "music_volume")
	# Phone controls, on touch screens.
	if TouchControls.wanted():
		_slider("settings.touch_look", 0.15, 1.5, 0.05, Settings.touch_look_sensitivity, "touch_look_sensitivity")
		_slider("settings.touch_size", 0.7, 1.4, 0.05, Settings.touch_size, "touch_size")
		_slider("settings.touch_opacity", 0.3, 1.0, 0.05, Settings.touch_opacity, "touch_opacity")
		_slider("settings.touch_aim_sensitivity", 0.2, 1.0, 0.05, Settings.touch_aim_sensitivity, "touch_aim_sensitivity")
		# Sensitivity presets: low / medium / high set the four look sliders below; "custom" when
		# they have been moved by hand.
		var pr_row := _row("settings.touch_preset")
		var pr := OptionButton.new()
		var names := ["low", "medium", "high", "custom"]
		for n: String in names:
			pr.add_item(tr("settings.preset_" + n))
		pr.set_item_disabled(3, true)
		pr.selected = names.find(Settings.touch_preset())
		pr.item_selected.connect(func(i: int) -> void:
			Settings.apply_touch_preset(names[i])
			for pair: Array in [["touch_look_sensitivity", Settings.touch_look_sensitivity], ["touch_aim_sensitivity", Settings.touch_aim_sensitivity],
					["touch_turn_accel", Settings.touch_turn_accel], ["touch_fire_sensitivity", Settings.touch_fire_sensitivity]]:
				if _values.has(pair[0]):
					(_values[pair[0]][0] as HSlider).set_value_no_signal(pair[1])
			_refresh_values())
		pr_row.add_child(pr)
		var fm_row := _row("settings.touch_fire_mode")
		var fm := OptionButton.new()
		for key in ["settings.fire_advanced", "settings.fire_simple", "settings.fire_ads"]:
			fm.add_item(key)
		fm.selected = Settings.touch_fire_mode
		fm.item_selected.connect(func(i: int) -> void: Settings.set_value("touch_fire_mode", i))
		fm_row.add_child(fm)
		var gy_row := _row("settings.touch_gyro")
		var gy := OptionButton.new()
		for key in ["settings.gyro_off", "settings.gyro_aim", "settings.gyro_always"]:
			gy.add_item(key)
		gy.selected = Settings.touch_gyro
		gy.item_selected.connect(func(i: int) -> void: Settings.set_value("touch_gyro", i))
		gy_row.add_child(gy)
		_slider("settings.touch_gyro_sensitivity", 0.3, 3.0, 0.1, Settings.touch_gyro_sensitivity, "touch_gyro_sensitivity")
		_slider("settings.touch_turn_accel", 0.0, 1.0, 0.05, Settings.touch_turn_accel, "touch_turn_accel")
		_slider("settings.touch_fire_sensitivity", 0.3, 1.5, 0.05, Settings.touch_fire_sensitivity, "touch_fire_sensitivity")
		var lf := CheckButton.new()
		lf.text = tr("settings.touch_left_fire")
		lf.button_pressed = Settings.touch_left_fire
		lf.toggled.connect(func(on: bool) -> void: Settings.set_value("touch_left_fire", on))
		add_child(lf)
		var ri := CheckButton.new()
		ri.text = tr("settings.touch_real_icons")
		ri.button_pressed = Settings.touch_real_icons
		ri.toggled.connect(func(on: bool) -> void: Settings.set_value("touch_real_icons", on))
		add_child(ri)
		add_child(UIKit.button("touch.edit", func() -> void:
			var ed := TouchLayoutEditor.new()
			# Over everything on screen (the menu or the match).
			var layer := CanvasLayer.new()
			layer.layer = 120
			get_tree().root.add_child(layer)
			layer.add_child(ed)
			ed.closed.connect(layer.queue_free)))

	var auto := CheckBox.new()
	auto.text = "settings.gfx_auto"
	auto.button_pressed = Settings.auto_graphics
	auto.toggled.connect(func(on: bool) -> void: Settings.set_value("auto_graphics", on))
	add_child(auto)
	_auto = auto

	var inv := CheckBox.new()
	inv.text = "settings.invert_y"
	inv.button_pressed = Settings.invert_y
	inv.toggled.connect(func(on: bool) -> void: Settings.set_value("invert_y", on))
	add_child(inv)

	add_child(UIKit.button("common.back", func() -> void: closed.emit(), &"Ghost"))
	Settings.changed.connect(_refresh_values)
	_refresh_values()


func _row(key: String) -> HBoxContainer:
	var row := UIKit.hbox(12)
	var l := UIKit.label(key)
	l.custom_minimum_size.x = 190
	row.add_child(l)
	add_child(row)
	return row


func _slider(key: String, lo: float, hi: float, step: float, value: float, setting: String) -> HSlider:
	var row := _row(key)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size.x = 180
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.drag_ended.connect(func(_changed: bool) -> void: Settings.set_value(setting, s.value))
	s.value_changed.connect(func(_v: float) -> void: _refresh_values())
	row.add_child(s)
	var v := UIKit.label("", &"Value", false)
	v.custom_minimum_size.x = 56
	row.add_child(v)
	# (Each label its own: one shared by every volume slider showed the master volume beside the
	# last one added.)
	_values[setting] = [s, v]
	return s


func _refresh_values() -> void:
	# The tier and the auto box can change from a match (AutoQuality lowers the tier).
	if _gfx and _gfx.selected != Settings.graphics:
		_gfx.select(Settings.graphics)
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
