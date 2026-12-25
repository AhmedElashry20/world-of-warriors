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
## "Chapter 2 · Follow the Money" over the title (the mission's chapter).
var _eyebrow: Label
var _brief_text: Label
## Start (from the beginning) and, when the character holds a checkpoint for this mission, Resume.
var _start_btn: Button
var _diff_label: Label
var _diff_btn: Button
var _resume_btn: Button
var _objective: Label
## A time limit's last seconds are drawn in this colour.
const URGENT_LEFT := 15.0
const URGENT_COLOR := Color(1.0, 0.35, 0.3)
var _lines: VBoxContainer
var _banner: Label
## The end (as the console campaigns close a mission): the mission's name, the time it took, kills
## and falls, and the way on: the next mission (none after the last: the campaign is complete) or the lobby.
## Shown END_AFTER seconds after the banner.
const END_AFTER := 3.0
var _end: PanelContainer
var _end_title: Label
var _end_stats: Label
var _end_next: Button
var _end_head: Label
## What the end's first button plays: the next mission, or this one again when lost ("" after the last).
var _end_play := ""
var _end_t := -1.0
var _played := 0.0
var _hid_touch := false
var _marker: Control
## Lines on screen: [label, seconds left].
var _shown: Array = []
## The radio line being spoken (VoiceLines: its speaker's recording, on the Radio bus); a new line
## cuts in on it, as a radio does.
var _radio: AudioStreamPlayer
## Lines spoken aloud so far (for tests).
var spoken := 0
## How long the squelch's tail waits after a line with no recording (s), as it did.
const TALK_TIME := 2.6
var _last_state := -1
## The card as the mission begins (as a film's opening caption): the title, the place, the time of
## day, in a corner (CornerCaption).
var _card: CornerCaption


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
	_card = CornerCaption.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	# (above the radio lines and their speaker's picture at the bottom)
	_card.offset_left = 32
	_card.offset_bottom = -300
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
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
	_eyebrow = UIKit.label("story.chapter")
	_eyebrow.add_theme_color_override("font_color", SPEAKER)
	box.add_child(_eyebrow)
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
	# The difficulty: the one remembered in the Settings, changeable until Start (the server is told it
	# with Start and checks it).
	var drow := UIKit.hbox(12)
	_diff_label = UIKit.label("", &"", false)
	drow.add_child(_diff_label)
	_diff_btn = UIKit.button("story.difficulty_change", _cycle_difficulty, &"Ghost")
	drow.add_child(_diff_btn)
	box.add_child(drow)
	var dhint := UIKit.label("story.difficulty_hint", &"Caption")
	dhint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(dhint)
	var brow := UIKit.hbox(12)
	_resume_btn = UIKit.button("story.resume", func() -> void: session.request_story_begin(true), &"Primary")
	_resume_btn.visible = false
	brow.add_child(_resume_btn)
	_start_btn = UIKit.button("story.start", func() -> void: session.request_story_begin(false))
	brow.add_child(_start_btn)
	box.add_child(brow)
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
	_call_view = MatchCallView.new()
	add_child(UIKit.full_rect(_call_view))
	session.story_line.connect(_on_line)


## The two moments a mission's end is made of, said large with the drums under them: a hold's last
## attack, and the run to the car with some after the player.
var _call_view: MatchCallView
var _called := -1
const DRUMS_LEFT := 20.0
func _call_out(m: StoryMission, playing: bool) -> void:
	var push := playing and m.last_push()
	var run := playing and m.chase() > 0
	if (push or run) and _called != m.index:
		_called = m.index
		_call_view.show_call(tr("story.call_push") if push else tr("story.call_run"), tr("story.call_push_sub") if push else tr("story.call_run_sub"))
		if session.has_method("call_sound"):
			session.call_sound("call_big")
	if not playing:
		_called = -1
	_call_view.set_drums(push or run or (playing and m.limit_seconds() > 0.0 and m.limit_left() < DRUMS_LEFT))


