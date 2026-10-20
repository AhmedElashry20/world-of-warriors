class_name RangeHud
extends CanvasLayer
## Range overlay: dynamic crosshair, hit markers, ammo, health, damage flash, death and kill
## notices, connection status, ping and frame rate, plus a pause panel that frees the mouse.
## Presentation only; it never changes game state except leaving the range.

const HITMARK_TIME := 0.28

var session: Node

var _info: Label
var _ammo: Label
var _reserve: Label
var _state: Label
var _hp_bar: ProgressBar
var _center: Label
var _pause: Control
var _crosshair: Control
var _refresh := 0.0
var _hit_t := 0.0
var _hit_head := false
var _hit_kill := false
var _damage_t := 0.0
var _last_hp := NetPlayer.MAX_HP
var _notice_t := 0.0


func _ready() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(root))

	_crosshair = Control.new()
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crosshair.draw.connect(_draw_overlay)
	root.add_child(UIKit.full_rect(_crosshair))

	var m := UIKit.margin(20, 16)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(UIKit.full_rect(m))
	var col := UIKit.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	_info = UIKit.label("", &"Caption", false)
	col.add_child(_info)
	_center = UIKit.label("", &"Heading", false)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Upper third, clear of the crosshair and hit markers.
	_center.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_center.add_theme_constant_override("line_spacing", 0)
	_center.custom_minimum_size.y = 0
	var gap := Control.new()
	gap.custom_minimum_size.y = 140
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	col.add_child(_center)
	var bottom := UIKit.hbox(16)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(bottom)
	# Health (start side) and ammo (end side); both stay left-to-right digits.
	var hp_box := UIKit.vbox(4)
	hp_box.custom_minimum_size.x = 220
	bottom.add_child(hp_box)
	hp_box.add_child(UIKit.label("range.health", &"Caption"))
	_hp_bar = UIKit.bar(Color("d9d2c3"), 10.0, NetPlayer.MAX_HP)
	hp_box.add_child(_hp_bar)
	var hint := UIKit.label("range.hint", &"Caption")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	bottom.add_child(hint)
	var ammo_box := UIKit.vbox(0)
	bottom.add_child(ammo_box)
	_state = UIKit.label("", &"Caption", false)
	ammo_box.add_child(_state)
	var ammo_row := UIKit.hbox(6)
	ammo_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	ammo_box.add_child(ammo_row)
	_ammo = UIKit.label("30", &"Title", false)
	_ammo.add_theme_font_size_override("font_size", 44)
	ammo_row.add_child(_ammo)
	_reserve = UIKit.label("/ 120", &"Caption", false)
	_reserve.size_flags_vertical = Control.SIZE_SHRINK_END
	ammo_row.add_child(_reserve)

	_pause = UIKit.full_rect(UIKit.margin(0))
	_pause.visible = false
	root.add_child(_pause)
	var center := CenterContainer.new()
	_pause.add_child(center)
	var panel := UIKit.panel()
	center.add_child(panel)
	var box := UIKit.vbox(10)
	box.custom_minimum_size.x = 300
	panel.add_child(box)
	box.add_child(UIKit.label("range.title", &"Heading"))
	box.add_child(UIKit.button("range.resume", func() -> void: _set_paused(false), &"Primary"))
	box.add_child(UIKit.button("range.leave", func() -> void: session.leave(), &"Ghost"))
	_set_paused(false)
	session.hit_confirmed.connect(_on_hit)


func _on_hit(head: bool, killed: bool) -> void:
	_hit_t = HITMARK_TIME
	_hit_head = head
	_hit_kill = killed
	session.ui_sound("kill" if killed else ("hit_head" if head else "hit_body"), -3.0 if killed else -6.0)
	if killed:
		_center.text = tr("range.kill")
		_notice_t = 1.2


func _process(dt: float) -> void:
	_hit_t = maxf(_hit_t - dt, 0.0)
	_damage_t = maxf(_damage_t - dt, 0.0)
	_notice_t = maxf(_notice_t - dt, 0.0)
	var p: NetPlayer = session.local_player
	if p:
		var w := p.weapon
		_ammo.text = str(w.ammo)
		_ammo.modulate = Color(1, 0.45, 0.35) if w.ammo <= 5 else Color.WHITE
		_reserve.text = "/ %d" % w.reserve
		_state.text = tr("range.reloading") if w.is_reloading() else ""
		_hp_bar.value = p.hp
		if p.hp < _last_hp - 0.5:
			_damage_t = 0.5
		_last_hp = p.hp
		if not p.alive:
			_center.text = tr("range.down")
		elif _notice_t <= 0.0:
			_center.text = ""
	_crosshair.queue_redraw()
	_refresh -= dt
	if _refresh > 0.0:
		return
	_refresh = 0.5
	var parts: PackedStringArray = [tr(session.status), Loc.fmt("range.players", {"n": session.players.size()})]
	var ping: int = session.ping_ms()
	if ping >= 0:
		parts.append(Loc.fmt("range.ping", {"ms": ping}))
	parts.append(Loc.fmt("range.fps", {"fps": int(Engine.get_frames_per_second())}))
	_info.text = "  ·  ".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_set_paused(not _pause.visible)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and not _pause.visible and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


## The game keeps running while paused: it is online, so the world cannot stop.
func _set_paused(on: bool) -> void:
	_pause.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	if on:
		(_pause.find_children("*", "Button", true, false)[0] as Button).grab_focus.call_deferred()


func _draw_overlay() -> void:
	var size := _crosshair.size
	var c := size * 0.5
	if _damage_t > 0.0:
		var a := _damage_t / 0.5 * 0.35
		var edge := Color(0.6, 0.0, 0.0, a)
		var w := size.x * 0.08
		_crosshair.draw_rect(Rect2(0, 0, w, size.y), edge)
		_crosshair.draw_rect(Rect2(size.x - w, 0, w, size.y), edge)
		_crosshair.draw_rect(Rect2(0, 0, size.x, w * 0.6), edge)
		_crosshair.draw_rect(Rect2(0, size.y - w * 0.6, size.x, w * 0.6), edge)
	var p: NetPlayer = session.local_player
	if p == null or _pause.visible or not p.alive:
		return
	# Crosshair gap shows the real spread cone; it fades out while aiming down sights.
	var vis := (1.0 - p.weapon.ads) * (0.0 if p.sprinting else 1.0)
	if vis > 0.02 and p.camera:
		var focal := (size.y * 0.5) / tan(deg_to_rad(p.camera.fov) * 0.5)
		var gap := clampf(tan(deg_to_rad(p.current_spread())) * focal, 3.0, 120.0)
		var arm := 9.0
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			_crosshair.draw_line(c + d * gap, c + d * (gap + arm), Color(0, 0, 0, 0.5 * vis), 3.0)
			_crosshair.draw_line(c + d * gap, c + d * (gap + arm), Color(1, 1, 1, 0.9 * vis), 1.5)
	if _hit_t > 0.0:
		var t := _hit_t / HITMARK_TIME
		var col := Color(1.0, 0.25, 0.2, t) if _hit_kill else (Color(1.0, 0.85, 0.3, t) if _hit_head else Color(1, 1, 1, t))
		var inner := 6.0 + (1.0 - t) * 4.0
		var outer := inner + (13.0 if _hit_kill else 9.0)
		var width := 3.0 if _hit_kill or _hit_head else 2.0
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var n := d.normalized()
			_crosshair.draw_line(c + n * inner, c + n * outer, Color(0, 0, 0, 0.4 * t), width + 2.0)
			_crosshair.draw_line(c + n * inner, c + n * outer, col, width)
