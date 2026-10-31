class_name StoryHud
extends Control
## A story mission on screen (only while the session has one): the briefing before it starts (the
## title, its lines and Start), then the objective at the top left with the seconds left to hold,
## a marker on the place the step leads to with its distance, the radio lines along the bottom
## with the speaker's name (as the console campaigns in the owner's clips show them), and
## "Mission complete" at the end. Reads session.story_view / story_target; sends only Start.

const LINE_TIME := 5.5
const SPEAKER := Color("e8c66a")
const MARKER := Color("f2d27a")

var session: Node

var _brief: PanelContainer
var _brief_title: Label
var _brief_text: Label
var _objective: Label
var _lines: VBoxContainer
var _banner: Label
## The end (as the console campaigns close a mission): the mission's name, the time it took, kills
## and falls, and the way on: the next mission (or the same again after the last) or the lobby.
## Shown END_AFTER seconds after the banner.
const END_AFTER := 3.0
var _end: PanelContainer
var _end_title: Label
var _end_stats: Label
var _end_next: Button
var _end_head: Label
## What the end's first button plays: the next mission, or this one again (lost, or the last).
var _end_play := ""
var _end_t := -1.0
var _played := 0.0
var _hid_touch := false
var _marker: Control
## Lines on screen: [label, seconds left].
var _shown: Array = []
var _last_state := -1
## The card as the mission begins (as a film's opening caption): the title, the place, the time of
## day, typed out one line after another, held, then faded.
const CARD_TYPE := 0.045   # seconds a letter
const CARD_HOLD := 4.0
const CARD_FADE := 1.2
var _card: VBoxContainer
var _card_lines: Array[Label] = []
var _card_t := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker = Control.new()
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.draw.connect(_draw_marker)
	add_child(UIKit.full_rect(_marker))
	_objective = UIKit.label("", &"", false)
	# Under the compass in the middle (at the top left it fell on the minimap once the Arabic
	# layout mirrored the screen).
	_objective.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_objective.offset_top = 62
	_objective.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.add_theme_font_size_override("font_size", 20)
	_objective.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_objective.add_theme_constant_override("outline_size", 6)
	add_child(_objective)
	_lines = UIKit.vbox(4)
	_lines.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_lines.offset_top = -190
	_lines.offset_bottom = -120
	_lines.offset_left = -420
	_lines.offset_right = 420
	_lines.alignment = BoxContainer.ALIGNMENT_END
	# (Grows upwards: a line with its speaker's face is taller, and went down over the weapons.)
	_lines.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_lines)
	_card = UIKit.vbox(2)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_card.offset_left = 48
	# (above the radio lines and their speaker's picture at the bottom)
	_card.offset_top = -380
	_card.offset_bottom = -300
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for i in 3:
		var l := UIKit.label("", &"", false)
		l.add_theme_font_size_override("font_size", [30, 20, 17][i])
		l.add_theme_color_override("font_color", [UITheme.ACCENT, Color(0.92, 0.9, 0.85), Color(0.75, 0.73, 0.68)][i])
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("outline_size", 6)
		l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		_card.add_child(l)
		_card_lines.append(l)
	_card.visible = false
	add_child(_card)
	_banner = UIKit.label("", &"", false)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 44)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.visible = false
	add_child(_banner)
	_brief = UIKit.panel()
	_brief.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_brief.custom_minimum_size = Vector2(760, 0)
	_brief.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_brief.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := UIKit.vbox(14)
	var m := UIKit.margin(26, 22)
	m.add_child(box)
	_brief.add_child(m)
	var eyebrow := UIKit.label("story.chapter")
	eyebrow.add_theme_color_override("font_color", SPEAKER)
	box.add_child(eyebrow)
	_brief_title = UIKit.label("", &"", false)
	_brief_title.add_theme_font_size_override("font_size", 34)
	box.add_child(_brief_title)
	_brief_text = UIKit.label("", &"", false)
	_brief_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brief_text.custom_minimum_size = Vector2(440, 0)
	_brief_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The map beside the words: where it starts, the place, the way out.
	var brief_row := UIKit.hbox(18)
	var bmap := StoryBriefMap.new()
	bmap.session = session
	brief_row.add_child(bmap)
	brief_row.add_child(_brief_text)
	box.add_child(brief_row)
	var legend := UIKit.label("story.map_legend", &"Caption")
	box.add_child(legend)
	box.add_child(UIKit.button("story.start", func() -> void:
		session.request_story_begin()))
	_brief.visible = false
	add_child(_brief)
	_end = UIKit.panel()
	_end.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_end.custom_minimum_size = Vector2(520, 0)
	_end.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_end.grow_vertical = Control.GROW_DIRECTION_BOTH
	var ebox := UIKit.vbox(14)
	var em := UIKit.margin(26, 22)
	em.add_child(ebox)
	_end.add_child(em)
	_end_head = UIKit.label("story.won")
	_end_head.add_theme_color_override("font_color", SPEAKER)
	ebox.add_child(_end_head)
	_end_title = UIKit.label("", &"", false)
	_end_title.add_theme_font_size_override("font_size", 30)
	ebox.add_child(_end_title)
	_end_stats = UIKit.label("", &"", false)
	ebox.add_child(_end_stats)
	var row := UIKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_next = UIKit.button("story.next", func() -> void: _play(_end_play))
	row.add_child(_end_next)
	row.add_child(UIKit.button("match.to_menu", func() -> void: session.leave(), &"Ghost"))
	ebox.add_child(row)
	_end.visible = false
	add_child(_end)
	session.story_line.connect(_on_line)


