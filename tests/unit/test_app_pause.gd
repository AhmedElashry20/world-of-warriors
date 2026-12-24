extends TestCase
## The phone taking the player out of a match and giving them back (AppPause), and people in the
## match silenced and reported (Voice.set_muted, ReportLog, PlayersPanel).


class FakeMatch extends Node:
	var touch: TouchControls
	var voice_mic: VoiceMic
	var alone := true
	var kept := 0
	var shown := 0
	var people: Array = [7, 9]
	var silenced := {}
	var told := {}
	func can_wait() -> bool: return alone
	func keep_now() -> void: kept += 1
	func show_waiting() -> void: shown += 1
	func other_people() -> Array: return people
	func is_voice_muted(id: int) -> bool: return silenced.get(id, false)
	func set_voice_muted(id: int, on: bool) -> void: silenced[id] = on
	func has_reported(id: int) -> bool: return told.has(id)
	func report_player(id: int, reason: String) -> void:
		told[id] = reason
		silenced[id] = true


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func test_every_finger_let_go() -> void:
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	t._stick_finger = 0
	t.move = Vector2(0, -1)
	t._over_lock = true
	t.run_locked = true
	t._sprint = true
	t._fingers[1] = "fire"
	t.firing = true
	t._fire_tap = true
	t._fingers[2] = "talk"
	t.talking = true
	var said: Array = []
	t.talk_changed.connect(func(on: bool) -> void: said.append(on))
	t.release_all()
	check(t.move == Vector2.ZERO and not t.run_locked, "stops walking, no run lock left")
	check(not t.firing and (t.buttons() & (NetInput.FIRE | NetInput.SPRINT)) == 0, "stops firing and sprinting")
	check(not t.talking and said == [false], "stops talking")
	check(t._fingers.is_empty() and t._stick_finger == -1, "no finger left down")
	t.free()


func test_a_match_alone_waits() -> void:
	var m := FakeMatch.new()
	m.voice_mic = VoiceMic.new()
	m.voice_mic.touch_talk(VoiceCodec.TEAM)
	var a := AppPause.new()
	a.session = m
	m.add_child(a)
	a.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(a.holding and _tree().paused, "alone on this phone: the match waits")
	check(m.shown == 1 and m.kept == 1, "the menu says so, and what was unsaved is written")
	check_eq(m.voice_mic.channel, -1, "the microphone stops")
	a.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check_eq(m.shown, 1, "gone twice: one menu")
	a.release()
	check(not a.holding and not _tree().paused, "Resume: it goes on")
	a.step_away()
	m.alone = false
	a._process(0.0)
	check(not _tree().paused, "someone joining: it goes on for them")
	a.step_away()
	check(not _tree().paused and not a.holding, "with other people it never waits")
	m.alone = true
	a.step_away()
	a.notification(Node.NOTIFICATION_EXIT_TREE)
	check(not _tree().paused, "left while waiting: the next screen is not frozen")
	m.voice_mic.free()
	m.free()


func test_a_silenced_voice() -> void:
	var v := Voice.new()
	var pkt := PackedByteArray()
	pkt.resize(VoiceCodec.FRAME)
	# (Their streams made by hand: a stream plays only inside the scene tree.)
	for id in [7, 9]:
		v._speakers[id] = [Node.new(), null, 0]
		v.talking[id] = 0
	check_eq(v.speakers(), 2, "two talking")
	v.set_muted(7, true)
	check(v.speakers() == 1 and not v.talking.has(7), "one silenced at once, the other still heard")
	v.play_packet(7, pkt)
	check_eq(v.speakers(), 1, "and no longer heard")
	v.set_muted(7, false)
	check(not v.muted.has(7), "heard again when allowed")
	(v._speakers[9][0] as Node).free()
	v.free()


func test_reports_kept_once() -> void:
	var log := ReportLog.new()
	log.dir = "user://test_reports_%d" % Time.get_ticks_usec()
	var where := {"map": "cairo", "match": "tdm"}
	check(log.add(2, 7, "voice", where), "a report is kept")
	check(not log.add(2, 7, "cheat", where), "the same person again: not twice")
	check(log.add(3, 7, "cheat", where), "another person's report of them: kept")
	check(not log.add(2, 2, "voice", where), "oneself: no")
	check(not log.add(2, -4, "voice", where), "a bot: no")
	check(not log.add(2, 9, "<script>", where), "an unknown reason: no")
	var lines := FileAccess.get_file_as_string(log.path()).strip_edges().split("\n")
	check_eq(lines.size(), 2, "two lines")
	var first: Dictionary = JSON.parse_string(lines[0])
	check(int(first["by"]) == 2 and int(first["who"]) == 7 and first["reason"] == "voice" and first["map"] == "cairo" and first.has("at"), "who, whom, why, where, when: %s" % [first])
	log.forget(7)
	check(log.add(2, 7, "voice", where), "a new person with that number can be reported")
	DirAccess.remove_absolute(log.path())
	DirAccess.remove_absolute(log.dir)


func test_players_panel() -> void:
	var m := FakeMatch.new()
	var p := PlayersPanel.new()
	p.session = m
	p.name_of = func(id: int) -> String: return "P%d" % id
	p._ready()
	check(p._list.get_child_count() == 2, "a row for each person")
	(p._list.get_node("Row7/Mute") as Button).pressed.emit()
	check(m.silenced.get(7, false) and (p._list.get_node("Row7/Mute") as Button).text == "players.unmute", "silenced, and the button offers to undo it")
	(p._list.get_node("Row9/Report") as Button).pressed.emit()
	var why := p._list.get_node_or_null("Reasons")
	check(why != null and why.get_child_count() == ReportLog.REASONS.size(), "a report asks why")
	(why.get_child(0) as Button).pressed.emit()
	check(m.told.get(9, "") == "voice" and (p._list.get_node("Row9/Report") as Button).disabled, "reported once")
	m.people = []
	p._process(0.0)
	check(p._list.get_child_count() == 1, "everyone left: it says only bots are here")
	p.free()
	m.free()
