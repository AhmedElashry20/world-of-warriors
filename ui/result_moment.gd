class_name ResultMoment
extends Control
## The first breath of a match's end (Dec 25): the owner's end video clear on the whole screen, the
## result's word struck large across it, the score run up under it, gold rising for a win and ash
## falling for a defeat; then it lifts away and the table comes in under it. A tap goes straight to
## the table. All drawn here in a few calls; nothing kept but its clock.

const IN := 0.22
const HOLD := 1.75
const OUT := 0.4
const LENGTH := IN + HOLD + OUT
const GOLD := Color(1.0, 0.8, 0.3)
const LOST := Color(0.9, 0.38, 0.28)
const EVEN := Color(0.88, 0.88, 0.86)
const BITS := 46

var word := ""
var line := ""
var color := GOLD
## The two scores (yours first); empty: the line alone.
var score: Array = []
var sides := [Color("5aa0d8"), Color("d0614b")]
var _t := -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func play(with_word: String, with_line: String, with_color: Color, with_score: Array = []) -> void:
	word = with_word
	line = with_line
	color = with_color
	score = with_score
	_t = 0.0
	visible = true
	queue_redraw()


func stop() -> void:
	_t = -1.0
	visible = false


## Whether the table waits still: 0 while the word stands, 1 once it is all there.
func table_in() -> float:
	return 1.0 if _t < 0.0 else smoothstep(IN + HOLD + OUT * 0.4, LENGTH, _t)


## The screen held for the moment: a tap ends it (and presses nothing behind it).
func _gui_input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventScreenTouch or event is InputEventMouseButton) and event.is_pressed()
	if tap and _t >= 0.0:
		_t = maxf(_t, IN + HOLD)
		accept_event()


func _process(dt: float) -> void:
	if _t < 0.0:
		return
	# (The first frames are the slow ones, the squad's stage being built: the word is not skipped.)
	_t += minf(dt, 0.05)
	if _t >= LENGTH:
		stop()
	queue_redraw()


## A score on its way up: `to` after the word has landed, over 0.8 s.
static func counted(to: int, t: float) -> int:
	return roundi(to * ease(clampf((t - IN - 0.15) / 0.8, 0.0, 1.0), 0.35))


