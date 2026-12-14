extends TestCase
## An open lobby panel dims the lobby behind it, and a press on the dim shuts it (a drag or a
## lifted finger does not).


func test_dim_behind_open_panel() -> void:
	var menu_script: GDScript = load("res://scenes/main_menu/main_menu.gd")
	var dim: Color = menu_script.DIM
	check(dim.a >= 0.4 and dim.a <= 0.7, "the lobby dimmed, still seen (%.2f)" % dim.a)
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	check(menu_script.shuts_panel(tap), "a finger down on the dim shuts the panel")
	var lift := InputEventScreenTouch.new()
	check(not menu_script.shuts_panel(lift), "a finger lifted does not")
	var click := InputEventMouseButton.new()
	click.pressed = true
	check(menu_script.shuts_panel(click), "a click does")
	check(not menu_script.shuts_panel(InputEventScreenDrag.new()), "a drag does not")


## The squad screen shows its four places (PUBG's lobby): you in the first, an open place with a
## "+" in the others, and a press on an open one makes the code to send.
func test_squad_places() -> void:
	var menu_script: GDScript = load("res://scenes/main_menu/main_menu.gd")
	var pressed := [0]
	var row: HBoxContainer = menu_script.squad_slots("Ahmed", func() -> void: pressed[0] += 1)
	check(row.get_child_count() == 4, "four places (%d)" % row.get_child_count())
	var mine := row.get_child(0) as Control
	var first_mark: Label = mine.get_child(0).get_child(0)
	check(first_mark.text == "A", "your first letter in the first (%s)" % first_mark.text)
	var open := row.get_child(1) as Control
	check((open.get_child(0).get_child(0) as Label).text == "+", "a + in an open place")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	open.gui_input.emit(tap)
	check(pressed[0] == 1, "a press on an open place makes the code")
	mine.gui_input.emit(tap)
	check(pressed[0] == 1, "a press on your own place does nothing")
	row.free()
