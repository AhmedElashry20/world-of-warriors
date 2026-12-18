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
## The wall clock at the last frame counted (0: none yet).
var _wall_us := 0
var _since := 0.0
var _shown := {"fps": 0.0, "ms": 0.0, "worst": 0.0, "dc": 0}
## The box the phone buttons' layout editor shows at the foot of its screen (part 48): while the
## editor is open (group "touch_editor") the lobby's and the match's own boxes stand aside, the
## lobby's lay half under the editor's bar at the top.
var in_editor := false
## In a match a tap on the box runs PerfScan (each part of the frame off a few seconds, measured);
## its lines are shown under the box until the next tap.
var _scan: PerfScan
var _scan_lines := PackedStringArray()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Left to right in either language: it is a meter, read as numbers.
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(20, 8)
	size = Vector2(WIDTH, HEIGHT)
	if _auto_in == 0.0 and GameState.cli.has("perf-scan"):
		_auto_in = maxf(float(GameState.cli["perf-scan"]), 1.0)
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


## The match the box is in (a scene with ping_ms), or null (the lobby, the menus).
func _match() -> Node:
	var cur := get_tree().current_scene if is_inside_tree() else null
	return cur if cur and cur.has_method("ping_ms") else null


func _gui_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventScreenTouch and event.pressed)
	if not tap:
		return
	accept_event()
	if not _scan_lines.is_empty():
		_scan_lines = PackedStringArray()
		z_index = 0
		queue_redraw()
		return
	var m := _match()
	if m == null or (_scan and _scan.running()):
		return
	_start_scan(m)


var _auto_in := 0.0
func _start_scan(m: Node) -> void:
	if _scan == null:
		_scan = PerfScan.new()
		add_child(_scan)
		_scan.finished.connect(_scanned)
	_scan.start(m)


func _scanned(lines: PackedStringArray) -> void:
	_scan_lines = lines
	z_index = 100
	queue_redraw()
	# (--wow-perf-scan-shot=path: the screen with the results kept as a picture.)
	if GameState.cli.has("perf-scan-shot"):
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(String(GameState.cli["perf-scan-shot"]))


func _process(dt: float) -> void:
	visible = Settings.perf_stats and (in_editor or get_tree().get_first_node_in_group(&"touch_editor") == null)
	mouse_filter = Control.MOUSE_FILTER_STOP if visible and not in_editor and _match() != null else Control.MOUSE_FILTER_IGNORE
	# (--wow-perf-scan=N: the scan started by itself N seconds into a match, for measuring in the cloud.)
	if GameState.cli.has("perf-scan") and _scan == null and _match() != null:
		_auto_in -= dt
		if _auto_in <= 0.0:
			_start_scan(_match())
	if not visible:
		_deltas.clear()
		_since = 0.0
		_wall_us = 0
		return
	# (Timed by the wall clock: the engine's delta is cut to the physics steps a frame may catch up,
	# Quality.catch_up, so on a slow phone every frame past 66 ms read as 66 ms, 15 fps.)
	var now := Time.get_ticks_usec()
	var wall := (now - _wall_us) / 1000000.0 if _wall_us > 0 else dt
	_wall_us = now
	_deltas.append(wall)
	_since += wall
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
	if _scan and _scan.running():
		var p := _scan.progress()
		parts.append(["%d/%d" % [p.x, p.y], tr("perf.scan.running"), Color(1.0, 0.78, 0.3)])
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
	# The scan's lines in a panel at the top of the screen's middle, over the rest of the screen's
	# panels (the squad's list is under the box), right-aligned in Arabic.
	if not _scan_lines.is_empty():
		var line_h := 26.0
		var fs := 17
		var w := 0.0
		for l in _scan_lines:
			w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var screen := get_viewport_rect().size
		var at_x := (screen.x - w - 28.0) * 0.5 - position.x
		var top := 70.0 - position.y
		draw_rect(Rect2(Vector2(at_x, top), Vector2(w + 28.0, line_h * _scan_lines.size() + 14.0)), Color(0.05, 0.05, 0.06, 0.88))
		var rtl := TranslationServer.get_locale().begins_with("ar")
		for i in _scan_lines.size():
			draw_string(font, Vector2(at_x + 14.0, top + 6.0 + line_h * (i + 1) - 6.0), _scan_lines[i],
				HORIZONTAL_ALIGNMENT_RIGHT if rtl else HORIZONTAL_ALIGNMENT_LEFT, w, fs,
				Color(1.0, 0.85, 0.45) if i == 0 else Color.WHITE)
	# The box fits what it says (the Arabic words are longer than "FPS").
	if absf(x - size.x) > 1.0:
		set_deferred("size", Vector2(x, size.y))
