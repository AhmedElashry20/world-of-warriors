class_name WarRules
extends RefCounted
## What sets each chapter of the war apart (WarCampaign tells the story; every chapter was the same
## fight at another place): 1 a shorter fight, with help for our side near the end; 2 the Legion's
## marksmen on the roofs; 3 its fallen come back slowly while we hold the landmark, fast while it
## does; 4 more of the Legion, coming back together in waves; 5 the longest, more of the Legion again.
## Our side, the Shield Force, is SHIELD: the player who opens a chapter is always on it. Pure; what
## clients need comes from the chapter, the clock and who holds the place, which they have.

const SHIELD := 0
const LEGION := 1
const LIMITS := [0, 100, 150, 150, 150, 200]
## The Legion's marksmen on the roofs (one of them on top of its own four), and how much slower they come back.
const ROOF_MEN := 2
const ROOF_WAIT := 14.0
## Chapter 3: seconds the Legion's fallen wait with their supplies cut, and with them coming in.
const CUT_WAIT := 9.0
const FED_WAIT := 2.0
## Chapter 4: seconds between waves, and the least anyone waits.
const WAVE := 18.0
const WAVE_LEAST := 4.0


static func limit(chapter: int) -> int:
	return LIMITS[clampi(chapter, 1, 5)]


## Bots on top of each side's own, `late`: in the last stretch.
static func extra(chapter: int, late: bool) -> Array[int]:
	match chapter:
		1:
			return [1 if late else 0, 0]
		2:
			return [0, ROOF_MEN - 1]
		4:
			return [0, 1]
		5:
			return [1 if late else 0, 1]
	return [0, 0]


## Seconds one of the Legion waits who falls now; under 0: as in any match. `clock`: the time left,
## `holder`: who holds the landmark (Hardpoint.holder), `roof`: one of its roofs' marksmen.
static func legion_wait(chapter: int, clock: float, holder: int, roof := false) -> float:
	if roof:
		return ROOF_WAIT
	if chapter == 3:
		return CUT_WAIT if holder == SHIELD else (FED_WAIT if holder == LEGION else -1.0)
	if chapter == 4:
		var left := to_wave(clock)
		return left if left >= WAVE_LEAST else left + WAVE
	return -1.0


## Seconds to the next wave (by the match's clock, the same on every machine; past its end too).
static func to_wave(clock: float) -> float:
	return fposmod(clock, WAVE)
