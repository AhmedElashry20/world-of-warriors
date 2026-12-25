class_name MatchHud
extends Control
## Team match display (only while session.tdm exists): both scores and the clock at the top, the
## warm-up countdown and the result, a kill feed, the scoreboard (held Tab, and on the results
## screen) and a marker with a name over each teammate. Bots are always named as bots. Squad mates
## (Squads) are marked in SQUAD and stay marked at any distance; a teammate talking (voice chat) has
## a dot by the name.

const FRIEND := Color("5aa0d8")
const ENEMY := Color("d0614b")
## Squad mates: the friends who joined with this player's code.
const SQUAD := Color("e8b84a")
## A teammate counts as talking this long after their last voice packet (msec).
const TALK_SHOWN := 300
const FEED_TIME := 6.0
const FEED_MAX := 5
## A new kill line's fade and slide in, seconds.
const FEED_IN := 0.18
## Teammate markers fade out beyond this distance.
const MARKER_RANGE := 60.0

var session: Node

var _top: Control
var _ours: Label
var _theirs: Label
var _clock: Label
var _phase: Label
var _flags_row: HBoxContainer
## Hardpoint: who holds the zone and when it moves.
var _hp_line: Label
var _feed: VBoxContainer
## Your own kill under the crosshair (part 47), and your kills this match as it counts them.
var _kill_banner: KillBanner
var _my_kills := 0
var _board: Control
var _board_panel: Control
var _ending: TextureRect
var _ending_sound: AudioStreamPlayer
var _ending_clip := ""
var _ending_t := 0.0
var _ending_shown := -1
var _board_title: Label
## On the results screen: the match's best player and where you finished.
var _board_sub: Label
## Results: your own kills, deaths and score, and the way back to the menu.
var _board_me: Label
var _board_buttons: HBoxContainer
var _board_next: Label
var _board_lists: Array[BoardList] = []
## Your match at the end as tiles (kills, deaths, score, experience; part 46).
var _board_stats: HBoxContainer
var _title_rules: Array[ColorRect] = []
var _stage_box: VBoxContainer
var _stage_names: HBoxContainer
var _stage: LobbyStage
## The ids on the stage now (rebuilt when they change).
var _stage_ids: Array = []
var _markers: Control
var _refresh := 0.0
## The score at the top left (as Call of Duty Mobile): [ours, theirs, out of, clock text].
var _score_panel: Control
var _score := [0, 0, 1, ""]
## A combat operation (as PUBG): players left and your kills beside the clock ("" otherwise).
var _left_line := ""
## A combat operation's top of the screen, as PUBG Mobile lays it (the owner, Dec 12: "like PUBG"):
## the squad down the start side, each with a coloured number and a health bar; beside the minimap
## two small boxes, players alive and your kills; under them the circle's clock with a runner on a
## track showing how far you are from the safe circle. Filled each tick, drawn by _draw_op_top.
var _op := {}
## PUBG's squad colours by place in the squad (1 yellow, 2 orange, 3 blue, 4 green).
const SLOT_COLORS := [Color("f2c230"), Color("f08a2c"), Color("4aa3e8"), Color("5ec46a")]
## The squad's rows top-left (px at 720 px): where the first starts, a row's height, the step
## from one to the next, the width; the names at NAME_FS (PUBG Mobile's are easy to read at a
## glance; 12 px were not).
const SQUAD_TOP := 44.0
const SQUAD_ROW_H := 30.0
const SQUAD_STEP := 33.0
const SQUAD_ROW_W := 200.0
const SQUAD_NAME_FS := 14
var _pill_style: StyleBox
var _pill_light: StyleBox
var _pill_light_rtl: StyleBox
var _row_style: StyleBox
var _top_s := -1.0
var _minimap_node: Control
## The circle's warning banner (as PUBG's "the play area shrinks in 1:05"), and how long it stays.
const BANNER_TIME := 4.0
const BANNER_MARKS := [60, 30, 10]
var _banner: PanelContainer
var _banner_text: Label
var _banner_left := 0.0
## The banner's panel (orange for the circle, red for the wanted hunt).
var _banner_style: StyleBoxFlat
const ZONE_COLOR := Color(0.86, 0.42, 0.1, 0.88)
const WANTED_COLOR := Color(0.72, 0.1, 0.08, 0.92)
## Case Run's banner (the case's light, amber).
const CASE_COLOR := Color(0.62, 0.42, 0.08, 0.92)
## The match's calls (MatchCalls), and the big ones' view.
var _calls := MatchCalls.new()
var _clock_color := Color.WHITE
var _call_view: MatchCallView
const GOOD_COLOR := Color(0.12, 0.4, 0.62, 0.92)
const PLAIN_COLOR := Color(0.1, 0.11, 0.13, 0.88)
var _zone_state := -1
var _zone_clock := INF
## Combat operation: the card when your squad is out, over the game (place, kills, damage, time
## alive, distance), until Spectate; and at the end the same tiles on the results.
const GOLD := Color(1.0, 0.8, 0.3)
var _run_panel: CenterContainer
var _run_place: Label
var _run_of: Label
var _run_line: Label
var _run_squad: VBoxContainer
var _run_tiles: HBoxContainer
var _run_watch: Button
var _run_hidden := false
var _board_tiles: HBoxContainer
## What the match earned (stars, level, season, the look saved for).
var _board_rewards: MatchRewards
var _board_cols: BoxContainer
## The end's two halves (Dec 25): your squad on its stage with your numbers under it, and beside
## them the two teams' lists one over the other. While playing only the lists show, side by side.
var _end_side: VBoxContainer
var _moment: ResultMoment


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers = Control.new()
	_markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_markers.draw.connect(_draw_markers)
	add_child(UIKit.full_rect(_markers))

	var top := UIKit.vbox(0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	# Under the compass.
	top.offset_top = 56
	add_child(top)
	_top = top
	var row := UIKit.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(row)
	_ours = _score_label(FRIEND)
	row.add_child(_ours)
	_clock = UIKit.label("0:00", &"Heading", false)
	_clock.layout_direction = Control.LAYOUT_DIRECTION_LTR
	row.add_child(_clock)
	_theirs = _score_label(ENEMY)
	row.add_child(_theirs)
	# Drawn at the top left instead, as two bars (the labels stay for their values).
	row.visible = false
	_score_panel = Control.new()
	_score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_panel.draw.connect(_draw_score)
	add_child(UIKit.full_rect(_score_panel))
	_phase = UIKit.label("", &"Caption", false)
	_phase.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_phase)
	# Domination: the three flags, coloured by who holds them (always A, B, C from the left).
	_flags_row = UIKit.hbox(18)
	_flags_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_flags_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_flags_row.visible = false
	top.add_child(_flags_row)
	_hp_line = UIKit.label("", &"Body", false)
	_hp_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_hp_line.add_theme_constant_override("outline_size", 5)
	_hp_line.visible = false
	top.add_child(_hp_line)
	_banner = PanelContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bs := StyleBoxFlat.new()
	_banner_style = bs
	bs.bg_color = ZONE_COLOR
	bs.set_corner_radius_all(4)
	bs.content_margin_left = 18
	bs.content_margin_right = 18
	bs.content_margin_top = 4
	bs.content_margin_bottom = 4
	_banner.add_theme_stylebox_override("panel", bs)
	_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_banner_text = UIKit.label("", &"Body", false)
	_banner_text.add_theme_color_override("font_color", Color.WHITE)
	_banner.add_child(_banner_text)
	_banner.visible = false
	top.add_child(_banner)
	# Each flag's letter, and under it the name of the place it stands at (a street, a souq, a
	# landmark: the city's own, as the owner's control points are real places).
	for letter: String in Domination.LETTERS:
		var col := UIKit.vbox(0)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var l := UIKit.label(letter, &"Heading", false)
		l.add_theme_font_size_override("font_size", 26)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		l.add_theme_constant_override("outline_size", 6)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)
		var n := UIKit.label("", &"Caption", false)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		n.add_theme_constant_override("outline_size", 4)
		n.custom_minimum_size.x = 110
		n.clip_text = true
		col.add_child(n)
		_flags_row.add_child(col)

	# The kill feed at the left under the score (as Call of Duty Mobile), clear of the minimap.
	_feed = UIKit.vbox(2)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_feed.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_feed.offset_top = 112
	_feed.offset_left = 20
	add_child(_feed)
	_kill_banner = KillBanner.make()
	add_child(_kill_banner)
	_call_view = MatchCallView.new()
	add_child(_call_view)

	# Behind the results: the owner's video of the end (soldiers raising their rifles on a rooftop
	# for a win, smoke settling over a ruined street for a defeat), once, then its last picture.
	_ending = TextureRect.new()
	_ending.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ending.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_ending.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ending.modulate = Color(0.75, 0.75, 0.75)
	_ending.visible = false
	add_child(UIKit.full_rect(_ending))
	_ending_sound = AudioStreamPlayer.new()
	_ending_sound.bus = &"UI" if AudioServer.get_bus_index(&"UI") >= 0 else &"Master"
	add_child(_ending_sound)
	_board = CenterContainer.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(_board))
	var panel := UIKit.panel()
	_board_panel = panel
	_board.add_child(panel)
	var box := UIKit.vbox(6)
	panel.add_child(box)
	# The title between two thin lines in its colour at the end (part 46), as a banner.
	var title_row := UIKit.hbox(16)
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(title_row)
	_board_title = UIKit.label("", &"Heading", false)
	_board_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 2:
		var rule := ColorRect.new()
		rule.custom_minimum_size = Vector2(110, 2)
		rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rule.visible = false
		title_row.add_child(rule)
		_title_rules.append(rule)
		if i == 0:
			title_row.add_child(_board_title)
	# Big, in the result's colour (as the phone shooters' end screens).
	_board_title.add_theme_font_size_override("font_size", 44)
	_board_me = UIKit.label("", &"Heading", false)
	_board_me.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# (Kept for its words, read by the tools; the tiles under it show them.)
	_board_me.visible = false
	box.add_child(_board_me)
	_board_sub = UIKit.label("", &"Body", false)
	_board_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_board_sub.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	box.add_child(_board_sub)
	# At the end, your team standing on a stage with their names and kills (as PUBG's end screen).
	var body := UIKit.hbox(28)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_side = UIKit.vbox(8)
	_end_side.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(_end_side)
	_stage_box = UIKit.vbox(2)
	_stage_box.visible = false
	_end_side.add_child(_stage_box)
	_board_stats = UIKit.hbox(8)
	_board_stats.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_stats.visible = false
	_end_side.add_child(_board_stats)
	_stage_names = UIKit.hbox(0)
	_stage_names.alignment = BoxContainer.ALIGNMENT_CENTER
	_stage_names.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_board_tiles = UIKit.hbox(10)
	_board_tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_tiles.visible = false
	box.add_child(_board_tiles)
	box.add_child(body)
	var cols := BoxContainer.new()
	cols.add_theme_constant_override("separation", 36)
	cols.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_board_cols = cols
	body.add_child(cols)
	# Each team a list of striped rows under its name and score (BoardList; part 46).
	for team_color in [FRIEND, ENEMY]:
		var list := BoardList.make("match.your_team" if team_color == FRIEND else "match.enemy_team", team_color)
		cols.add_child(list)
		_board_lists.append(list)
	_board_rewards = MatchRewards.make()
	box.add_child(_board_rewards)
	# Under the teams at the end: when the next match starts, and the way out.
	_board_next = UIKit.label("", &"Caption", false)
	_board_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_board_next)
	_board_buttons = UIKit.hbox(12)
	_board_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_board_buttons)
	_board_buttons.add_child(UIKit.button("match.to_menu", func() -> void: session.leave(), &"Ghost"))
	_moment = ResultMoment.new()
	add_child(_moment)
	_build_run_card()
	if session.has_signal("run_card_came"):
		session.run_card_came.connect(func(_card: Dictionary) -> void: _run_hidden = false)
	session.kill_feed.connect(_on_kill)
	if session.has_signal("challenges_finished"):
		session.challenges_finished.connect(_on_challenges)
	if session.has_signal("bounty_said"):
		session.bounty_said.connect(_on_bounty)
	if session.has_signal("case_said"):
		session.case_said.connect(_on_case)
	visible = false


