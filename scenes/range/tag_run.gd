class_name TagRun
extends RefCounted
## Server, Kill Confirmed: which bot runs for which tag. One of each side, the nearest within SEEK
## metres, goes for every tag lying about, fighting on the way as for any objective: its killers'
## to confirm it, the fallen one's to take it back. (They used to pass over a tag only when on their
## rounds within 30 m of it: of 50 falls a match in Riyadh, Cairo and Dubai, 40 tags were left
## lying and a match to 40 ended 5 to 6, the mode probe, 2026-12-25.)

const SEEK := 70.0
const EVERY := 30
## A tag not reached in this many seconds is left to another (on a roof, or its way held).
const GIVE_UP := 18.0

var session: Node
## Bot -> [tag, place, the tick it was sent].
var _for := {}
## "tag:bot" given up on.
var _left := {}
var _next := 0


func _init(range_node: Node) -> void:
	session = range_node


## Where bot `id` is to run now; INF with no tag to go for.
func goal(id: int) -> Vector3:
	return _for[id][1] if _for.has(id) else Vector3.INF


func step() -> void:
	var tick: int = session._tick
	if tick < _next:
		return
	_next = tick + EVERY
	var tags := {}
	for pid: int in session._pickups:
		var kind: int = session._pickups[pid]["kind"]
		if kind == session.KIND_TAG0 or kind == session.KIND_TAG1:
			tags[pid] = session._pickups[pid]["pos"]
	if tags.is_empty():
		_left.clear()
	var taken := {}
	for id: int in _for.keys():
		var run: Array = _for[id]
		var p: NetPlayer = session.players.get(id)
		if p == null or not p.alive or not tags.has(run[0]):
			_for.erase(id)
		elif tick - int(run[2]) > GIVE_UP * Engine.physics_ticks_per_second:
			_left["%d:%d" % [run[0], id]] = true
			_for.erase(id)
		else:
			taken["%d:%d" % [run[0], session.tdm.team_of(id)]] = true
	# (Each free bot given its nearest tag nobody of its side runs for; nearest pairs first.)
	var pairs: Array = []
	for id: int in session._bots:
		var p: NetPlayer = session.players[id]
		if _for.has(id) or not p.alive:
			continue
		for pid: int in tags:
			var d := p.global_position.distance_to(tags[pid])
			if d < SEEK and not taken.has("%d:%d" % [pid, session.tdm.team_of(id)]) and not _left.has("%d:%d" % [pid, id]):
				pairs.append([d, id, pid])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for pr: Array in pairs:
		var side := "%d:%d" % [pr[2], session.tdm.team_of(pr[1])]
		if _for.has(pr[1]) or taken.has(side):
			continue
		taken[side] = true
		_for[pr[1]] = [pr[2], tags[pr[2]], tick]
