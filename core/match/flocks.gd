class_name Flocks
extends RefCounted
## The city's pigeons (docs/IDEAS.md 11, Dec 25): by day a few flocks feed on its lanes and squares. Whoever
## runs into one puts it up, and it wheels over the roofs for all to see and hear: the city tells on him.
## Crouched he goes by them; a shot or a blast nearby puts them up as well.
##
## Rules only, the same on the server and every client (the places come from the map's data); the server
## says when a flock goes up. They come down again by themselves.

## How near (m) each gait puts them up; a car; a shot, a silenced one, a blast.
const REACH := {"sprint": 8.5, "run": 6.0, "walk": 3.2, "crouch": 1.1, "crawl": 0.6}
const CAR := 13.0
const SHOT := 42.0
const SHOT_QUIET := 12.0
const BLAST := 85.0
## Seconds in the air, and on the ground again before they can be put up once more.
const UP := 24.0
const CALM := 6.0
## How far bots take a flock going up for someone there.
const SEEN := 58.0
## Birds in a flock, how far they spread on the ground (m).
const BIRDS := 16
const SPREAD := 2.3
## How far apart two flocks are and how many a city has at most.
const APART := 34.0
const MOST := 26
## How far out they wheel, and how far above the highest roof they pass.
const WHEEL := 11.0
const OVER := 4.5
const LEAST_HIGH := 10.0
const MOST_HIGH := 24.0

## Each flock: [where on the ground (Vector2), how high it wheels].
var places: Array = []
## Seconds since each went up (INF: on the ground a long time).
var since := PackedFloat32Array()


func add(at: Vector2, high: float) -> void:
	places.append([at, high])
	since.append(INF)


func down(i: int) -> bool:
	return since[i] >= UP


func can_rise(i: int) -> bool:
	return since[i] >= UP + CALM


func rise(i: int) -> void:
	since[i] = 0.0


func tick(dt: float) -> void:
	for i in since.size():
		since[i] += dt


func settle() -> void:
	since.fill(INF)


## The flocks that something at `at` heard or seen within `reach` puts up.
func startled(at: Vector3, reach: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var here := Vector2(at.x, at.z)
	for i in places.size():
		if can_rise(i) and here.distance_squared_to(places[i][0]) < reach * reach:
			out.append(i)
	return out


## How near someone who moves so puts them up (0: standing still, he does not).
static func reach_of(speed: float, sprinting: bool, crouching: bool, prone: bool) -> float:
	if speed < 0.4:
		return 0.0
	if prone:
		return REACH["crawl"]
	if crouching:
		return REACH["crouch"]
	if sprinting:
		return REACH["sprint"]
	return REACH["run"] if speed > 3.0 else REACH["walk"]


## The places of a city's flocks out of `spots` ([where, how good it is]) : the best ones first, apart from
## each other, wherever `roof_over` (the highest roof under their wheel; Callable(Vector2) -> float) lets them fly.
static func choose(spots: Array, roof_over: Callable) -> Flocks:
	var f := Flocks.new()
	var left := spots.duplicate()
	left.sort_custom(func(a: Array, b: Array) -> bool:
		return a[1] > b[1] if a[1] != b[1] else (a[0].x < b[0].x if a[0].x != b[0].x else a[0].y < b[0].y))
	for s: Array in left:
		if f.places.size() >= MOST:
			break
		var at: Vector2 = s[0]
		if f.places.any(func(o: Array) -> bool: return at.distance_squared_to(o[0]) < APART * APART):
			continue
		var high := maxf(float(roof_over.call(at)) + OVER, LEAST_HIGH)
		if high <= MOST_HIGH:
			f.add(at, high)
	return f
