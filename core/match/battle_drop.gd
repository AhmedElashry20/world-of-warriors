class_name BattleDrop
extends RefCounted
## Where a battle's squads come down, and who leads a squad. Every bot used to jump on its own at a
## random point of the plane's path and fall where it was: 60 people came down along one line
## through the city, no squad together, and 40 of them were dead a minute after landing (Riyadh, the
## mode probe, 2026-12-25). Now each squad jumps together and glides to a place of its own, the
## places spread over the city; a player's bot mates jump when the player does and land by them.
## Engine-neutral: points and a random source in, a point out.

## How far (m) across from the jump a landing may be: the glide of a level fall and the canopy
## (about 15 s at 24 m/s and 20 s at 7) with a margin.
const REACH := 320.0
## Places looked at for each squad; the one furthest from the squads already placed is taken.
const TRIES := 24
## A squad's bots leave the plane this many seconds apart, and land up to this far apart (m).
const GAP := 0.5
const SPREAD := 14.0


## A landing for a squad jumping over `over` (X/Z): of TRIES of `places` within REACH of it, the one
## furthest from every one of `taken`; `over` itself when none is in reach.
static func landing(rng: RandomNumberGenerator, over: Vector2, places: PackedVector3Array, taken: Array[Vector2]) -> Vector2:
	var best := over
	var best_d := -1.0
	if places.is_empty():
		return best
	for i in TRIES:
		var p := places[rng.randi() % places.size()]
		var at := Vector2(p.x, p.z)
		if p.y > 1.0 or at.distance_to(over) > REACH:
			continue
		var d := INF
		for t in taken:
			d = minf(d, t.distance_to(at))
		if d > best_d:
			best_d = d
			best = at
	return best


## Who leads a squad: its player (the first to join) while they stand, else its first bot standing;
## 0 with nobody up. `up`: the ids of those standing.
static func leader(up: Array) -> int:
	var best := 0
	for id: int in up:
		if best == 0 or (id > 0 and best < 0) or (signi(id) == signi(best) and absi(id) < absi(best)):
			best = id
	return best
