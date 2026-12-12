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
var _board: Control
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
var _board_lists: Array[GridContainer] = []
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
var _zone_state := -1
var _zone_clock := INF
## Combat operation: the card when your squad is out, over the game (place, kills, damage, time
## alive, distance), until Spectate; and at the end the same tiles on the results.
const GOLD := Color(1.0, 0.8, 0.3)
var _run_panel: CenterContainer
var _run_place: Label
var _run_line: Label
var _run_tiles: HBoxContainer
var _run_watch: Button
var _run_hidden := false
var _board_tiles: HBoxContainer
var _board_cols: HBoxContainer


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
	_board.add_child(panel)
	var box := UIKit.vbox(10)
	panel.add_child(box)
	_board_title = UIKit.label("", &"Heading", false)
	_board_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_board_title)
	# Big, in the result's colour (as the phone shooters' end screens).
	_board_title.add_theme_font_size_override("font_size", 44)
	_board_me = UIKit.label("", &"Heading", false)
	_board_me.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_board_me)
	_board_sub = UIKit.label("", &"Body", false)
	_board_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_board_sub.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	box.add_child(_board_sub)
	# At the end, your team standing on a stage with their names and kills (as PUBG's end screen).
	_stage_box = UIKit.vbox(2)
	_stage_box.visible = false
	box.add_child(_stage_box)
	_stage_names = UIKit.hbox(0)
	_stage_names.alignment = BoxContainer.ALIGNMENT_CENTER
	_stage_names.layout_direction = Control.LAYOUT_DIRECTION_LTR
	_board_tiles = UIKit.hbox(10)
	_board_tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_tiles.visible = false
	box.add_child(_board_tiles)
	var cols := UIKit.hbox(36)
	_board_cols = cols
	box.add_child(cols)
	for team_color in [FRIEND, ENEMY]:
		var col := UIKit.vbox(6)
		col.custom_minimum_size.x = 320
		cols.add_child(col)
		var head := UIKit.label("match.your_team" if team_color == FRIEND else "match.enemy_team", &"Caption")
		head.add_theme_color_override("font_color", team_color)
		col.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 18)
		col.add_child(grid)
		_board_lists.append(grid)
	# Under the teams at the end: when the next match starts, and the way out.
	_board_next = UIKit.label("", &"Caption", false)
	_board_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_board_next)
	_board_buttons = UIKit.hbox(12)
	_board_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_board_buttons)
	_board_buttons.add_child(UIKit.button("match.to_menu", func() -> void: session.leave(), &"Ghost"))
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
	# A combat operation's bars: the squad out of its size, the others out of all who are left; the
	# other modes' out of the score to win.
	_score = [ours, theirs, maxi(theirs, 1) if op else m.limit(), _clock.text]
	if op:
		_score.append(maxi(m.rules.team_size, 1))
	var mine_stats: Array = m.stats.get(_me(), [0, 0, 0])
	if op and m.rules.team_size > 1:
		_left_line = Loc.fmt("match.left_squads", {"left": all_up, "squads": squads, "kills": mine_stats[0]})
	else:
		_left_line = Loc.fmt("match.left_kills", {"left": all_up, "kills": mine_stats[0]}) if op else ""
	_update_banner(dt, session.get("zone") if op and m.phase == TdmMatch.Phase.PLAYING else null)
	_feed.offset_top = 112.0 * size.y / 720.0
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
			elif session.get("dom") != null:
				_phase.text = Loc.fmt("match.dom_goal", {"n": m.limit()})
			elif session.get("match_mode") == "cp":
				_phase.text = Loc.fmt("match.cp_goal", {"name": _landmark_name(), "n": m.limit()})
			elif session.get("match_mode") == "case":
				_phase.text = _case_line()
			elif session.get("match_mode") == "hp":
				_phase.text = Loc.fmt("match.hp_goal", {"n": m.limit()})
			elif session.get("match_mode") == "kc":
				_phase.text = Loc.fmt("match.kc_goal", {"n": m.limit()})
			else:
				_phase.text = Loc.fmt("match.first_to", {"n": m.rules.score_limit})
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
	for e in _feed.get_children():
		var left: float = e.get_meta("left") - dt
		e.set_meta("left", left)
		e.modulate.a = clampf(left, 0.0, 1.0)
		if left <= 0.0:
			e.queue_free()
	# (The results wait for the final killcam.)
	var kc: Killcam = session.get("killcam")
	var final_cam := kc != null and kc.playing and kc.final
	var results := m.phase == TdmMatch.Phase.RESULTS and not final_cam
	_show_ending(results, m, mine, dt)
	var show_board := results or Input.is_action_pressed("scoreboard")
	_board.visible = show_board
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
	if hud and hud.has_method("set_results"):
		hud.set_results(results)
	_refresh -= dt
	if show_board and _refresh <= 0.0:
		_refresh = 0.5
		_fill_board(m, mine)
	_markers.queue_redraw()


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