func _on_line(who: String, say: String) -> void:
	# The radio's squelch as it comes in (our own sound), and its tail when the line goes.
	session.ui_sound("radio_in", -6.0)
	# Spoken, in Arabic, when the line has its recording: on screen as long as it is said.
	var talk := TALK_TIME
	var clip := VoiceLines.stream(VoiceLines.speaker_of(who), say)
	if clip:
		if _radio == null:
			_radio = AudioStreamPlayer.new()
			_radio.bus = AudioSetup.RADIO if AudioServer.get_bus_index(AudioSetup.RADIO) >= 0 else &"Master"
			add_child(_radio)
		_radio.stream = clip
		if is_inside_tree():
			_radio.play()
		spoken += 1
		talk = clip.get_length() + 0.15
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
	# [the row, its time left, the time left when the squelch's tail comes]
	var life := maxf(LINE_TIME, talk + 2.9)
	_shown.append([row, life, life - talk])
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
		if was > float(s[2]) and float(s[1]) <= float(s[2]):
			session.ui_sound("radio_out", -9.0)
		if float(s[1]) <= 0.0:
			(s[0] as Node).queue_free()
			_shown.erase(s)
	var playing := m.state == StoryMission.State.PLAYING
	if playing:
		_played += dt
		# A limit counts down smoothly between the server's updates (each one sets the time again).
		if m.limit_seconds() > 0.0:
			m.step_time += dt
	if _end_t >= 0.0 and not _end.visible:
		_end_t -= dt
		if _end_t < 0.0:
			_show_end(m)
	_call_out(m, playing)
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
		_eyebrow.text = tr(StoryMission.chapter_key(m.chapter))
		var lines := PackedStringArray()
		for b in m.briefing:
			lines.append(tr(b))
		_brief_text.text = "\n\n".join(lines)
		# A checkpoint this player holds (the server checks it when it is offered back).
		var cp: Dictionary = session.story_kept(m.id)
		var step := int(cp.get("s", 0))
		_resume_btn.visible = not cp.is_empty() and step >= 1 and step < m.steps.size()
		if _resume_btn.visible:
			_resume_btn.text = tr("story.resume") % tr(String(m.steps[step].get("objective", "")))
		_start_btn.text = tr("story.start_over") if _resume_btn.visible else tr("story.start")
		_diff_label.text = Loc.fmt("story.difficulty_line", {"level": tr(DifficultyLevels.name_key(_chosen_level()))})
	_objective.visible = playing
	if playing:
		var text := tr(String(m.step().get("objective", "")))
		if String(m.step().get("kind", "")) == "plant" and m.held > 0.0:
			text += "   " + tr("story.planting") % ceili(m.hold_left())
		if String(m.step().get("kind", "")) == "search":
			text += "   " + tr("story.search_count") % [m.found_count(), int(m.step().get("count", 0))]
		if String(m.step().get("kind", "")) == "hold":
			text += "   " + tr("story.hold_left") % ceili(m.hold_left())
			# Being overrun: back to it, with the seconds left before it falls.
			if m.overrun > 0.5:
				text += "   " + tr("story.overrun") % ceili(StoryMission.OVERRUN_TIME - m.overrun)
		# Stealth and a time limit (Chapter 3): the rule, and the seconds left.
		if m.unseen():
			text += "   " + tr("story.unseen")
		if m.limit_seconds() > 0.0:
			var left := ceili(m.limit_left())
			text += "   " + tr("story.time_left") % [floori(left / 60.0), left % 60]
		_objective.text = "◆  " + text
		# The last seconds of a limit in red.
		var urgent := m.limit_seconds() > 0.0 and m.limit_left() <= URGENT_LEFT
		var ward := m.escort_ally()
		var friends: Array = session.get("story_friends")
		if ward >= 0 and ward < mini(friends.size(), m.allies.size()):
			var f: NetPlayer = session.players.get(friends[ward])
			if f != null and f.alive and f.hp < NetPlayer.MAX_HP * ESCORT_LOW:
				_objective.text += "   " + Loc.fmt("story.escort_hurt", {"who": tr(m.allies[ward])})
				urgent = true
		if urgent:
			_objective.add_theme_color_override("font_color", URGENT_COLOR)
		else:
			_objective.remove_theme_color_override("font_color")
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


## The level the briefing shows: the Settings'.
func _chosen_level() -> String:
	var settings: Node = get_tree().root.get_node_or_null("Settings")
	return DifficultyLevels.normalize(settings.get("story_difficulty") if settings else "normal")


func _cycle_difficulty() -> void:
	var settings: Node = get_tree().root.get_node_or_null("Settings")
	if settings:
		settings.call("set_value", "story_difficulty", DifficultyLevels.next_id(_chosen_level()))


## The win's reward was taken before (nothing more to pay at this level): the character already holds
## its transaction id.
func _end_paid_before() -> bool:
	var gs: Node = get_tree().root.get_node_or_null("GameState")
	var ch: Variant = gs.get("character") if gs else null
	var m: StoryMission = session.get("story_view")
	return ch != null and m != null and ch.txns.has(StoryMission.reward_txn(m.id, m.difficulty))


func _start_card(m: StoryMission) -> void:
	var arabic := TranslationServer.get_locale().begins_with("ar")
	var map: Node = session.get("map")
	var place := String(map.call("title", arabic)) if map != null and map.has_method("title") else ""
	_card.play([tr(m.title_key), place, tr("story.card_time." + m.time_name)])


