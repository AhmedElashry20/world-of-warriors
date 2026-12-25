extends SceneTree
## A mode's telling moments as the player sees them, staged and pictured:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --fixed-fps 20 --resolution 1280x576 --path . -s res://tools/mode_shot.gd -- <mode> <map> <dir> <moment> [...]
## Moments of a team match: minute, overtime, lead, near; of a battle: air (the squad falling with
## you), mates (the squad by you on the ground), last5, last2, early. Pictures <dir>/<mode>_<moment>.png.

const RANGE := "res://scenes/range/range.tscn"
var _r: Node
var _dir := ""
var _mode := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	_mode = a[0]
	_dir = a[2]
	DirAccess.make_dir_recursive_absolute(_dir)
	var gs: Node = root.get_node("GameState")
	var cli: Dictionary = gs.cli
	cli["match"] = _mode
	cli["touch"] = "1"
	cli["no-music"] = "1"
	cli["seed"] = "5"
	cli["no-haboob"] = "1"
	if OS.has_environment("MODE_PROBE_CHAPTER"):
		cli["war-chapter"] = OS.get_environment("MODE_PROBE_CHAPTER")
	if OS.has_environment("SHOT_STORY"):
		cli["story"] = OS.get_environment("SHOT_STORY")
	cli["time"] = OS.get_environment("SHOT_TIME") if OS.has_environment("SHOT_TIME") else "day"
	root.get_node("Settings").graphics = int(OS.get_environment("SHOT_GFX")) if OS.has_environment("SHOT_GFX") else 1
	_r = load(RANGE).instantiate()
	_r.mode = "host"
	_r.port = 20000 + OS.get_process_id() % 20000
	_r.map_name = a[1]
	_r.match_mode = _mode
	root.add_child(_r)
	current_scene = _r
	while _r.local_player == null or (_r.tdm == null and _mode != "ffa") or _r.get("_loading") != null:
		await process_frame
	if _mode == "ffa":
		await _secs(1.5)
		for k in range(3, a.size()):
			RenderingServer.render_loop_enabled = false
			await call("_" + a[k])
		quit()
		return
	if _r.tdm.phase == 0:
		_r.tdm.clock = 0.2 if _mode != "op" else 3.0
	while _r.tdm.phase != 1:
		await process_frame
	await _secs(1.5)
	for k in range(3, a.size()):
		# (Nothing drawn while a moment is being reached: only the seconds before its picture are.)
		RenderingServer.render_loop_enabled = false
		await call("_" + a[k])
	quit()


func _secs(s: float) -> void:
	await create_timer(s).timeout


func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [_mode, name]))
	print("SHOT %s" % name)


func _sides(mine: int, theirs: int) -> void:
	var t: int = _r.tdm.team_of(_r.my_id())
	_r.tdm.scores[t] = mine
	_r.tdm.scores[1 - t] = theirs


func _minute() -> void:
	_sides(21, 22)
	_r.tdm.clock = 60.6
	await _secs(1.7)
	await _shot("minute")


func _overtime() -> void:
	_sides(26, 26)
	_r.tdm.clock = 0.4
	await _secs(1.7)
	await _shot("overtime")


func _lead() -> void:
	_sides(14, 15)
	_r.tdm.clock = 200.0
	await _secs(0.5)
	_sides(16, 15)
	await _secs(0.8)
	await _shot("lead")


func _near() -> void:
	_sides(20, 24)
	_r.tdm.clock = 150.0
	await _secs(0.5)
	_sides(20, 25)
	await _secs(0.8)
	await _shot("near")


## Out of the plane a third of the way over, then a look back at the squad in the air.
func _air() -> void:
	while _r.plane_share() < 0.3:
		await process_frame
	_r.local_player.start_run()
	while not _r.local_player.freefall:
		await process_frame
	await _secs(float(OS.get_environment("SHOT_AFTER")) if OS.has_environment("SHOT_AFTER") else 9.0)
	await _shot("air")


