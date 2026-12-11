class_name TouchLayoutEditor
extends Control
## Laying out the phone controls, as the phone shooters let you: every button shown at its place,
## a finger drags one anywhere; Save keeps the layout (Settings.touch_layout), Default puts every
## button back where it started, Cancel leaves without saving.

signal closed

var _pad: TouchControls


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.05, 0.06, 0.82)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(shade))
	_pad = TouchControls.new()
	_pad.editing = true
	# Every button the match can show is laid out here, the talk button too.
	_pad.can_talk = true
	_pad.layout = Settings.touch_layout.duplicate()
	add_child(_pad)
	var title := UIKit.label("touch.edit_title", &"Heading")
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.offset_top = 90
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	var row := UIKit.hbox(12)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(row)
	row.add_child(UIKit.button("touch.save", func() -> void:
		Settings.set_value("touch_layout", _pad.layout)
		_close(), &"Primary"))
	row.add_child(UIKit.button("touch.default", func() -> void:
		_pad.layout = {}
		_pad.queue_redraw()))
	row.add_child(UIKit.button("common.back", func() -> void: _close(), &"Ghost"))


func _close() -> void:
	closed.emit()
	queue_free()