## The card over the game when your squad is out: your place big, out of how many, what came of
## it, the four tiles, and Spectate or the way back to the menu.
func _build_run_card() -> void:
	_run_panel = CenterContainer.new()
	_run_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_run_panel.visible = false
	add_child(UIKit.full_rect(_run_panel))
	var panel := UIKit.panel()
	_run_panel.add_child(panel)
	var box := UIKit.vbox(8)
	box.custom_minimum_size.x = 560
	panel.add_child(box)
	_run_place = UIKit.label("", &"Heading", false)
	_run_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_run_place.add_theme_font_size_override("font_size", 64)
	box.add_child(_run_place)
	_run_line = UIKit.label("", &"Body", false)
	_run_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_run_line)
	_run_tiles = UIKit.hbox(10)
	_run_tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_run_tiles)
	var buttons := UIKit.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	_run_watch = UIKit.button("op.watch", func() -> void: _run_hidden = true)
	buttons.add_child(_run_watch)
	buttons.add_child(UIKit.button("match.to_menu", func() -> void: session.leave(), &"Ghost"))


## The card's place line ("#3") and what came of it (out, of how many; or the win).
func _fill_run(card: Dictionary, place: Label, line: Label, tiles: HBoxContainer) -> void:
	var size: int = session.tdm.rules.team_size if session.tdm else 1
	var won := int(card["place"]) == 1
	place.text = Loc.fmt("op.place", {"place": card["place"]})
	place.add_theme_color_override("font_color", GOLD if won else Color(0.95, 0.95, 0.92))
	var of := Loc.fmt("op.of_squads" if size > 1 else "op.of_solo", {"of": card["of"]})
	line.text = op_title(card, size) if won else (tr("op.out_squad" if size > 1 else "op.out_solo") + "  ·  " + of)
	_fill_tiles(tiles, card)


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
	return session.multiplayer.get_unique_id() if session.multiplayer.has_multiplayer_peer() else 1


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
	var row := UIKit.hbox(8)
	row.set_meta("left", FEED_TIME)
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
	icon.custom_minimum_size = Vector2(46, 20) if WeaponIcon.has(with) else Vector2(14, 20)
	icon.draw.connect(func() -> void:
		if WeaponIcon.has(with):
			WeaponIcon.draw(icon, with, Rect2(Vector2.ZERO, icon.size), Color(1, 1, 1, 0.92), rtl)
		else:
			icon.draw_circle(icon.size * 0.5, 4.0, Color(1, 1, 1, 0.8)))
	row.add_child(icon)
	if head:
		var mark := UIKit.label("◎", &"Caption", false)
		mark.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
		row.add_child(mark)
	row.add_child(_feed_name(victim, m.team_of(victim) == mine))
	_feed.add_child(row)
	while _feed.get_child_count() > FEED_MAX:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