func _on_line(who: String, say: String) -> void:
	# The radio's squelch as it comes in (our own sound), and its tail when the line goes.
	session.ui_sound("radio_in", -6.0)
	var l := UIKit.label("", &"", false)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = "%s:  %s" % [tr(who), tr(say)]
	l.add_theme_font_size_override("font_size", 19)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 6)
	# The speaker's face beside the line (the owner's pictures; as the campaigns put the radio's
	# speaker in a small frame), in a thin amber frame; none for a voice without one.
	var row: Control = l
	var face_path := String(OwnerArt.RADIO.get(who, ""))
	if face_path != "" and ResourceLoader.exists(face_path):
		var box := UIKit.hbox(10)
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.is_rtl() else Control.LAYOUT_DIRECTION_LTR
		var frame := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.6)
		sb.border_color = SPEAKER
		sb.set_border_width_all(2)
		frame.add_theme_stylebox_override("panel", sb)
		var face := TextureRect.new()
		face.texture = load(face_path)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		face.custom_minimum_size = Vector2(56, 56)
		frame.add_child(face)
		box.add_child(frame)
		# (A wrapping label in a row needs a width of its own, or it is drawn none wide.)
		l.custom_minimum_size.x = 640
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if Loc.is_rtl() else HORIZONTAL_ALIGNMENT_LEFT
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(l)
		row = box
	_lines.add_child(row)
	_shown.append([row, LINE_TIME])
	while _shown.size() > 3:
		(_shown.pop_front()[0] as Node).queue_free()


