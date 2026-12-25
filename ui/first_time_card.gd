class_name FirstTimeCard
extends Control
## The very first time the lobby opens: a minute on the training ground, or straight in. (The six
## pages to read that came up here before are under "How to play".)

signal chosen(train: bool)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	add_child(UIKit.full_rect(dim))
	var centre := CenterContainer.new()
	add_child(UIKit.full_rect(centre))
	var card := UIKit.panel()
	card.custom_minimum_size = Vector2(520, 0)
	centre.add_child(card)
	var pad := UIKit.margin(28, 22)
	card.add_child(pad)
	var box := UIKit.vbox(14)
	pad.add_child(box)
	var head := UIKit.label("first.title", &"Heading")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var text := UIKit.label("first.text")
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(460, 0)
	box.add_child(text)
	var go := UIKit.button("first.train", func() -> void: _choose(true), &"Primary")
	go.custom_minimum_size.y = 64
	box.add_child(go)
	box.add_child(UIKit.button("first.skip", func() -> void: _choose(false), &"Ghost"))


func _choose(train: bool) -> void:
	Settings.set_value("tutorial_done", true)
	chosen.emit(train)
	queue_free()