## The names' row is kept out of the tree between results (taken off the stage, re-added): if the
## match is left meanwhile it is freed here (it leaked at every exit, "1 RID of type CanvasItem").
func _exit_tree() -> void:
	_hide_world(false)
	if _stage_names and not _stage_names.is_inside_tree():
		_stage_names.free()
		_stage_names = null


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("match hud", frame_t0)


func _process_timed(dt: float) -> void:
	var m: TdmMatch = session.tdm
	# Not in a story: no scores to show (its own display, StoryHud, has the objective).
	visible = m != null and session.get("match_mode") != "story"
	if not visible:
		return
	var mine := maxi(m.team_of(_me()), 0)
	var op: bool = session.get("match_mode") == "op"
	# A combat operation shows who is still standing on each side, not kills.
	var counts: PackedInt32Array = session.alive_per_team() if op else m.scores
	var ours: int = counts[mine] if mine < counts.size() else 0
	var all_up := 0
	var squads := 0
	for c in counts:
		all_up += c
		squads += 1 if c > 0 else 0
	# (A combat operation's many squads: everyone else standing is the second row.)
	var theirs: int = all_up - ours if op else counts[1 - mine]
	_ours.text = str(ours)
	_theirs.text = str(theirs)
	var secs := ceili(maxf(m.clock, 0.0))
	_clock.text = "%d:%02d" % [secs / 60, secs % 60]
	if m.is_overtime():
		var over := int(-m.clock)
		_clock.text = "\u200e+%d:%02d" % [over / 60, over % 60]
	# A combat operation's bars: the squad out of its size, the others out of all who are left; the
	# other modes' out of the score to win.
	_score = [ours, theirs, maxi(theirs, 1) if op else m.limit(), _clock.text]
	if op:
		_score.append(maxi(m.rules.team_size, 1))
	# The clock in the last minute gold, its last ten seconds red and beating, overtime gold.
	_clock_color = Color.WHITE
	if not op and m.phase == TdmMatch.Phase.PLAYING and m.clock <= MatchCalls.LAST_MINUTE:
		_clock_color = GOLD if m.clock > MatchCalls.LAST_SECONDS or m.is_overtime() else ENEMY.lerp(Color.WHITE, 0.5 + 0.5 * sin(m.clock * TAU))
	var mine_stats: Array = m.stats.get(_me(), [0, 0, 0])
	if op and m.rules.team_size > 1:
		_left_line = Loc.fmt("match.left_squads", {"left": all_up, "squads": squads, "kills": mine_stats[0]})
	else:
		_left_line = Loc.fmt("match.left_kills", {"left": all_up, "kills": mine_stats[0]}) if op else ""
	_call_out(m, op, ours, theirs, squads, dt)
	_update_banner(dt, session.get("zone") if op and m.phase == TdmMatch.Phase.PLAYING else null)
	_feed.offset_top = 112.0 * size.y / 720.0
	if op:
		_fill_op(m, all_up, int(mine_stats[0]))
		# The kill feed under the squad's list, on the same side.
		var rows: int = (_op["squad"] as Array).size()
		_feed.offset_top = (SQUAD_TOP + rows * SQUAD_STEP + 8.0) * size.y / 720.0
	else:
		_op = {}
	_phase.visible = not op or m.phase != TdmMatch.Phase.PLAYING
	_score_panel.queue_redraw()
	match m.phase:
		TdmMatch.Phase.WARMUP:
			_phase.text = Loc.fmt("match.warmup", {"s": secs})
		TdmMatch.Phase.RESULTS:
			_phase.text = Loc.fmt("match.next", {"s": secs})
		_:
			var z: ShrinkingZone = session.get("zone")
			var me: NetPlayer = session.get("local_player")
			if op and z and z.state == ShrinkingZone.State.WAITING and z.phase == 0 and me and (me.in_plane or me.freefall or me.chute):
				# (Its wait runs from the last landing: ShrinkingZone.hold.)
				_phase.text = Loc.fmt("match.zone_after_landing", {"s": ceili(maxf(z.clock, 0.0))})
			elif op and z and z.state == ShrinkingZone.State.WAITING:
				_phase.text = Loc.fmt("match.zone_wait", {"s": ceili(maxf(z.clock, 0.0))})
			elif op and z and z.state == ShrinkingZone.State.SHRINKING:
				_phase.text = tr("match.zone_closing")
			elif op:
				_phase.text = tr("match.last_standing")
			elif m.is_overtime():
				_phase.text = tr({"kc": "match.overtime_tag", "dom": "match.overtime_flags", "hp": "match.overtime_zone", "cp": "match.overtime_zone"}.get(String(session.get("match_mode")), "match.overtime_kill"))
			elif session.get("dom") != null:
				_phase.text = Loc.fmt("match.dom_close" if m.in_stretch() else "match.dom_goal", {"n": m.limit()})
			elif session.get("match_mode") == "cp":
				_phase.text = Loc.fmt("match.cp_goal", {"name": _landmark_name(), "n": m.limit()})
			elif session.get("match_mode") == "case":
				_phase.text = _case_line()
			elif session.get("match_mode") == "hp":
				_phase.text = Loc.fmt("match.hp_goal", {"n": m.limit()})
			elif session.get("match_mode") == "kc":
				_phase.text = Loc.fmt("match.kc_goal_double" if m.worth() > 1 else "match.kc_goal", {"n": m.limit()})
			elif m.worth() > 1:
				_phase.text = Loc.fmt("match.first_to_double", {"n": m.limit()})
			else:
				_phase.text = Loc.fmt("match.first_to", {"n": m.limit()})
	var top_y := top_clear(_phase.get_minimum_size().x if _phase.visible else 0.0)
	if not is_equal_approx(_top.offset_top, top_y):
		_top.offset_top = top_y
	var hp: Hardpoint = session.get("hardpoint")
	_hp_line.visible = hp != null and m.phase == TdmMatch.Phase.PLAYING
	if _hp_line.visible:
		var cp: bool = session.get("match_mode") == "cp"
		var key := "match.cp_nobody" if cp else "match.hp_nobody"
		var col := Color(0.92, 0.92, 0.9)
		if hp.holder == Hardpoint.CONTESTED:
			key = "match.cp_contested" if cp else "match.hp_contested"
			col = Color(1.0, 0.8, 0.3)
		elif hp.holder == 0 or hp.holder == 1:
			key = ("match.cp_ours" if hp.holder == mine else "match.cp_theirs") if cp else ("match.hp_ours" if hp.holder == mine else "match.hp_theirs")
			col = FRIEND if hp.holder == mine else ENEMY
		# (The control point never moves: its clock is INF.)
		var left := ceili(clampf(hp.clock, 0.0, 3600.0))
		_hp_line.text = Loc.fmt(key, {"t": "%d:%02d" % [left / 60, left % 60]})
		_hp_line.add_theme_color_override("font_color", col)
	var d: Domination = session.get("dom")
	_flags_row.visible = d != null and m.phase == TdmMatch.Phase.PLAYING
	if d:
		for i in 3:
			var owner: int = d.flags[i][2]
			var col := Color(0.85, 0.85, 0.85) if owner < 0 else (FRIEND if owner == mine else ENEMY)
			# Being taken: blink between the colours.
			var prog: float = d.flags[i][3]
			if owner < 0 and absf(prog) > 0.05:
				var taker := 1 if prog > 0.0 else 0
				col = col.lerp(FRIEND if taker == mine else ENEMY, 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012))
			var cell := _flags_row.get_child(i)
			(cell.get_child(0) as Label).add_theme_color_override("font_color", col)
			var name_label := cell.get_child(1) as Label
			var spot := Vector2(d.flags[i][0], d.flags[i][1])
			if name_label.get_meta("at", Vector2.INF) != spot:
				name_label.set_meta("at", spot)
				var map: Node = session.get("map")
				name_label.text = (map as CityMap).place_name(spot, TranslationServer.get_locale().begins_with("ar")) if map is CityMap else ""
	_fit_feed()
	if m.phase != TdmMatch.Phase.PLAYING:
		_my_kills = 0
	for e in _feed.get_children():
		var left: float = e.get_meta("left") - dt
		e.set_meta("left", left)
		# Fading in over its first moment (part 47), out over its last second.
		var age: float = float(e.get_meta("age", FEED_IN)) + dt
		e.set_meta("age", age)
		e.modulate.a = minf(clampf(left, 0.0, 1.0), clampf(age / FEED_IN, 0.0, 1.0))
		if left <= 0.0:
			e.queue_free()
	# (The results wait for the final killcam.)
	var kc: Killcam = session.get("killcam")
	var final_cam := kc != null and kc.playing and kc.final
	var results := m.phase == TdmMatch.Phase.RESULTS and not final_cam
	_show_ending(results, m, mine, dt)
	var show_board := results or Input.is_action_pressed("scoreboard")
	_board.visible = show_board
	# The phone buttons under the open scoreboard go while it is up (part 48).
	var touch: TouchControls = session.get("touch")
	if touch:
		touch.cover = _board_panel.get_global_rect() if show_board and not results else Rect2()
	# A combat operation's card: from when your squad is out until Spectate, while play goes on.
	var card: Dictionary = session.get("my_run") if op and session.get("my_run") is Dictionary else {}
	if m.phase == TdmMatch.Phase.WARMUP and not card.is_empty():
		session.set("my_run", {})
		card = {}
	_run_panel.visible = op and not card.is_empty() and not _run_hidden and m.phase == TdmMatch.Phase.PLAYING and not show_board
	_run_panel.mouse_filter = Control.MOUSE_FILTER_PASS if _run_panel.visible else Control.MOUSE_FILTER_IGNORE
	if _run_panel.visible and _run_panel.get_meta("card", {}) != card:
		_run_panel.set_meta("card", card)
		_fill_run(card, _run_place, _run_line, _run_tiles)
	# The results screen takes taps and clicks (its button), the on-screen controls step aside.
	_board.mouse_filter = Control.MOUSE_FILTER_PASS if results else Control.MOUSE_FILTER_IGNORE
	var hud: Node = session.get("_hud")
	# (The out card too, as PUBG's: its own buttons only, the on-screen controls gone and the
	# pointer free for them; the pause, map and talk buttons sat over it.)
	if hud and hud.has_method("set_results"):
		hud.set_results(results or _run_panel.visible)
	_refresh -= dt
	if show_board and _refresh <= 0.0:
		_refresh = 0.5
		_fill_board(m, mine)
	if show_board:
		_fit_board()
	# The end's word first, the table after it.
	if results and not _moment_done:
		_moment_done = true
		_play_moment(m, mine, op, card)
	elif not results and _moment_done:
		_moment_done = false
		_moment.stop()
	_board.modulate.a = _moment.table_in()
	# (The squad's stage is a viewport's picture and does not fade with the rest: it comes with the
	# table nearly there.)
	if _stage:
		_stage.visible = _board.modulate.a > 0.7
	_markers.queue_redraw()


