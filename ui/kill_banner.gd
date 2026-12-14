class_name KillBanner
extends Control
## Your own kill, under the crosshair for a moment (part 47; the owner, Dec 14: the screens to the
## level of the phone shooters): a gold ring with your kills this match inside it, the one you
## took down beside it, a small word over the name. It springs in, stays, then fades. One
## Control drawing itself (a ring, a disc, three words): a handful of draw calls, nothing kept.

const POP := 0.18
const HOLD := 1.8
const FADE := 0.35
const GOLD := Color(0.886, 0.69, 0.29)
const HEAD := Color(1.0, 0.45, 0.3)
## Below the middle, over the weapon bar and clear of your own soldier, on a 720 px high screen.
const BELOW := 192.0

var victim := ""
var count := 0
var head := false
var _t := -1.0


static func make() -> KillBanner:
	var b := KillBanner.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.layout_direction = Control.LAYOUT_DIRECTION_LTR
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.visible = false
	return b


## A new kill: shown from the start again (the newer one takes the older's place).
func show_kill(name: String, n: int, headshot: bool) -> void:
	victim = name
	count = n
	head = headshot
	_t = 0.0
	visible = true
	queue_redraw()


## 0..1 how big (springing past 1 a little, then settling) and how seen, `t` seconds in; [-1, 0]
## when over.
static func look_at(t: float) -> Vector2:
	if t < 0.0 or t >= POP + HOLD + FADE:
		return Vector2(-1.0, 0.0)
	if t < POP:
		var k := t / POP
		return Vector2(1.35 - 0.35 * ease(k, 0.4), k)
	if t < POP + HOLD:
		return Vector2(1.0, 1.0)
	return Vector2(1.0, 1.0 - (t - POP - HOLD) / FADE)


func _process(dt: float) -> void:
	if _t < 0.0:
		return
	_t += dt
	if look_at(_t).x < 0.0:
		_t = -1.0
		visible = false
	queue_redraw()


func _draw() -> void:
	var lk := look_at(_t)
	if lk.x < 0.0:
		return
	var s := size.y / 720.0
	var grow := lk.x
	var a := lk.y
	var bold := UITheme.font(true)
	var font := UITheme.font()
	var name_fs := int(22 * s)
	var cap_fs := int(14 * s)
	var r := 22.0 * s * grow
	var name_w := bold.get_string_size(victim, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
	var gap := 12.0 * s
	var wide := r * 2.0 + gap + name_w
	var rtl := Loc.is_rtl()
	var cy := size.y * 0.5 + BELOW * s
	var left := size.x * 0.5 - wide * 0.5
	# In Arabic the ring stands on the right, the name reads from it leftwards.
	var ring_x := left + wide - r if rtl else left + r
	var name_x := left if rtl else left + r * 2.0 + gap
	var c := Vector2(ring_x, cy)
	var ring_col := HEAD if head else GOLD
	# Shapes first, then words (one batch each).
	draw_circle(c, r, Color(0.03, 0.04, 0.05, 0.7 * a))
	draw_arc(c, r, 0.0, TAU, 40, Color(ring_col, a), maxf(2.0 * s, 1.0), true)
	# Four short ticks on the ring, a sight's marks, thin.
	for k in 4:
		var d := Vector2.from_angle(k * TAU / 4.0 + TAU / 8.0)
		draw_line(c + d * (r - 5.0 * s), c + d * (r + 4.0 * s), Color(ring_col, a), maxf(1.5 * s, 1.0), true)
	var num := Loc.num(count)
	var num_fs := int(20 * s * grow)
	var nw := bold.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, num_fs).x
	draw_string(bold, c + Vector2(-nw * 0.5, num_fs * 0.36), num, HORIZONTAL_ALIGNMENT_LEFT, -1, num_fs, Color(1, 1, 1, a))
	# (A headshot shows in the ring's colour; the score popup over the crosshair says it in words.)
	var word := tr("kill.banner")
	var ww := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_fs).x
	var word_x := name_x + name_w - ww if rtl else name_x
	draw_string_outline(font, Vector2(word_x, cy - 8.0 * s), word, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_fs, int(3 * s), Color(0, 0, 0, 0.5 * a))
	draw_string(font, Vector2(word_x, cy - 8.0 * s), word, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_fs, Color(GOLD.lerp(Color.WHITE, 0.25), a))
	draw_string_outline(bold, Vector2(name_x, cy + 17.0 * s), victim, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs, int(4 * s), Color(0, 0, 0, 0.55 * a))
	draw_string(bold, Vector2(name_x, cy + 17.0 * s), victim, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs, Color(1, 1, 1, a))