func _draw() -> void:
	if _t < 0.0 or word == "":
		return
	var s := size.y / 720.0
	var land := clampf(_t / IN, 0.0, 1.0)
	var gone := clampf((_t - IN - HOLD) / OUT, 0.0, 1.0)
	var a := land * (1.0 - gone)
	var mid := Vector2(size.x * 0.5, size.y * 0.44 - 150.0 * s * gone * gone)
	# The dark it stands on: deep in the middle, none at the screen's edges.
	var dark := Color(0.02, 0.022, 0.028, 0.72 * a)
	var clear := Color(dark, 0.0)
	var tall := 215.0 * s
	for side: float in [-1.0, 1.0]:
		var far := size.x * 0.5 * side
		for up: float in [-1.0, 1.0]:
			draw_polygon(PackedVector2Array([mid, mid + Vector2(far, 0), mid + Vector2(far, tall * up), mid + Vector2(0, tall * up)]),
					PackedColorArray([dark, Color(dark, dark.a * 0.35), clear, clear]))
	_draw_bits(s, a)
	var bold := UITheme.font(true)
	var fs := int(172 * s)
	var w := bold.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if w > size.x * 0.8:
		fs = int(fs * size.x * 0.8 / w)
		w = bold.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	# Struck: from half as large again, settling a hair past its size and back; then it keeps
	# growing very slowly while it stands.
	var big := lerpf(1.55, 1.0, ease(land, 0.3)) + 0.035 * sin(clampf((_t - IN) / 0.18, 0.0, 1.0) * PI) + 0.02 * clampf((_t - IN) / HOLD, 0.0, 1.0)
	draw_set_transform(mid, 0.0, Vector2(big, big))
	var at := Vector2(-w * 0.5, fs * 0.2)
	draw_string_outline(bold, at + Vector2(0, 5 * s), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(14 * s), Color(0, 0, 0, 0.5 * a))
	draw_string(bold, at, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(color.lerp(Color.WHITE, 1.0 - clampf((_t - IN) / 0.3, 0.0, 1.0)), a))
	draw_set_transform(Vector2.ZERO)
	# A line of its colour running out from the middle under it.
	var run := ease(clampf((_t - IN * 0.5) / 0.4, 0.0, 1.0), 0.3) * 330.0 * s
	var y := mid.y + 92.0 * s
	for side: float in [-1.0, 1.0]:
		draw_polygon(PackedVector2Array([Vector2(mid.x, y - 1.5 * s), Vector2(mid.x + run * side, y - 0.5 * s), Vector2(mid.x + run * side, y + 0.5 * s), Vector2(mid.x, y + 1.5 * s)]),
				PackedColorArray([Color(color, a), Color(color, 0.0), Color(color, 0.0), Color(color, a)]))
	var under := a * clampf((_t - IN) / 0.25, 0.0, 1.0)
	if score.size() == 2:
		var nfs := int(54 * s)
		var rtl := Loc.is_rtl()
		for i in 2:
			var text := Loc.num(counted(int(score[i]), _t))
			var nw := bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
			# (Yours on the side the reading starts from.)
			var right := (i == 0) == rtl
			var x := mid.x + 34.0 * s if right else mid.x - 34.0 * s - nw
			draw_string_outline(bold, Vector2(x, y + 62.0 * s), text, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, int(7 * s), Color(0, 0, 0, 0.55 * under))
			draw_string(bold, Vector2(x, y + 62.0 * s), text, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, Color((sides[i] as Color).lightened(0.15), under))
		draw_rect(Rect2(mid.x - 11.0 * s, y + 41.0 * s, 22.0 * s, 4.0 * s), Color(1, 1, 1, 0.6 * under))
	elif line != "":
		var font := UITheme.font()
		var lfs := int(27 * s)
		var lw := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
		draw_string_outline(font, Vector2(mid.x - lw * 0.5, y + 44.0 * s), line, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, int(5 * s), Color(0, 0, 0, 0.55 * under))
		draw_string(font, Vector2(mid.x - lw * 0.5, y + 44.0 * s), line, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, Color(0.95, 0.93, 0.88, under))


## Sparks rising (a win) or ash coming down (a defeat): one mesh, one draw call.
func _draw_bits(s: float, a: float) -> void:
	if color == EVEN:
		return
	var up := color == GOLD
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var index := PackedInt32Array()
	for i in BITS:
		var r0 := fposmod(sin(i * 12.9898) * 43758.5, 1.0)
		var r1 := fposmod(sin(i * 78.233) * 12345.7, 1.0)
		var r2 := fposmod(sin(i * 39.425) * 24634.6, 1.0)
		var way := fposmod(r1 + _t * lerpf(0.1, 0.32, r2) * (1.0 if up else 0.45), 1.0)
		var c := Vector2(size.x * r0 + sin(_t * (1.0 + r2) + i) * 16.0 * s, size.y * ((1.0 - way) if up else way))
		var big := lerpf(1.6, 5.0, r2 * r2) * s
		var turn := Vector2.from_angle(_t * (r1 - 0.5) * 6.0 + i) * big
		var col := (GOLD.lerp(Color(1.0, 0.5, 0.15), r1) if up else Color(0.55, 0.53, 0.5)) as Color
		col.a = a * sin(way * PI) * (0.95 if up else 0.6)
		var n := points.size()
		points.append_array([c + turn, c + turn.orthogonal() * 0.55, c - turn, c - turn.orthogonal() * 0.55])
		for k in 4:
			colors.append(col)
		index.append_array([n, n + 1, n + 2, n, n + 2, n + 3])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), index, points, colors)
