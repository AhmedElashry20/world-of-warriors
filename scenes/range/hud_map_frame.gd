class_name HudMapFrame
extends Control
## Round the whole map while it is open, as PUBG Mobile frames its map: the game behind it dimmed,
## and a bar over the map with where you are (the quarter's name), the circle's clock and how far
## the safe circle is (or that you are inside it), a button to take your marker off when one is
## set, and a close button. Taps on the bar come through tap_at (the phone: RangeHud.touch_tap;
## a computer: a click). Drawn only while the map is open: a dim, a bar, a few rectangles and two runs of words.

const BAR_H := 42.0
## How far past the close button's square a finger still closes the map: the square is 32 px,
## smaller than a fingertip on a phone, so the tap counts over 64 px.
const CLOSE_REACH := 16.0
const GAP := 6.0
## Over the game while the map is open (the stick on the left still walks).
const DIM := Color(0.02, 0.03, 0.05, 0.42)
const SAFE := Color(0.45, 0.85, 0.5)
const WARN := Color(1.0, 0.55, 0.2)
const FS := 15
const BAR_BG := Color(0.07, 0.08, 0.1, 0.86)
const CHIP_BG := Color(1, 1, 1, 0.12)
## The card round the bar and the map, and its rim.
const CARD_BG := Color(0.04, 0.05, 0.06, 0.92)
const CARD_RIM := Color(1, 1, 1, 0.14)
const CARD_PAD := 5.0
const FS_SMALL := 14

var session: Node
var minimap: HudMinimap

## Where the close button and the marker's button are (this control's coordinates), last drawn.
var _close := Rect2()
var _unmark := Rect2()
var _place := ""
var _place_t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


## The bar over the map (this control's coordinates), from the map's place on screen.
static func bar_rect(map_rect: Rect2) -> Rect2:
	return Rect2(map_rect.position.x, map_rect.position.y - BAR_H - GAP, map_rect.size.x, BAR_H)


## The dark card round the bar and the map (this control's coordinates), from the map's place.
static func card_rect(map_rect: Rect2) -> Rect2:
	var bar := bar_rect(map_rect)
	return Rect2(bar.position, Vector2(map_rect.size.x, map_rect.end.y - bar.position.y)).grow(CARD_PAD)


## What the zone part of the bar says: [text, colour] for the circle's state, the seconds on its
## clock, the metres to the safe circle's edge (0: inside) and whether it waits for the landing.
static func zone_text(state: int, secs: int, out: float, held: bool) -> Array:
	var clock := "%d:%02d" % [secs / 60, secs % 60]
	var closing := state == ShrinkingZone.State.SHRINKING
	var said := String(TranslationServer.translate("hud.zone_held")) if held else (clock if not closing else "%s  %s" % [clock, TranslationServer.translate("hud.zone_closing")])
	if state == ShrinkingZone.State.DONE:
		said = String(TranslationServer.translate("hud.zone_done"))
	var col := WARN if closing or out > 0.0 else Color(1, 1, 1, 0.92)
	return [said, col]


## The safe circle's part: "320 m to safety", or that you are inside it.
static func safe_text(out: float) -> Array:
	if out <= 0.0:
		return [String(TranslationServer.translate("hud.map_inside")), SAFE]
	return [String(TranslationServer.translate("hud.map_to_safety")).replace("%d", Loc.num(roundi(out))), WARN]


func _process(dt: float) -> void:
	var open := minimap != null and minimap.full and minimap.visible
	if open != visible:
		visible = open
	if not open:
		return
	_place_t -= dt
	if _place_t <= 0.0:
		_place_t = 0.5
		var map: Node = session.get("map") if session else null
		var p: Node3D = session.get("local_player") if session else null
		_place = ""
		if map and p and map.has_method("place_name"):
			_place = map.place_name(Vector2(p.global_position.x, p.global_position.z), TranslationServer.get_locale().begins_with("ar"))
		if _place == "":
			_place = tr("hud.map_title")
	queue_redraw()


