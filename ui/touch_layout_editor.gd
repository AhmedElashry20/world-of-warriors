class_name TouchLayoutEditor
extends Control
## Laying out the phone controls, as the phone shooters let you: every button shown at its place
## with its name under it, a finger drags one anywhere. A bar at the top, as PUBG's editor has it:
## Save keeps the layout (Settings.touch_layout) and says so, Reset puts every button back where
## it started (kept only once saved), Exit leaves; with changes not saved it asks first.

signal closed

var _pad: TouchControls
var _saved: Dictionary
var _note: Label
var _note_t := 0.0
var _ask: Control
## The button picked (tapped or dragged): its name and two sliders, its size and its see-through.
var _tune: Control
var _tune_name: Label
var _size: HSlider
var _alpha: HSlider
var _size_v: Label
var _alpha_v: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.get_theme()
	var shade := ColorRect.new()
	# Light: the game (or the lobby) shows behind, as it will under the buttons.
	shade.color = Color(0.03, 0.04, 0.05, 0.38)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(shade))
	_pad = TouchControls.new()
	_pad.editing = true
	# Every button the match can show is laid out here, the talk button too.
	_pad.can_talk = true
	_pad.layout = Settings.touch_layout.duplicate()
	_saved = Settings.touch_layout.duplicate()
	add_child(_pad)
	# The bar: a dark strip at the top middle, clear of the buttons.
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UITheme.box(Color(0.08, 0.09, 0.1, 0.92), UITheme.LINE, 10, 10))
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.offset_top = 12
	# Left of the middle: the top middle and right hold the bag, view, pause and map buttons.
	# (Anchors are mirrored in Arabic: the same place on the screen either way.)
	var across := 0.67 if is_layout_rtl() else 0.33
	bar.anchor_left = across
	bar.anchor_right = across
	add_child(bar)
	var col := UIKit.vbox(6)
	bar.add_child(col)
	var row := UIKit.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	var save := UIKit.button("touch.save", _save, &"Primary")
	save.custom_minimum_size = Vector2(150, 46)
	row.add_child(save)
	var reset := UIKit.button("touch.default", func() -> void:
		_pad.layout = {}
		_on_picked(_pad.picked)
		_pad.queue_redraw()
		_say("touch.reset_note"))
	reset.custom_minimum_size = Vector2(150, 46)
	row.add_child(reset)
	var leave := UIKit.button("touch.exit", _leave, &"Ghost")
	leave.custom_minimum_size = Vector2(110, 46)
	row.add_child(leave)
	var hint := UIKit.label("touch.edit_title", &"Caption")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	_build_tune(col)
	_pad.picked_changed.connect(_on_picked)
	# The performance box (Settings.perf_stats) at the foot of the screen in the middle, clear of
	# the bar and the buttons (the lobby's own stands aside while this is open).
	add_to_group(&"touch_editor")
	var perf := HudPerf.new()
	perf.in_editor = true
	add_child(perf)
	var place_perf := func() -> void: perf.position = Vector2(roundf((size.x - perf.size.x) * 0.5), size.y - perf.size.y - 12.0)
	resized.connect(place_perf)
	perf.resized.connect(place_perf)
	place_perf.call_deferred()
	_note = UIKit.label("", &"Body", false)
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.grow_vertical = Control.GROW_DIRECTION_BOTH
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_stylebox_override("normal", UITheme.box(Color(0.1, 0.12, 0.1, 0.92), UITheme.OK, 10, 16))
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.visible = false
	add_child(_note)


## Under the bar: the picked button's name, then its size and its see-through, each a slider
## with its value (as PUBG's editor, which sizes and fades one button at a time).
func _build_tune(col: VBoxContainer) -> void:
	_tune = UIKit.vbox(4)
	_tune.visible = false
	col.add_child(_tune)
	_tune_name = UIKit.label("", &"Body", false)
	_tune_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tune_name.add_theme_color_override("font_color", UITheme.ACCENT)
	_tune.add_child(_tune_name)
	var made := _tune_row("touch.button_size", Settings.BUTTON_SIZE_MIN, Settings.BUTTON_SIZE_MAX, "size:")
	_size = made[0]
	_size_v = made[1]
	made = _tune_row("touch.button_alpha", Settings.BUTTON_ALPHA_MIN, 1.0, "alpha:")
	_alpha = made[0]
	_alpha_v = made[1]


func _tune_row(key: String, lo: float, hi: float, prefix: String) -> Array:
	var row := UIKit.hbox(10)
	_tune.add_child(row)
	var name := UIKit.label(key, &"Caption")
	name.custom_minimum_size.x = 96
	name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.custom_minimum_size = Vector2(300, 30)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := UIKit.label("", &"Value", false)
	v.custom_minimum_size.x = 64
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(v)
	s.value_changed.connect(func(x: float) -> void:
		v.text = "%d%%" % roundi(x * 100.0)
		if _pad.picked == "":
			return
		# At 100% the key goes: a button never touched and one put back read the same.
		if is_equal_approx(x, 1.0):
			_pad.layout.erase(prefix + _pad.picked)
		else:
			_pad.layout[prefix + _pad.picked] = x
		_pad.queue_redraw())
	return [s, v]


func _on_picked(button: String) -> void:
	_tune.visible = button != ""
	if button == "":
		return
	_tune_name.text = tr("touch.name_" + button)
	_size.set_value_no_signal(_pad.button_size(button))
	_alpha.set_value_no_signal(_pad.button_alpha(button))
	_size_v.text = "%d%%" % roundi(_size.value * 100.0)
	_alpha_v.text = "%d%%" % roundi(_alpha.value * 100.0)


func _process(delta: float) -> void:
	if _note_t > 0.0:
		_note_t -= delta
		_note.modulate.a = clampf(_note_t / 0.4, 0.0, 1.0)
		_note.visible = _note_t > 0.0


func changed() -> bool:
	return _pad.layout != _saved


func _save() -> void:
	Settings.set_value("touch_layout", _pad.layout)
	_saved = _pad.layout.duplicate()
	_say("touch.saved")


func _say(key: String) -> void:
	_note.text = tr(key)
	_note.modulate.a = 1.0
	_note.visible = true
	_note_t = 1.8


func _leave() -> void:
	if not changed():
		_close()
		return
	if _ask:
		return
	# Changes not saved: save them, leave them, or stay.
	_ask = PanelContainer.new()
	_ask.add_theme_stylebox_override("panel", UITheme.box(Color(0.08, 0.09, 0.1, 0.96), UITheme.ACCENT, 12, 18))
	_ask.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_ask.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_ask.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_ask)
	var col := UIKit.vbox(12)
	_ask.add_child(col)
	var q := UIKit.label("touch.unsaved", &"Body")
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(q)
	var row := UIKit.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	row.add_child(UIKit.button("touch.save_exit", func() -> void:
		_save()
		_close(), &"Primary"))
	row.add_child(UIKit.button("touch.discard", func() -> void: _close()))
	row.add_child(UIKit.button("touch.stay", func() -> void:
		_ask.queue_free()
		_ask = null, &"Ghost"))


func _close() -> void:
	closed.emit()
	queue_free()
