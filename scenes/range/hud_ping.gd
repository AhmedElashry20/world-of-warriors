class_name HudPing
extends Control
## The ping in the top-left corner, as PUBG Mobile shows it (Settings.ping_shown, on by default):
## four signal bars and the round trip to the server in ms, green under 60, yellow to 120, red
## above. Read from the server link's own round-trip time (Range.ping_ms) twice a second; against
## bots with no server (hosting the match on the phone) the bars are grey and the number a dash.
## Beside the performance box when that is shown. Costs a rectangle, the bars and one string.

const HEIGHT := 30.0
const EVERY := 0.5
## Round trips (ms) under which the ping is good (green), then fair (yellow); above, bad (red).
const GOOD_MS := 60
const FAIR_MS := 120
## Above this the link is very poor: a single bar lit.
const POOR_MS := 250

var session: Node
## The performance box beside which it sits (to its right when that is shown).
var perf: Control
## For pictures of the HUD: a ping shown as if connected (-2: read it from the link).
var fake_ms := -2

var _ms := -1
var _since := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Left to right in either language: a meter, read as a number.
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	size = Vector2(96, HEIGHT)
	_place()
	visible = Settings.ping_shown
	set_process(true)
	_read()


## How good a round trip is: 0 no link (offline), 1 good, 2 fair, 3 bad.
static func level(ms: int) -> int:
	if ms < 0:
		return 0
	if ms < GOOD_MS:
		return 1
	if ms <= FAIR_MS:
		return 2
	return 3


## How many of the four bars are lit for a round trip (none offline).
static func bars(ms: int) -> int:
	match level(ms):
		0:
			return 0
		1:
			return 4
		2:
			return 3
	return 1 if ms > POOR_MS else 2


static func level_color(lvl: int) -> Color:
	match lvl:
		1:
			return Color(0.45, 0.9, 0.5)
		2:
			return Color(1.0, 0.85, 0.3)
		3:
			return Color(1.0, 0.4, 0.35)
	return Color(1, 1, 1, 0.45)



func _process(dt: float) -> void:
	visible = Settings.ping_shown
	if not visible:
		return
	_place()
	_since += dt
	if _since < EVERY:
		return
	_since = 0.0
	_read()


func _read() -> void:
	var ms := fake_ms
	if ms == -2:
		ms = int(session.ping_ms()) if session and session.has_method("ping_ms") else -1
	if ms != _ms:
		_ms = ms
		queue_redraw()


## Right of the performance box when it is shown, else in the corner itself.
func _place() -> void:
	var x := 20.0
	if perf and perf.visible:
		x = perf.position.x + perf.size.x + 6.0
	if absf(position.x - x) > 0.5 or position.y != 8.0:
		position = Vector2(x, 8.0)


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := 16
	var lvl := level(_ms)
	var col := level_color(lvl)
	var text := "—" if lvl == 0 else "%d %s" % [_ms, tr("ping.ms")]
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := 8.0 + 22.0 + 6.0 + tw + 8.0
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, size.y)), Color(0, 0, 0, 0.45))
	# Four bars rising left to right, the lit ones in the level's colour, the rest faint.
	var lit := bars(_ms)
	var dim := Color(1, 1, 1, 0.22)
	for i in 4:
		var h := 6.0 + i * 4.0
		draw_rect(Rect2(Vector2(8.0 + i * 6.0, size.y - 7.0 - h), Vector2(4.0, h)), col if i < lit else dim)
	draw_string(font, Vector2(8.0 + 22.0 + 6.0, size.y * 0.5 + 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col if lvl > 0 else Color(1, 1, 1, 0.7))
	if absf(w - size.x) > 1.0:
		set_deferred("size", Vector2(w, size.y))
