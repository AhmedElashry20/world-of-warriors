class_name HudWatch
extends Control
## After the player falls, a card at the bottom of the screen (as PUBG Mobile's spectate bar):
## - in an operation, watching a teammate still standing (SpectateCam): "Watching", the teammate's
##   number in their squad colour, their name, health and kills, with ‹ and › to move to the other
##   teammates (the fire button did it, but on a phone the fire button is not the mouse's, so it
##   never moved), and how many of the squad are still standing;
## - in a match with respawns: who killed the player, the picture of the gun in their hands (no
##   names of guns), how far off they were and the health they had left, "KILLCAM" while it plays.
## It looks twice or so a second; it is built once and its words changed, so it costs a few rects
## and words only while it shows.

const EVERY := 0.2
const WIDTH := 520.0
## The card's height and its gap from the screen's foot (px).
const HEIGHT := 130.0
const BOTTOM := 18.0

var session: Node
var _t := 0.0
var _panel: PanelContainer
var _head: Label
var _prev: Button
var _next: Button
var _badge: PanelContainer
var _badge_n: Label
var _pic: _GunPic
var _name: Label
var _line: Label
var _hp: ProgressBar
var _foot: Label
var _marks: Array[Control] = []
## What it shows: "", "watch" or "killer".
var showing := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -WIDTH * 0.5
	offset_right = WIDTH * 0.5
	# At the screen's foot as PUBG's (it sat in the middle, over the one watched; the weapon bar
	# and the touch buttons are down while fallen, so the foot is free).
	offset_top = -(BOTTOM + HEIGHT)
	offset_bottom = -BOTTOM
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.03, 0.04, 0.05, 0.66), Color(1, 1, 1, 0.08), 8, 10))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(_panel))
	var col := UIKit.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(col)
	_head = UIKit.label("", &"Caption", false)
	_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head.modulate = Color(1, 0.86, 0.45)
	col.add_child(_head)
	var row := UIKit.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	# (Arrows by the screen's sides whatever the language: › always moves on.)
	row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_prev = UIKit.button("", func() -> void: _step(-1), &"Ghost")
	_next = UIKit.button("", func() -> void: _step(1), &"Ghost")
	for b: Button in [_prev, _next]:
		b.custom_minimum_size = Vector2(56, 48)
		# A drawn chevron (the ‹ and › characters came out mirrored in the Arabic font).
		var mark := _Chevron.new()
		mark.left = b == _prev
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(UIKit.full_rect(mark))
		_marks.append(mark)
	row.add_child(_prev)
	_badge = PanelContainer.new()
	_badge_n = UIKit.label("", &"Body", false)
	_badge_n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge_n.custom_minimum_size = Vector2(26, 0)
	_badge.add_child(_badge_n)
	_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_badge)
	_pic = _GunPic.new()
	_pic.custom_minimum_size = Vector2(96, 40)
	row.add_child(_pic)
	var mid := UIKit.vbox(3)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	row.add_child(mid)
	_name = UIKit.label("", &"Body", false)
	_name.add_theme_font_size_override("font_size", 20)
	_name.clip_text = true
	mid.add_child(_name)
	_hp = UIKit.bar(Color(0.92, 0.92, 0.92), 5.0)
	_hp.add_theme_stylebox_override("background", UITheme.box(Color(1, 1, 1, 0.15), Color.TRANSPARENT, 2, 0))
	mid.add_child(_hp)
	_line = UIKit.label("", &"Caption", false)
	_line.modulate = Color(1, 1, 1, 0.75)
	mid.add_child(_line)
	row.add_child(_next)
	_foot = UIKit.label("", &"Caption", false)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_foot.modulate = Color(1, 1, 1, 0.55)
	col.add_child(_foot)
	visible = false


func _step(by: int) -> void:
	var spec: SpectateCam = session.get("spectate") if session else null
	if spec:
		spec.cycle(by)
		_t = EVERY


func _process(dt: float) -> void:
	_t += dt
	if _t < EVERY:
		return
	_t = 0.0
	showing = _what()
	visible = showing != ""
	if showing == "watch":
		_fill_watch()
	elif showing == "killer":
		_fill_killer()


