extends TestCase
## The end's word over the screen before the table (ResultMoment, Dec 25).


func test_the_word_then_the_table() -> void:
	var m := ResultMoment.new()
	check_eq(m.table_in(), 1.0, "no word: the table is simply there")
	m.play("فوز", "", ResultMoment.GOLD, [40, 33])
	check_eq(m.table_in(), 0.0, "the table waits for the word")
	m._process(0.4)
	check(m._t <= 0.051, "a slow first frame does not eat the word")
	for i in 60:
		m._process(0.05)
	check(not m.visible and m.table_in() == 1.0, "gone by itself, the table all there")
	m.free()


func test_a_tap_goes_to_the_table() -> void:
	var m := ResultMoment.new()
	m.play("هزيمة", "", ResultMoment.LOST)
	check_eq(m.mouse_filter, Control.MOUSE_FILTER_STOP, "nothing behind it is pressed")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	m._t = 0.5
	m._gui_input(tap)
	check(m._t >= ResultMoment.IN + ResultMoment.HOLD, "on its way out")
	m.free()


func test_the_score_runs_up() -> void:
	check_eq(ResultMoment.counted(40, 0.0), 0, "from nothing")
	check_eq(ResultMoment.counted(40, 1.4), 40, "to the score while the word still stands")
	check(ResultMoment.LENGTH < 3.0, "short: the results themselves are ten seconds")
