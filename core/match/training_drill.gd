class_name TrainingDrill
extends RefCounted
## Training as a round with an end, not an endless walk about the range: nobody attacks while the
## player warms up; the first steel target shot down starts it. STEEL seconds of targets that come
## back up quickly, then the raid: WAVES of soldiers, each bigger than the last, with a breath and
## fresh ammunition between them. Two lives. The end counts it up: points, stars, the best so far.
## Only the machine that runs the range keeps one (training is played on the player's own); nothing
## of it is sent. No scene or network in here, so the tests play it by itself.

enum Phase { FREE, STEEL, BREATH, WAVE, DONE }

const STEEL := 40.0
const BREATH := 6.0
const DONE := 20.0
const WAVES: Array[int] = [1, 2, 3, 4]
## A new player's first round is a short one, over in two minutes.
const FIRST_WAVES: Array[int] = [1, 2]
const FIRST_STEEL := 25.0
## A wave not cleared by then is joined by the next one (somebody hiding holds nothing up).
const WAVE_LIMIT := 60.0
const LIVES := 2
## A target shot down comes back this soon in the steel stage.
const TARGET_BACK := 1.2
## Points: a target; more for one within CHAIN seconds of the last; a soldier; more by the head; a
## wave cleared; a life left at the end.
const TARGET := 10
const CHAIN := 2.5
const CHAIN_MORE := 5
const SOLDIER := 25
const HEAD_MORE := 10
const CLEARED := 50
const LIFE_LEFT := 100

var phase := Phase.FREE
var left := 0.0
var wave := 0
var lives := LIVES
var points := 0
var steel := 0
var soldiers := 0
## The best before this round, and whether this one beat it (at DONE).
var best := 0
var record := false
var won := false
var first := false
var _since := INF


## Whether the raid's soldiers may come (else the range is quiet).
func raiding() -> bool:
	return phase == Phase.WAVE


func waves() -> Array[int]:
	return FIRST_WAVES if first else WAVES


func last_wave() -> bool:
	return phase == Phase.WAVE and wave == waves().size()


## A steel target went down (by the player).
func target_down() -> void:
	if phase == Phase.FREE:
		phase = Phase.STEEL
		left = FIRST_STEEL if first else STEEL
		wave = 0
		lives = LIVES
		points = 0
		steel = 0
		soldiers = 0
		record = false
		won = false
		_since = INF
	if phase != Phase.STEEL:
		return
	steel += 1
	points += TARGET + (CHAIN_MORE if _since <= CHAIN else 0)
	_since = 0.0


## One of the raid fell to the player.
func soldier_down(head: bool) -> void:
	if phase in [Phase.WAVE, Phase.BREATH]:
		soldiers += 1
		points += SOLDIER + (HEAD_MORE if head else 0)


## The player fell: a life gone, the last one ends the round.
func player_down() -> void:
	if not phase in [Phase.STEEL, Phase.BREATH, Phase.WAVE]:
		return
	lives -= 1
	if lives <= 0:
		_end(false)


## `standing`: the raid's soldiers alive. Returns how many to send now (0 mostly).
func tick(dt: float, standing: int) -> int:
	_since += dt
	if phase == Phase.FREE:
		return 0
	left -= dt
	match phase:
		Phase.STEEL:
			if left <= 0.0:
				phase = Phase.BREATH
				left = BREATH
		Phase.BREATH:
			if left <= 0.0:
				wave += 1
				phase = Phase.WAVE
				left = WAVE_LIMIT
				return waves()[wave - 1]
		Phase.WAVE:
			if standing == 0:
				points += CLEARED
				if wave == waves().size():
					points += LIFE_LEFT * (lives - 1)
					_end(true)
				else:
					phase = Phase.BREATH
					left = BREATH
			elif left <= 0.0 and wave < waves().size():
				wave += 1
				left = WAVE_LIMIT
				return waves()[wave - 1]
		Phase.DONE:
			if left <= 0.0:
				again()
	return 0


## The range quiet again, for another round (the full one, from then on).
func again() -> void:
	phase = Phase.FREE
	first = false


func _end(clean: bool) -> void:
	won = clean
	record = points > best
	best = maxi(best, points)
	phase = Phase.DONE
	left = DONE


## One for the first wave cleared, two for the last one reached, three for all of them.
func stars() -> int:
	if won:
		return 3
	return 2 if wave == waves().size() else (1 if wave > 1 else 0)