## Challenges finished in this match: a gold line each in the feed, with the stars they paid.
## The wanted hunt's news, in the banner under the score, red.
func _on_case(text: String) -> void:
	_banner_text.text = "▣  " + text
	_banner_style.bg_color = CASE_COLOR
	_banner_left = BANNER_TIME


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
	_banner_text.text = "◆  " + text
	_banner_style.bg_color = WANTED_COLOR
	_banner_left = BANNER_TIME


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
	l.add_theme_color_override("font_color", FRIEND if friend else ENEMY)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 4)
	return l


## The score at the top left: our number and bar (blue) over theirs (red), each bar the share of
## the score to win, and the clock under them.
func _draw_score() -> void:
	var s := size.y / 720.0
	var font := UITheme.font(true)
	var at := Vector2(20, 42) * s
	var bar_w := 150.0 * s
	for k in 2:
		var y := at.y + k * 24.0 * s
		var col := FRIEND if k == 0 else ENEMY
		var n: int = _score[k]
		var fs := int(20 * s)
		_score_panel.draw_string_outline(font, Vector2(at.x, y + 18.0 * s), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(4 * s), Color(0, 0, 0, 0.6))
		_score_panel.draw_string(font, Vector2(at.x, y + 18.0 * s), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		var bx := at.x + 40.0 * s
		var bar := Rect2(bx, y + 8.0 * s, bar_w, 6.0 * s)
		_score_panel.draw_rect(bar, Color(0, 0, 0, 0.45))
		var of: float = float(_score[4]) if k == 0 and _score.size() > 4 else float(_score[2])
		_score_panel.draw_rect(Rect2(bar.position, Vector2(bar_w * clampf(float(n) / maxf(of, 1.0), 0.0, 1.0), bar.size.y)), col)
	# The score to win at the bars' end, the clock under them.
	var cap := int(13 * s)
	_score_panel.draw_string(font, Vector2(at.x + 40.0 * s + bar_w + 6.0 * s, at.y + 30.0 * s), str(_score[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, cap, Color(1, 1, 1, 0.75))
	_score_panel.draw_string_outline(font, Vector2(at.x, at.y + 66.0 * s), _score[3], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), int(4 * s), Color(0, 0, 0, 0.6))
	_score_panel.draw_string(font, Vector2(at.x, at.y + 66.0 * s), _score[3], HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), Color.WHITE)
	if _left_line != "":
		var lx := at.x + 56.0 * s
		_score_panel.draw_string_outline(font, Vector2(lx, at.y + 66.0 * s), _left_line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), int(4 * s), Color(0, 0, 0, 0.6))
		_score_panel.draw_string(font, Vector2(lx, at.y + 66.0 * s), _left_line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * s), Color(1, 0.86, 0.45))
	_draw_team(Vector2(at.x + 40.0 * s + bar_w + 40.0 * s, at.y - 2.0 * s), s)