## A tap at `at` (screen point): the close button closes the map, the marker's button takes the
## marker off. Returns whether the bar took it (anywhere on the bar counts, so it never turns the
## view).
func tap_at(at: Vector2) -> bool:
	if not visible:
		return false
	var local := at - global_position
	if _close.grow(CLOSE_REACH).has_point(local):
		var hud := get_parent()
		while hud and not hud.has_method("toggle_map"):
			hud = hud.get_parent()
		if hud:
			hud.toggle_map()
		_click()
		return true
	if _unmark.has_area() and _unmark.grow(4.0).has_point(local):
		session.set("waypoint", Vector3.INF)
		_click()
		return true
	return minimap != null and bar_rect(minimap.get_global_rect()).has_point(at)


## Whether `event` is a mouse event the touch controls already handle: one the phone makes up
## from a touch, or any while the game runs with touch controls (they take the mouse as a finger).
static func is_touch_mouse(event: InputEvent, game: Node) -> bool:
	if not (event is InputEventMouse):
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return true
	return game != null and game.get("touch") != null


func _click() -> void:
	if not is_inside_tree():
		return
	var gs := get_tree().root.get_node_or_null("GameState")
	if gs and gs.has_method("ui_sound"):
		gs.ui_sound("click")


func _input(event: InputEvent) -> void:
	# (A computer's click only. On the phone the tap comes through RangeHud.touch_tap, and the
	# mouse click the phone makes up from the same touch closed the map a second time, opening it
	# again: the owner's "the map doesn't close", Dec 14.)
	if is_touch_mouse(event, session):
		return
	if visible and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if tap_at(event.position):
			get_viewport().set_input_as_handled()


