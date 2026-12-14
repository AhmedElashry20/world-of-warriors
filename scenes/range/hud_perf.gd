class_name HudPerf
extends Control
## The performance box (Settings.perf_stats, on by default since v21): a small box in the top-left corner
## with the frame rate (green, amber or red), the time a frame takes on average and the slowest
## frame of the last half second (a hitch shows there even when the average is fine), and the
## draw calls. Read twice a second, so the numbers can be read on the owner's own phone; it costs
## one rectangle and a few words.

const WIDTH := 300.0
const HEIGHT := 30.0
const EVERY := 0.5
## Frame rates at and above which the number is green, then amber; below, red.
const GOOD_FPS := 50.0
const FAIR_FPS := 30.0

var _deltas := PackedFloat32Array()
var _since := 0.0
var _shown := {"fps": 0.0, "ms": 0.0, "worst": 0.0, "dc": 0}
## The box the phone buttons' layout editor shows at the foot of its screen (part 48): while the
## editor is open (group "touch_editor") the lobby's and the match's own boxes stand aside, the
## lobby's lay half under the editor's bar at the top.
var in_editor := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Left to right in either language: it is a meter, read as numbers.
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(20, 8)
	size = Vector2(WIDTH, HEIGHT)
	visible = Settings.perf_stats


## What a run of frame times (seconds) comes to: {fps, ms (the average frame), worst (ms)}.
static func summarise(deltas: PackedFloat32Array) -> Dictionary:
	if deltas.is_empty():
		return {"fps": 0.0, "ms": 0.0, "worst": 0.0}
	var total := 0.0
	var worst := 0.0
	for d in deltas:
		total += d
		worst = maxf(worst, d)
	if total <= 0.0:
		return {"fps": 0.0, "ms": 0.0, "worst": 0.0}
	return {"fps": deltas.size() / total, "ms": total / deltas.size() * 1000.0, "worst": worst * 1000.0}


static func fps_color(fps: float) -> Color:
	if fps >= GOOD_FPS:
		return Color(0.45, 0.9, 0.5)
	if fps >= FAIR_FPS:
		return Color(1.0, 0.78, 0.3)
	return Color(1.0, 0.4, 0.35)


func _process(dt: float) -> void:
	visible = Settings.perf_stats and (in_editor or get_tree().get_first_node_in_group(&"touch_editor") == null)
	if not visible:
		_deltas.clear()
		_since = 0.0
		return
	_deltas.append(dt)
	_since += dt
	if _since < EVERY:
		return
	_shown = summarise(_deltas)
	_shown["dc"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_deltas.clear()
	_since = 0.0
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	var font := get_theme_default_font()
	var big := 18
	var small := 11
	var base := size.y * 0.5 + 6.0
	var x := 8.0
	var parts := [
		[str(roundi(_shown["fps"])), tr("perf.fps"), fps_color(_shown["fps"])],
		["%.1f" % _shown["ms"], tr("perf.ms"), Color.WHITE],
		["%.0f" % _shown["worst"], tr("perf.worst"), Color(1, 1, 1, 0.75) if _shown["worst"] < 50.0 else Color(1.0, 0.55, 0.4)],
		[str(int(_shown["dc"])), tr("perf.draws"), Color.WHITE],
	]
	# The numbers first, then the small words: each size is its own glyph sheet, and drawing them
	# in turn made a draw call of every one (9 for the box, now 3).
	var at := []
	for p: Array in parts:
		at.append(x)
		x += font.get_string_size(p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + 3.0
		at.append(x)
		x += font.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, small).x + 10.0
	for i in parts.size():
		draw_string(font, Vector2(at[i * 2], base), parts[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, big, parts[i][2])
	for i in parts.size():
		draw_string(font, Vector2(at[i * 2 + 1], base), parts[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1, 1, 1, 0.6))
	# The box fits what it says (the Arabic words are longer than "FPS").
	if absf(x - size.x) > 1.0:
		set_deferred("size", Vector2(x, size.y))
