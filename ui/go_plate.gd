class_name GoPlate
extends Control
## The plate under the lobby's big Start (part 43; the owner, Dec 14: the lobby "بدائي"): gold
## going deeper toward its foot, a thin light along its top edge, a darker line along its foot as
## its thickness, and now and then a soft shine passing across it, as the phone shooters' Start
## buttons catch the eye. Drawn under the button, which keeps only its word.

## Seconds between two shines, and how long one takes to cross.
const SHINE_EVERY := 4.5
const SHINE_TAKES := 0.9
const TOP := Color("f2c96e")
const FOOT := Color("b98a33")
const EDGE := Color("ffe6a8")
const DEPTH := Color("7a5618")

var button: BaseButton
var _t := 0.0


static func make(for_button: BaseButton) -> GoPlate:
	var p := GoPlate.new()
	p.button = for_button
	return p


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _process(dt: float) -> void:
	_t += dt
	if is_visible_in_tree():
		queue_redraw()


## Where the shine's middle is, 0..1 across the plate, `t` seconds in (below 0 or past 1: none).
static func shine_at(t: float) -> float:
	var into := fposmod(t, SHINE_EVERY)
	return -1.0 if into > SHINE_TAKES else into / SHINE_TAKES


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	var lit := 1.0
	if button:
		if button.button_pressed or (button.is_hovered() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
			lit = 0.82
		elif button.is_hovered():
			lit = 1.08
	var top := Color(TOP.r * lit, TOP.g * lit, TOP.b * lit)
	var foot := Color(FOOT.r * lit, FOOT.g * lit, FOOT.b * lit)
	var r := 8.0
	var deep := 4.0
	# Its thickness: a darker plate a little lower, seen along the foot.
	draw_polygon(_rounded(Rect2(0, deep, w, h - deep), r), PackedColorArray([DEPTH]))
	var face := _rounded(Rect2(0, 0, w, h - deep), r)
	var cols := PackedColorArray()
	for v in face:
		cols.append(top.lerp(foot, clampf(v.y / (h - deep), 0.0, 1.0)))
	draw_polygon(face, cols)
	# The light along the top edge.
	draw_line(Vector2(r, 1.5), Vector2(w - r, 1.5), Color(EDGE, 0.85), 2.0)
	# The shine: a slanted soft band passing across.
	var at := shine_at(_t)
	var band := h * 0.5
	var lean := h * 0.45
	if at >= 0.0 and at <= 1.0 and w > 2.0 * band + lean + 2.0 * r:
		# (Kept wholly on the face: from one end to the other.)
		var x := lerpf(r + band, w - r - band - lean, at)
		var clear := Color(1, 1, 1, 0.0)
		var bright := Color(1, 1, 0.92, 0.3)
		var b := h - deep
		draw_polygon(PackedVector2Array([Vector2(x - band, b), Vector2(x - band + lean, 0), Vector2(x + lean, 0), Vector2(x, b)]),
			PackedColorArray([clear, clear, bright, bright]))
		draw_polygon(PackedVector2Array([Vector2(x, b), Vector2(x + lean, 0), Vector2(x + band + lean, 0), Vector2(x + band, b)]),
			PackedColorArray([bright, bright, clear, clear]))


## A rectangle with its corners cut round (a few points a corner).
static func _rounded(rect: Rect2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [[rect.position + Vector2(rect.size.x - r, r), -90.0], [rect.end - Vector2(r, r), 0.0],
		[Vector2(rect.position.x + r, rect.end.y - r), 90.0], [rect.position + Vector2(r, r), 180.0]]
	for c: Array in corners:
		for i in 5:
			var a := deg_to_rad(float(c[1]) + i * 22.5)
			pts.append(Vector2(c[0]) + Vector2(cos(a), sin(a)) * r)
	return pts