## Whether this match's end has had its word (ResultMoment).
var _moment_done := false


func _play_moment(m: TdmMatch, mine: int, op: bool, card: Dictionary) -> void:
	if op and not card.is_empty():
		var first := int(card["place"]) == 1
		var word := tr("match.victory") if first else Loc.fmt("op.place", {"place": card["place"]})
		var line := op_title(card, m.rules.team_size) if first else Loc.fmt("op.of_squads" if m.rules.team_size > 1 else "op.of_solo", {"of": card["of"]})
		_moment.play(word, line, ResultMoment.GOLD if first else ResultMoment.EVEN)
		return
	var even := m.winner == TdmMatch.DRAW
	var won := m.winner == mine
	var points: Array = [m.scores[mine], m.scores[1 - mine]] if m.scores.size() == 2 and mine in [0, 1] else []
	_moment.play(tr("match.draw" if even else ("match.victory" if won else "match.defeat")), "",
			ResultMoment.EVEN if even else (ResultMoment.GOLD if won else ResultMoment.LOST), points)


## What the match is won by, said large as play starts (a new player saw a line of small grey words at
## the top, and stood where they were). The war says its chapter's own rule instead (MatchCalls).
var _aim_said := -1
func _say_aim(m: TdmMatch, op: bool) -> void:
	if op or m.phase != TdmMatch.Phase.PLAYING:
		if m.phase != TdmMatch.Phase.PLAYING:
			_aim_said = -1
		return
	if _aim_said == m.round:
		return
	_aim_said = m.round
	var mode := String(session.get("match_mode"))
	if mode == "story" or int(session.get("war_chapter")) > 0 or m.clock < m.rules.time_limit - 8.0:
		return
	_call_view.show_call(tr("mode." + mode), Loc.fmt("aim." + mode, {"n": m.limit()}))


## What there is to call out now (MatchCalls), said: the big ones across the screen, the others in
## the banner under the score, each with its sound; and the end's drums in or out.
func _call_out(m: TdmMatch, op: bool, ours: int, theirs: int, squads: int, dt: float) -> void:
	var now := {"playing": m.phase == TdmMatch.Phase.PLAYING, "round": m.round, "op": op, "clock": m.clock,
		"mine": ours, "theirs": theirs, "limit": m.limit()}
	if op:
		var z: ShrinkingZone = session.get("zone")
		# (Not before the squads are in, nor while they are still coming down.)
		now["playing"] = now["playing"] and z != null and squads > 0 and not z.hold
		now["squads"] = squads
		now["mine_up"] = ours > 0
		now["zone_wait"] = z.clock if z and z.state == ShrinkingZone.State.WAITING else -1.0
		now["zone_phase"] = z.phase if z else 0
	else:
		var mode := String(session.get("match_mode"))
		now["minute_sub"] = ("call.double_tags" if mode == "kc" else "call.double_kills") if m.double_last else ""
		now["overtime_sub"] = {"kc": "call.golden_tag", "dom": "call.golden_flags", "hp": "call.golden_zone", "cp": "call.golden_zone", "case": "call.golden_case"}.get(mode, "call.golden_kill")
		now["stretch"] = m.in_stretch()
		now["stretch_sub"] = {"dom": "call.stretch_dom", "hp": "call.stretch_hp", "cp": "call.stretch_cp", "case": "call.stretch_case"}.get(mode, "")
		var mine := maxi(m.team_of(_me()), 0)
		var d: Domination = session.get("dom")
		if d:
			now["flags"] = d.flags.map(func(f: Array) -> int: return -1 if int(f[2]) < 0 else (0 if int(f[2]) == mine else 1))
		var cr: CaseRun = session.get("case_run")
		if cr and mode == "case":
			now["last_run"] = cr.holds_time(m.team_of(cr.holder), m.scores)
			var side := m.team_of(cr.holder) if cr.holder != 0 else -1
			now["case_near"] = -1
			if side in [0, 1] and Vector2(cr.pos.x, cr.pos.z).distance_to(cr.homes[side]) < CASE_NEAR:
				now["case_near"] = 0 if side == mine else 1
		var hz: Hardpoint = session.get("hardpoint")
		var chapter := int(session.get("war_chapter"))
		if hz and chapter > 0:
			now["war"] = chapter
			now["holder"] = hz.holder if hz.holder < 0 or hz.holder > 1 else (0 if hz.holder == mine else 1)
			now["wave"] = WarRules.to_wave(m.clock)
			if chapter in [1, 5]:
				now["stretch_sub"] = "call.war_help"
		if hz and mode == "hp":
			now["zone"] = hz.index
			now["zone_left"] = hz.clock
	_say_aim(m, op)
	for c: Dictionary in _calls.look(now, dt):
		if String(c["sound"]) != "" and session.has_method("call_sound"):
			session.call_sound(String(c["sound"]))
		if String(c["key"]) == "":
			continue
		var text := Loc.fmt(String(c["key"]), c["args"])
		if op and m.rules.team_size == 1 and TranslationServer.translate(String(c["key"]) + "_solo") != StringName(String(c["key"]) + "_solo"):
			text = Loc.fmt(String(c["key"]) + "_solo", c["args"])
		if int(c["tone"]) == MatchCalls.Tone.BIG:
			var sub := String(c["sub"])
			if op and m.rules.team_size == 1 and sub != "":
				sub += "_solo"
			# (What was still waiting to be said is old news now.)
			_banner_next.clear()
			_banner_left = 0.0
			_call_view.show_call(text, tr(sub) if sub != "" else "")
			continue
		_say(text, GOOD_COLOR if int(c["tone"]) == MatchCalls.Tone.GOOD else (WANTED_COLOR if int(c["tone"]) == MatchCalls.Tone.BAD else PLAIN_COLOR))
	_call_view.set_drums(MatchCalls.drums(now))


## The end's video behind the results: "win" or "lose" by the result (none for a draw), from the
## first picture when the results come up, 24 a second, held on its last.
const ENDING_DIR := "res://assets/ui/intro/%s/"
const ENDING_FRAMES := 240
func _show_ending(results: bool, m: TdmMatch, mine: int, dt: float) -> void:
	if not results:
		if _ending.visible:
			_ending.visible = false
			_ending_sound.stop()
		_ending_clip = ""
		_hide_world(false)
		return
	if _ending_clip == "":
		_ending_clip = "none" if m.winner == TdmMatch.DRAW else ("win" if m.winner == mine else "lose")
		_ending_t = 0.0
		_ending_shown = -1
		var sound := (ENDING_DIR % _ending_clip) + _ending_clip + ".ogg"
		if ResourceLoader.exists(sound):
			_ending_sound.stream = load(sound)
			_ending_sound.play()
	if _ending_clip == "none":
		return
	_ending_t += dt
	var frame := mini(int(_ending_t * 24.0), ENDING_FRAMES - 1)
	if frame != _ending_shown:
		_ending_shown = frame
		var path := (ENDING_DIR % _ending_clip) + "f_%03d.jpg" % (frame + 1)
		if ResourceLoader.exists(path):
			_ending.texture = load(path)
			_ending.visible = true
	# The end's picture covers the whole screen, opaque: the match world behind it is not drawn
	# (part 46: about 650 of the end screen's 1,050 draw calls went to a world nobody saw).
	_hide_world(_ending.visible and _ending.texture != null)


## The match's own 3D off while something opaque covers the whole screen, back on after; the
## results' squad stage is its own viewport and keeps drawing.
## Where the lines under the compass start (from the top): 56, or lower, under the top row of
## phone buttons, when a line `wide` would run under one of them (part 48: on a 16:9 phone and a
## 4:3 tablet the goal line lay under the bag button).
func top_clear(wide: float) -> float:
	var touch: TouchControls = session.get("touch") if session else null
	var top := 56.0
	if touch == null or not touch.is_visible_in_tree() or wide <= 0.0:
		return top
	var mid := get_global_rect().get_center().x
	var half := wide * 0.5 + 8.0
	for b: Array in TouchControls.BUTTONS:
		var r: Rect2 = touch.button_rect(b[0])
		if not r.has_area() or r.position.y > size.y * 0.2:
			continue
		if r.position.x < mid + half and r.end.x > mid - half:
			top = maxf(top, r.end.y + 6.0 - global_position.y)
	return top


