extends SceneTree
## Whole matches of a mode played by bots, faster than real time, to see how they end: every 30 s
## the score (or who still stands), each lead change, and how and when each match ended.
##   godot --headless --fixed-fps 60 --path . -s res://tools/mode_probe.gd -- <mode> <map> [matches] [team size]
## (Scripts of the range are used untyped here, as in tests/run_net_tests.gd.)

const RANGE := "res://scenes/range/range.tscn"

var _r: Node
var _t := 0.0
## Falls this match (counted from who is alive: a server has no kill feed of its own).
var _fell := 0
var _was_up := {}
var _costing := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var mode: String = a[0] if a.size() > 0 else "tdm"
	var map: String = a[1] if a.size() > 1 else "riyadh"
	var matches := int(a[2]) if a.size() > 2 else 2
	var size := a[3] if a.size() > 3 else "4"
	var cli: Dictionary = root.get_node("GameState").cli
	cli["match"] = mode
	cli["op-lobby"] = "1"
	if mode == "op":
		cli["squad"] = size
		cli["op-bodies"] = a[4] if a.size() > 4 else "60"
	else:
		cli["team-size"] = size
	cli["server-fps"] = "0"
	if OS.has_environment("MODE_PROBE_CHAPTER"):
		cli["war-chapter"] = OS.get_environment("MODE_PROBE_CHAPTER")
	if OS.has_environment("MODE_PROBE_COST"):
		cli["cost-probe"] = "1"
	_r = load(RANGE).instantiate()
	_r.mode = "server"
	_r.port = 20000 + OS.get_process_id() % 20000
	_r.map_name = map
	_r.match_mode = mode
	_r.ui_enabled = false
	root.add_child(_r)
	current_scene = _r
	while _r.tdm == null:
		await process_frame
	var done := 0
	var phase := -1
	var lead := -1
	var changes := 0
	var next := 30.0
	var last_up := {}
	var last_scores := []
	var last_clock := 0.0
	while done < matches:
		await physics_frame
		var m: Variant = _r.tdm
		if m.phase == 1:
			_t += 1.0 / Engine.physics_ticks_per_second
		if m.phase != phase:
			if m.phase == 1:
				_t = 0.0
				next = 30.0
				lead = -1
				changes = 0
				_fell = 0
				last_up = {}
			elif m.phase == 2:
				done += 1
				if _r.get("war_fight"):
					print("ROOFS %d posts %s" % [_r.war_fight.roofs.size(), str(_r.war_fight.posts)])
				print("END %s %s match %d at %d s: winner %d, scores %s, clock %.0f, lead changes %d, kills %d" % [mode, map, done, roundi(_t), m.winner,
					str(last_scores) if mode != "op" else "-", last_clock, changes, _fell])
			phase = m.phase
		if m.phase != 1:
			continue
		for id: int in _r.players:
			var alive: bool = _r.players[id].alive
			if not alive and bool(_was_up.get(id, false)):
				_fell += 1
			_was_up[id] = alive
		# MODE_PROBE_COST=S: what the server's tick cost over the minute from S seconds in.
		if OS.has_environment("MODE_PROBE_COST"):
			var from := float(OS.get_environment("MODE_PROBE_COST"))
			if _t >= from and not _costing:
				_costing = true
				_r.cost.clear()
			elif _t >= from + 60.0:
				var ticks := maxf(float(_r.cost.get("ticks", 1)), 1.0)
				var line: PackedStringArray = []
				var all := 0.0
				for k: String in _r.cost:
					var ms := float(_r.cost[k]) / ticks / 1000.0
					if k in ["players", "bots", "vehicles, pickups", "match", "match: clock", "match: circle", "respawns, history", "townsfolk", "snapshots"]:
						all += ms
					if ms > 0.02 and k != "ticks":
						line.append("%s %.2f" % [k, ms])
				print("COST %s %s from %.0f s: %.2f ms a tick (%s)" % [mode, map, from, all, ", ".join(line)])
				quit()
				return
		last_scores = Array(m.scores)
		last_clock = m.clock
		if mode == "op":
			var sq := 0
			var up := 0
			for c: int in _r.alive_per_team():
				sq += 1 if c > 0 else 0
				up += c
			for mark in [10, 5, 3, 2]:
				if sq <= mark and not last_up.has(mark):
					last_up[mark] = true
					print("  %4d s: %d squads, %d standing, circle phase %d r %.0f" % [roundi(_t), sq, up, _r.zone.phase if _r.zone else -1, _r.zone.radius if _r.zone else -1.0])
			if _t >= next:
				next += 60.0
				print("  %4d s: %d squads %d up, phase %d %s r %.0f" % [roundi(_t), sq, up, _r.zone.phase if _r.zone else -1, _r.zone.state if _r.zone else -1, _r.zone.radius if _r.zone else -1.0])
			continue
		var now: int = -1 if m.scores[0] == m.scores[1] else (0 if m.scores[0] > m.scores[1] else 1)
		if now >= 0 and now != lead:
			changes += 1 if lead >= 0 else 0
			lead = now
		if _t >= next:
			next += 30.0
			var extra := ""
			if _r.dom:
				extra = " flags " + str(_r.dom.flags.map(func(f: Array) -> int: return int(f[2])))
			if _r.hardpoint:
				extra = " zone %d holder %d" % [_r.hardpoint.index, _r.hardpoint.holder]
			if _r.case_run:
				extra = " case holder %d" % _r.case_run.holder
			print("  %4d s: %s%s" % [roundi(_t), str(m.scores), extra])
			if OS.has_environment("MODE_PROBE_BOTS"):
				_bots()
	quit()


## Every bot: where, what it is doing, how far it got since last time, its nearest enemy.
var _at := {}
func _bots() -> void:
	for id: int in _r._bots:
		var b: Variant = _r._bots[id]
		var p: Variant = b.body
		var near := INF
		for o: int in _r.players:
			if _r.players[o].alive and _r.tdm.enemies(id, o):
				near = minf(near, _r.players[o].global_position.distance_to(p.global_position))
		var at: Vector3 = p.global_position
		print("    %4d t%d st %d hp %3.0f at %s moved %.0f near %.0f route %d to %s wait %.1f replans %d obj %s ammo %d" % [id, _r.tdm.team_of(id), b.state, p.hp, str(Vector3i(at)),
			at.distance_to(_at.get(id, at)), near, b._route.size(), str(Vector3i(b._route[-1])) if not b._route.is_empty() else "-", b._wait, b.replans, str(b.objective) if b.objective != Vector3.INF else "-", p.weapon.ammo])
		_at[id] = at
