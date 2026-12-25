extends Control
## The opening film ("the night the lights went out", docs/FILM.md): shown once, the first time the game is
## opened, and again from the settings. The picture has no words on it: they are written here in the player's
## language, at the times tools/film/cut.py gives (WORDS). A tap or a key ends it.

const FILM := "res://assets/ui/film/opening.ogv"
# (Beside the story: that folder is in every export preset's list of JSON, docs/BUILD_STORES.md.)
const WORDS := "res://data/story/opening_film.json"
## A word comes and goes over this long (s).
const EASE := 0.18

var _video: VideoStreamPlayer
var _said: Label
var _place: Label
var _words: Array = []
var _done := false
var _shown := 0.0


## Whether there is a film to show, and it has not been shown on this phone.
static func due() -> bool:
	return not Settings.film_seen and ResourceLoader.exists(FILM)


func _ready() -> void:
	GameState.play_music("")
	theme = UITheme.get_theme()
	Settings.set_value("film_seen", true)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	# (The tap that skips is this screen's own: _gui_input.)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(bg))
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WORDS)) if FileAccess.file_exists(WORDS) else null
	_words = parsed if parsed is Array else []
	_video = VideoStreamPlayer.new()
	_video.stream = load(FILM) if ResourceLoader.exists(FILM) else null
	_video.expand = true
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_video.bus = &"UI" if AudioServer.get_bus_index(&"UI") >= 0 else &"Master"
	_video.finished.connect(_leave)
	add_child(_video)
	_said = _line(30, HORIZONTAL_ALIGNMENT_CENTER)
	_place = _line(26, HORIZONTAL_ALIGNMENT_RIGHT)
	var skip := UIKit.label("intro.skip", &"Caption")
	skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	skip.offset_left = -240
	skip.offset_top = 16
	skip.offset_right = -28
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip.modulate.a = 0.6
	add_child(skip)
	resized.connect(_fit)
	_fit()
	if _video.stream == null:
		_leave.call_deferred()
		return
	_video.play()


func _line(size_px: int, side: HorizontalAlignment) -> Label:
	var l := UIKit.label("", &"", false)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = side
	l.modulate.a = 0.0
	add_child(l)
	return l


## The film across the whole width (its own 2.39 : 1), the words at its foot.
func _fit() -> void:
	var h := minf(size.x / 2.388, size.y)
	_video.size = Vector2(h * 2.388, h)
	_video.position = (size - _video.size) * 0.5
	var foot := _video.position.y + _video.size.y
	_said.size = Vector2(size.x - 80.0, 44.0)
	# (Under the picture where there is room, else on it: never across its edge.)
	_said.position = Vector2(40.0, foot + 6.0 if size.y - foot > 56.0 else foot - 56.0)
	_place.size = Vector2(520.0, 40.0)
	_place.position = Vector2(size.x - 580.0, foot - 112.0)


func _process(_dt: float) -> void:
	if _done or _video.stream == null:
		return
	var t := _video.stream_position
	var said := word_at(_words, t, false)
	var place := word_at(_words, t, true)
	_put(_said, said, t)
	_put(_place, place, t)


## The word (`place`: the city's name) on the picture at `t` seconds, {} for none.
static func word_at(words: Array, t: float, place: bool) -> Dictionary:
	for w: Dictionary in words:
		if w.has("place") == place and t >= float(w["at"]) and t < float(w["at"]) + float(w["for"]):
			return w
	return {}


func _put(l: Label, w: Dictionary, t: float) -> void:
	if w.is_empty():
		l.modulate.a = 0.0
		return
	var text := tr(String(w["place"])) if w.has("place") else tr(String(w["say"]))
	if String(w.get("who", "")) != "":
		text = "%s: %s" % [tr(String(w["who"])), text]
	l.text = text
	l.modulate.a = clampf(minf(t - float(w["at"]), float(w["at"]) + float(w["for"]) - t) / EASE, 0.0, 1.0)


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		_leave()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed():
		_leave()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_leave()


func _leave() -> void:
	if _done:
		return
	_done = true
	_video.stop()
	GameState.go_loading(GameState.MAIN_MENU, {"start": true})