func _mates() -> void:
	while _r.local_player.freefall or _r.local_player.chute or _r.local_player.in_plane:
		if _r.local_player.in_plane and _r.plane_share() > 0.3 and _r.local_player.plane_run <= 0.0:
			_r.local_player.start_run()
		await process_frame
	await _secs(14.0)
	var me: Node3D = _r.local_player
	var mates: Array = []
	for id: int in _r.players:
		if id != _r.my_id() and _r.tdm.team_of(id) == _r.tdm.team_of(_r.my_id()):
			mates.append(roundi(_r.players[id].global_position.distance_to(me.global_position)))
	print("MATES at %s m" % str(mates))
	# Turned to them.
	var mid := Vector3.ZERO
	for id: int in _r.players:
		if id != _r.my_id() and _r.tdm.team_of(id) == _r.tdm.team_of(_r.my_id()):
			mid += _r.players[id].global_position / 3.0
	var to: Vector3 = mid - me.global_position
	_r.set("_yaw", atan2(-to.x, -to.z))
	_r.set("_look_yaw", atan2(-to.x, -to.z))
	await _shot("mates")


func _keep(n: int) -> void:
	var left := {}
	var mine: int = _r.tdm.team_of(_r.my_id())
	left[mine] = true
	for id: int in _r.tdm.teams:
		var t: int = _r.tdm.teams[id]
		if left.size() < n:
			left[t] = true
	for id: int in _r.tdm.teams.keys():
		if not left.has(_r.tdm.teams[id]) and _r.players.has(id):
			for k in 2:
				if _r.players[id].alive:
					_r._damage(_r.ZONE_KILLER, null, _r.players[id], 9999.0, false)


func _down() -> void:
	# (Before the plane reaches the area everyone is kept aboard.)
	while _r.plane_share() < 0.0:
		await process_frame
	if _r.zone:
		_r.zone.hold = false
	for id: int in _r.players:
		var p: Node3D = _r.players[id]
		if p.in_plane or p.freefall or p.chute:
			p.in_plane = false
			p.freefall = false
			p.chute = false
			var pts: Array = _r._team_points(_r.tdm.team_of(id) % 2)
			p.global_position = pts[absi(id) % pts.size()] + Vector3(randf() * 3.0, 0.1, randf() * 3.0)
	_r.bots_oblivious = true
	_r.bots_passive = true


func _last5() -> void:
	await _down()
	await _secs(1.0)
	_keep(5)
	await _secs(1.5)
	await _shot("last5")


func _last2() -> void:
	await _down()
	await _secs(1.0)
	_keep(2)
	await _secs(1.7)
	await _shot("last2")


## At `at`, looking along `yaw`, the bots standing about; `mates` of our side and `foes` of theirs
## a few metres in front.
func _stand(at: Vector3, yaw: float, mates := 1, foes := 2) -> void:
	_r.bots_oblivious = true
	_r.bots_passive = true
	var me: Node3D = _r.local_player
	var mine: int = _r.tdm.team_of(_r.my_id())
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side := ahead.cross(Vector3.UP)
	me.global_position = at - ahead * 9.0
	_r.set("_yaw", yaw)
	_r.set("_look_yaw", yaw)
	var left := [mates, foes]
	for id: int in _r.players:
		var k := 0 if _r.tdm.team_of(id) == mine else 1
		if id == _r.my_id() or left[k] <= 0:
			continue
		left[k] -= 1
		_r.players[id].global_position = at + side * (2.2 * float(left[k]) + 1.4) * (1.0 if k == 0 else -1.0) + ahead * (3.0 * k)


## The clear way to look at `at` from: the longest line in the open.
func _open_yaw(at: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = _r.get_world_3d().direct_space_state
	var best := 0.0
	var far := -1.0
	for k in 24:
		var yaw := TAU * k / 24.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var from := at + Vector3(0, 1.4, 0)
		var len := 0.0
		for s: float in [1.0, -1.0]:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * s * (60.0 if s > 0.0 else 12.0), 1))
			len += from.distance_to(hit["position"]) if not hit.is_empty() else (60.0 if s > 0.0 else 12.0)
		if len > far:
			far = len
			best = yaw
	return best