func _show_end(m: StoryMission) -> void:
	_banner.visible = false
	_end_title.text = tr(m.title_key)
	var me: int = session.my_id()
	var tdm: TdmMatch = session.get("tdm")
	var st: Array = tdm.stats.get(me, [0, 0, 0]) if tdm else [0, 0, 0]
	_end_stats.text = Loc.fmt("story.end_stats", {"time": "%d:%02d" % [int(_played) / 60, int(_played) % 60], "kills": st[0], "deaths": st[1]})
	# (The level it was played at: the server's, told in the mission's state.)
	_end_stats.text += "\n" + Loc.fmt("story.difficulty_line", {"level": tr(DifficultyLevels.name_key(m.difficulty))})
	var paid: int = int(session.get("last_story_xp"))
	if paid > 0 and m.state == StoryMission.State.WON:
		_end_stats.text += "\n" + Loc.fmt("story.xp_earned", {"xp": paid})
	elif m.state == StoryMission.State.WON and _end_paid_before():
		_end_stats.text += "\n" + tr("story.xp_paid_before")
	var lost := m.state == StoryMission.State.FAILED
	# Lost: again. Won: the next mission; after the last, the campaign is complete (nothing to play
	# next: the menu button is the way on).
	var plan := StoryMission.end_plan(m.id, lost, m.fail_key)
	_end_head.text = tr(String(plan["head"]))
	_end_head.add_theme_color_override("font_color", Color("e07a62") if lost else SPEAKER)
	_end_play = String(plan["play"])
	_end_next.visible = not _end_play.is_empty()
	if _end_next.visible:
		_end_next.text = tr(String(plan["key"]))
	_end.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Plays story mission `id` (the next one, or this one again), as the lobby would start it.
func _play(id: String) -> void:
	if id.is_empty():
		return
	var next := StoryMission.load_mission(id)
	var mp: MultiplayerPeer = session.multiplayer.multiplayer_peer
	if mp:
		mp.close()
		session.multiplayer.multiplayer_peer = null
	GameState.net_launch = {"mode": "host", "address": "127.0.0.1", "port": 7777, "map": next.map_name if next else "riyadh", "match": "story", "story": next.id if next else ""}
	GameState.go_loading(GameState.RANGE, {"mode": tr("mode.story"), "place": tr(next.title_key) if next else "",
		"map": next.map_name if next else "riyadh", "art": String(OwnerArt.MISSION.get(next.map_name if next else "", ""))})


## A diamond over the step's place, with its distance; held at the screen's edge when off screen
## or behind.
func _draw_marker() -> void:
	_draw_allies()
	_draw_search_points()
	_draw_place()


## The allies' names over their heads (as the campaigns name their companions), within 60 m
## and in front of the camera.
const ALLY := Color("8fc4ec")
## Under this share of their health the objective says the one to keep alive is hurt, in red.
const ESCORT_LOW := 0.45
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
		# The one the step must keep alive: how much is left of them.
		if i == m.escort_ally():
			var left := clampf(f.hp / NetPlayer.MAX_HP, 0.0, 1.0)
			var bar := Rect2(sp + Vector2(-32, 6), Vector2(64, 5))
			_marker.draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.7))
			_marker.draw_rect(Rect2(bar.position, Vector2(64.0 * left, 5)), URGENT_COLOR if left < ESCORT_LOW else ALLY)


## The points of a search not yet collected (a small diamond over each in front of the camera,
## with its distance); the nearest is the big marker `_draw_place` draws.
func _draw_search_points() -> void:
	var m: StoryMission = session.get("story_view")
	var p: NetPlayer = session.get("local_player")
	var pts: PackedVector3Array = session.get("story_points")
	if m == null or p == null or p.camera == null or m.state != StoryMission.State.PLAYING or String(m.step().get("kind", "")) != "search":
		return
	var font := get_theme_default_font()
	for i in pts.size():
		if m.found & (1 << i) != 0:
			continue
		var at := pts[i] + Vector3(0, 1.6, 0)
		if p.camera.is_position_behind(at):
			continue
		var sp := p.camera.unproject_position(at)
		if sp.x < 20.0 or sp.y < 20.0 or sp.x > _marker.size.x - 20.0 or sp.y > _marker.size.y - 20.0:
			continue
		var r := 6.0
		_marker.draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r, 0), sp + Vector2(0, r), sp + Vector2(-r, 0)]), Color(MARKER, 0.9))
		var txt := "%d m" % roundi(p.global_position.distance_to(pts[i]))
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 14).x
		_marker.draw_string_outline(font, sp + Vector2(-w * 0.5, r + 14), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.9))
		_marker.draw_string(font, sp + Vector2(-w * 0.5, r + 14), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MARKER)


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
