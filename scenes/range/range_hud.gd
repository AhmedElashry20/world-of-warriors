class_name RangeHud
extends CanvasLayer
## Range overlay: crosshair, connection status, ping and frame rate, plus a pause panel that
## frees the mouse. Presentation only; it never changes game state except leaving the range.

var session: Node

var _info: Label
var _pause: Control
var _crosshair: Control
var _refresh := 0.0


func _ready() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(root))

	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_crosshair)
	root.add_child(UIKit.full_rect(_crosshair))

	var m := UIKit.margin(20, 16)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(UIKit.full_rect(m))
	var col := UIKit.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	_info = UIKit.label("", &"Caption", false)
	col.add_child(_info)
	col.add_child(UIKit.spacer())
	var hint := UIKit.label("range.hint", &"Caption")
	col.add_child(hint)

	_pause = UIKit.full_rect(UIKit.margin(0))
	_pause.visible = false
	root.add_child(_pause)
	var center := CenterContainer.new()
	_pause.add_child(center)
	var panel := UIKit.panel()
	center.add_child(panel)
	var box := UIKit.vbox(10)
	box.custom_minimum_size.x = 300
	panel.add_child(box)
	box.add_child(UIKit.label("range.title", &"Heading"))
	box.add_child(UIKit.button("range.resume", func() -> void: _set_paused(false), &"Primary"))
	box.add_child(UIKit.button("range.leave", func() -> void: session.leave(), &"Ghost"))
	_set_paused(false)


func _process(dt: float) -> void:
	_refresh -= dt
	if _refresh > 0.0:
		return
	_refresh = 0.5
	var parts: PackedStringArray = [tr(session.status), Loc.fmt("range.players", {"n": session.players.size()})]
	var ping: int = session.ping_ms()
	if ping >= 0:
		parts.append(Loc.fmt("range.ping", {"ms": ping}))
	parts.append(Loc.fmt("range.fps", {"fps": int(Engine.get_frames_per_second())}))
	_info.text = "  ·  ".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not _pause.visible)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not _pause.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The game keeps running while paused: it is online, so the world cannot stop.
func _set_paused(on: bool) -> void:
	_pause.visible = on
	_crosshair.visible = not on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	if on:
		(_pause.find_children("*", "Button", true, false)[0] as Button).grab_focus.call_deferred()


func _draw_crosshair() -> void:
	var c := _crosshair.size * 0.5
	var col := Color(1, 1, 1, 0.85)
	var gap := 5.0
	var arm := 8.0
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_crosshair.draw_line(c + d * gap, c + d * (gap + arm), Color(0, 0, 0, 0.5), 3.0)
		_crosshair.draw_line(c + d * gap, c + d * (gap + arm), col, 1.5)
