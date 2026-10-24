class_name SettingsPanel
extends VBoxContainer
## Settings form shared by the main menu and the pause menu. Every control writes through
## Settings.set_value, which validates, persists and applies the change.

signal closed

var _sens: HSlider
var _fov: HSlider
var _scale: HSlider
var _vol: HSlider
var _sens_val: Label
var _fov_val: Label
var _vol_val: Label
var _scale_val: Label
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
	for key in Quality.NAMES:
		gfx.add_item(key)
	gfx.selected = Settings.graphics
	gfx.item_selected.connect(func(i: int) -> void: Settings.set_value("graphics", i))
	gfx_row.add_child(gfx)
	_gfx = gfx

	_sens = _slider("settings.mouse_sensitivity", 0.05, 1.0, 0.01, Settings.mouse_sensitivity, "mouse_sensitivity")
	_fov = _slider("settings.fov", 60.0, 100.0, 1.0, Settings.fov, "fov")
	_scale = _slider("settings.render_scale", 0.5, 1.0, 0.05, Settings.render_scale, "render_scale")
	_vol = _slider("settings.volume", 0.0, 1.0, 0.05, Settings.master_volume, "master_volume")
	_slider("settings.sfx_volume", 0.0, 1.0, 0.05, Settings.sfx_volume, "sfx_volume")
	_slider("settings.ambience_volume", 0.0, 1.0, 0.05, Settings.ambience_volume, "ambience_volume")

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
	match setting:
		"mouse_sensitivity": _sens_val = v
		"fov": _fov_val = v
		"render_scale": _scale_val = v
		_: _vol_val = v
	return s


func _refresh_values() -> void:
	# The tier and the auto box can change from a match (AutoQuality lowers the tier).
	if _gfx and _gfx.selected != Settings.graphics:
		_gfx.select(Settings.graphics)
	if _auto:
		_auto.set_pressed_no_signal(Settings.auto_graphics)
	if _sens_val:
		_sens_val.text = Loc.num(_sens.value * 100.0)
		_fov_val.text = Loc.num(_fov.value) + "°"
		_vol_val.text = Loc.pct(_vol.value * 100.0, 0)
		_scale_val.text = Loc.pct(_scale.value * 100.0, 0)
