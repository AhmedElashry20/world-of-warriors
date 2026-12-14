extends TestCase
## Dying puts the own weapon away (the v16 death screen: the first-person pistol stayed drawn
## behind the killer's card). Down, NetPlayer._process_timed stops early, before the per-frame
## update that shows the hands, so _hands_away runs there.


func test_own_hands_put_away() -> void:
	var p := NetPlayer.new()
	var vm := Viewmodel.new()
	p.viewmodel = vm
	vm.visible = true
	p._hands_away()
	check(not vm.visible, "down, the weapon in the hands is put away")
	vm.free()
	p.free()


func test_down_branch_puts_hands_away() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/range/net_player.gd")
	var at := src.find("\tif _down:\n")
	var ret := src.find("return", at)
	var away := src.find("_hands_away()", at)
	check(at > 0 and away > at and away < ret, "the early return when down puts the hands away first")
