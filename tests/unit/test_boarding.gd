extends TestCase
## Start in the lobby for a battle (the owner, Dec 14): the squad boards the plane, then the
## loading screen, then the jump. The boarding scene is the lead's; the way through it is here:
## a Skip shown after a moment, pressed once, and a fade to black before the loading screen.


func test_skip_shows_after_a_moment() -> void:
	var hits := [0]
	var layer := BoardingSkip.make(func() -> void: hits[0] += 1)
	check(not layer.button.visible, "not at once (a tap may be the Start's own)")
	layer._process(BoardingSkip.SHOW_AFTER + 0.5)
	check(layer.button.visible and layer.button.modulate.a > 0.9, "then shown")
	check(layer.button.text.begins_with(TranslationServer.translate("boarding.skip")), "it says Skip")
	layer.button.pressed.emit()
	check(hits[0] == 1, "a press skips")
	check(layer.button.disabled, "and only once")
	layer.free()


func test_boarding_goes_on_to_loading() -> void:
	check(GameState.BOARDING.begins_with("res://scenes/boarding/"), "the lead's scene's place")
	# Nothing waiting: finishing does nothing (a second Skip, or the scene's own end after it).
	GameState.boarding_next = {}
	GameState.finish_boarding()
	check(GameState.boarding_next.is_empty(), "nothing to go on to")


func test_perf_box_on_by_default() -> void:
	var fresh: Object = load("res://autoload/settings.gd").new()
	check(fresh.get("perf_stats") == true, "the numbers shown from the start (v21)")
	if fresh is Node:
		fresh.free()


func test_boarding_setting_on_by_default() -> void:
	var fresh: Object = load("res://autoload/settings.gd").new()
	check(fresh.get("boarding_scene") == true, "the boarding scene on until a player turns it off")
	if fresh is Node:
		fresh.free()


func test_boarding_path_takes_either_scene() -> void:
	var p := GameState.boarding_path()
	check(p == "" or p in [GameState.BOARDING, GameState.BOARDING_SCENE_TSCN, GameState.BOARDING_SCRIPT], "ours, the lead's scene or the lead's script")
	check(GameState.boarding_ready() == (p != ""), "ready only when one is there")
