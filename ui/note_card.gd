class_name NoteCard
extends Control
## A card over the lobby with something to say and one thing to do about it: the game closed by itself
## last time (ProblemReport), a new version is out (UpdateCheck).

signal closed

var title := ""
var words := ""
var act := ""
var leave := "shop.not_now"
## Pressed: returns the words that take the card's place ("" closes it).
var on_act: Callable
var _said: Label
var _act: Button
var _leave: Button


static func make(title_text: String, body: String, act_key: String, then: Callable, leave_key := "shop.not_now") -> NoteCard:
	var c := NoteCard.new()
	c.title = title_text
	c.words = body
	c.act = act_key
	c.on_act = then
	c.leave = leave_key
	return c


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.04, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UIKit.full_rect(dim))
	var mid := CenterContainer.new()
	add_child(UIKit.full_rect(mid))
	var p := RewardUI.plate(RewardUI.GOLD, 26, 16, Color(0.07, 0.08, 0.09, 0.97))
	p.custom_minimum_size.x = 520
	mid.add_child(p)
	var col := UIKit.vbox(12)
	col.layout_direction = Control.LAYOUT_DIRECTION_LOCALE
	p.add_child(col)
	var head := UIKit.label(title, &"Heading", false)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)
	_said = UIKit.label(words, &"", false)
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_said.custom_minimum_size.x = 468
	col.add_child(_said)
	var row := UIKit.hbox(12)
	col.add_child(row)
	_act = UIKit.button(act, _press, &"Primary")
	_leave = UIKit.button(leave, _done)
	for b: Button in [_act, _leave]:
		b.custom_minimum_size.y = 58
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	if act == "":
		_act.visible = false


func _press() -> void:
	var after := String(on_act.call()) if on_act.is_valid() else ""
	if after == "":
		_done()
		return
	_said.text = after
	_act.visible = false
	_leave.text = "level.great"


func _done() -> void:
	closed.emit()
	queue_free()