func _process(dt: float) -> void:
	var m: StoryMission = session.get("story_view")
	visible = m != null
	if m == null:
		return
	for s: Array in _shown.duplicate():
		var was := float(s[1])
		s[1] = was - dt
		if was > LINE_TIME - 2.6 and float(s[1]) <= LINE_TIME - 2.6:
			session.ui_sound("radio_out", -9.0)
		if float(s[1]) <= 0.0:
			(s[0] as Node).queue_free()
			_shown.erase(s)
	var playing := m.state == StoryMission.State.PLAYING
	if playing:
		_played += dt
	if _end_t >= 0.0 and not _end.visible:
		_end_t -= dt
		if _end_t < 0.0:
			_show_end(m)
	_brief.visible = m.state == StoryMission.State.BRIEFING
	# The on-screen controls step aside for the briefing and the end, as for the results.
	# (Only what this hid is shown again: the pause panel and the results hide them too.)
	var touch: Node = session.get("touch")
	var hide_touch := _brief.visible or _end.visible
	if touch and hide_touch != _hid_touch:
		_hid_touch = hide_touch
		touch.visible = not hide_touch
	if _brief.visible:
		_brief_title.text = tr(m.title_key)
		var lines := PackedStringArray()
		for b in m.briefing:
			lines.append(tr(b))
		_brief_text.text = "\n\n".join(lines)
	_objective.visible = playing
	if playing:
		var text := tr(String(m.step().get("objective", "")))
		if String(m.step().get("kind", "")) == "plant" and m.held > 0.0:
			text += "   " + tr("story.planting") % ceili(m.hold_left())
		if String(m.step().get("kind", "")) == "hold":
			text += "   " + tr("story.hold_left") % ceili(m.hold_left())
			# Being overrun: back to it, with the seconds left before it falls.
			if m.overrun > 0.5:
				text += "   " + tr("story.overrun") % ceili(StoryMission.OVERRUN_TIME - m.overrun)
		_objective.text = "◆  " + text
	_step_card(dt)
	if m.state != _last_state:
		if m.state == StoryMission.State.PLAYING and _last_state == StoryMission.State.BRIEFING:
			_start_card(m)
		_last_state = m.state
		# Done: remembered, so the lobby's Story goes on to the next mission.
		if m.state == StoryMission.State.WON:
			var settings: Node = get_tree().root.get_node_or_null("Settings")
			if settings and not m.id in String(settings.story_done).split(",", false):
				var done := String(settings.story_done).split(",", false)
				done.append(m.id)
				settings.set_value("story_done", ",".join(done))
		_banner.visible = m.state in [StoryMission.State.WON, StoryMission.State.FAILED]
		if m.state in [StoryMission.State.WON, StoryMission.State.FAILED]:
			_end_t = END_AFTER
		_banner.text = tr("story.won") if m.state == StoryMission.State.WON else tr("story.failed")
	_marker.queue_redraw()


func _start_card(m: StoryMission) -> void:
	var arabic := TranslationServer.get_locale().begins_with("ar")
	var map: Node = session.get("map")
	var place := String(map.call("title", arabic)) if map != null and map.has_method("title") else ""
	var texts := [tr(m.title_key), place, tr("story.card_time." + m.time_name)]
	for i in 3:
		_card_lines[i].text = texts[i]
		_card_lines[i].visible_characters = 0
	_card.modulate.a = 1.0
	_card.visible = true
	_card_t = 0.0


## The card's letters by the time since it began: line after line, then held, then faded.
func _step_card(dt: float) -> void:
	if _card_t < 0.0:
		return
	_card_t += dt
	var left := _card_t / CARD_TYPE
	var typed := 0
	for l in _card_lines:
		var n := l.get_total_character_count()
		l.visible_characters = clampi(int(left), 0, n)
		left -= n
		typed += n
	var shown := typed * CARD_TYPE
	if _card_t > shown + CARD_HOLD:
		_card.modulate.a = clampf(1.0 - (_card_t - shown - CARD_HOLD) / CARD_FADE, 0.0, 1.0)
		if _card.modulate.a <= 0.0:
			_card.visible = false
			_card_t = -1.0


func _show_end(m: StoryMission) -> void:
	_banner.visible = false
	_end_title.text = tr(m.title_key)
	var me := session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1
	var tdm: TdmMatch = session.get("tdm")
	var st: Array = tdm.stats.get(me, [0, 0, 0]) if tdm else [0, 0, 0]
	_end_stats.text = Loc.fmt("story.end_stats", {"time": "%d:%02d" % [int(_played) / 60, int(_played) % 60], "kills": st[0], "deaths": st[1]})
	var settings: Node = get_tree().root.get_node_or_null("Settings")
	var next := StoryMission.next_id(String(settings.story_done).split(",", false) if settings else PackedStringArray())
	var lost := m.state == StoryMission.State.FAILED
	_end_head.text = tr("story.failed_overrun") if lost else tr("story.won")
	_end_head.add_theme_color_override("font_color", Color("e07a62") if lost else SPEAKER)
	_end_play = m.id if lost else next
	_end_next.text = tr("story.retry") if lost else (tr("story.next") if next != m.id else tr("story.again"))
	_end.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Plays story mission `id` (the next one, or this one again), as the lobby would start it.
