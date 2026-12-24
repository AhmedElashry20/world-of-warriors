class_name PlayersPanel
extends VBoxContainer
## The other people in the match (not the bots), in the match menu: each can be silenced on this
## device, and reported to the machine that runs the match. Reporting also silences them.

signal closed

var session: Node
## display_name of the match's HUD ("Player 2").
var name_of := Callable()

var _list: VBoxContainer
var _note: Label
## Whose reasons are open (0: nobody's), and the ids shown.
var _asking := 0
var _shown: Array = []


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := UIKit.hbox(12)
	var title := UIKit.label("players.title", &"Heading")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var back := UIKit.button("common.back", func() -> void: closed.emit(), &"Small")
	back.custom_minimum_size.x = 110
	head.add_child(back)
	add_child(head)
	_note = UIKit.label("players.hint", &"Caption")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_note)
	_list = UIKit.vbox(8)
	add_child(_list)
	refresh()


func _process(_dt: float) -> void:
	if session and session.other_people() != _shown:
		refresh()


func refresh() -> void:
	if session == null or _list == null:
		return
	_shown = session.other_people()
	if not _asking in _shown:
		_asking = 0
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if _shown.is_empty():
		_list.add_child(UIKit.label("players.nobody", &"Body"))
	for id: int in _shown:
		_list.add_child(_row(id))
		if id == _asking:
			_list.add_child(_reasons(id))


func _row(id: int) -> Control:
	var row := UIKit.hbox(10)
	row.name = "Row%d" % id
	var who := UIKit.label(String(name_of.call(id)) if name_of.is_valid() else str(id), &"Body", false)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(who)
	var muted: bool = session.is_voice_muted(id)
	var mute := UIKit.button("players.unmute" if muted else "players.mute", func() -> void:
		session.set_voice_muted(id, not session.is_voice_muted(id))
		refresh(), &"Small")
	mute.name = "Mute"
	mute.custom_minimum_size.x = 130
	row.add_child(mute)
	var told: bool = session.has_reported(id)
	var report := UIKit.button("players.reported" if told else "players.report", func() -> void:
		_asking = 0 if _asking == id else id
		refresh(), &"Small")
	report.name = "Report"
	report.custom_minimum_size.x = 130
	report.disabled = told
	row.add_child(report)
	return row


func _reasons(id: int) -> Control:
	var row := UIKit.hbox(8)
	row.name = "Reasons"
	for reason in ReportLog.REASONS:
		var b := UIKit.button("players.why_" + reason, func() -> void:
			session.report_player(id, reason)
			_asking = 0
			_note.text = "players.thanks"
			refresh(), &"Small")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	return row
