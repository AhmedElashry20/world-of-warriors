class_name TutorialPanel
extends Control
## How to play, for a new player (the owner: a tutorial screen; the keys' help line in a match
## shows for its first minute only): a few pages, each one of the owner's icons, a title and two
## or three lines, the phone's buttons or the keys as the device has them. Shown once by itself
## the first time the lobby opens (Settings.tutorial_done), and from the lobby's "How to play".
## `finished` tells whether it was gone through to the end or skipped.

signal started
signal finished(skipped: bool)

## [icon (assets/ui/icons_real), title, the text on a phone, the text with keys].
const PAGES := [
	["btn_sprint", "tutorial.move", "tutorial.move_touch", "tutorial.move_keys"],
	["btn_fire", "tutorial.shoot", "tutorial.shoot_touch", "tutorial.shoot_keys"],
	["btn_switch_weapon", "tutorial.weapons", "tutorial.weapons_touch", "tutorial.weapons_keys"],
	["btn_crouch", "tutorial.cover", "tutorial.cover_touch", "tutorial.cover_keys"],
	["btn_heal", "tutorial.heal", "tutorial.heal_touch", "tutorial.heal_keys"],
	["btn_map", "tutorial.map", "tutorial.map_touch", "tutorial.map_keys"],
]
const ICONS := "res://assets/ui/icons_real/%s.png"

var page := 0
var _icon: TextureRect
var _title: Label
var _text: Label
var _dots: HBoxContainer
var _back: Button
var _next: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	add_child(UIKit.full_rect(dim))
	var centre := CenterContainer.new()
	add_child(UIKit.full_rect(centre))
	var card := UIKit.panel()
	card.custom_minimum_size = Vector2(560, 0)
	centre.add_child(card)
	var box := UIKit.vbox(14)
	card.add_child(UIKit.margin(28, 22))
	(card.get_child(0) as Control).add_child(box)
	var head := UIKit.label("tutorial.title", &"Caption")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(110, 110)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(_icon)
	_title = UIKit.label("", &"Heading")
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_text = UIKit.label("")
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(500, 96)
	box.add_child(_text)
	_dots = UIKit.hbox(8)
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_dots)
	for i in PAGES.size():
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(10, 10)
		_dots.add_child(dot)
	var row := UIKit.hbox(10)
	box.add_child(row)
	row.add_child(UIKit.button("tutorial.skip", func() -> void: _end(true), &"Ghost"))
	row.add_child(UIKit.spacer())
	_back = UIKit.button("tutorial.back", func() -> void: show_page(page - 1))
	row.add_child(_back)
	_next = UIKit.button("tutorial.next", _on_next, &"Primary")
	row.add_child(_next)
	show_page(0)
	started.emit()


## Page `i` (kept in range): its icon, title and the text for this device.
func show_page(i: int) -> void:
	page = clampi(i, 0, PAGES.size() - 1)
	var p: Array = PAGES[page]
	_icon.texture = load(ICONS % p[0]) if ResourceLoader.exists(ICONS % p[0]) else null
	_title.text = tr(p[1])
	_text.text = tr(p[2] if TouchControls.wanted() else p[3])
	# Right to left in Arabic even when a line starts with a key's letter (W A S D, R...): left to
	# the text itself, such a line was laid out left to right and its sentences came out of order.
	_text.text_direction = Control.TEXT_DIRECTION_RTL if Settings.language == "ar" else Control.TEXT_DIRECTION_AUTO
	for k in _dots.get_child_count():
		(_dots.get_child(k) as ColorRect).color = Color(0.91, 0.69, 0.23) if k == page else Color(1, 1, 1, 0.3)
	_back.disabled = page == 0
	_next.text = tr("tutorial.done" if page == PAGES.size() - 1 else "tutorial.next")


func _on_next() -> void:
	if page >= PAGES.size() - 1:
		_end(false)
	else:
		show_page(page + 1)


func _end(skipped: bool) -> void:
	Settings.set_value("tutorial_done", true)
	finished.emit(skipped)
	queue_free()
