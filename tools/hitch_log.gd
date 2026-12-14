extends Node
## Logs long frames in a hosted match, to find hitches:
##   godot --path . --disable-vsync -- --wow-host --wow-map=cairo --wow-hitch=40
## prints every frame over 40 ms for the given number of seconds (default 40) with the process and
## physics times and the node and draw-call counts, the frame rate every 10 s, and at the end how evenly the townspeople's models moved from frame to frame
## (a walking body should cover about the same distance each frame: frames where it stood still
## or jumped double are judder), then quits.

var _t := 0.0
var _for := 40.0
var _r: Node = null
## Body -> [position last frame, distance moved the frame before, and the frame before that];
## per group: walking frames, frames where a walking body stood still for one frame (moved before
## and after), and frames where it moved more than 1.6 times as far as the frame before.
var _last := {}
## Body -> [where it was at its last step, that step's length] (bodies' own steps, per tick).
var _steps := {}
var _groups := {}
var _frames := 0
var _window_frames := 0
var _window_start := 0.0
## Drawing time of the main viewport as the renderer measures it (CPU side and GPU side), summed.
var _draw_cpu := 0.0
var _draw_gpu := 0.0
var _started := 0.0


var _motion_dt := 0.0
## --wow-hitch-room: [inside the doorway, the way in].
var _room_view: Array = []
## --wow-hitch-palm: [the palm, where to stand].
var _palm_view: Array = []
## --wow-hitch-wallback: [spot by the wall, the wall's outward normal].
var _wall_spot: Array = []
## --wow-hitch-steps: where the host stands, and the loudest the SFX bus got [enemy, own].
var _steps_home := Vector3.INF
var _steps_peak := [-200.0, -200.0]
## --wow-hitch-shelter: the house the staged townspeople stand before.
var _stage_shelter: Array = []


func _ready() -> void:
	FrameCost.on = true
	var s := String(GameState.cli.get("hitch", "1"))
	_for = float(s) if s.is_valid_float() and float(s) > 1.0 else 40.0
	# What came into the scene in the frame before a long one (its drawing is what took long).
	get_tree().node_added.connect(func(n: Node) -> void: _added_now.append(n))


## At each (re)spawn of the player: how far the nearest living other player or bot is.
func _spawn_report() -> void:
	var me: Node3D = _r.get("local_player") if _r and is_instance_valid(_r) else null
	if me == null:
		return
	var alive := bool(me.get("alive"))
	if alive and not _was_alive:
		var nearest := INF
		for id in _r.players:
			var o: Node3D = _r.players[id]
			if o != me and bool(o.get("alive")):
				nearest = minf(nearest, o.global_position.distance_to(me.global_position))
		print("HITCH spawn t=%.2f: nearest enemy %.1f m" % [_t, nearest])
	_was_alive = alive


## Nodes added this frame and the frame before.
var _added_now: Array[Node] = []
var _added_before: Array[Node] = []


## The nodes added, as "name (class)" with counts, the most common first, at most `limit`.
func _added_summary(nodes: Array[Node], limit: int) -> String:
	var counts := {}
	for n in nodes:
		if not is_instance_valid(n):
			continue
		var key := "%s (%s)" % [String(n.name).rstrip("0123456789@"), n.get_class()]
		counts[key] = int(counts.get(key, 0)) + 1
	var keys := counts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return counts[a] > counts[b])
	var parts: PackedStringArray = []
	for k: String in keys.slice(0, limit):
		parts.append("%s x%d" % [k, counts[k]])
	return ", ".join(parts) if not parts.is_empty() else "nothing new"


## The player's alive state last frame, to report how far the nearest enemy is at each spawn.
var _was_alive := false


## Wall clock at the last frame (µs): the engine's frame delta is capped (150 ms here), so a
## freeze of a second showed as 150 ms; WOW_HITCH_WALL=<ms> prints each frame over it by the clock.
var _wall_last := 0


