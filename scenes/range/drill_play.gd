class_name DrillPlay
extends RefCounted
## The training round (TrainingDrill) on the range: its soldiers sent, sent home and pointed at the
## player, the targets quick to come back, ammunition between waves. On the machine that runs the
## range only; its HUD (DrillHud) reads `drill` there. The best score is kept in the settings.

## The raid comes over the fort's wall in the north, never closer to a player than this.
const APART := 34.0
const BODY_TIME := 4.0

var session: Node
var drill := TrainingDrill.new()
## Soldiers of the raid alive; those down, with the time until they are taken away.
var raid: Array = []
var _down := {}
var _next := -101


func _init(of: Node) -> void:
	session = of
	var settings: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")
	drill.best = int(settings.get("drill_best")) if settings else 0
	drill.first = bool(GameState.net_launch.get("first", false))


func tick(dt: float) -> void:
	for id: int in raid.duplicate():
		if not session.players.has(id):
			raid.erase(id)
	for id: int in _down.keys():
		_down[id] = float(_down[id]) - dt
		if float(_down[id]) <= 0.0:
			_down.erase(id)
			session._remove_bot(id)
	var was := drill.phase
	var send := drill.tick(dt, raid.size())
	for i in send:
		_send(i)
	if drill.phase != was:
		_entered()
	session.bots_objective = _prey()


func target_down(by: int) -> void:
	if by > 0:
		var was := drill.phase
		drill.target_down()
		if was == TrainingDrill.Phase.FREE and drill.phase != was:
			_resupply()


## How soon a target shot down is back.
func target_back(usual: float) -> float:
	return TrainingDrill.TARGET_BACK if drill.phase == TrainingDrill.Phase.STEEL else usual


## Someone fell: a soldier of the raid stays down, a player's fall costs a life.
func on_down(victim: NetPlayer, by: int, head: bool) -> void:
	if victim.peer_id in raid:
		raid.erase(victim.peer_id)
		_down[victim.peer_id] = BODY_TIME
		victim.respawn_left = INF
		if by > 0:
			drill.soldier_down(head)
	elif victim.peer_id > 0:
		var was := drill.phase
		drill.player_down()
		if drill.phase != was:
			_entered()


func _entered() -> void:
	match drill.phase:
		TrainingDrill.Phase.BREATH:
			_resupply()
		TrainingDrill.Phase.DONE:
			# The rest of the raid goes home.
			for id: int in raid:
				session._remove_bot(id)
			raid.clear()
			var settings: Node = session.get_node_or_null("/root/Settings")
			if settings and drill.record:
				settings.set_value("drill_best", drill.best)


func _resupply() -> void:
	for id: int in session.players:
		var p: NetPlayer = session.players[id]
		if id > 0 and p.alive:
			p.hp = NetPlayer.MAX_HP
			p.loadout.refill()


func _send(i: int) -> void:
	var id := _next
	_next -= 1
	session._add_bot(id)
	raid.append(id)
	var p: NetPlayer = session.players[id]
	var spots: Array = session.BOT_SPAWNS
	var best: Vector3 = spots[(i + drill.wave) % spots.size()]
	for k in spots.size():
		var at: Vector3 = spots[(i + drill.wave + k) % spots.size()]
		var clear := true
		for o: int in session.players:
			var other: NetPlayer = session.players[o]
			if o != id and other.alive and other.global_position.distance_to(at) < (APART if o > 0 else 3.0):
				clear = false
		if clear:
			best = at
			break
	p.global_position = Vector3(best.x, RangeMap.height_at(best.x, best.z) + 0.1, best.z)


## Where the raid goes: the player nearest the fort.
func _prey() -> Vector3:
	if not drill.raiding():
		return Vector3.INF
	var out := Vector3.INF
	for id: int in session.players:
		var p: NetPlayer = session.players[id]
		if id > 0 and p.alive and (out == Vector3.INF or p.global_position.z < out.z):
			out = p.global_position
	return out
