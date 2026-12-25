class_name FlagRun
extends RefCounted
## Server, Domination: which flag each bot goes for. A side spreads over the flags it is after, one
## or two to each, comes back to one of its own when an enemy stands at it, and leaves a guard
## behind once it holds enough. (Each used to go for whichever flag was nearest at that thought: half
## way between two, three bots in Riyadh walked to and fro on one spot for a whole match and it
## ended 0 to 149; the mode probe, 2026-12-25.)

const EVERY := 30
## What a flag costs, in metres of walking: for each of the side already going there, for being
## one's own and quiet, and for being one's own with an enemy at it.
const CROWDED := 45.0
const GUARD := 90.0
const TROUBLE := 10.0
## The middle flag draws them in the last stretch, when it pays double.
const DOUBLE := 40.0
## A flag it is on its way to is kept unless another is this much better.
const KEEP := 40.0

var session: Node
## Bot -> flag.
var _for := {}
var _next := 0


func _init(range_node: Node) -> void:
	session = range_node


## Where bot `id` is to go; INF when it has not been told.
func goal(id: int) -> Vector3:
	var dom: Domination = session.dom
	if dom == null or not _for.has(id):
		return Vector3.INF
	var at := dom.position(_for[id])
	return Vector3(at.x, 0.1, at.y)


func step() -> void:
	var tick: int = session._tick
	if tick < _next:
		return
	_next = tick + EVERY
	var dom: Domination = session.dom
	# How many of each side stand at each flag, or are on their way there.
	var here: Array = []
	var going: Array = []
	for i in dom.flags.size():
		here.append([0, 0])
		going.append([0, 0])
	for id: int in session.players:
		var p: NetPlayer = session.players[id]
		if not p.alive:
			_for.erase(id)
			continue
		var at := Vector2(p.global_position.x, p.global_position.z)
		for i in dom.flags.size():
			if at.distance_to(dom.position(i)) < Domination.RADIUS:
				here[i][session.tdm.team_of(id)] += 1
				# (A person at a flag counts as one going there: the bots take the others.)
				if not session._bots.has(id):
					going[i][session.tdm.team_of(id)] += 1
	for id: int in _for:
		if session._bots.has(id):
			going[_for[id]][session.tdm.team_of(id)] += 1
	for id: int in session._bots:
		var p: NetPlayer = session.players[id]
		if not p.alive:
			continue
		var team: int = session.tdm.team_of(id)
		var had: int = _for.get(id, -1)
		if had >= 0:
			going[had][team] -= 1
		var to := choose(dom, team, Vector2(p.global_position.x, p.global_position.z), going, here, had, session.tdm.in_stretch())
		_for[id] = to
		going[to][team] += 1


## The flag for one of `team` at `at`: `going[i]` and `here[i]` count each side's players sent to and
## standing at flag i, `had` is the one it is on its way to (-1: none).
static func choose(dom: Domination, team: int, at: Vector2, going: Array, here: Array, had: int, last: bool) -> int:
	var best := 0
	var best_cost := INF
	for i in dom.flags.size():
		var d := at.distance_to(dom.position(i))
		var own := int(dom.flags[i][2]) == team
		# Standing at one not yet its side's: that one, until it is taken.
		if not own and d < Domination.RADIUS:
			return i
		var cost := d + CROWDED * float(going[i][team])
		if own:
			cost += TROUBLE if int(here[i][1 - team]) > 0 else GUARD
		if last and i == Domination.MIDDLE:
			cost -= DOUBLE
		if i == had:
			cost -= KEEP
		if cost < best_cost:
			best_cost = cost
			best = i
	return best
