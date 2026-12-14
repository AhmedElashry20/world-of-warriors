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