## What there is to show now (see the top).
func _what() -> String:
	var me: NetPlayer = session.local_player if session else null
	if me == null or me.alive:
		return ""
	var spec: SpectateCam = session.get("spectate")
	if spec and spec.watching != 0 and session.players.has(spec.watching):
		return "watch"
	var kc: Killcam = session.get("killcam")
	if kc and kc.playing and kc.final:
		return ""
	var kid: int = session.get("killed_by")
	if kid != 0 and session.players.has(kid) and not session.get("killed_by_mortar"):
		return "killer"
	return ""


func _hud() -> MatchHud:
	var mh := get_tree().root.find_children("*", "MatchHud", true, false)
	return mh[0] as MatchHud if not mh.is_empty() else null


func _name_of(id: int) -> String:
	var mh := _hud()
	return mh.display_name(id) if mh else str(id)


func _fill_watch() -> void:
	var spec: SpectateCam = session.spectate
	var id := spec.watching
	var t: NetPlayer = session.players[id]
	var tdm: TdmMatch = session.get("tdm")
	var me: NetPlayer = session.local_player
	_head.text = tr("watch.watching")
	_prev.visible = true
	_next.visible = true
	_pic.visible = false
	var order: Array = MatchHud.squad_order(tdm, me.peer_id) if tdm else []
	var slot := order.find(id)
	_badge.visible = slot >= 0
	if slot >= 0:
		var c: Color = MatchHud.SLOT_COLORS[slot % MatchHud.SLOT_COLORS.size()]
		_badge.add_theme_stylebox_override("panel", UITheme.box(c, Color.TRANSPARENT, 3, 2))
		_badge_n.text = str(slot + 1)
		_badge_n.add_theme_color_override("font_color", Color(0.08, 0.08, 0.08))
	_name.text = _name_of(id)
	_name.remove_theme_color_override("font_color")
	_hp.visible = true
	_hp.value = clampf(t.hp, 0.0, 100.0)
	var kills := int((tdm.stats.get(id, [0]) as Array)[0]) if tdm else 0
	_line.text = Loc.fmt("watch.kills", {"n": kills})
	var left := SpectateCam.team_left(session, tdm.team_of(me.peer_id)).size() if tdm else 0
	# (The squad out: everyone still standing can be watched.)
	var rivals := left == 0
	if rivals:
		left = SpectateCam.rivals_left(session).size()
	_foot.text = Loc.fmt("watch.left_all" if rivals else "watch.left", {"n": left}) + ("  ·  " + tr("watch.switch") if left > 1 else "")
	_prev.disabled = left < 2
	_next.disabled = left < 2
	for m in _marks:
		m.queue_redraw()


func _fill_killer() -> void:
	var kid: int = session.killed_by
	var k: NetPlayer = session.players[kid]
	var me: NetPlayer = session.local_player
	var kc: Killcam = session.get("killcam")
	_head.text = tr("range.killcam") if kc and kc.playing else tr("watch.killed_by")
	_prev.visible = false
	_next.visible = false
	_badge.visible = false
	_pic.visible = true
	_pic.gun = held_icon(k)
	_pic.queue_redraw()
	_name.text = _name_of(kid)
	_name.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	_hp.visible = true
	_hp.value = clampf(k.hp, 0.0, 100.0)
	_line.text = Loc.fmt("watch.killer_line", {"m": roundi(k.global_position.distance_to(me.global_position)), "hp": roundi(k.hp)})
	_foot.text = tr("watch.back_soon")


## The icon of the gun in `p`'s hands ("" when not known), drawn as its picture, never named.
static func held_icon(p: NetPlayer) -> String:
	if p == null or p.loadout == null or p.loadout.weapons.is_empty():
		return ""
	var w: WeaponSim = p.loadout.current()
	return w.data.icon_id() if w and w.data else ""


class _Chevron extends Control:
	var left := false

	func _draw() -> void:
		var c := size * 0.5
		var w := 7.0 if left else -7.0
		var col := Color(1, 1, 1, 0.9) if not (get_parent() as Button).disabled else Color(1, 1, 1, 0.3)
		draw_polyline(PackedVector2Array([c + Vector2(-w * 0.5 + w, -11), c + Vector2(-w * 0.5, 0), c + Vector2(-w * 0.5 + w, 11)]), col, 3.0, true)


class _GunPic extends Control:
	var gun := ""

	func _draw() -> void:
		if gun == "":
			return
		var r := Rect2(Vector2.ZERO, size)
		if not WeaponIcon.draw_picture(self, gun, r):
			WeaponIcon.draw(self, gun, r, Color(1, 1, 1, 0.9))
