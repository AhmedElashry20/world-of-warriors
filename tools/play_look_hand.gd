extends RefCounted
## The local player's hands in tools/play_look.gd: a bot's brain, sent where the mode is fought.

var _r: Node
var _brain: BotBrain


func _init(r: Node) -> void:
	_r = r
	_brain = BotBrain.new(r.local_player, 4242)


func think() -> NetInput:
	var me: NetPlayer = _r.local_player
	if not me.alive or me.in_plane or (_r.tdm and _r.tdm.phase != TdmMatch.Phase.PLAYING):
		var idle := NetInput.new()
		idle.yaw = me.yaw
		if me.in_plane:
			idle.buttons = NetInput.JUMP if Engine.get_physics_frames() % 20 < 10 else 0
		return idle
	var patrol: PackedVector3Array = (_r.map as CityMap).waypoints if _r.map is CityMap else PackedVector3Array(_r.RANGE_PATROL)
	if _r.tdm and _r.match_mode != "op":
		patrol = _r._push_patrol(patrol, _r.tdm.team_of(me.peer_id))
	if _r.hardpoint:
		var p: Vector2 = _r.hardpoint.position()
		patrol = PackedVector3Array([Vector3(p.x, 0.1, p.y)])
	var clear := func(from: Vector3, to: Vector3) -> bool:
		return _r._clear_way(from, to)
	return _brain.think(1.0 / Engine.physics_ticks_per_second, _r._bot_enemies(me.peer_id), clear, patrol, _r._bot_way if _r.map is CityMap else Callable())
