class_name HudNearby
extends Control
## PUBG Mobile's "nearby" list (phone controls): what lies on the ground within reach, nearest
## first, one row each (a weapon's silhouette and ammo, or the item's name); tapping a row takes
## that one (the server checks it is still in reach). Between the screen's middle and the right
## thumb's buttons, clear of them. The nearest is still taken with the use button / F.

## The most rows shown, and a row's height (at 720 px).
const ROWS := 5
const ROW_H := 34.0
## Where it sits, in shares of the screen: left edge, top, width.
const AT := Vector2(0.55, 0.22)
const WIDTH := 0.17

var session: Node
var _items: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func _process(_dt: float) -> void:
	var touch: Control = session.get("touch") if session else null
	_items = session.pickups_in_reach().slice(0, ROWS) if touch and touch.visible else []
	visible = not _items.is_empty()
	if visible:
		var vs := get_viewport_rect().size
		var s := vs.y / 720.0
		position = Vector2(vs.x * AT.x, vs.y * AT.y)
		size = Vector2(vs.x * WIDTH, (ROW_H * _items.size() + 4.0) * s)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var row := row_at(event.position.y, get_viewport_rect().size.y / 720.0)
		if row >= 0 and row < _items.size():
			session.request_pickup(int(_items[row]["pid"]))
			accept_event()


## The row under `y` (pixels down the list) for a screen `s` times 720 px high; -1 above it.
static func row_at(y: float, s: float) -> int:
	if y < 2.0 * s:
		return -1
	return int((y - 2.0 * s) / (ROW_H * s))


func _draw() -> void:
	if _items.is_empty():
		return
	var s := get_viewport_rect().size.y / 720.0
	var font := UITheme.font(false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.07, 0.55))
	for i in _items.size():
		var it: Dictionary = _items[i]
		var top := 2.0 * s + i * ROW_H * s
		var row := Rect2(4.0 * s, top + 2.0 * s, size.x - 8.0 * s, ROW_H * s - 4.0 * s)
		draw_rect(row, Color(1, 1, 1, 0.08))
		var kind: int = it["kind"]
		var datas: Array = session.weapon_datas
		var icon_r := Rect2(row.position + Vector2(6.0 * s, 5.0 * s), Vector2(56.0 * s, row.size.y - 10.0 * s))
		if kind >= 0 and kind < datas.size() and WeaponIcon.has(datas[kind].icon_id()):
			if not WeaponIcon.draw_picture(self, datas[kind].icon_id(), icon_r):
				WeaponIcon.draw(self, datas[kind].icon_id(), icon_r, Color(1, 1, 1, 0.9))
			var ammo := "%d" % (int(it["ammo"]) + int(it["reserve"]))
			draw_string(font, Vector2(row.end.x - 6.0 * s, top + ROW_H * s * 0.66), ammo, HORIZONTAL_ALIGNMENT_RIGHT, -1, int(13 * s), Color(1, 0.86, 0.45))
		var name := tr(session.pickup_name_key(kind))
		draw_string(font, Vector2(icon_r.end.x + 8.0 * s, top + ROW_H * s * 0.66), name, HORIZONTAL_ALIGNMENT_LEFT, row.end.x - icon_r.end.x - 50.0 * s, int(14 * s), Color.WHITE)