func _draw() -> void:
	if minimap == null:
		return
	# Shapes first, then the words grouped by font (each font and size is its own sheet of
	# letters: mixing them with shapes breaks the batches).
	var bold_txt: Array = []
	var plain_txt: Array = []
	var screen := Rect2(Vector2.ZERO, size)
	var map_r := Rect2(minimap.global_position - global_position, minimap.size)
	# The game dimmed behind (the map covers its own square).
	draw_rect(screen, DIM)
	var bar := bar_rect(map_r)
	# One dark card under the bar and the map, with a thin light rim (PUBG's map sits in a frame;
	# it lay bare on the game, its edge lost in a bright street).
	var card := card_rect(map_r)
	_box(card, CARD_BG)
	draw_rect(card, CARD_RIM, false, 1.0)
	_box(bar, BAR_BG)
	draw_rect(Rect2(bar.position.x, bar.end.y - 1.0, bar.size.x, 1.0), Color(1, 1, 1, 0.1))
	var rtl := is_layout_rtl()
	var font := UITheme.font()
	var bold := UITheme.font(true)
	var mid_y := bar.position.y + bar.size.y * 0.5
	var base_y := mid_y + 5.5
	var pad := 14.0
	var dir := -1.0 if rtl else 1.0
	# The close button at the end of the bar (left in Arabic, right in English).
	var cs := BAR_H - 10.0
	var cx := bar.position.x + 5.0 if rtl else bar.end.x - 5.0 - cs
	_close = Rect2(cx, bar.position.y + 5.0, cs, cs)
	_box(_close, CHIP_BG)
	var cc := _close.get_center()
	var arm := cs * 0.2
	draw_line(cc + Vector2(-arm, -arm), cc + Vector2(arm, arm), Color(1, 1, 1, 0.95), 2.5)
	draw_line(cc + Vector2(-arm, arm), cc + Vector2(arm, -arm), Color(1, 1, 1, 0.95), 2.5)
	# Laid out from the start of the bar: the quarter's name, then the circle.
	var x := bar.end.x - pad if rtl else bar.position.x + pad
	var place_w := bold.get_string_size(_place, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
	bold_txt.append([Vector2(x - place_w if rtl else x, base_y), _place, Color(1, 1, 1, 0.95)])
	x += dir * (place_w + 18.0)
	var zone: ShrinkingZone = session.get("zone") if session else null
	var p: Node3D = session.get("local_player") if session else null
	if zone and p:
		var at := Vector2(p.global_position.x, p.global_position.z)
		var tc := zone.next_centre if zone.state == ShrinkingZone.State.WAITING else zone.centre
		var tr_ := zone.next_radius if zone.state == ShrinkingZone.State.WAITING else zone.radius
		var out := maxf(at.distance_to(tc) - tr_, 0.0)
		var held := zone.hold and zone.phase == 0 and zone.state == ShrinkingZone.State.WAITING
		var zt := zone_text(zone.state, ceili(maxf(zone.clock, 0.0)), out, held)
		# A thin line between the name and the circle.
		var sep := x - dir * 9.0
		draw_rect(Rect2(sep, bar.position.y + 10.0, 1.0, bar.size.y - 20.0), Color(1, 1, 1, 0.18))
		# A stopwatch (a box with a hand, drawn in straight lines), its clock, then the way to
		# safety.
		var zc: Color = zt[1]
		var ic := Vector2(x + dir * 7.0, mid_y + 1.0)
		draw_rect(Rect2(ic - Vector2(6, 6), Vector2(12, 12)), zc, false, 1.6)
		draw_rect(Rect2(ic + Vector2(-0.8, -4.5), Vector2(1.6, 4.5)), zc)
		draw_rect(Rect2(ic + Vector2(0, -0.8), Vector2(3.5, 1.6)), zc)
		draw_rect(Rect2(ic + Vector2(-2, -10), Vector2(4, 2.5)), zc)
		x += dir * 20.0
		var zw := bold.get_string_size(zt[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		bold_txt.append([Vector2(x - zw if rtl else x, base_y), zt[0], zc])
		x += dir * (zw + 16.0)
		var st := safe_text(out)
		var sw := font.get_string_size(st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, FS_SMALL).x
		# A square in the safe circle's colour, then the words.
		draw_rect(Rect2(Vector2(x + dir * 4.0, mid_y) - Vector2(3.5, 3.5), Vector2(7, 7)), st[1])
		x += dir * 12.0
		plain_txt.append([Vector2(x - sw if rtl else x, base_y), st[0], Color(1, 1, 1, 0.88)])
		x += dir * (sw + 16.0)
	# The marker's button, beside the close button, while a marker is set.
	_unmark = Rect2()
	var wp: Vector3 = session.get("waypoint") if session and session.get("waypoint") != null else Vector3.INF
	if wp != Vector3.INF:
		var label := tr("hud.map_unmark")
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FS_SMALL).x
		var w := lw + 30.0
		var ux := _close.end.x + 8.0 if rtl else _close.position.x - 8.0 - w
		# (Only where it fits beside what is already on the bar.)
		if (rtl and ux + w < x) or (not rtl and ux > x):
			_unmark = Rect2(ux, _close.position.y, w, _close.size.y)
			_box(_unmark, CHIP_BG)
			# The marker's colour as a small mark at the button's start.
			var mx := _unmark.end.x - 14.0 if rtl else _unmark.position.x + 10.0
			draw_rect(Rect2(mx, _unmark.get_center().y - 5.0, 4.0, 10.0), HudMinimap.WAYPOINT)
			var tx := _unmark.end.x - 20.0 - lw if rtl else _unmark.position.x + 20.0
			plain_txt.append([Vector2(tx, base_y - 0.5), label, Color(1, 1, 1, 0.92)])
	for t: Array in bold_txt:
		draw_string(bold, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, FS, t[2])
	for t: Array in plain_txt:
		draw_string(font, t[0], t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, FS_SMALL, t[2])


## A box with its corners cut by a pixel (plain rectangles batch; a rounded style box does not).
func _box(r: Rect2, col: Color) -> void:
	draw_rect(Rect2(r.position.x + 1.0, r.position.y, r.size.x - 2.0, 1.0), col)
	draw_rect(Rect2(r.position.x, r.position.y + 1.0, r.size.x, r.size.y - 2.0), col)
	draw_rect(Rect2(r.position.x + 1.0, r.end.y - 1.0, r.size.x - 2.0, 1.0), col)
