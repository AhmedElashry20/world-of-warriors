class_name MatchCallView
extends Control
## A match's big moments over the game (the last minute, overtime, the last two squads): the words
## large between two thin lines that run out from the middle, a second line under them, on a soft
## dark band, for a moment. Drawn by itself, a few draw calls, nothing kept. The end's drums play
## from here too, coming in and going out.

const IN := 0.28
const HOLD := 2.1
const OUT := 0.45
const GOLD := Color(1.0, 0.8, 0.3)
## How far down the middle of the band is (share of the height): over the crosshair, under the top.
const DOWN := 0.27
const DRUMS := "res://assets/audio/world/drums_last.wav"
const DRUMS_DB := -13.0

var _text := ""
var _sub := ""
var _t := -1.0
var _drums: AudioStreamPlayer
var _drums_on := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


func show_call(text: String, sub: String) -> void:
	_text = text
	_sub = sub
	_t = 0.0
	visible = true
	queue_redraw()


## The drums in or out (faded; made the first time they are wanted).
func set_drums(on: bool) -> void:
	if on == _drums_on:
		return
	_drums_on = on
	if on and _drums == null:
		_drums = AudioStreamPlayer.new()
		_drums.stream = Ambience.looped(DRUMS)
		_drums.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else &"Master"
		_drums.volume_db = -50.0
		add_child(_drums)
	if _drums == null:
		return
	var tw := create_tween()
	if on:
		_drums.play()
		tw.tween_property(_drums, "volume_db", DRUMS_DB, 1.5).set_trans(Tween.TRANS_SINE)
	else:
		tw.tween_property(_drums, "volume_db", -50.0, 0.8)
		tw.tween_callback(func() -> void:
			if not _drums_on:
				_drums.stop())


func _process(dt: float) -> void:
	if _t < 0.0:
		return
	_t += dt
	if _t >= IN + HOLD + OUT:
		_t = -1.0
		visible = false
	queue_redraw()


func _draw() -> void:
	if _t < 0.0 or _text == "":
		return
	var s := size.y / 720.0
	var k := ease(clampf(_t / IN, 0.0, 1.0), 0.3)
	var a := k * (1.0 - clampf((_t - IN - HOLD) / OUT, 0.0, 1.0))
	var bold := UITheme.font(true)
	var font := UITheme.font()
	var fs := int(46 * s)
	var sub_fs := int(20 * s)
	var mid := Vector2(size.x * 0.5, size.y * DOWN)
	var w := bold.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var half := maxf(w * 0.5 + 60.0 * s, 210.0 * s)
	var tall := (112.0 if _sub != "" else 66.0) * s
	# The band: dark in the middle, nothing at its ends.
	var dark := Color(0.02, 0.025, 0.03, 0.62 * a)
	var none := Color(dark, 0.0)
	var reach := half * 1.55 * k
	for side: float in [-1.0, 1.0]:
		draw_polygon(PackedVector2Array([mid + Vector2(0, -tall * 0.5), mid + Vector2(reach * side, -tall * 0.5), mid + Vector2(reach * side, tall * 0.5), mid + Vector2(0, tall * 0.5)]),
			PackedColorArray([dark, none, none, dark]))
		for edge: float in [-1.0, 1.0]:
			var y := mid.y + tall * 0.5 * edge
			draw_polygon(PackedVector2Array([Vector2(mid.x, y - s), Vector2(mid.x + reach * side, y - s), Vector2(mid.x + reach * side, y + s), Vector2(mid.x, y + s)]),
				PackedColorArray([Color(GOLD, 0.9 * a), Color(GOLD, 0.0), Color(GOLD, 0.0), Color(GOLD, 0.9 * a)]))
	var base := mid.y + (fs * 0.36 if _sub == "" else -6.0 * s)
	draw_string_outline(bold, Vector2(mid.x - w * 0.5, base), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(6 * s), Color(0, 0, 0, 0.55 * a))
	draw_string(bold, Vector2(mid.x - w * 0.5, base), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.96, 0.86, a))
	if _sub != "":
		var sw := font.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
		var sa := a * clampf((_t - IN) / 0.25, 0.0, 1.0)
		draw_string_outline(font, Vector2(mid.x - sw * 0.5, base + 36.0 * s), _sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, int(4 * s), Color(0, 0, 0, 0.55 * sa))
		draw_string(font, Vector2(mid.x - sw * 0.5, base + 36.0 * s), _sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, Color(GOLD, sa))
