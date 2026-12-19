extends Node
## How much a team match with bots fights (the playtest, Dec 19: 1 kill in 300 s in Cairo):
##   godot --headless --path . -- --wow-host --wow-map=cairo --wow-match=tdm --wow-gfx=0 --wow-team-probe=300
## Every 30 s of game time: the teams' scores and the nearest pair of enemies; then the total.

var _secs := 300.0
var _r: Node = null
var _hp := {}
var _taken := 0.0
var _healed := 0.0
var _hits := 0


var _phase := -1
var _scores := []


func _physics_process(_dt: float) -> void:
	if _r == null or not is_instance_valid(_r):
		return
	# A match's end: its final scores (a new match starts at 0-0, the tester read a reset as 0-0).
	var tm: TdmMatch = _r.tdm
	if tm:
		if _phase == TdmMatch.Phase.PLAYING and tm.phase != TdmMatch.Phase.PLAYING:
			print("MATCH END scores %s" % str(_scores))
		_phase = tm.phase
		_scores = tm.scores.duplicate()
	for id: int in _r.players:
		var p: NetPlayer = _r.players[id]
		var h := float(p.hp)
		if _hp.has(id) and p.alive:
			var d := h - float(_hp[id])
			if d < 0.0:
				_taken -= d
				_hits += 1
			elif d > 0.0:
				_healed += d
		_hp[id] = h


func _ready() -> void:
	_secs = float(GameState.cli.get("team-probe", 300.0))
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("tdm") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	_r = r
	var t := 0.0
	while t < _secs:
		await get_tree().create_timer(15.0, true, true).timeout
		t += 15.0
		var nearest := INF
		var tdm: TdmMatch = r.tdm
		for a: int in r.players:
			for b: int in r.players:
				if a < b and tdm.team_of(a) != tdm.team_of(b) and r.players[a].alive and r.players[b].alive:
					nearest = minf(nearest, (r.players[a] as Node3D).global_position.distance_to((r.players[b] as Node3D).global_position))
		var states := {}
		var bot_near := INF
		var pair := []
		for a: int in r._bots:
			var st := int((r._bots[a] as BotBrain).state)
			states[st] = int(states.get(st, 0)) + 1
			for b: int in r._bots:
				if a < b and tdm.team_of(a) != tdm.team_of(b) and r.players[a].alive and r.players[b].alive:
					var dd: float = (r.players[a] as Node3D).global_position.distance_to((r.players[b] as Node3D).global_position)
					if dd < bot_near:
						bot_near = dd
						pair = [a, b]
		var fights := []
		for a: int in r._bots:
			var br: BotBrain = r._bots[a]
			if br.state == BotBrain.State.COMBAT and br.target != null and fights.size() < 4:
				var last: NetInput = r._bot_last.get(a)
				fights.append("%d->%d %.0fm vis %s seen %.1f fire %s ammo %d wpn %s" % [a, br.target.peer_id, br.body.global_position.distance_to(br.target.global_position), br._visible, br._seen_for,
					(last.buttons & NetInput.FIRE) != 0 if last else false, br.body.loadout.mag if br.body.loadout.get("mag") != null else -1, br.body.weapon.data.resource_path.get_file() if br.body.weapon and br.body.weapon.data else "?"])
		if not pair.is_empty() and bot_near < 15.0:
			var words := []
			for k in 2:
				var me: BotBrain = r._bots[pair[k]]
				var other: NetPlayer = r.players[pair[1 - k]]
				var fwd := Basis(Vector3.UP, me._yaw) * Vector3.FORWARD
				var to := (other.global_position - me.body.global_position).normalized()
				var clear_line: bool = r._clear_way(me.body.eye_position(), other.global_position + Vector3(0, 1.3, 0))
				var last: NetInput = r._bot_last.get(pair[k])
				words.append("seen %.1f react %.2f ammo %d reload %s pause %.2f fire %s yawdiff %.2f other hp %d hit %s skill %.2f err %s || " % [me._seen_for, me._react, me.body.weapon.ammo, me.body.weapon.is_reloading(), me._pause, (last.buttons & NetInput.FIRE) != 0 if last else false, absf(wrapf(me._yaw - me._desired_yaw(), -PI, PI)) if me.target else -1.0, other.hp, str(other.get_meta("last_hit_by", "-")), me.skill, str(me._aim_error)])
				words.append("%d state %d target %s vis %s facing %.0f deg clear %s spawned %.0f s ago hiding %s" % [pair[k], me.state, str(me.target.peer_id) if me.target else "-", me._visible,
					rad_to_deg(fwd.angle_to(to)), clear_line, (Time.get_ticks_msec() - other.spawned_at) / 1000.0, me._hiding])
			print("PAIR %.0f m: %s" % [bot_near, " || ".join(words)])
		if not fights.is_empty():
			print("FIGHT " + " | ".join(fights))
		var hp := []
		for a: int in r.players:
			hp.append(int(r.players[a].hp))
		# How the bots get about: speed, ways left, distance to where they are going, energy.
		var moves := []
		for a: int in r._bots:
			var br: BotBrain = r._bots[a]
			if moves.size() < 6 and br.body.alive:
				var v := Vector2(br.body.velocity.x, br.body.velocity.z).length()
				moves.append("%d st %d v %.1f route %d to %.0f m stam %s wait %.1f stuck %s" % [a, br.state, v, br._route.size(),
					br.body.global_position.distance_to(br.last_known), str(br.body.get("stamina")), br._wait, "%.1f" % br._stuck])
		print("MOVE " + " | ".join(moves))
		# Hardpoint: where it is, and each side's nearest living member to it.
		var hpo: Variant = r.get("hardpoint")
		if hpo != null:
			var hp_at: Vector2 = hpo.position()
			var near := [INF, INF]
			for a: int in r.players:
				var pl: NetPlayer = r.players[a]
				var tm := tdm.team_of(a)
				if pl.alive and tm >= 0 and tm < 2:
					near[tm] = minf(near[tm], Vector2(pl.global_position.x, pl.global_position.z).distance_to(hp_at))
			print("HARDPOINT at %s, nearest of each side %.0f m / %.0f m" % [str(hp_at), near[0], near[1]])
		print("HITS %.0f s: %d hits, %.0f taken, %.0f healed" % [t, _hits, _taken, _healed])
		print("TEAM %.0f s: phase %d, scores %s, nearest enemies %.0f m, bots %.0f m, states %s, hp %s" % [t, tdm.phase, str(tdm.scores), nearest, bot_near, str(states), str(hp)])
	print("TEAM DONE %s %s" % [r.map_name, str(r.tdm.scores)])
	get_tree().quit()
