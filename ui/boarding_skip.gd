class_name BoardingSkip
extends CanvasLayer
## Over the squad boarding the plane (GameState.go_boarding): a small Skip in the bottom corner,
## shown after a moment (as the phone shooters' cut-scenes), and the fade to black at the end
## before the loading screen. It outlives the boarding scene's own nodes (it hangs on the root)
## and is freed once the loading screen is on its way.

## Seconds before Skip shows (a tap at once is likely the Start's own); the fade's length.
const SHOW_AFTER := 0.8
const FADE := 0.35

var on_skip: Callable
var button: Button
var _black: ColorRect
var _t := 0.0


static func make(skip: Callable) -> BoardingSkip:
	var l := BoardingSkip.new()
	l.on_skip = skip
	l._build()
	return l


func _build() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	# (Left to right: the corner is set by hand, a lone control would be mirrored.)
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	add_child(root)
	button = Button.new()
	button.name = "Skip"
	button.text = TranslationServer.translate("boarding.skip") + ("  ‹" if Loc.is_rtl() else "  ›")
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 20)
	var sb := UITheme.box(Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.35), 18, 10, 1)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	for st in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(st, sb)
	button.custom_minimum_size = Vector2(130, 44)
	# The bottom corner on the reading side's end (right in English, left in Arabic).
	var rtl := Loc.is_rtl()
	button.anchor_left = 0.0 if rtl else 1.0
	button.anchor_right = button.anchor_left
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = 28.0 if rtl else -158.0
	button.offset_right = button.offset_left + 130.0
	button.offset_top = -72.0
	button.offset_bottom = -28.0
	button.modulate.a = 0.0
	button.visible = false
	button.pressed.connect(_skip)
	root.add_child(button)
	_black = ColorRect.new()
	_black.name = "Fade"
	_black.color = Color(0, 0, 0, 0)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_black)


func _process(dt: float) -> void:
	_t += dt
	if _t >= SHOW_AFTER and _black.color.a == 0.0:
		button.visible = true
		button.modulate.a = minf(1.0, (_t - SHOW_AFTER) / 0.3)


func _skip() -> void:
	button.disabled = true
	if on_skip.is_valid():
		on_skip.call()


## To black (Skip hidden); awaited before the loading screen comes.
func fade_out() -> void:
	button.visible = false
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0, FADE)
	await tw.finished
