class_name LivingTalkPanel
extends CanvasLayer
## The Living World's talk window in the test bed (docs/LIVING_WORLD.md): the person's name, the
## last lines, "..." while waiting, a mission offered (its title, brief, each step with its line,
## the reward; take it or not), the line being typed (Enter sends, Escape closes), and giving the
## running mission up (pressed twice). The world (LivingWorld) does everything; this only shows.

signal said(text: String)
signal answered(accept: bool)
signal abandon_pressed
signal closed

const KEEP := 12

var _root: Control
var _name: Label
var _log: Label
var _card_box: VBoxContainer
var _card: Label
var _input: LineEdit
var _abandon: Button
var _lines: Array[String] = []
var _waiting := false
var _live := ""  # (the person's words while they are still coming: not kept)


func _ready() -> void:
	layer = 13
	_root = UIKit.full_rect(Control.new())
	_root.theme = UITheme.get_theme()
	_root.layout_direction = Control.LAYOUT_DIRECTION_APPLICATION_LOCALE
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var m := UIKit.full_rect(UIKit.margin(20, 90))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(m)
	var row := UIKit.hbox(0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(row)
	row.add_child(UIKit.spacer())
	var panel := UIKit.panel()
	panel.custom_minimum_size.x = 480
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(panel)
	var col := UIKit.vbox(10)
	panel.add_child(col)
	var top := UIKit.hbox(10)
	_name = UIKit.label("", &"Heading", false)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name)
	top.add_child(UIKit.button("living.close", close, &"Small"))
	col.add_child(top)
	_log = UIKit.label("", &"", false)
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.custom_minimum_size.x = 440
	col.add_child(_log)
	_card_box = UIKit.vbox(6)
	_card = UIKit.label("", &"", false)
	_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card.modulate = Color(1.0, 0.85, 0.5)
	_card_box.add_child(_card)
	var buttons := UIKit.hbox(8)
	buttons.add_child(UIKit.button("living.accept", func() -> void: answered.emit(true), &"Small"))
	buttons.add_child(UIKit.button("living.decline", func() -> void: answered.emit(false), &"Small"))
	_card_box.add_child(buttons)
	_card_box.visible = false
	col.add_child(_card_box)
	_input = LineEdit.new()
	_input.placeholder_text = tr("living.say_hint")
	_input.max_length = 300
	_input.text_submitted.connect(func(t: String) -> void:
		if t.strip_edges() != "" and not _waiting:
			said.emit(t.strip_edges())
			_input.clear())
	col.add_child(_input)
	_abandon = UIKit.button("living.abandon", func() -> void: abandon_pressed.emit(), &"Small")
	_abandon.visible = false
	col.add_child(_abandon)
	col.add_child(UIKit.label("living.paid_note", &"Caption"))
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open(person_name: String) -> void:
	if not visible:
		_lines.clear()
		_live = ""
		_card_box.visible = false
	_name.text = person_name
	_refresh()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_input.grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()  # (the world takes the mouse back)


func add_line(text: String, mine: bool) -> void:
	_lines.append(("▸ " if mine else "") + text)
	while _lines.size() > KEEP:
		_lines.pop_front()
	_refresh()


## The person's words while they are still being written ("" ends it; the checked answer then
## comes as a line of its own).
func set_live(text: String) -> void:
	_live = text
	_refresh()


func set_waiting(on: bool) -> void:
	_waiting = on
	_refresh()


## The mission card ({} hides it).
func show_card(card: Dictionary) -> void:
	_card_box.visible = not card.is_empty()
	if card.is_empty():
		return
	var spec: Dictionary = card.get("spec", {})
	var text := PackedStringArray()
	for k in ["title", "brief"]:
		if String(spec.get(k, "")) != "":
			text.append(String(spec[k]))
	var i := 0
	for s: Dictionary in LivingRun.steps_of(card):
		i += 1
		text.append("%d. %s  %s" % [i, tr("living.kind." + String(s.get("kind", ""))), String(s.get("line", ""))])
	text.append(tr("living.reward").format({"money": int(card.get("money", 0)), "xp": int(card.get("xp", 0))}))
	_card.text = "\n".join(text)


## The give-up button: shown while a mission runs; `armed`: the next press gives it up.
func show_abandon(running: bool, armed: bool) -> void:
	_abandon.visible = running
	_abandon.text = tr("living.abandon_confirm" if armed else "living.abandon")


func lines() -> Array[String]:
	return _lines


func _refresh() -> void:
	var live := ("\n" + _live) if _live != "" else ("\n..." if _waiting else "")
	_log.text = "\n".join(_lines) + live