func _process(dt: float) -> void:
	var wall_now := Time.get_ticks_usec()
	var wall_ms := (wall_now - _wall_last) / 1000.0 if _wall_last > 0 else 0.0
	_wall_last = wall_now
	if OS.get_environment("WOW_HITCH_WALL") != "" and _r != null and wall_ms > float(OS.get_environment("WOW_HITCH_WALL")):
		print("HITCH wall t=%.2f %.0f ms  new the frame before: %s" % [_t, wall_ms, _added_summary(_added_now, 8)])
	_added_before = _added_now
	_added_now = []
	_spawn_report()
	if _r == null:
		var cur := get_tree().current_scene
		if cur and cur.has_method("ping_ms") and cur.is_node_ready():
			_r = cur
			print("HITCH start")
			# --wow-hitch-walk: the host's player walks on, turning slowly (for the own camera's
			# evenness, reported as "own camera"); --wow-hitch-fps=N caps the frame rate there (a
			# phone's 40-50 against the 60 steps a second).
			if GameState.cli.has("hitch-walk"):
				var t0 := Time.get_ticks_msec()
				_r.set("input_source", func() -> NetInput:
					var f := NetInput.new()
					f.move = Vector2(0, -1)
					f.yaw = (Time.get_ticks_msec() - t0) / 1000.0 * 0.4
					return f)
			if GameState.cli.has("hitch-fps"):
				Engine.max_fps = int(GameState.cli["hitch-fps"])
			# --wow-gfx=N: measure that graphics tier (0 low .. 3 ultra); the saved settings stay.
			if GameState.cli.has("gfx"):
				Settings.graphics = clampi(int(GameState.cli["gfx"]), 0, 3)
				if GameState.cli.has("scale"):
					Settings.render_scale = float(GameState.cli["scale"])
				Settings.changed.emit()
			RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
			_started = Time.get_ticks_msec() / 1000.0
		return
	_t += dt
	_frames += 1
	_draw_cpu += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
	_draw_gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	_window_frames += 1
	# --wow-hitch-die=<s>: the host's own player falls at that time (to look at what follows).
	if GameState.cli.has("hitch-die") and _t >= float(GameState.cli["hitch-die"]) and _t - dt < float(GameState.cli["hitch-die"]):
		var me: Node = _r.get("local_player")
		if me and _r.has_method("_damage"):
			_r.call("_damage", -1, null, me, 999.0, false)
	# --wow-hitch-out=<s>: from that time the host's player stands just outside the operation's
	# circle (to look at the warning).
	if GameState.cli.has("hitch-out") and _t >= float(GameState.cli["hitch-out"]):
		var me2: Node3D = _r.get("local_player")
		var z: ShrinkingZone = _r.get("zone")
		if me2 and z:
			var dir := (Vector2(me2.global_position.x, me2.global_position.z) - z.centre).normalized()
			var at: Vector2 = z.centre + (dir if dir != Vector2.ZERO else Vector2.RIGHT) * (z.radius + 6.0)
			me2.global_position = Vector3(at.x, me2.global_position.y, at.y)
	# --wow-hitch-kill=<s>: at that time the host's player is credited with a kill (head) of the
	# nearest enemy, then two more over the next seconds (to look at the score popups and streaks).
	if GameState.cli.has("hitch-kill"):
		var at_s := float(GameState.cli["hitch-kill"])
		for k in 3:
			var when := at_s + k * 1.5
			if _t >= when and _t - dt < when:
				var me3: Node = _r.get("local_player")
				var tdm3: TdmMatch = _r.get("tdm")
				if me3 and tdm3:
					for id in _r.get("players"):
						var o: Node = _r.players[id]
						if o != me3 and o.alive and tdm3.enemies(1, id):
							# A headshot with the rifle, then the pistol, then a grenade (for the kill feed).
							_r.call("_damage", 1, me3, o, 999.0, k == 0, ["rifle", "pistol", "grenade"][k])
							_r.call("_notify_hit", 1, true, true)
							break
	# --wow-hitch-board=<s>: from that time the scoreboard is held open (Tab).
	if GameState.cli.has("hitch-board") and _t >= float(GameState.cli["hitch-board"]) and not Input.is_action_pressed("scoreboard"):
		Input.action_press("scoreboard")
	# --wow-hitch-end=<s>: at that time the match ends (results screen); an enemy bot is first given
	# 600 points so the results show both the best player and the host's place.
	if GameState.cli.has("hitch-end"):
		var et := float(GameState.cli["hitch-end"])
		var tdm5: TdmMatch = _r.get("tdm")
		if _t >= et and _t - dt < et and tdm5:
			for id in tdm5.stats:
				if tdm5.enemies(1, id):
					tdm5.add_score(id, 600)
					break
			tdm5._finish()
	# --wow-hitch-at-hp=<s>: from that time the host's player stands 14 m from Hardpoint's zone,
	# looking at it (to see it in the world).
	if GameState.cli.has("hitch-at-hp") and _t >= float(GameState.cli["hitch-at-hp"]):
		var hpz: Hardpoint = _r.get("hardpoint")
		var me6: Node3D = _r.get("local_player")
		if hpz and me6:
			var c := hpz.position()
			me6.global_position = Vector3(c.x + 14.0, me6.global_position.y, c.y)
			_r.set("_look_yaw", PI * 0.5)
			_r.set("_look_pitch", -0.12)
	# --wow-hitch-killcam=<s>: staged for a look at the killcam: from 2 s before, the nearest enemy
	# bot stands 8 m in front of the host's player facing it, fires three shots at it over the
	# last second (shown as any remote shot) and at <s> kills it.
	if GameState.cli.has("hitch-killcam"):
		var kt := float(GameState.cli["hitch-killcam"])
		var me7: NetPlayer = _r.get("local_player")
		var tdm7: TdmMatch = _r.get("tdm")
		if me7 and tdm7 and _t >= kt - 2.0 and _t - dt < kt + 0.01:
			var foe: NetPlayer = null
			for id in _r.get("players"):
				if tdm7.enemies(1, id) and (foe == null or _r.players[id].global_position.distance_to(me7.global_position) < foe.global_position.distance_to(me7.global_position)):
					foe = _r.players[id]
			if foe:
				var ahead := Basis(Vector3.UP, me7.yaw) * Vector3.FORWARD
				foe.global_position = me7.global_position + ahead * 8.0
				var to_me := me7.eye_position() - foe.eye_position()
				foe.yaw = atan2(-to_me.x, -to_me.z)
				foe.pitch = atan2(to_me.y, Vector2(to_me.x, to_me.z).length())
				foe.velocity = Vector3.ZERO
				for k in 3:
					var when := kt - 0.9 + k * 0.4
					if _t >= when and _t - dt < when:
						var from := foe.eye_position()
						_r.call("_show_remote_shot", foe.peer_id, from, me7.eye_position() + Vector3(randf_range(-0.2, 0.2), -0.3, 0), 0, Vector3.UP, 0, true)
				if _t >= kt and _t - dt < kt:
					_r.call("_damage", foe.peer_id, foe, me7, 999.0, false)
	# --wow-hitch-final=<s>: staged for a look at the final killcam: from 2 s before (bots quiet), an enemy bot
	# stands 8 m from a bot of the host's team facing it; at <s> the enemy team is put one kill
	# from winning and that bot kills ours, which ends the match.
	if GameState.cli.has("hitch-final"):
		var ft := float(GameState.cli["hitch-final"])
		var tdm8: TdmMatch = _r.get("tdm")
		if tdm8 and _t >= ft - 2.0 and _t - dt < ft + 0.01:
			var foe8: NetPlayer = null
			var mate8: NetPlayer = null
			for id in _r.get("players"):
				if id < 0 and tdm8.enemies(1, id) and foe8 == null:
					foe8 = _r.players[id]
				elif id < 0 and not tdm8.enemies(1, id) and mate8 == null:
					mate8 = _r.players[id]
			# (Quiet bots meanwhile, or the two may settle it among themselves first.)
			_r.set("bots_passive", true)
			if foe8 and mate8 and mate8.alive:
				foe8.global_position = mate8.global_position + Basis(Vector3.UP, mate8.yaw) * Vector3.FORWARD * 8.0
				var to8 := mate8.eye_position() - foe8.eye_position()
				foe8.yaw = atan2(-to8.x, -to8.z)
				foe8.pitch = atan2(to8.y, Vector2(to8.x, to8.z).length())
				foe8.velocity = Vector3.ZERO
				if _t >= ft and _t - dt < ft:
					tdm8.scores[tdm8.team_of(foe8.peer_id)] = tdm8.limit() - 1
					_r.call("_damage", foe8.peer_id, foe8, mate8, 999.0, false)
	# --wow-hitch-roof=<s>: from that time the host's player stands at the foot of a flight to a
	# roof, looking up it; --wow-hitch-onroof=<s>: on that roof, looking out over the district.
	for key: String in ["hitch-roof", "hitch-onroof"]:
		if GameState.cli.has(key) and _t >= float(GameState.cli[key]):
			var city9: Node = _r.get("map")
			var me9: NetPlayer = _r.get("local_player")
			if city9 and me9 and city9.get("roof_stairs") != null and not (city9.roof_stairs as Array).is_empty():
				var rs: Dictionary = city9.roof_stairs[int(GameState.cli.get("hitch-roof-pick", 0)) % (city9.roof_stairs as Array).size()]
				var d9: Vector2 = rs["dir"]
				var at9: Vector2 = (rs["start"] as Vector2) + (rs["in"] as Vector2) * 0.5
				if key == "hitch-roof":
					me9.global_position = Vector3(at9.x - d9.x * 0.3, float(rs["base"]) + 0.05, at9.y - d9.y * 0.3)
					_r.set("_look_pitch", 0.35)
				else:
					var top9 := at9 + d9 * (float(rs["run"]) + 0.8)
					me9.global_position = Vector3(top9.x, float(rs["top"]) + 0.05, top9.y)
					_r.set("_look_pitch", -0.08)
				me9.velocity = Vector3.ZERO
				_r.set("_look_yaw", atan2(-d9.x, -d9.y))
	# --wow-hitch-helmet=<s>: from that time the host's player stands 1.6 m from the nearest helmet
	# lying in an operation, looking down at it; at <s>+3 it puts on a helmet and a vest.
	if GameState.cli.has("hitch-helmet") and _t >= float(GameState.cli["hitch-helmet"]):
		var me10: NetPlayer = _r.get("local_player")
		var pk10: Dictionary = _r.get("_pickups")
		if me10 and pk10 and _t < float(GameState.cli["hitch-helmet"]) + 3.0:
			var best10 := Vector3.INF
			for pid in pk10:
				if int(pk10[pid]["kind"]) == int(_r.get("KIND_HELMET")):
					var at10: Vector3 = pk10[pid]["pos"]
					if best10 == Vector3.INF or at10.distance_to(me10.global_position) < best10.distance_to(me10.global_position):
						best10 = at10
			if best10 != Vector3.INF:
				me10.global_position = best10 + Vector3(1.6, 0.05, 0)
				me10.velocity = Vector3.ZERO
				_r.set("_look_yaw", PI * 0.5)
				_r.set("_look_pitch", -0.75)
		elif me10 and me10.helmet == 0.0:
			me10.helmet = 100.0
			me10.armor = 100.0
	# --wow-hitch-red=<s>: at that time a red zone starts in an operation and the host's player is
	# put at its edge.
	if GameState.cli.has("hitch-red"):
		var rt := float(GameState.cli["hitch-red"])
		if _t >= rt and _t - dt < rt and _r.get("zone"):
			_r.call("start_red_zone")
			var rz: Array = _r.get("red_zone")
			var me11: NetPlayer = _r.get("local_player")
			if me11 and not rz.is_empty():
				var rc: Vector2 = rz[0]
				me11.global_position = Vector3(rc.x + float(rz[1]) + 5.0, me11.global_position.y + 0.5, rc.y)
	# --wow-hitch-map=<s>: at that time the whole map opens (as the map button does).
	if GameState.cli.has("hitch-map"):
		var mt2 := float(GameState.cli["hitch-map"])
		if _t >= mt2 and _t - dt < mt2:
			var hud2: Node = _r.get("_hud")
			if hud2:
				hud2.call("toggle_map")
	# --wow-hitch-tpp=<s>: at that time the host's player goes to third person.
	if GameState.cli.has("hitch-tpp"):
		var tt := float(GameState.cli["hitch-tpp"])
		if _t >= tt and _t - dt < tt and _r.get("local_player"):
			_r.local_player.set_third_person(true)
	# --wow-hitch-shelter=<s>: staged for a look at townspeople taking shelter: at <s> six of them
	# stand about in the street before the open house nearest the host's player, who looks at its
	# doorway from 10 m; at <s>+9 a shot behind the player sends them in.
	if GameState.cli.has("hitch-shelter"):
		var st := float(GameState.cli["hitch-shelter"])
		var folk12: Townsfolk = _r.get("townsfolk")
		var me12: NetPlayer = _r.get("local_player")
		if folk12 and me12 and not folk12.shelters.is_empty():
			# The nearest whose doorway opens onto 12 m of open street (a lane is too narrow to see
			# it), picked once.
			var map12: Node = _r.get("map")
			var best12 := INF
			for cand: Array in (folk12.shelters if _stage_shelter.is_empty() else []):
				var d0: Vector3 = cand[1][-2]
				var o0: Vector3 = (d0 - (cand[1][-1] as Vector3)).normalized()
				var s0 := Vector3(-o0.z, 0.0, o0.x)
				var open0 := true
				for k in 13:
					for off in [-2.5, 0.0, 2.5]:
						var q: Vector3 = d0 + o0 * float(k) + s0 * off
						if map12.inside_depth(Vector2(q.x, q.z)) > 0.0:
							open0 = false
				var dd0 := d0.distance_to(me12.global_position)
				if open0 and dd0 < best12:
					best12 = dd0
					_stage_shelter = cand
			var sh12: Array = _stage_shelter if not _stage_shelter.is_empty() else folk12.shelters[0]
			var door12: Vector3 = sh12[1][-2]
			var out12: Vector3 = (door12 - (sh12[1][-1] as Vector3)).normalized()
			var side12 := Vector3(-out12.z, 0.0, out12.x)
			if _t >= st and _t - dt < st:
				for i in 6:
					var p12: Dictionary = folk12._people[i]
					p12["pos"] = door12 + out12 * (2.0 + i * 1.2) + side12 * (2.2 if i % 2 == 0 else -2.2)
					p12["pos"].y = 0.0
					p12["vel"] = Vector3.ZERO
					p12["route"] = []
					p12["goal"] = {}
					p12["partner"] = -1
					p12["doing"] = "wait"
					p12["timer"] = 30.0
					p12["face"] = randf() * TAU
			if _t >= st and _t < st + 9.0:
				var at12 := door12 + out12 * 10.0
				me12.global_position = Vector3(at12.x, me12.global_position.y, at12.z)
				me12.velocity = Vector3.ZERO
				_r.set("_look_yaw", atan2(out12.x, out12.z))
				_r.set("_look_pitch", -0.12)
			var shot_t := st + 9.0
			if _t >= shot_t and _t - dt < shot_t:
				folk12.hear_shot(door12 + out12 * 16.0)
			for after in [2.0, 4.0, 8.0]:
				if _t >= shot_t + after and _t - dt < shot_t + after:
					var inside12 := 0
					for i in 6:
						var q12: Dictionary = folk12._people[i]
						inside12 += 1 if q12["shelter"] >= 0 and q12["doing"] == "wait" and map12.inside_depth(Vector2(q12["pos"].x, q12["pos"].z)) > 0.3 else 0
					print("HITCH shelter: %.0f s after the shot %d of the 6 are inside a house" % [after, inside12])
	# --wow-hitch-lowammo=<s>: at that time the host's weapon is left with 5 rounds (to look at
	# the low-ammo colours and word).
	if GameState.cli.has("hitch-lowammo"):
		var la := float(GameState.cli["hitch-lowammo"])
		var me13: NetPlayer = _r.get("local_player")
		if _t >= la and _t - dt < la and me13 and me13.weapon:
			me13.weapon.ammo = 5
	# --wow-hitch-steps=<s>: measures how loud footsteps are. From <s> the bots are quiet and
	# parked far off, but one enemy, which sprints to and fro 10 m in front of the standing host
	# for 4 s; then the host sprints alone for 4 s. Prints the loudest the SFX bus got in each.
	if GameState.cli.has("hitch-steps"):
		var t0 := float(GameState.cli["hitch-steps"])
		var me14: NetPlayer = _r.get("local_player")
		if me14 and _t >= t0 and _t < t0 + 9.0:
			_r.set("bots_passive", true)
			var tdm14: TdmMatch = _r.get("tdm")
			var foe14: NetPlayer = null
			for id in _r.get("players"):
				var o14: NetPlayer = _r.players[id]
				if o14 != me14 and foe14 == null and (tdm14 == null or tdm14.enemies(me14.peer_id, id)):
					foe14 = o14
				elif o14 != me14:
					o14.global_position = Vector3(80 + id % 5, o14.global_position.y, 80)
					o14.velocity = Vector3.ZERO
			if _steps_home == Vector3.INF:
				_steps_home = me14.global_position
			var phase := 0 if _t < t0 + 4.5 else 1
			var swing := sin((_t - t0) * 0.9) * 8.0
			var speed := 6.4 * cos((_t - t0) * 0.9) * 0.9
			if phase == 0:
				me14.global_position = _steps_home
				me14.velocity = Vector3.ZERO
				me14.sprinting = false
				if foe14:
					foe14.global_position = _steps_home + Vector3(swing, 0, -10)
					foe14.velocity = Vector3(speed, 0, 0)
					foe14.sprinting = true
			else:
				me14.global_position = _steps_home + Vector3(swing, 0, 0)
				me14.velocity = Vector3(speed, 0, 0)
				me14.sprinting = true
				if foe14:
					foe14.global_position = Vector3(90, foe14.global_position.y, 90)
					foe14.velocity = Vector3.ZERO
			var bus := AudioServer.get_bus_index(AudioSetup.SFX)
			var peak := maxf(AudioServer.get_bus_peak_volume_left_db(bus, 0), AudioServer.get_bus_peak_volume_right_db(bus, 0))
			if _t > t0 + 0.5 + phase * 4.5:
				_steps_peak[phase] = maxf(_steps_peak[phase], peak)
		if _t >= t0 + 9.0 and _t - dt < t0 + 9.0:
			print("HITCH steps: loudest on the SFX bus, an enemy sprinting 10 m off: %.1f dB; the player's own sprint: %.1f dB" % [_steps_peak[0], _steps_peak[1]])
	# --wow-hitch-wallback=<s>: from that time the host's player stands with its back to the wall
	# of the open house nearest it (beside the doorway, as close as its body lets it), facing out
	# (to look at the third-person camera by a wall). --wow-hitch-wallback-lean=1 leans too.
	if GameState.cli.has("hitch-wallback") and _t >= float(GameState.cli["hitch-wallback"]):
		var me15: NetPlayer = _r.get("local_player")
		var map15: Node = _r.get("map")
		if me15 and map15 and map15.has_method("shelters"):
			if _wall_spot.is_empty():
				var best15 := INF
				for sh: Array in map15.shelters():
					var o: Vector3 = sh[1][-2]
					var inn: Vector3 = sh[1][-1]
					var d15 := o.distance_to(me15.global_position)
					if d15 < best15:
						best15 = d15
						var n15 := (o - inn).normalized()
						var mid15 := o - n15 * 1.5
						var along15 := Vector3(-n15.z, 0, n15.x)
						_wall_spot = [mid15 + along15 * 1.5 + n15 * (NetPlayer.RADIUS + 0.02), n15]
			var at15: Vector3 = _wall_spot[0]
			var n16: Vector3 = _wall_spot[1]
			me15.global_position = Vector3(at15.x, me15.global_position.y, at15.z)
			_r.set("_look_yaw", atan2(-n16.x, -n16.z))
			_r.set("_look_pitch", -0.1)
	# --wow-hitch-at=x,z,yaw: the host's player stands there (yaw in degrees), seen in third person
	# (to look at the third-person camera by a given wall; tools/tpp_wall_check.gd prints such spots).
	if GameState.cli.has("hitch-at") and _t >= 1.0:
		var me17: NetPlayer = _r.get("local_player")
		var at17 := String(GameState.cli["hitch-at"]).split(",")
		if me17 and at17.size() >= 3:
			me17.global_position = Vector3(float(at17[0]), me17.global_position.y, float(at17[1]))
			me17.velocity = Vector3.ZERO
			if not me17.third_person:
				me17.set_third_person(true)
			_r.set("_look_yaw", deg_to_rad(float(at17[2])))
			_r.set("_look_pitch", -0.05)
	# --wow-hitch-palm=<s>: from that time the host's player stands 7 m from the palm nearest it
	# (on its street side), looking at its crown, with grass about (to look at the plants).
	if GameState.cli.has("hitch-palm") and _t >= float(GameState.cli["hitch-palm"]):
		var me16: NetPlayer = _r.get("local_player")
		var map16: Node = _r.get("map")
		if me16 and map16 and map16.get("palm_spots") != null and not (map16.palm_spots as PackedVector2Array).is_empty():
			if _palm_view.is_empty():
				var here := Vector2(me16.global_position.x, me16.global_position.z)
				var best16 := INF
				for ps: Vector2 in map16.palm_spots:
					if ps.distance_to(here) < best16:
						best16 = ps.distance_to(here)
						_palm_view = [ps]
				var ps2: Vector2 = _palm_view[0]
				for k in 16:
					var dir16 := Vector2.from_angle(k * TAU / 16.0)
					var at16 := ps2 + dir16 * 7.0
					if map16.inside_depth(at16) == 0.0 and map16.inside_depth(ps2 + dir16 * 3.5) == 0.0:
						_palm_view.append(at16)
						break
			if _palm_view.size() == 2:
				var p0: Vector2 = _palm_view[0]
				var p1: Vector2 = _palm_view[1]
				me16.global_position = Vector3(p1.x, me16.global_position.y, p1.y)
				me16.velocity = Vector3.ZERO
				var to16 := p0 - p1
				_r.set("_look_yaw", atan2(-to16.x, -to16.y))
				_r.set("_look_pitch", 0.32)
	# --wow-hitch-room=<s>: from that time the host's player stands just inside the doorway of the
	# open house nearest it (of those with furniture), looking into the room.
	if GameState.cli.has("hitch-room") and _t >= float(GameState.cli["hitch-room"]):
		var me17: NetPlayer = _r.get("local_player")
		var map17: Node = _r.get("map")
		if me17 and map17 and map17.has_method("shelters"):
			if _room_view.is_empty():
				var best17 := INF
				for sh: Array in map17.shelters():
					var inn: Vector3 = sh[1][-1]
					var d17 := inn.distance_to(me17.global_position)
					var room_size := (sh[0] as Vector3).distance_to(inn)
					if d17 < best17 and room_size > 1.0:
						best17 = d17
						_room_view = [inn, (inn - (sh[1][-2] as Vector3)).normalized()]
			var at17: Vector3 = _room_view[0]
			var dir17: Vector3 = _room_view[1]
			me17.global_position = Vector3(at17.x, 0.1, at17.z) - dir17 * 0.3
			me17.velocity = Vector3.ZERO
			# Turned a little to one side (--wow-hitch-room-turn=<degrees>, 35 by default), to see a
			# side wall as well as the far one.
			_r.set("_look_yaw", atan2(-dir17.x, -dir17.z) + deg_to_rad(float(GameState.cli.get("hitch-room-turn", 35.0))))
			_r.set("_look_pitch", -0.32)
	# --wow-hitch-noshadows=<s>: at that time real-time shadows go off (the setting, not saved).
	if GameState.cli.has("hitch-noshadows"):
		var ns := float(GameState.cli["hitch-noshadows"])
		if _t >= ns and _t - dt < ns:
			Settings.shadows = false
			Settings.changed.emit()
	# --wow-hitch-mates=<s>: at that time one of the host's teammates is left at 20 hp and another
	# is killed by the circle (to look at the squad list).
	if GameState.cli.has("hitch-mates"):
		var mt3 := float(GameState.cli["hitch-mates"])
		var tdm6: TdmMatch = _r.get("tdm")
		if _t >= mt3 and _t - dt < mt3 and tdm6:
			var k6 := 0
			for id in tdm6.teams.keys():
				if id != 1 and tdm6.teams[id] == tdm6.team_of(1):
					var o6: NetPlayer = _r.players.get(id)
					if o6 == null:
						continue
					if k6 == 0:
						o6.hp = 20.0
					elif k6 == 1:
						_r.call("_damage", _r.ZONE_KILLER, null, o6, 999.0, false)
					k6 += 1
	# --wow-hitch-fps=<n>: the whole run held at n frames a second (not saved), as a phone's rate,
	# for the motion measures (frames and 60 Hz ticks out of step).
	if GameState.cli.has("hitch-fps") and Engine.max_fps != int(GameState.cli["hitch-fps"]):
		Settings.auto_graphics = false
		Engine.max_fps = int(GameState.cli["hitch-fps"])
	# --wow-hitch-slow=<s>: from that time the game is held at 20 fps with automatic graphics
	# lowering off (neither saved), as a slow phone on a tier chosen by hand (to see the hint).
	if GameState.cli.has("hitch-slow"):
		var sl := float(GameState.cli["hitch-slow"])
		if _t >= sl and _t - dt < sl:
			Settings.auto_graphics = false
			Engine.max_fps = 20
		# A picture 1 s after the hint comes (AutoQuality: SETTLE, then HINT_FOR slow seconds).
		var shot_at := sl + AutoQuality.SETTLE + AutoQuality.HINT_FOR + 1.0
		if _t >= shot_at and _t - dt < shot_at and GameState.cli.has("hitch-shots"):
			get_viewport().get_texture().get_image().save_png(String(GameState.cli["hitch-shots"]).path_join("slow_hint.png"))
	# --wow-hitch-mortar=<s>: at that time the host's player calls a mortar barrage (to look at the
	# warning and the marks).
	if GameState.cli.has("hitch-mortar"):
		var mt := float(GameState.cli["hitch-mortar"])
		if _t >= mt and _t - dt < mt and _r.get("tdm"):
			_r.call("_call_mortar", 1)
	# --wow-hitch-mortar-in=<s>: the same, called by an enemy bot (shells on the host's side).
	if GameState.cli.has("hitch-mortar-in"):
		var mi := float(GameState.cli["hitch-mortar-in"])
		var tdm4: TdmMatch = _r.get("tdm")
		if _t >= mi and _t - dt < mi and tdm4:
			for id in _r.get("players"):
				if tdm4.enemies(1, id):
					_r.call("_call_mortar", id)
					break
	# --wow-hitch-shots=<dir>: a screenshot at each 10 s mark too (they stall a frame: not for
	# timing runs).
	if GameState.cli.has("hitch-shots") and int(_t / 10.0) != int((_t - dt) / 10.0):
		var dir := String(GameState.cli["hitch-shots"])
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png(dir.path_join("t%02d.png" % int(_t)))
	if _t - _window_start >= 10.0:
		print("HITCH window %.0f-%.0f s: %.1f fps" % [_window_start, _t, _window_frames / (_t - _window_start)])
		print("HITCH scripts, ms a frame: %s" % FrameCost.report(_window_frames))
		_window_start = _t
		_window_frames = 0
	if dt > 0.04:
		print("HITCH t=%.2f %.0f ms  process %.0f ms  physics %.0f ms  navigation %.0f ms  nodes %d  draw calls %d" % [_t, dt * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		var me: Node = _r.get("local_player") if _r else null
		var lit := 0
		for l: Node in get_tree().root.find_children("*", "Light3D", true, false):
			if (l as Light3D).is_visible_in_tree() and not l is DirectionalLight3D:
				lit += 1
		var covered := _r != null and _r.get("_loading") != null
		print("HITCH   player %s%s; %d point/spot lights on; new the frame before: %s" % ["alive" if me and me.get("alive") else "down/none", ", under the loading screen" if covered else "", lit, _added_summary(_added_before, 6)])
	# Motion is sampled just before the frame is drawn, after every node's _process: read in the
	# middle of them, a body already stepped by physics but not yet given its drawing offset for
	# this frame looked like a double step (35% "longer steps" that were never on screen).
	_motion_dt = dt
	if not RenderingServer.frame_pre_draw.is_connected(_sample_motion):
		RenderingServer.frame_pre_draw.connect(_sample_motion)
	if _t > _for:
		if _r.get("server_tick_usec") != null:
			print("HITCH server ticks %.0f ms per second" % (float(_r.get("server_tick_usec")) / 1000.0 / maxf(Time.get_ticks_msec() / 1000.0 - _started, 0.001)))
		print("HITCH per frame: %.1f ms in all; drawing %.1f ms on the CPU, %.1f ms on the GPU" % [_t / _frames * 1000.0, _draw_cpu / _frames, _draw_gpu / _frames])
		print("HITCH overall %.1f fps (keep the window in front: a hidden window is not drawn, and gives meaningless rates; --always-on-top)" % (_frames / _t))
		_report_motion()
		print("HITCH done")
		get_tree().quit()


## Distances are per second of frame time, so uneven frame times are not counted as judder.
func _sample_motion() -> void:
	if _r == null or not is_instance_valid(_r):
		return
	var folk: Node = _r.get("townsfolk")
	if folk:
		_measure("townspeople", folk.get("_models"), _motion_dt)
	var others: Array = []
	for id in _r.get("players"):
		var pl: Node3D = _r.players[id]
		if pl != _r.get("local_player") and pl.get("_soldier") is Node3D:
			others.append(pl.get("_soldier"))
	_measure("players and bots", others, _motion_dt)
	var me: Node3D = _r.get("local_player")
	if GameState.cli.has("hitch-walk") and me and me.get("camera") is Camera3D and bool(me.get("alive")) and not bool(me.get("in_plane")):
		_measure("own camera", [me.get("camera")], _motion_dt)


## The same measure on the players' and bots' bodies themselves, tick by tick (not as drawn): what
## of the drawn unevenness is in the movement itself (stops, starts, changes of pace).
func _physics_process(dt: float) -> void:
	if _r == null or not is_instance_valid(_r) or _r.get("players") == null:
		return
	var bodies: Array = []
	for id in _r.players:
		var pl: Node3D = _r.players[id]
		if pl != _r.get("local_player"):
			bodies.append(pl)
	_measure("players and bots, bodies per tick", bodies, dt)
	# Bots step every other tick: their steps compared with the step before (still ticks skipped).
	var c: Array = _groups.get("players and bots, body steps", [0, 0, 0])
	_groups["players and bots, body steps"] = c
	for b: Node3D in bodies:
		if not _steps.has(b):
			_steps[b] = [b.global_position, 0.0]
			continue
		var was: Array = _steps[b]
		var d := b.global_position.distance_to(was[0])
		if d > 0.0005 and d < 1.0:
			c[0] += 1
			if float(was[1]) > 0.0005 and d > float(was[1]) * 1.6:
				c[2] += 1
			_steps[b] = [b.global_position, d]
		elif d >= 1.0:
			_steps[b] = [b.global_position, 0.0]


func _measure(group: String, bodies: Array, dt: float) -> void:
	if not _groups.has(group):
		_groups[group] = [0, 0, 0]
	var c: Array = _groups[group]
	for m: Node3D in bodies:
		if not m.is_visible_in_tree():
			continue
		if not _last.has(m):
			_last[m] = [m.global_position, 0.0, 0.0]
			continue
		var before: Array = _last[m]
		var d := m.global_position.distance_to(before[0]) / maxf(dt, 0.001) / 60.0
		var prev: float = before[1]
		var prev2: float = before[2]
		if d > 0.001 and d < 0.3:
			c[0] += 1
			if prev < 0.0002 and prev2 > 0.001:
				c[1] += 1
			elif prev > 0.001 and d > prev * 1.6:
				c[2] += 1
		_last[m] = [m.global_position, d, prev]


func _report_motion() -> void:
	for group: String in _groups:
		var c: Array = _groups[group]
		print("HITCH motion, %s: %d walking frames, one-frame stalls %.1f%%, sudden longer steps %.1f%%" % [group, c[0],
			100.0 * c[1] / maxi(c[0], 1), 100.0 * c[2] / maxi(c[0], 1)])