## Domination, the last stretch called: the middle flag pays double.
func _stretch() -> void:
	var mine: int = _r.tdm.team_of(_r.my_id())
	_r.dom.flags[0][2] = mine
	_r.dom.flags[1][2] = -1
	_r.dom.flags[2][2] = 1 - mine
	_sides(96, 98)
	var at := Vector3(_r.dom.flags[1][0], 0.1, _r.dom.flags[1][1])
	_stand(at, _open_yaw(at))
	await _secs(1.0)
	_sides(97, 100)
	await _secs(1.2)
	await _shot("stretch")


## Hardpoint and Landmark: in the zone, level near the end; the zone about to move (hp).
func _zone() -> void:
	_sides(97, 96)
	if _mode == "hp":
		_r.hardpoint.clock = 24.0
	var p: Vector2 = _r.hardpoint.position()
	var at := Vector3(p.x, 0.1, p.y)
	_stand(at, _open_yaw(at))
	await _secs(1.0)
	_sides(100, 98)
	await _secs(1.2)
	await _shot("zone")


## Kill Confirmed: tags on the ground in the last minute, when they count double.
func _tags() -> void:
	_sides(17, 18)
	var me: Vector3 = _r.local_player.global_position
	var pts: Array = _r._team_points(_r.tdm.team_of(_r.my_id()))
	var at: Vector3 = pts[0] if not pts.is_empty() else me
	_stand(at, _open_yaw(at), 1, 3)
	_r.tdm.clock = 62.0
	await _secs(0.6)
	for id: int in _r.players:
		if _r.tdm.enemies(_r.my_id(), id) and _r.players[id].global_position.distance_to(at) < 12.0:
			_r._damage(_r.my_id(), _r.local_player, _r.players[id], 9999.0, false)
	await _secs(2.4)
	await _shot("tags")


## Case Run, the time up and the case in hand a few steps from home, one behind: the last run.
func _last_run() -> void:
	var mine: int = _r.tdm.team_of(_r.my_id())
	_sides(3, 4)
	var home: Vector2 = _r.case_run.homes[mine]
	var way: Array = _r.map.route_open(Vector3(home.x, 0.1, home.y), Vector3(_r.case_run.start.x, 0.1, _r.case_run.start.y))
	var from := CaseRun.cut_off(Vector3(home.x, 0.1, home.y), way, 24.0 / maxf(CaseRun.walk(Vector3(home.x, 0.1, home.y), way), 25.0))
	var to := Vector3(home.x, 0.1, home.y) - from
	_stand(from, atan2(-to.x, -to.z))
	_r.local_player.global_position = from
	_r.case_run.holder = _r.my_id()
	_r.tdm.clock = 0.5
	await _secs(1.7)
	await _shot("last_run")


## The war's second chapter: a marksman of the Legion on a roof, seen from below.
func _roof() -> void:
	while _r.war_fight == null or _r.war_fight.posts.is_empty() or _r.war_fight.posts.values().has(Vector3.INF):
		await process_frame
	_r.bots_oblivious = true
	_r.bots_passive = true
	# (Where one of the roofs is well seen from, near the landmark or on the way to it.)
	var space: PhysicsDirectSpaceState3D = _r.get_world_3d().direct_space_state
	var best := INF
	var from := Vector3.ZERO
	var at := Vector3.ZERO
	var lm: Vector2 = _r.hardpoint.position()
	for top: Vector3 in _r.war_fight.roofs:
		for t: float in [0.0, 0.15, 0.3, 0.45, 0.6, 0.7]:
			for side: float in [0.0, 4.0, -4.0]:
				var way := Vector2(top.x, top.z) - lm
				var q := lm + way * t + way.orthogonal().normalized() * side
				var p := Vector3(q.x, 0.1, q.y)
				if not _r._clear_way(p + Vector3(0, 30, 0), p + Vector3(0, 0.6, 0)) or not _r._clear_way(p + Vector3(0, 1.0, 0), p + Vector3(0, 1.0, 0) - Vector3(way.x, 0, way.y).normalized() * 4.0):
					continue
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.8, 0), top + Vector3(0, 1.1, 0), 1))
				var far := p.distance_to(top)
				if hit.is_empty() and far < best and far > 12.0:
					best = far
					from = p
					at = top
	var id: int = _r.war_fight.posts.keys()[0]
	_r.war_fight.posts[id] = at
	_r.players[id].global_position = at + Vector3(0, 0.05, 0)
	var to := at - from
	print("ROOF %s from %s" % [str(at), str(from)])
	_stand(from, atan2(-to.x, -to.z), 1, 0)
	_r.local_player.global_position = from
	_r._bots[id]._yaw = atan2(to.x, to.z)
	_r.players[id].yaw = atan2(to.x, to.z)
	var up := atan2(at.y - 0.8, Vector2(to.x, to.z).length()) * 0.8
	for key in ["_pitch", "_look_pitch"]:
		_r.set(key, up)
	await _secs(5.5)
	for key in ["_pitch", "_look_pitch"]:
		_r.set(key, up)
	await _secs(1.2)
	await _shot("roof")


