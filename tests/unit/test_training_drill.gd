extends TestCase
## The training round by itself (TrainingDrill): steel starts it, the raid grows, two lives, the end.


func _round() -> TrainingDrill:
	var d := TrainingDrill.new()
	d.tick(5.0, 0)
	check(d.phase == TrainingDrill.Phase.FREE, "nothing happens until a target falls")
	d.target_down()
	return d


## Through the steel and to wave `n`, clearing those before it.
func _to_wave(d: TrainingDrill, n: int) -> void:
	d.tick(TrainingDrill.STEEL + 0.1, 0)
	while d.wave < n:
		check_eq(d.tick(TrainingDrill.BREATH + 0.1, 0), d.waves()[d.wave - 1], "a wave of its size is sent")
		if d.wave < n:
			d.tick(0.1, 0)


func test_steel() -> void:
	var d := _round()
	check(d.phase == TrainingDrill.Phase.STEEL and d.points == TrainingDrill.TARGET, "the first target starts it and counts")
	d.tick(1.0, 0)
	d.target_down()
	check_eq(d.points, TrainingDrill.TARGET * 2 + TrainingDrill.CHAIN_MORE, "one soon after is worth more")
	d.tick(5.0, 0)
	d.target_down()
	check_eq(d.points, TrainingDrill.TARGET * 3 + TrainingDrill.CHAIN_MORE, "one after a pause is not")
	d.tick(TrainingDrill.STEEL, 0)
	d.target_down()
	check_eq(d.steel, 3, "steel counts only in its own time")


func test_won() -> void:
	var d := _round()
	d.best = 100
	_to_wave(d, TrainingDrill.WAVES.size())
	check(d.last_wave() and d.stars() == 2, "the last wave reached: two stars")
	d.soldier_down(true)
	d.tick(0.1, 0)
	check(d.phase == TrainingDrill.Phase.DONE and d.won and d.stars() == 3, "all down: won, three stars")
	check(d.record and d.best == d.points, "and the best so far")
	d.tick(TrainingDrill.DONE + 0.1, 0)
	check(d.phase == TrainingDrill.Phase.FREE, "then the range is quiet again")
	d.target_down()
	check(d.points == TrainingDrill.TARGET and d.lives == TrainingDrill.LIVES, "and a new round starts from nothing")


func test_lives() -> void:
	var d := _round()
	_to_wave(d, 1)
	d.player_down()
	check(d.phase == TrainingDrill.Phase.WAVE and d.lives == 1, "a fall costs a life")
	d.player_down()
	check(d.phase == TrainingDrill.Phase.DONE and not d.won and d.stars() == 0, "the last ends the round")
	d.player_down()
	check_eq(d.lives, 0, "a fall after the end counts for nothing")


func test_hiding() -> void:
	var d := _round()
	_to_wave(d, 1)
	check_eq(d.tick(TrainingDrill.WAVE_LIMIT + 0.1, 1), TrainingDrill.WAVES[1], "a wave hidden from is joined by the next")
	d.phase = TrainingDrill.Phase.WAVE
	d.wave = TrainingDrill.WAVES.size()
	d.left = 0.0
	check_eq(d.tick(0.1, 2), 0, "nothing after the last")


func test_a_first_round_is_short() -> void:
	var d := TrainingDrill.new()
	d.first = true
	d.target_down()
	check_eq(d.left, TrainingDrill.FIRST_STEEL, "less steel")
	_to_wave(d, TrainingDrill.FIRST_WAVES.size())
	check(d.last_wave(), "fewer waves")
	d.tick(0.1, 0)
	check(d.won and d.stars() == 3, "and it is won with them down")
	d.again()
	check(d.phase == TrainingDrill.Phase.FREE and not d.first, "the next is a full one")
