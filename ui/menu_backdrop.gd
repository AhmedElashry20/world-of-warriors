class_name MenuBackdrop
extends Control
## Painted dusk-over-dunes background for menu screens (no image assets required).

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var top := Color("0f1319")
	var mid := Color("3a2a26")
	var horizon := Color("b8724a")
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.62), Vector2(0, h * 0.62)]),
		PackedColorArray([top, top, horizon, horizon]))
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.62), Vector2(w, h * 0.62), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([mid, mid, Color("120f0e"), Color("120f0e")]))
	draw_circle(Vector2(w * (0.3 if Loc.is_rtl() else 0.7), h * 0.58), h * 0.07, Color("e9b26b", 0.85))
	_ridge(h * 0.6, h * 0.05, Color("4a3328"), 3.1, w, h)
	_ridge(h * 0.68, h * 0.07, Color("2e211c"), 1.7, w, h)
	_ridge(h * 0.78, h * 0.06, Color("1a1412"), 5.3, w, h)


func _ridge(base: float, amp: float, color: Color, seed: float, w: float, h: float) -> void:
	var pts := PackedVector2Array()
	pts.append(Vector2(0, h))
	var steps := 48
	for i in steps + 1:
		var x := w * float(i) / steps
		var y := base - amp * (0.6 * sin(x / w * 5.0 + seed) + 0.4 * sin(x / w * 13.0 + seed * 2.0))
		pts.append(Vector2(x, y))
	pts.append(Vector2(w, h))
	draw_colored_polygon(pts, color)