func _play(id: String) -> void:
	var next := StoryMission.load_mission(id)
	var mp: MultiplayerPeer = session.multiplayer.multiplayer_peer
	if mp:
		mp.close()
		session.multiplayer.multiplayer_peer = null
	GameState.net_launch = {"mode": "host", "address": "127.0.0.1", "port": 7777, "map": next.map_name if next else "riyadh", "match": "story", "story": next.id if next else ""}
	GameState.go_loading(GameState.RANGE, {"mode": tr("mode.story"), "place": tr(next.title_key) if next else "",
		"art": String(OwnerArt.MISSION.get(next.map_name if next else "", OwnerArt.LOADING))})


## A diamond over the step's place, with its distance; held at the screen's edge when off screen
## or behind.
func _draw_marker() -> void:
	_draw_allies()
	_draw_place()


## The allies' names over their heads (as the campaigns name their companions), within 60 m
## and in front of the camera.
const ALLY := Color("8fc4ec")
func _draw_allies() -> void:
	var m: StoryMission = session.get("story_view")
	var p: NetPlayer = session.get("local_player")
	if m == null or p == null or p.camera == null or m.state != StoryMission.State.PLAYING:
		return
	var ids: Array = session.get("story_friends")
	var font := get_theme_default_font()
	for i in mini(ids.size(), m.allies.size()):
		var f: NetPlayer = session.players.get(ids[i])
		if f == null or not f.alive:
			continue
		var at := f.global_position + Vector3(0, 2.15, 0)
		if p.camera.is_position_behind(at) or at.distance_to(p.camera.global_position) > 60.0:
			continue
		var sp := p.camera.unproject_position(at)
		var txt := tr(m.allies[i])
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 18).x
		_marker.draw_string_outline(font, sp - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.85))
		_marker.draw_string(font, sp - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ALLY)


func _draw_place() -> void:
	var m: StoryMission = session.get("story_view")
	var target: Vector3 = session.get("story_target")
	var p: NetPlayer = session.get("local_player")
	if m == null or m.state != StoryMission.State.PLAYING or target == Vector3.INF or p == null or p.camera == null:
		return
	var at := target + Vector3(0, 2.2, 0)
	var size := _marker.size
	var sp := size * 0.5
	var behind := p.camera.is_position_behind(at)
	if not behind:
		sp = p.camera.unproject_position(at)
	var edge := 40.0
	if behind or sp.x < edge or sp.y < edge or sp.x > size.x - edge or sp.y > size.y - edge:
		var dir := (sp - size * 0.5).normalized() if not behind else Vector2(0.0, 1.0)
		if behind:
			var rel := p.camera.global_transform.basis.inverse() * (at - p.camera.global_position)
			dir = Vector2(rel.x, 0.4).normalized()
		sp = size * 0.5 + dir * (minf(size.x, size.y) * 0.5 - edge)
	var r := 11.0
	var pts := PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0)])
	_marker.draw_colored_polygon(pts, Color(0, 0, 0, 0.45))
	pts = PackedVector2Array([sp + Vector2(0, -r + 3), sp + Vector2(r - 3, 0), sp + Vector2(0, r - 3), sp + Vector2(-r + 3, 0)])
	_marker.draw_colored_polygon(pts, MARKER)
	var dist := p.global_position.distance_to(target)
	var font := get_theme_default_font()
	var txt := "%d m" % roundi(dist)
	var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 16).x
	_marker.draw_string_outline(font, sp + Vector2(-w * 0.5, r + 18), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.9))
	_marker.draw_string(font, sp + Vector2(-w * 0.5, r + 18), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MARKER)