## A story mission taken to step `i`, its briefing read.
func _to_step(i: int) -> void:
	if _r.story.mission.state == StoryMission.State.BRIEFING:
		_r.story.begin()
	await _secs(1.0)
	for id: int in _r.story.enemies.duplicate():
		_r._remove_bot(id)
	_r.story.enemies.clear()
	_r.story.mission._enter(i)
	_r.story._enter_step()


## Turned to the nearest of the mission's enemies, who are brought `far` m off down an open line.
func _face_them(far: float) -> void:
	var me: Node3D = _r.local_player
	var best := 0.0
	var turn := 0.0
	for k in 24:
		var to := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 24.0)
		var hit: Dictionary = _r.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP, me.global_position + Vector3.UP + to * 40.0, 1))
		var open := 40.0 if hit.is_empty() else (hit["position"] as Vector3).distance_to(me.global_position)
		if open > best:
			best = open
			turn = TAU * k / 24.0
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, turn)
	var ids: Array = _r.story._alive_enemies()
	for k in ids.size():
		var p: Node3D = ids[k]
		p.global_position = me.global_position + ahead * (minf(best - 2.0, far) + k * 1.5) + ahead.cross(Vector3.UP) * (k * 2.0 - ids.size())
	_r.set("_yaw", turn)
	_r.set("_look_yaw", turn)
	me.set("yaw", turn)


## A hold's last push.
func _push() -> void:
	_r.bots_passive = true
	var m: StoryMission = _r.story.mission
	var i := 0
	while String(m.steps[i]["kind"]) != "hold":
		i += 1
	await _to_step(i)
	_r.local_player.global_position = _r.story.place(String(m.steps[i]["at"]))
	await _secs(4.0)
	m.held = m.seconds() - StoryMission.LAST_PUSH - 0.3
	await _secs(0.7)
	_face_them(13.0)
	await _secs(0.5)
	await _shot("push")


## The run to the car, with some behind.
func _chase() -> void:
	_r.bots_passive = true
	var m: StoryMission = _r.story.mission
	_r.local_player.global_position = _r.story.checkpoint
	await _to_step(m.steps.size() - 1)
	await _secs(0.7)
	_face_them(13.0)
	await _secs(0.5)
	await _shot("chase")


## The training round: the steel, the last wave, the count at the end.
func _steel() -> void:
	var play = _r.get("drill")
	_r.local_player.global_position = Vector3(0, 0.1, 18)
	_r.set("_yaw", 0.0)
	_r.set("_look_yaw", 0.0)
	if play:
		for k in 4:
			play.target_down(_r.my_id())
			await _secs(0.4)
		play.drill.left = 31.0
	await _shot("steel")


func _raid() -> void:
	var play = _r.get("drill")
	_r.bots_passive = true
	if play.drill.phase == 0:
		play.target_down(_r.my_id())
	play.drill.wave = 3
	play.drill.points = 415
	play.drill.phase = TrainingDrill.Phase.BREATH
	play.drill.left = 0.1
	await _secs(0.4)
	for k in play.raid.size():
		(_r.players[play.raid[k]] as Node3D).global_position = Vector3(-5.0 + k * 3.2, 0.1, 4.0 - k * 2.5)
	await _secs(0.7)
	await _shot("raid")


func _round_end() -> void:
	var play = _r.get("drill")
	play.drill.points = 640
	play.drill.best = 480
	for id: int in play.raid.duplicate():
		_r._damage(_r.my_id(), _r.local_player, _r.players[id], 5000.0, false)
	await _secs(0.8)
	await _shot("round_end")