func _hide_world(on: bool) -> void:
	var vp := get_viewport()
	if vp and vp.disable_3d != on:
		vp.disable_3d = on


## The card over the game when your squad is out: your place big, out of how many, what came of
## it, the four tiles, and Spectate or the way back to the menu.
func _build_run_card() -> void:
	_run_panel = CenterContainer.new()
	_run_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_run_panel.visible = false
	add_child(UIKit.full_rect(_run_panel))
	# The game darkened behind the card (PUBG's end screen dims the world, so the card reads).
	_run_panel.draw.connect(func() -> void:
		_run_panel.draw_rect(Rect2(Vector2.ZERO, _run_panel.size), Color(0.02, 0.025, 0.03, 0.62)))
	var panel := UIKit.panel()
	_run_panel.add_child(panel)
	var box := UIKit.vbox(8)
	box.custom_minimum_size.x = 600
	panel.add_child(box)
	# The place as PUBG writes it: "#7" big, "/16" small beside it (left to right in both languages).
	var rank := UIKit.hbox(4)
	rank.alignment = BoxContainer.ALIGNMENT_CENTER
	rank.layout_direction = Control.LAYOUT_DIRECTION_LTR
	box.add_child(rank)
	_run_place = UIKit.label("", &"Heading", false)
	_run_place.add_theme_font_size_override("font_size", 72)
	_run_place.text_direction = Control.TEXT_DIRECTION_LTR
	rank.add_child(_run_place)
	_run_of = UIKit.label("", &"Heading", false)
	_run_of.add_theme_font_size_override("font_size", 30)
	_run_of.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_run_of.text_direction = Control.TEXT_DIRECTION_LTR
	# On the big number's baseline, not under it.
	var of_box := UIKit.margin(0, 0, 0, 16)
	of_box.size_flags_vertical = Control.SIZE_SHRINK_END
	of_box.add_child(_run_of)
	rank.add_child(of_box)
	_run_line = UIKit.label("", &"Body", false)
	_run_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_run_line)
	_run_tiles = UIKit.hbox(10)
	_run_tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_run_tiles)
	# The squad, one row each in its colour: kills and the squad's best marked.
	_run_squad = UIKit.vbox(4)
	box.add_child(_run_squad)
	var buttons := UIKit.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_run_watch = UIKit.button("op.watch", func() -> void: _run_hidden = true, &"Primary")
	_run_watch.custom_minimum_size = Vector2(170, 48)
	buttons.add_child(_run_watch)
	buttons.add_child(UIKit.button("match.to_menu", func() -> void: session.leave(), &"Ghost"))


## The card's place line ("#3") and what came of it (out, of how many; or the win).
func _fill_run(card: Dictionary, place: Label, line: Label, tiles: HBoxContainer) -> void:
	var size: int = session.tdm.rules.team_size if session.tdm else 1
	var won := int(card["place"]) == 1
	place.text = "#" + Loc.num(int(card["place"]))
	place.add_theme_color_override("font_color", GOLD if won else Color(0.95, 0.95, 0.92))
	if place == _run_place:
		_run_of.text = "/" + Loc.num(int(card["of"]))
	line.text = op_title(card, size) if won else tr("op.out_squad" if size > 1 else "op.out_solo")
	_fill_tiles(tiles, card)
	if place == _run_place and session.tdm:
		_fill_squad(_run_squad, session.tdm)


## The squad's rows on the card: number in its colour, name (yours gold), kills, and a star on
## the one with the most (none when nobody killed). Solo: no rows.
func _fill_squad(list: VBoxContainer, m: TdmMatch) -> void:
	for c in list.get_children():
		c.queue_free()
	var ids := squad_order(m, _me())
	list.visible = ids.size() > 1
	if not list.visible:
		return
	var best := squad_best(m, ids)
	for i in ids.size():
		var id: int = ids[i]
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", UITheme.box(Color(0.06, 0.07, 0.08, 0.7), Color(0, 0, 0, 0), 6, 6))
		list.add_child(row)
		var h := UIKit.hbox(10)
		row.add_child(h)
		var num := UIKit.label(Loc.num(i + 1), &"Heading", false)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.custom_minimum_size = Vector2(30, 0)
		num.add_theme_font_size_override("font_size", 18)
		num.add_theme_color_override("font_color", Color(0.08, 0.07, 0.05))
		num.add_theme_stylebox_override("normal", UITheme.box(SLOT_COLORS[i % SLOT_COLORS.size()], Color(0, 0, 0, 0), 4, 2))
		h.add_child(num)
		var name := UIKit.label(display_name(id) + ("  ★" if id == best else ""), &"Body", false)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if id == _me():
			name.add_theme_color_override("font_color", GOLD)
		h.add_child(name)
		var st: Array = m.stats.get(id, [0, 0, 0])
		var k := UIKit.label(Loc.fmt("op.squad_kills", {"n": int(st[0])}), &"Body", false)
		k.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
		h.add_child(k)


## Who in the squad killed the most (ties: the first in squad order); 0 when nobody killed.
static func squad_best(m: TdmMatch, ids: Array) -> int:
	var best := 0
	var most := 0
	for id: int in ids:
		var k := int((m.stats.get(id, [0]) as Array)[0])
		if k > most:
			most = k
			best = id
	return best


## The title for a combat operation's card: the win in its own words, or "#n of m".
static func op_title(card: Dictionary, team_size: int) -> String:
	if int(card["place"]) == 1:
		return TranslationServer.translate("op.won_squad" if team_size > 1 else "op.won_solo")
	return Loc.fmt("op.place", {"place": card["place"]})


## Four tiles: kills, damage, time alive (m:ss), distance (metres, or km from 1 km).
func _fill_tiles(tiles: HBoxContainer, card: Dictionary) -> void:
	for c in tiles.get_children():
		c.queue_free()
	var secs := int(card["seconds"])
	var metres := int(card["metres"])
	var dist := Loc.fmt("op.km", {"n": snappedf(metres / 1000.0, 0.1)}) if metres >= 1000 else Loc.fmt("op.metres", {"n": metres})
	for t: Array in [["op.kills", Loc.num(int(card["kills"]))], ["op.damage", Loc.num(int(card["damage"]))],
			["op.alive", Loc.num(secs / 60) + ":" + Loc.num(secs % 60).lpad(2, Loc.num(0))], ["op.distance", dist]]:
		var tile := UIKit.panel()
		tile.custom_minimum_size = Vector2(124, 0)
		var col := UIKit.vbox(0)
		tile.add_child(col)
		var v := UIKit.label(t[1], &"Heading", false)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_theme_font_size_override("font_size", 30)
		col.add_child(v)
		var k := UIKit.label(t[0], &"Caption")
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k.modulate.a = 0.7
		col.add_child(k)
		tiles.add_child(tile)


## The name shown for a player: "You", "Player n" (numbered by joining order) or "BOT n".
func display_name(id: int) -> String:
	if id == session.ZONE_KILLER:
		return tr("match.zone")
	if id == _me():
		return tr("match.you")
	if id < 0:
		return Loc.fmt("match.bot", {"n": -id})
	var humans: Array = session.players.keys().filter(func(i: int) -> bool: return i > 0)
	humans.sort()
	return Loc.fmt("match.player", {"n": humans.find(id) + 1})


func _me() -> int:
	return session.my_id()


func _score_label(color: Color) -> Label:
	var l := UIKit.label("0", &"Title", false)
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", color)
	l.custom_minimum_size.x = 56
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _on_kill(killer: int, victim: int, head: bool) -> void:
	var m: TdmMatch = session.tdm
	if m == null:
		return
	var mine := m.team_of(_me())
	if killer == _me() and victim != killer and m.enemies(killer, victim):
		# (A client's table can come a moment after the kill: never fewer than one more.)
		var listed: int = m.stats[_me()][0] if m.stats.has(_me()) else 0
		_my_kills = maxi(_my_kills + 1, listed)
		_kill_banner.show_kill(display_name(victim), _my_kills, head)
	var row := UIKit.hbox(6)
	# Killer, what it was made with, victim (a headshot marked after the weapon); right to left
	# in Arabic, the muzzle pointing at the victim.
	var rtl := TranslationServer.get_locale().begins_with("ar")
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL if rtl else Control.LAYOUT_DIRECTION_LTR
	if killer != victim and killer != 0:
		row.add_child(_feed_name(killer, m.team_of(killer) == mine))
	var with: String = session.get("last_kill_with") if session.get("last_kill_with") != null else ""
	# A weapon from the owner's list draws its category's icon.
	for d: WeaponData in session.get("weapon_datas") if session.get("weapon_datas") != null else []:
		if d.id == with:
			with = d.icon_id()
			break
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(52, 22) if feed_has_picture(with) else (Vector2(46, 20) if WeaponIcon.has(with) else Vector2(14, 20))
	icon.draw.connect(func() -> void:
		feed_icon(icon, with, rtl))
	row.add_child(icon)
	if head:
		var mark := UIKit.label("◎", &"Caption", false)
		mark.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
		row.add_child(mark)
	row.add_child(_feed_name(victim, m.team_of(victim) == mine))
	# Each line on its own small dark strip (as the phone shooters' feeds), so it reads over sand
	# and sky alike without a thick outline on every letter. Your own kills on a gold-edged one.
	var strip := PanelContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	strip.add_theme_stylebox_override("panel", feed_style(killer == _me() and killer != victim))
	strip.set_meta("left", FEED_TIME)
	strip.set_meta("age", 0.0)
	strip.add_child(row)
	_feed.add_child(strip)
	_slide_in(strip)
	while _feed.get_child_count() > FEED_MAX:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


