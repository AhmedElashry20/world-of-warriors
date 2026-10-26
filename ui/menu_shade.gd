class_name MenuShade
extends Control
## A darkening over the lobby's 3D scene down its left side and along its foot, so the writing
## there reads; the soldier in the middle stays clear.

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var dark := Color(0.04, 0.04, 0.05, 0.78)
	var clear := Color(0.04, 0.04, 0.05, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.38, 0), Vector2(w * 0.38, h), Vector2(0, h)]),
		PackedColorArray([dark, clear, clear, dark]))
	draw_polygon(PackedVector2Array([Vector2(w * 0.72, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.72, h)]),
		PackedColorArray([clear, Color(dark, 0.6), Color(dark, 0.6), clear]))
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.72), Vector2(w, h * 0.72), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([clear, clear, Color(dark, 0.7), Color(dark, 0.7)]))