## The circle's banner: shown BANNER_TIME seconds when the wait before it closes passes a mark in
## BANNER_MARKS, and when it starts closing (zone_banner).
func _update_banner(dt: float, z: ShrinkingZone) -> void:
	_banner_left -= dt
	if z == null:
		_zone_state = -1
		_zone_clock = INF
	else:
		var say := zone_banner(_zone_state, z.state, _zone_clock, z.clock)
		if not say.is_empty():
			var t: int = say[1]
			_banner_text.text = "⚠  " + Loc.fmt(say[0], {"t": "%d:%02d" % [t / 60, t % 60]})
			_banner_style.bg_color = ZONE_COLOR
			_banner_left = BANNER_TIME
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
		_score_panel.draw_string_outline(font, Vector2(at.x, y + 10.0 * s), display_name(id), HORIZONTAL_ALIGNMENT_LEFT, w, int(12 * s), int(3 * s), Color(0, 0, 0, 0.6))
		_score_panel.draw_string(font, Vector2(at.x, y + 10.0 * s), display_name(id), HORIZONTAL_ALIGNMENT_LEFT, w, int(12 * s), name_col)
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
	_board_me.visible = at_end and m.stats.has(_me()) and not op_end
	if _board_me.visible:
		var st: Array = m.stats[_me()]
		_board_me.text = Loc.fmt("match.you_did", {"k": st[0], "d": st[1], "s": st[2]})
	_board_next.visible = at_end
	_board_buttons.visible = at_end
	_show_stage(m, mine, at_end)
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
				line += "\n" + Loc.fmt("match.xp", {"n": xp})
				var ch: CharacterData = GameState.character
				if ch:
					line += "   ·   " + Loc.fmt("match.level", {"level": ch.level, "xp": roundi(ch.xp), "next": roundi(Progression.xp_for_level(ch.level, GameState.config))})
					if int(session.get("last_match_levels")) > 0:
						line += "   ·   " + tr("match.level_up")
			_board_sub.text = line
	for i in 2:
		var grid := _board_lists[i]
		for c in grid.get_children():
			grid.remove_child(c)
			c.queue_free()
		var team := mine if i == 0 else 1 - mine
		var ids: Array = m.teams.keys().filter(func(id: int) -> bool: return m.teams[id] == team)
		# Best score first, as Call of Duty orders it.
		ids.sort_custom(func(a: int, b: int) -> bool: return _ahead(m.stats[a], m.stats[b]))
		for key in ["match.name", "match.score", "match.kills", "match.deaths"]:
			var h := UIKit.label(key, &"Caption")
			h.modulate.a = 0.6
			grid.add_child(h)
		for id: int in ids:
			var n := UIKit.label(display_name(id), &"Body", false)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if id == _me():
				n.add_theme_color_override("font_color", FRIEND)
			grid.add_child(n)
			var st: Array = m.stats[id]
			for v in [st[2], st[0], st[1]]:
				grid.add_child(UIKit.label(str(v), &"Body", false))


## The results' stage: your team, best score in the middle, each with name and kills under. Built
## when the results come up and freed after (its 3D scene is not drawn during play).
func _show_stage(m: TdmMatch, mine: int, at_end: bool) -> void:
	var ids: Array = []
	if at_end:
		ids = m.teams.keys().filter(func(id: int) -> bool: return m.teams[id] == mine)
		ids.sort_custom(func(a: int, b: int) -> bool: return _ahead(m.stats[a], m.stats[b]))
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
	_stage.team = mine
	_stage.custom_minimum_size = Vector2(640, 170)
	_stage_box.add_child(_stage)
	_stage.size = _stage.custom_minimum_size
	_stage_box.add_child(_stage_names)
	# Each name under its soldier: cells as wide as the gap between them on screen.
	var cell_w := 640.0 * _stage.gap_share() if _stage.is_node_ready() else 640.0 / ids.size()
	for id: int in ids:
		var cell := UIKit.vbox(0)
		cell.custom_minimum_size.x = cell_w
		var n := UIKit.label(display_name(id), &"Body", false)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if id == _me():
			n.add_theme_color_override("font_color", FRIEND)
		cell.add_child(n)
		var k := UIKit.label(Loc.fmt("match.stage_kills", {"n": m.stats[id][0]}), &"Caption", false)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(k)
		_stage_names.add_child(cell)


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
		_markers.draw_primitive(PackedVector2Array([sp + Vector2(-9, -11), sp + Vector2(9, -11), sp]), PackedColorArray([c, c, c]), PackedVector2Array())
		var name := display_name(id)
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_markers.draw_string_outline(font, sp + Vector2(-w * 0.5, -16), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, a * 0.75))
		_markers.draw_string(font, sp + Vector2(-w * 0.5, -16), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(SQUAD, a) if squad else Color(1, 1, 1, a))
		if _talking(id):
			var dot := sp + Vector2(w * 0.5 + 8.0, -21.0)
			_markers.draw_circle(dot, 5.0, Color(0, 0, 0, a * 0.75))
			_markers.draw_circle(dot, 3.5, Color(0.45, 0.95, 0.5, a))