## A new line slides in from the screen's edge (part 47), once the list has placed it.
func _slide_in(strip: Control) -> void:
	await get_tree().process_frame
	if not is_instance_valid(strip) or not strip.is_inside_tree():
		return
	var to := strip.position.x
	strip.position.x = to - 28.0 * size.y / 720.0
	strip.create_tween().tween_property(strip, "position:x", to, FEED_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Challenges finished in this match: a gold line each in the feed, with the stars they paid.
## The wanted hunt's news, in the banner under the score, red.
func _on_case(text: String) -> void:
	_say("▣  " + text, CASE_COLOR)


## Case Run's line under the score: who has the case and how far it is to bring it, or to go
## for it (the player's own reckoning, from the state the server sent).
func _case_line() -> String:
	var c: CaseRun = session.get("case_run")
	var me: NetPlayer = session.get("local_player")
	if c == null or me == null or session.tdm == null:
		return Loc.fmt("match.case_goal", {"n": CaseRun.LIMIT})
	var mine: int = session.tdm.team_of(me.peer_id)
	var p2 := Vector2(me.global_position.x, me.global_position.z)
	if c.holder == me.peer_id and mine >= 0 and mine < 2:
		return Loc.fmt("case.line_mine", {"m": roundi(p2.distance_to(c.homes[mine]))})
	var to := roundi(p2.distance_to(Vector2(c.pos.x, c.pos.z)))
	if c.holder == 0:
		return Loc.fmt("case.line_free", {"m": to})
	if session.tdm.team_of(c.holder) == mine:
		return Loc.fmt("case.line_ours", {"m": to})
	return Loc.fmt("case.line_theirs", {"m": to})


func _on_bounty(text: String) -> void:
	_say("◆  " + text, WANTED_COLOR)


func _on_challenges(ids: Array) -> void:
	for id: Variant in ids:
		var def := Challenges.def_of(String(id))
		if def.is_empty():
			continue
		var l := UIKit.label("%s  %s" % [tr("challenges.finished") % Challenges.words(def["text"], int(def["count"])), tr("challenges.reward") % int(def["reward"])], &"Caption", false)
		l.add_theme_color_override("font_color", SQUAD)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		l.add_theme_constant_override("outline_size", 4)
		l.set_meta("left", FEED_TIME * 1.5)
		_feed.add_child(l)
	while _feed.get_child_count() > FEED_MAX:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


func _feed_name(id: int, friend: bool) -> Label:
	var l := UIKit.label(display_name(id), &"Caption", false)
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", GOLD if id == _me() else (FRIEND.lightened(0.25) if friend else Color(1.0, 0.62, 0.55)))
	return l


## The kill feed's weapon: its picture (the weapon slots' light copy, as PUBG's feed shows the
## gun), muzzle towards the victim (mirrored right to left in Arabic); else the drawn silhouette
## (the grenade, the car, a fall...); else a dot.
static func feed_icon(canvas: Control, with: String, flip: bool) -> void:
	var box := Rect2(Vector2.ZERO, canvas.size)
	if feed_has_picture(with):
		if flip:
			canvas.draw_set_transform(Vector2(canvas.size.x, 0.0), 0.0, Vector2(-1.0, 1.0))
		WeaponIcon.draw_picture(canvas, with, box, 0.95)
		canvas.draw_set_transform(Vector2.ZERO)
	elif WeaponIcon.has(with):
		WeaponIcon.draw(canvas, with, box, Color(1, 1, 1, 0.92), flip)
	else:
		canvas.draw_circle(canvas.size * 0.5, 4.0, Color(1, 1, 1, 0.8))


static func feed_has_picture(with: String) -> bool:
	return with != "" and ResourceLoader.exists("res://assets/ui/weapons/%s.png" % with)


## A kill feed line's strip: dark glass, rounded; edged in gold for your own kill.
static func feed_style(mine: bool) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.02, 0.03, 0.04, 0.42)
	st.set_corner_radius_all(4)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 1
	st.content_margin_bottom = 1
	if mine:
		st.border_color = Color(GOLD, 0.8)
		st.border_width_left = 2
		st.border_width_right = 2
	return st


## The score at the top left: our number and bar (blue) over theirs (red), each bar the share of
## the score to win, and the clock under them.
## The words of the operation's top bar, drawn after its boxes and bars (each word between two
## boxes was its own draw call).
var _top_later: Array[Callable] = []
var _top_rects: Array[Callable] = []
var _top_round: Array[Callable] = []
## The op top's panels and the pictures on them, all from the HUD's sheet (part 55): one batch.
var _top_panels: Array[Callable] = []


func _draw_score() -> void:
	if not _op.is_empty():
		_top_later.clear()
		_draw_op_top()
		# The panels went down as they came; then every bar, then the round marks and last the
		# words by sheet (part 51: a panel between two bars broke the batch for each squad row).
		for d: Callable in _top_panels:
			d.call()
		for d: Callable in _top_rects:
			d.call()
		for d: Callable in _top_round:
			d.call()
		_top_panels.clear()
		_top_rects.clear()
		_top_round.clear()
		flush_grouped(_top_later)
		return
	_top_later.clear()
	var s := size.y / 720.0
	var font := UITheme.font(true)
	var at := Vector2(20, 42) * s
	var bar_w := 150.0 * s
	for k in 2:
		var y := at.y + k * 24.0 * s
		var col := FRIEND if k == 0 else ENEMY
		var n: int = _score[k]
		var fs := int(20 * s)
		_top_later.append(_score_panel.draw_string_outline.bind(font, Vector2(at.x, y + 18.0 * s), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(4 * s), Color(0, 0, 0, 0.6)))
		_top_later.append(_score_panel.draw_string.bind(font, Vector2(at.x, y + 18.0 * s), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col))
		var bx := at.x + 40.0 * s
		var bar := Rect2(bx, y + 8.0 * s, bar_w, 6.0 * s)
		_score_panel.draw_rect(bar, Color(0, 0, 0, 0.45))
		var of: float = float(_score[4]) if k == 0 and _score.size() > 4 else float(_score[2])
		_score_panel.draw_rect(Rect2(bar.position, Vector2(bar_w * clampf(float(n) / maxf(of, 1.0), 0.0, 1.0), bar.size.y)), col)
	# The score to win at the bars' end, the clock under them.
	var cap := int(13 * s)
	_top_later.append(_score_panel.draw_string.bind(font, Vector2(at.x + 40.0 * s + bar_w + 6.0 * s, at.y + 30.0 * s), str(_score[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, cap, Color(1, 1, 1, 0.75)))
	_top_later.append(_score_panel.draw_string_outline.bind(font, Vector2(at.x, at.y + 66.0 * s), _score[3], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), int(4 * s), Color(0, 0, 0, 0.6)))
	_top_later.append(_score_panel.draw_string.bind(font, Vector2(at.x, at.y + 66.0 * s), _score[3], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), _clock_color))
	if _left_line != "":
		var lx := at.x + 56.0 * s
		_top_later.append(_score_panel.draw_string_outline.bind(font, Vector2(lx, at.y + 66.0 * s), _left_line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), int(4 * s), Color(0, 0, 0, 0.6)))
		_top_later.append(_score_panel.draw_string.bind(font, Vector2(lx, at.y + 66.0 * s), _left_line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), Color(1, 0.86, 0.45)))
	_draw_team(Vector2(at.x + 40.0 * s + bar_w + 40.0 * s, at.y - 2.0 * s), s)
	# The words after every bar (part 46: a word between two bars broke the batch, 17 draw calls).
	flush_grouped(_top_later)


## Runs deferred text draws grouped by glyph sheet (font, size, outline), each group in the order
## it was added, and empties the list. A line of words that switches size or outline breaks the
## batch every time; grouped, each sheet costs one draw call (part 51). A word's outline is always
## added before its fill, so the outline sheet's group still comes first.
static func flush_grouped(later: Array[Callable]) -> void:
	var groups := {}
	for d: Callable in later:
		var key := text_sheet(d)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(d)
	for key: String in groups:
		for d: Callable in groups[key]:
			d.call()
	later.clear()


## The glyph sheet a deferred draw_string or draw_string_outline uses: its font, size and
## outline width; anything else keeps its own place.
static func text_sheet(d: Callable) -> String:
	var a: Array = d.get_bound_arguments()
	var m := String(d.get_method())
	if a.size() >= 7 and a[0] is Font:
		if m == "draw_string_outline":
			return "%d/%d/o%d" % [a[0].get_instance_id(), a[5], a[6]]
		if m == "draw_string":
			return "%d/%d" % [a[0].get_instance_id(), a[5]]
	return "%s#%d" % [m, d.hash()]


## A combat operation's top of the screen, from this tick's state: the squad (you first, then
## your mates by joining order), players alive, your kills, and the circle's clock and how far
## you are from safety.
## A battle's squad in its slots (me first, then by id; four at most): the order of the list at
## the top and of the numbered markers on the map.
static func squad_order(m: TdmMatch, me: int) -> Array:
	var mine := m.team_of(me)
	if mine < 0 or m.rules.team_size <= 1:
		return []
	var ids: Array = m.teams.keys().filter(func(id: int) -> bool: return m.teams[id] == mine)
	ids.sort_custom(func(a: int, b: int) -> bool:
		if a == me or b == me:
			return a == me
		return absi(a) < absi(b))
	return ids.slice(0, 4)


func _fill_op(m: TdmMatch, alive: int, kills: int) -> void:
	var squad: Array = []
	var mine := m.team_of(_me())
	if mine >= 0 and m.rules.team_size > 1:
		for id: int in squad_order(m, _me()):
			var p: NetPlayer = session.players.get(id)
			if p:
				squad.append([id, team_state(p.alive, p.knocked, p.hp), clampf(p.hp / NetPlayer.MAX_HP, 0.0, 1.0)])
	_op["squad"] = squad
	_op["alive"] = alive
	_op["kills"] = kills
	var z: ShrinkingZone = session.get("zone")
	var me: NetPlayer = session.get("local_player")
	_op["zone"] = []
	if z and me and m.phase == TdmMatch.Phase.PLAYING:
		var at := Vector2(me.global_position.x, me.global_position.z)
		# Outside the circle it closes to (the one now while it closes): metres to its edge.
		var target_c := z.next_centre if z.state == ShrinkingZone.State.WAITING else z.centre
		var target_r := z.next_radius if z.state == ShrinkingZone.State.WAITING else z.radius
		var out := maxf(at.distance_to(target_c) - target_r, 0.0)
		var held := z.hold and z.phase == 0 and z.state == ShrinkingZone.State.WAITING
		_op["zone"] = [int(z.state), ceili(maxf(z.clock, 0.0)), out, held, not z.contains(at)]


