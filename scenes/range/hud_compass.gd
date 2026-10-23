class_name HudCompass
extends Control
## A compass strip across the top of the screen: the heading the view faces in the middle, ticks
## every 5 degrees, numbers every 15, the eight winds named, fading towards the ends.

const SPAN := 120.0
const WIDTH := 440.0
const HEIGHT := 30.0
const WINDS := {0: "compass.n", 45: "compass.ne", 90: "compass.e", 135: "compass.se", 180: "compass.s",
	225: "compass.sw", 270: "compass.w", 315: "compass.nw"}

var session: Node


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	custom_minimum_size = Vector2(WIDTH, HEIGHT + 18.0)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	offset_top = 6.0
	offset_bottom = 6.0 + HEIGHT + 18.0


## Degrees clockwise from north (-Z) that a camera with this basis faces.
static func heading(basis: Basis) -> float:
	var f := -basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)


func _process(_dt: float) -> void:
	var p: Node = session.local_player if session else null
	visible = p != null and p.alive and p.camera != null
	queue_redraw()


func _draw() -> void:
	var p: Node = session.local_player
	if p == null or p.camera == null:
		return
	var h := heading(p.camera.global_basis)
	var font := get_theme_default_font()
	var mid := WIDTH * 0.5
	var per_deg := WIDTH / SPAN
	draw_rect(Rect2(0, 0, WIDTH, HEIGHT), Color(0, 0, 0, 0.22))
	var first := int(ceil((h - SPAN * 0.5) / 5.0)) * 5
	var deg := first
	while deg <= h + SPAN * 0.5:
		var x := mid + (deg - h) * per_deg
		var a := clampf(1.0 - absf(x - mid) / mid, 0.0, 1.0)
		a = a * a * (3.0 - 2.0 * a)
		var d := posmod(deg, 360)
		var col := Color(1, 1, 1, 0.9 * a)
		if d % 45 == 0:
			draw_line(Vector2(x, 2), Vector2(x, 12), col, 2.0)
			var text := tr(WINDS[d])
			var size := 15 if d % 90 == 0 else 12
			var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			var c := Color(1.0, 0.82, 0.45, a) if d == 0 else col
			draw_string(font, Vector2(x - w * 0.5, 27), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)
		elif d % 15 == 0:
			draw_line(Vector2(x, 2), Vector2(x, 9), col, 1.5)
			var num := Loc.num(d)
			var w := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			draw_string(font, Vector2(x - w * 0.5, 25), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.6 * a))
		else:
			draw_line(Vector2(x, 2), Vector2(x, 6), Color(1, 1, 1, 0.5 * a), 1.0)
		deg += 5
	# The heading itself, under a marker in the middle.
	draw_colored_polygon(PackedVector2Array([Vector2(mid - 6, HEIGHT + 7), Vector2(mid + 6, HEIGHT + 7), Vector2(mid, HEIGHT + 1)]), Color(1.0, 0.82, 0.45))
	var hd := Loc.num(roundi(h) % 360)
	var hw := font.get_string_size(hd, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font, Vector2(mid - hw * 0.5, HEIGHT + 19), hd, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.85))