## Draws the combat operation's top (see _op). The squad sits on the side away from the minimap.
## How many of the kill feed's newest rows (`heights`, oldest first, `gap` apart) fit between
## `top` and `floor`; at least one.
static func feed_rows_fitting(heights: Array, gap: float, top: float, floor: float) -> int:
	var y := top
	var n := 0
	for i in range(heights.size() - 1, -1, -1):
		y += float(heights[i]) + (gap if n > 0 else 0.0)
		if y > floor and n > 0:
			break
		n += 1
	return n


## On a phone, the kill feed's oldest rows hide while the list would run over the left fire button
## under it (its third row reached the button's top; five went over half of it). Shown again as
## the newer ones fade out.
func _fit_feed() -> void:
	var kids := _feed.get_children()
	var floor := INF
	var t: Object = session.get("touch") if session else null
	if t != null and t.has_method("button_rect"):
		var b: Rect2 = t.button_rect("fire_l")
		var fx := _feed.get_global_rect()
		if b.size.x > 0.0 and b.position.x < fx.position.x + 330.0 * size.y / 720.0 and b.end.x > fx.position.x:
			floor = b.position.y - 6.0 * size.y / 720.0
	var heights := []
	for k: Control in kids:
		heights.append(k.get_combined_minimum_size().y)
	var n := feed_rows_fitting(heights, float(_feed.get_theme_constant("separation")), _feed.get_global_rect().position.y, floor) if floor < INF else kids.size()
	for i in kids.size():
		(kids[i] as Control).visible = i >= kids.size() - n


## The squad's row `i`, from `x`, on a screen `s` times 720 px high.
static func squad_row(i: int, x: float, s: float) -> Rect2:
	return Rect2(x, (SQUAD_TOP + i * SQUAD_STEP) * s, SQUAD_ROW_W * s, SQUAD_ROW_H * s)


func _draw_op_top() -> void:
	var s := size.y / 720.0
	var c := _score_panel
	var font := UITheme.font()
	var bold := UITheme.font(true)
	if _top_s != s:
		# (Rounded panels from the shared sheet, part 55: a rounded StyleBoxFlat is a polygon,
		# a draw call of its own on the phone.)
		_top_s = s
		_pill_style = HudWeaponBar._panel(int(5 * s))
		HudNearby.tint(_pill_style, Color(0.02, 0.03, 0.04, 0.5))
		_row_style = HudWeaponBar._panel(int(4 * s))
		HudNearby.tint(_row_style, Color(0.02, 0.03, 0.04, 0.34))
		_pill_light = _tab_box(int(5 * s), true)
		_pill_light_rtl = _tab_box(int(5 * s), false)
	var mm := _minimap()
	var mm_rect := mm.get_global_rect() if mm and mm.visible else Rect2(size.x - 210.0 * s, 46.0 * s, 190.0 * s, 190.0 * s)
	var map_right := mm_rect.get_center().x > size.x * 0.5
	# The squad: a row each, a numbered square in the slot's colour, the name, the health bar.
	var squad: Array = _op.get("squad", [])
	var row_w := SQUAD_ROW_W * s
	var sx := 20.0 * s if map_right else size.x - 20.0 * s - row_w
	for i in squad.size():
		var id: int = squad[i][0]
		var state: String = squad[i][1]
		var share: float = squad[i][2]
		var r := squad_row(i, sx, s)
		_top_panels.append(c.draw_style_box.bind(_row_style, r))
		var slot_col: Color = SLOT_COLORS[i % SLOT_COLORS.size()]
		var badge := Rect2(r.position + Vector2(3, 3) * s, Vector2(r.size.y - 6.0 * s, r.size.y - 6.0 * s))
		_top_rects.append(c.draw_rect.bind(badge, slot_col if state != "down" else Color(0.45, 0.45, 0.45)))
		var num := str(i + 1)
		var nfs := int(15 * s)
		var nw := bold.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
		_top_later.append(c.draw_string.bind(bold, badge.position + Vector2((badge.size.x - nw) * 0.5, badge.size.y * 0.5 + nfs * 0.36), num, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, Color(0.08, 0.07, 0.05)))
		var nx := badge.end.x + 7.0 * s
		var name_col := Color(1, 1, 1, 0.95) if state != "down" else Color(1, 1, 1, 0.4)
		if id == _me():
			name_col = Color(GOLD, 0.95)
		var name_end := r.end.x - (24.0 if state == "knocked" else 6.0) * s
		_top_later.append(c.draw_string.bind(font, Vector2(nx, r.position.y + 15.0 * s), display_name(id), HORIZONTAL_ALIGNMENT_LEFT, name_end - nx, int(SQUAD_NAME_FS * s), name_col))
		# The health bar under the name: a dark groove with a faint rim, the health white in it.
		var bar := Rect2(nx, r.position.y + 20.0 * s, r.end.x - nx - 8.0 * s, 5.0 * s)
		_top_rects.append(c.draw_rect.bind(bar.grow(1.0 * s), Color(1, 1, 1, 0.1)))
		_top_rects.append(c.draw_rect.bind(bar, Color(0, 0, 0, 0.6)))
		var col := Color(0.94, 0.93, 0.9)
		match state:
			"low":
				col = Color(0.95, 0.3, 0.25)
			"knocked":
				col = Color(1.0, 0.25, 0.2, 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.008))
				share = maxf(share, 0.25)
			"down":
				col = Color(0.5, 0.5, 0.5)
				share = 0.0
		_top_rects.append(c.draw_rect.bind(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), col))
		if state == "knocked":
			# A small cross: this one can still be picked up.
			var cx := Vector2(r.end.x - 14.0 * s, r.position.y + 9.0 * s)
			_top_rects.append(c.draw_rect.bind(Rect2(cx - Vector2(1.5, 5) * s, Vector2(3, 10) * s), Color(1, 0.3, 0.25)))
			_top_rects.append(c.draw_rect.bind(Rect2(cx - Vector2(5, 1.5) * s, Vector2(10, 3) * s), Color(1, 0.3, 0.25)))
	# Beside the minimap, towards the middle: alive, then your kills (number on a light tab, the
	# word on the dark), and under them the circle's clock.
	var gap := 10.0 * s
	var pill_h := 30.0 * s
	var pills := [[str(_op.get("alive", 0)), tr("hud.alive")], [str(_op.get("kills", 0)), tr("hud.kills")]]
	var widths: Array[float] = []
	var total := 0.0
	for pl: Array in pills:
		var w := bold.get_string_size(pl[0], HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * s)).x + font.get_string_size(pl[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * s)).x + 30.0 * s
		w = maxf(w, 74.0 * s)
		widths.append(w)
		total += w
	total += 6.0 * s
	var px := mm_rect.position.x - gap - total if map_right else mm_rect.end.x + gap
	var py := mm_rect.position.y
	for k in pills.size():
		var pr := Rect2(px, py, widths[k], pill_h)
		_top_panels.append(c.draw_style_box.bind(_pill_style, pr))
		var num: String = pills[k][0]
		var num_w := bold.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * s)).x + 14.0 * s
		var tab := Rect2(pr.position, Vector2(num_w, pill_h))
		# (The light tab on the number's side: the start of reading.)
		if is_layout_rtl():
			tab.position.x = pr.end.x - num_w
		_top_panels.append(c.draw_style_box.bind(_pill_light_rtl if is_layout_rtl() else _pill_light, tab))
		_top_later.append(c.draw_string.bind(bold, tab.position + Vector2(7.0 * s, 21.5 * s), num, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * s), Color(0.1, 0.09, 0.07)))
		var word_x := tab.end.x + 6.0 * s if not is_layout_rtl() else pr.position.x + 8.0 * s
		_top_later.append(c.draw_string.bind(font, Vector2(word_x, pr.position.y + 20.0 * s), pills[k][1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * s), Color(1, 1, 1, 0.85)))
		px += widths[k] + 6.0 * s
	var zone: Array = _op.get("zone", [])
	if zone.is_empty():
		return
	var zx := mm_rect.position.x - gap - total if map_right else mm_rect.end.x + gap
	var zr := Rect2(zx, py + pill_h + 6.0 * s, total, 34.0 * s)
	_top_panels.append(c.draw_style_box.bind(_pill_style, zr))
	var state_z: int = zone[0]
	var secs: int = zone[1]
	var out: float = zone[2]
	var held: bool = zone[3]
	var outside: bool = zone[4]
	var closing := state_z == ShrinkingZone.State.SHRINKING
	var clock := "%d:%02d" % [secs / 60, secs % 60]
	var accent := Color(1.0, 0.55, 0.2) if closing or outside else Color(1, 1, 1, 0.92)
	# A stopwatch, then the clock, then (closing) the word for it.
	var icon_c := zr.position + Vector2(14.0 * s, 13.0 * s)
	if is_layout_rtl():
		icon_c.x = zr.end.x - 14.0 * s
	# (The stopwatch's rim from the sheet, as thick as the drawn arc was: 1.6 of a 6.8 half side.)
	var rim := IconAtlas.ring(0.24)
	if rim:
		_top_panels.append(c.draw_texture_rect.bind(rim, IconAtlas.ring_rect(icon_c, 6.0 * s, 1.6 * s), false, accent))
	else:
		_top_round.append(c.draw_arc.bind(icon_c, 6.0 * s, 0.0, TAU, 20, accent, 1.6 * s, true))
	_top_round.append(c.draw_line.bind(icon_c, icon_c + Vector2(0, -4.0) * s, accent, 1.4 * s))
	_top_round.append(c.draw_line.bind(icon_c, icon_c + Vector2(3.0, 0) * s, accent, 1.4 * s))
	_top_rects.append(c.draw_rect.bind(Rect2(icon_c + Vector2(-1.5, -9.5) * s, Vector2(3, 2) * s), accent))
	var label := tr("hud.zone_held") if held else (clock if not closing else "%s  %s" % [clock, tr("hud.zone_closing")])
	var lw := bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * s)).x
	var lx := icon_c.x + 12.0 * s if not is_layout_rtl() else icon_c.x - 12.0 * s - lw
	_top_later.append(c.draw_string.bind(bold, Vector2(lx, zr.position.y + 18.0 * s), label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * s), accent))
	# The track: the safe circle's edge at its end, a runner as far along as you are from it
	# (all the way: inside), and the metres left when outside.
	var track := Rect2(zr.position.x + 10.0 * s, zr.position.y + 25.0 * s, zr.size.x - 20.0 * s, 3.0 * s)
	_top_rects.append(c.draw_rect.bind(track, Color(1, 1, 1, 0.22)))
	var share := clampf(1.0 - out / 400.0, 0.04, 1.0)
	var fill := Rect2(track.position, Vector2(track.size.x * share, track.size.y))
	if is_layout_rtl():
		fill.position.x = track.end.x - fill.size.x
	_top_rects.append(c.draw_rect.bind(fill, Color(1, 1, 1, 0.85) if out <= 0.0 else Color(1.0, 0.55, 0.2, 0.9)))
	var edge_x := track.end.x if not is_layout_rtl() else track.position.x
	_top_rects.append(c.draw_rect.bind(Rect2(edge_x - 1.0 * s, track.position.y - 3.0 * s, 2.0 * s, 9.0 * s), Color(0.55, 0.78, 1.0)))
	var runner_x := fill.end.x if not is_layout_rtl() else fill.position.x
	_top_round.append(c.draw_circle.bind(Vector2(runner_x, track.get_center().y), 4.0 * s, Color(0, 0, 0, 0.6)))
	_top_round.append(c.draw_circle.bind(Vector2(runner_x, track.get_center().y), 3.0 * s, Color.WHITE))
	if out > 0.0:
		var m_text := tr("hud.metres").replace("%d", Loc.num(roundi(out)))
		var mw := font.get_string_size(m_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * s)).x
		var mx := zr.end.x - mw - 8.0 * s if not is_layout_rtl() else zr.position.x + 8.0 * s
		_top_later.append(c.draw_string.bind(font, Vector2(mx, zr.position.y + 17.0 * s), m_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(11 * s), Color(1.0, 0.7, 0.45)))


func _minimap() -> Control:
	if _minimap_node == null or not is_instance_valid(_minimap_node):
		var found := get_parent().find_children("*", "HudMinimap", false, false) if get_parent() else []
		_minimap_node = found[0] if not found.is_empty() else null
	return _minimap_node


## Says `text` in the banner under the score: at once, or after the one just put up has had
## BANNER_LEAST seconds (two said together wrote over each other: "5 squads left" was never seen
## when the circle spoke in the same moment), and not over a big call. No more than two wait.
const BANNER_LEAST := 1.8
## Metres from a side's home at which the case is said to be close to it.
const CASE_NEAR := 35.0
var _banner_next: Array = []
func _say(text: String, color: Color) -> void:
	if _banner_left > BANNER_TIME - BANNER_LEAST or _call_view.visible:
		_banner_next.append([text, color])
		if _banner_next.size() > 2:
			_banner_next.pop_front()
		return
	_put(text, color)


func _put(text: String, color: Color) -> void:
	_banner_text.text = text
	_banner_style.bg_color = color
	_banner_left = BANNER_TIME


## The circle's banner: shown BANNER_TIME seconds when the wait before it closes passes a mark in
## BANNER_MARKS, and when it starts closing (zone_banner).
func _update_banner(dt: float, z: ShrinkingZone) -> void:
	_banner_left -= dt
	if not _banner_next.is_empty() and _banner_left <= BANNER_TIME - BANNER_LEAST and not _call_view.visible:
		var n: Array = _banner_next.pop_front()
		_put(n[0], n[1])
	if z == null:
		_zone_state = -1
		_zone_clock = INF
	else:
		var say := zone_banner(_zone_state, z.state, _zone_clock, z.clock)
		if not say.is_empty():
			var t: int = say[1]
			_say("⚠  " + Loc.fmt(say[0], {"t": "%d:%02d" % [t / 60, t % 60]}), ZONE_COLOR)
		_zone_state = z.state
		_zone_clock = z.clock
	_banner.visible = _banner_left > 0.0


## What the circle's banner says on this tick, from the state and the wait's clock last tick and
## now: [string key, seconds] or [] for nothing new. The wait passing 60, 30 or 10 s ("closes in"),
## a new wait starting, or the circle starting to close.
static func zone_banner(prev_state: int, state: int, prev_clock: float, clock: float) -> Array:
	if state == ShrinkingZone.State.SHRINKING and prev_state != ShrinkingZone.State.SHRINKING:
		return ["match.zone_banner_closing", 0]
	if state != ShrinkingZone.State.WAITING:
		return []
	if prev_state != ShrinkingZone.State.WAITING:
		return ["match.zone_banner_wait", ceili(maxf(clock, 0.0))]
	for mark: int in BANNER_MARKS:
		if prev_clock > mark and clock <= mark:
			return ["match.zone_banner_wait", mark]
	return []


## Your teammates beside the score (as PUBG lists the squad): each one's name and a health bar,
## white, red when low, yellow and blinking when knocked down, grey when down for good.
func _draw_team(at: Vector2, s: float) -> void:
	var m: TdmMatch = session.tdm
	if m == null or not session.players.has(_me()):
		return
	var mine := m.team_of(_me())
	if mine < 0:
		return
	var mates: Array = m.teams.keys().filter(func(id: int) -> bool: return id != _me() and m.teams[id] == mine)
	# By joining order, as the names number them (bots have negative ids: -1 is "BOT 1").
	mates.sort_custom(func(a: int, b: int) -> bool: return absi(a) < absi(b))
	var font := UITheme.font()
	var w := 130.0 * s
	var row := 0
	for id: int in mates.slice(0, 4):
		var p: NetPlayer = session.players.get(id)
		if p == null:
			continue
		var y := at.y + row * 22.0 * s
		var state := team_state(p.alive, p.knocked, p.hp)
		var name_col := FRIEND if state != "down" else Color(1, 1, 1, 0.4)
		_top_later.append(_score_panel.draw_string_outline.bind(font, Vector2(at.x, y + 10.0 * s), display_name(id), HORIZONTAL_ALIGNMENT_LEFT, w, int(12 * s), int(3 * s), Color(0, 0, 0, 0.6)))
		_top_later.append(_score_panel.draw_string.bind(font, Vector2(at.x, y + 10.0 * s), display_name(id), HORIZONTAL_ALIGNMENT_LEFT, w, int(12 * s), name_col))
		var bar := Rect2(at.x, y + 13.0 * s, w, 4.0 * s)
		_score_panel.draw_rect(bar, Color(0, 0, 0, 0.45))
		var col := Color(0.92, 0.9, 0.85)
		var share := clampf(p.hp / NetPlayer.MAX_HP, 0.0, 1.0)
		match state:
			"low":
				col = ENEMY
			"knocked":
				col = Color(1.0, 0.82, 0.3, 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.008))
				share = 1.0
			"down":
				col = Color(0.5, 0.5, 0.5)
				share = 1.0
		_score_panel.draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), col)
		row += 1


## A teammate's state for the list: "down" (dead), "knocked", "low" (under 35 hp) or "ok".
static func team_state(alive: bool, knocked: bool, hp: float) -> String:
	if not alive:
		return "down"
	if knocked:
		return "knocked"
	return "low" if hp < 35.0 else "ok"


func _fill_board(m: TdmMatch, mine: int) -> void:
	var at_end := m.phase == TdmMatch.Phase.RESULTS
	# A combat operation's end: your place and your run, not two sides' lists.
	var card: Dictionary = session.get("my_run") if session.get("match_mode") == "op" and session.get("my_run") is Dictionary else {}
	var op_end := at_end and not card.is_empty()
	_board_tiles.visible = op_end
	_board_cols.visible = not op_end
	if op_end:
		_board_title.text = op_title(card, m.rules.team_size)
		_board_title.add_theme_color_override("font_color", GOLD if int(card["place"]) == 1 else Color(0.92, 0.92, 0.9))
		if _board_tiles.get_meta("card", {}) != card:
			_board_tiles.set_meta("card", card)
			_fill_tiles(_board_tiles, card)
	elif at_end:
		_board_title.text = tr("match.draw" if m.winner == TdmMatch.DRAW else ("match.victory" if m.winner == mine else "match.defeat"))
		_board_title.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85) if m.winner == TdmMatch.DRAW else (Color(1.0, 0.8, 0.3) if m.winner == mine else ENEMY))
	else:
		_board_title.text = tr("match.title")
		_board_title.remove_theme_color_override("font_color")
	for rule in _title_rules:
		rule.visible = at_end
		rule.color = _board_title.get_theme_color("font_color")
	var you_shown := at_end and m.stats.has(_me()) and not op_end
	_board_stats.visible = you_shown
	if you_shown:
		var st: Array = m.stats[_me()]
		_board_me.text = Loc.fmt("match.you_did", {"k": st[0], "d": st[1], "s": st[2]})
		var xp_now: int = session.get("last_match_xp") if session.get("last_match_xp") != null else -1
		var want := [st[0], st[1], st[2], xp_now]
		if _board_stats.get_meta("shown", []) != want:
			_board_stats.set_meta("shown", want)
			for c in _board_stats.get_children():
				c.queue_free()
			_board_stats.add_child(StatTile.make(Loc.num(st[0]), "match.kills"))
			_board_stats.add_child(StatTile.make(Loc.num(st[1]), "match.deaths"))
			_board_stats.add_child(StatTile.make(Loc.num(st[2]), "match.score"))
			if xp_now >= 0:
				_board_stats.add_child(StatTile.make("+" + Loc.num(xp_now), "match.xp_short", true))
	_board_next.visible = at_end
	_board_buttons.visible = at_end
	var paid: Variant = session.get("last_match_shop")
	_board_rewards.show_for(paid if at_end and paid is Dictionary and int(session.get("last_match_xp")) >= 0 else {})
	# (The stage only beside short lists: over ten a side it pushed the way out off the screen.)
	_show_stage(m, mine, at_end and m.rules.team_size <= STAGE_MOST)
	_end_side.visible = _stage_box.visible or _board_stats.visible
	_board_cols.vertical = _stage_box.visible
	_board_cols.add_theme_constant_override("separation", 14 if _board_cols.vertical else 36)
	if at_end:
		_board_next.text = Loc.fmt("match.next", {"s": ceili(maxf(m.clock, 0.0))})
	# The match's best player (by score, as everywhere on the board) and your place, at the end.
	_board_sub.visible = m.phase == TdmMatch.Phase.RESULTS
	if _board_sub.visible:
		var all: Array = m.stats.keys()
		all.sort_custom(func(a: int, b: int) -> bool: return _ahead(m.stats[a], m.stats[b]))
		if not all.is_empty():
			var best: int = all[0]
			var place := all.find(_me()) + 1
			var line := Loc.fmt("match.best", {"name": display_name(best), "n": m.stats[best][2]})
			if op_end:
				line = Loc.fmt("op.of_squads" if m.rules.team_size > 1 else "op.of_solo", {"of": card["of"]})
			elif place > 0 and best != _me():
				line += "   ·   " + Loc.fmt("match.your_place", {"place": place, "of": all.size(), "n": m.stats[_me()][2]})
			var xp: int = session.get("last_match_xp")
			if xp >= 0:
				# (The experience is on its tile in a team match: the line keeps the level.)
				var more: Array = []
				if op_end:
					more.append(Loc.fmt("match.xp", {"n": xp}))
				var ch: CharacterData = GameState.character
				if ch:
					more.append(Loc.fmt("match.level", {"level": ch.level, "xp": roundi(ch.xp), "next": roundi(Progression.xp_for_level(ch.level, GameState.config))}))
					if int(session.get("last_match_levels")) > 0:
						more.append(tr("match.level_up"))
				# (The stars, the season and the player's level: _board_rewards.)
				# (No empty second line when there is nothing to put on it.)
				if not more.is_empty():
					line += "\n" + "   ·   ".join(PackedStringArray(more))
			# The war: the chapter won, or the city freed (Range._war_won).
			var war := String(session.get("war_result")) if session.get("war_result") != null else ""
			if war != "":
				line = war + "\n" + line
			_board_sub.text = line
	for i in 2:
		var team := mine if i == 0 else 1 - mine
		var ids: Array = m.teams.keys().filter(func(id: int) -> bool: return m.teams[id] == team)
		# Best score first, as Call of Duty orders it.
		ids.sort_custom(func(a: int, b: int) -> bool: return _ahead(m.stats[a], m.stats[b]))
		var rows: Array = []
		for id: int in ids:
			var st: Array = m.stats[id]
			rows.append({"name": display_name(id), "score": st[2], "kills": st[0], "deaths": st[1], "me": id == _me()})
		var team_score: int = m.scores[team] if team >= 0 and team < m.scores.size() else 0
		if _board_lists[i].get_meta("rows", []) != rows or _board_lists[i].get_meta("score", -1) != team_score:
			_board_lists[i].set_meta("rows", rows)
			_board_lists[i].set_meta("score", team_score)
			_board_lists[i].fill(rows, team_score)


## The results' stage: your team, best score in the middle, each with name and kills under. Built
## when the results come up and freed after (its 3D scene is not drawn during play).
func _show_stage(m: TdmMatch, mine: int, at_end: bool) -> void:
	var ids: Array = []
	var top := 0
	if at_end:
		ids = m.teams.keys().filter(func(id: int) -> bool: return m.teams[id] == mine)
		ids.sort_custom(func(a: int, b: int) -> bool: return _ahead(m.stats[a], m.stats[b]))
		top = ids[0] if not ids.is_empty() else 0
		ids = stage_order(ids.slice(0, 4))
	if ids == _stage_ids and (_stage != null) == at_end:
		return
	_stage_ids = ids
	for c in _stage_box.get_children():
		_stage_box.remove_child(c)
		if c != _stage_names:
			c.queue_free()
	for c in _stage_names.get_children():
		c.queue_free()
	_stage = null
	_stage_box.visible = not ids.is_empty()
	if ids.is_empty():
		return
	_stage = LobbyStage.new()
	_stage.count = ids.size()
	_stage.strip = true
	_stage.team = mine
	_stage.custom_minimum_size = STAGE_SIZE
	var place := Control.new()
	place.custom_minimum_size = STAGE_SIZE
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_box.add_child(place)
	place.add_child(_stage)
	_stage.size = _stage.custom_minimum_size
	_stage_box.add_child(_stage_names)
	# Each name under its soldier: cells as wide as the gap between them on screen.
	var cell_w := STAGE_SIZE.x * (_stage.gap_share() if _stage.is_node_ready() else 1.0 / ids.size())
	for id: int in ids:
		var cell := UIKit.vbox(0)
		cell.custom_minimum_size.x = cell_w
		# (The one who scored most on it is starred; your own name gold, as your row beside it.)
		var n := UIKit.label(("★ " if id == top and int(m.stats[id][2]) > 0 else "") + display_name(id), &"Body", false)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.add_theme_font_size_override("font_size", 19)
		if id == _me():
			n.add_theme_color_override("font_color", BoardList.YOU)
		cell.add_child(n)
		var k := UIKit.label(Loc.fmt("match.stage_kills", {"n": m.stats[id][0]}), &"Caption", false)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(k)
		_stage_names.add_child(cell)


## The results' stage is shown for teams up to this size.
const STAGE_MOST := 6
## The stage at the end: large enough to know your squad on (it was a strip 136 high until Dec 25).
const STAGE_SIZE := Vector2(620, 292)
## The board drawn smaller when it is taller than the screen, so its last button is always in reach.
func _fit_board() -> void:
	var need := _board_panel.get_combined_minimum_size()
	var k := 1.0
	if need.y > 0.0 and need.x > 0.0 and size.y > 0.0:
		# (By its width too since the squad stands beside the lists: a 4:3 tablet is narrower.)
		k = minf(1.0, minf((size.y - 8.0) / need.y, (size.x - 16.0) / need.x))
	_board.pivot_offset = Vector2(_board.size.x * 0.5, 0.0 if need.y > size.y - 8.0 else _board.size.y * 0.5)
	_board.scale = Vector2(k, k)


## Stage order for ids best first: the best in the middle, the next either side of them (as
## PUBG's squad line-up), left to right.
static func stage_order(best_first: Array) -> Array:
	var out: Array = []
	for i in best_first.size():
		if i % 2 == 0:
			out.append(best_first[i])
		else:
			out.push_front(best_first[i])
	return out


## Whether a board row with stats `sa` comes before one with `sb`: best score first, then most
## kills, then fewest deaths.
static func _ahead(sa: Array, sb: Array) -> bool:
	return sa[2] > sb[2] or (sa[2] == sb[2] and (sa[0] > sb[0] or (sa[0] == sb[0] and sa[1] < sb[1])))


## The control point's landmark name in the game's language (cached: it comes from the map).
var _lm_name := ""
func _landmark_name() -> String:
	if _lm_name == "" and session.has_method("landmark"):
		var lm: Dictionary = session.landmark()
		_lm_name = lm["ar"] if TranslationServer.get_locale().begins_with("ar") else lm["en"]
	return _lm_name


## Whether `id` was heard on voice chat a moment ago (Voice.talking).
func _talking(id: int) -> bool:
	var v: Voice = session.get("voice")
	return v != null and Time.get_ticks_msec() - int(v.talking.get(id, -100000)) < TALK_SHOWN


## A small chevron and the name over each living teammate in view.
func _draw_markers() -> void:
	var m: TdmMatch = session.tdm
	var cam := get_viewport().get_camera_3d()
	# (Not over the killcam's replay: the live teammates are elsewhere.)
	var kc: Killcam = session.get("killcam")
	if m == null or cam == null or (kc and kc.playing):
		return
	var mine := m.team_of(_me())
	var font := get_theme_default_font()
	# Each kind of mark for every mate, then the next kind (part 59): a chevron, a name's outline
	# and its fill, in turn for each mate, broke the batch three times a mate.
	var chevrons: Array[Callable] = []
	var outlines: Array[Callable] = []
	var fills: Array[Callable] = []
	var dots: Array[Callable] = []
	var disc := IconAtlas.disc()
	for id in session.players:
		var p: NetPlayer = session.players[id]
		if id == _me() or not p.alive or m.team_of(id) != mine:
			continue
		var at := p.global_position + Vector3(0, p.eye_height() + 0.45, 0)
		if cam.is_position_behind(at):
			continue
		var d := cam.global_position.distance_to(at)
		var squad: bool = session.has_method("is_squad_mate") and session.is_squad_mate(id)
		var a := 1.0 if squad else clampf(remap(d, MARKER_RANGE * 0.7, MARKER_RANGE, 1.0, 0.25), 0.25, 1.0)
		var sp := cam.unproject_position(at)
		var c := Color(SQUAD if squad else FRIEND, a)
		# A plain triangle: draw_primitive needs no triangulation (a squashed polygon fails it).
		chevrons.append(_markers.draw_primitive.bind(PackedVector2Array([sp + Vector2(-9, -11), sp + Vector2(9, -11), sp]), PackedColorArray([c, c, c]), PackedVector2Array()))
		var name := display_name(id)
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		outlines.append(_markers.draw_string_outline.bind(font, sp + Vector2(-w * 0.5, -16), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, a * 0.75)))
		fills.append(_markers.draw_string.bind(font, sp + Vector2(-w * 0.5, -16), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(SQUAD, a) if squad else Color(1, 1, 1, a)))
		if _talking(id):
			var dot := sp + Vector2(w * 0.5 + 8.0, -21.0)
			if disc:
				dots.append(_markers.draw_texture_rect.bind(disc, Rect2(dot - Vector2(5, 5), Vector2(10, 10)), false, Color(0, 0, 0, a * 0.75)))
				dots.append(_markers.draw_texture_rect.bind(disc, Rect2(dot - Vector2(3.5, 3.5), Vector2(7, 7)), false, Color(0.45, 0.95, 0.5, a)))
			else:
				dots.append(_markers.draw_circle.bind(dot, 5.0, Color(0, 0, 0, a * 0.75)))
				dots.append(_markers.draw_circle.bind(dot, 3.5, Color(0.45, 0.95, 0.5, a)))
	for list: Array[Callable] in [chevrons, outlines, fills, dots]:
		for d: Callable in list:
			d.call()


## The light tab at a pill's start: rounded on the reading side only (part 55, from the sheet).
static func _tab_box(radius: int, rounded_left: bool) -> StyleBox:
	var sb: StyleBox = IconAtlas.half_box(radius, rounded_left)
	if sb == null:
		var flat := StyleBoxFlat.new()
		flat.corner_radius_top_left = radius if rounded_left else 0
		flat.corner_radius_bottom_left = flat.corner_radius_top_left
		flat.corner_radius_top_right = 0 if rounded_left else radius
		flat.corner_radius_bottom_right = flat.corner_radius_top_right
		sb = flat
	HudNearby.tint(sb, Color(0.95, 0.93, 0.88, 0.88))
	return sb
