class_name Killcam
extends Node3D
## Call of Duty's killcam: killed in a team match, the last seconds before the kill are played
## again from over the killer's shoulder: the killer and the local player as stand-in soldiers
## at the poses recorded then, the killer's shots as tracers and flashes. Everyone's pose is
## recorded all the time (what this side saw: interpolated on a client, simulated on the host);
## the live players are hidden while it plays (`NetPlayer.replay_hidden`), the rest of the live
## world goes on around it.

## How often poses are recorded, and how much is kept (seconds).
const RECORD_EVERY := 0.05
const KEEP := 5.0
## The stretch played: from REPLAY_FROM seconds before the death up to it, starting START_AFTER
## seconds after it (all within the 3 s before a respawn).
const REPLAY_FROM := 2.4
const START_AFTER := 0.4
## Over the shoulder: behind, to the right, above the killer's eyes (metres).
const BEHIND := 2.0
const ASIDE := 0.55
const ABOVE := 0.25
## A kill counts as the one that ended the match if play ended this soon after it (msec).
const FINAL_WITHIN := 3000

var session: Node
## True while it plays.
var playing := false
## Who it is showing (for the HUD).
var killer := 0
## True while it is the final killcam: the kill that ended the match, shown to everyone.
var final := false
## Shots played again so far (all killcams; for tests).
var replayed_shots := 0

## [msec, {id: [feet, yaw, pitch, eye height, prone, alive, held]}], oldest first.
var _frames: Array = []
## [msec, shooter, muzzle, end, weapon slot, loud (not suppressed)], oldest first.
var _shots: Array = []
var _since := 0.0
var _died_at := 0
## The last kill seen: [killer, victim, msec]; and the match phase seen last frame.
var _last_kill := [0, 0, 0]
var _phase_seen := -1
var _victim := 0
var _clock := 0.0
var _shot_i := 0
## The camera being moved while it plays (the local player's), and its field of view before.
var _view: Camera3D
var _view_fov := 75.0
var _ghosts := {}
## The two stand-ins, made once at the start and kept hidden in between (no soldier is built in
## the middle of a match).
var _pool: Array[SoldierModel] = []
## Frames left drawing the stand-ins once, tiny, in front of the player's view, so all they need
## is loaded and ready before the first killcam.
var _warm := -1


func _ready() -> void:
	session.kill_feed.connect(func(k: int, v: int, _head: bool) -> void: _last_kill = [k, v, Time.get_ticks_msec()])
	for i in 2:
		var g := SoldierModel.new()
		g.visible = false
		add_child(g)
		# A fixed box to cull by: a stand-in can jump across the map within a replay (a respawn in
		# the stretch played) and its skinned body then went unseen, culled by where it had been,
		# while its rifle showed.
		for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			mi.custom_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3.0, 3.0, 3.0))
		_pool.append(g)


## A shot seen (from _show_remote_shot): kept for a replay.
func note_shot(shooter: int, muzzle: Vector3, end: Vector3, slot := 0, loud := true) -> void:
	_shots.append([Time.get_ticks_msec(), shooter, muzzle, end, slot, loud])


## The local player (`victim`) was just killed by `by`: play it back shortly.
func start(by: int, victim: int) -> void:
	if playing or by == 0 or by == victim or not session.players.has(by):
		return
	killer = by
	_victim = victim
	_died_at = Time.get_ticks_msec()
	_clock = -START_AFTER


## The kill that ended the match, played again for everyone (Call of Duty's final killcam).
func start_final(by: int, victim: int, at: int) -> void:
	if by == 0 or by == victim or not session.players.has(by) or not session.players.has(victim):
		return
	_stop()
	final = true
	killer = by
	_victim = victim
	_died_at = at
	_clock = -START_AFTER


func _process(dt: float) -> void:
	_record(dt)
	_warm_up()
	_watch_match_end()
	if _died_at == 0:
		return
	_clock += dt
	var lp: NetPlayer = session.local_player
	# Back in play (respawned, or the match moved on) or the killer gone: stop. (Not alive yet is
	# not looked at before it starts: on a client the word of the kill can come before the
	# snapshot that has the player down.)
	if lp == null or (lp.alive and _clock > 0.0 and not final) or not session.players.has(killer) or _clock > REPLAY_FROM:
		_stop()
		return
	if _clock < 0.0:
		return
	if not playing:
		_begin()
	_show(_died_at - int((REPLAY_FROM - _clock) * 1000.0))


## Play turned to results just after a kill: that kill ended it.
func _watch_match_end() -> void:
	var tdm: TdmMatch = session.get("tdm")
	# (An operation's rounds end on the last one standing; it watches teammates instead.)
	if tdm == null or session.get("match_mode") == "op":
		return
	if tdm.phase == TdmMatch.Phase.RESULTS and _phase_seen == TdmMatch.Phase.PLAYING:
		if Time.get_ticks_msec() - int(_last_kill[2]) < FINAL_WITHIN and int(_last_kill[0]) != session.ZONE_KILLER:
			start_final(_last_kill[0], _last_kill[1], _last_kill[2])
	_phase_seen = tdm.phase


func _warm_up() -> void:
	var lp: NetPlayer = session.local_player
	if _warm == 0 or lp == null or lp.camera == null or playing:
		return
	if _warm < 0:
		_warm = 3
	_warm -= 1
	var cam := lp.camera
	for i in 2:
		var g := _pool[i]
		# Each in one team's camo, so both teams' textures are loaded and on the GPU (putting on
		# the camo when it began loaded them then: the 140 ms stall).
		if g.team != i:
			g.set_team(i)
		g.visible = _warm > 0
		g.scale = Vector3.ONE * 0.002
		g.global_position = cam.global_position - cam.global_basis.z * 1.0 + cam.global_basis.x * (0.01 * i)
	if _warm == 0:
		for g in _pool:
			g.scale = Vector3.ONE


func _record(dt: float) -> void:
	_since += dt
	if _since < RECORD_EVERY:
		return
	_since = 0.0
	var now := Time.get_ticks_msec()
	var poses := {}
	for id in session.players:
		var p: NetPlayer = session.players[id]
		# (7: the held weapon's model, as the body draws it: SoldierModel.set_model.)
		var hi: int = p.loadout.held_index()
		var hd: WeaponData = p.loadout.weapons[hi].data
		poses[id] = [p.global_position, p.yaw, p.pitch, p.eye_height(), p.prone, p.alive, hi,
				[hd.model if hi >= 4 else "", hd.scope, hd.category == "pistol"]]
	_frames.append([now, poses])
	while not _frames.is_empty() and now - int(_frames[0][0]) > KEEP * 1000.0:
		_frames.pop_front()
	while not _shots.is_empty() and now - int(_shots[0][0]) > KEEP * 1000.0:
		_shots.pop_front()


func _begin() -> void:
	playing = true
	_shot_i = 0
	var tdm: TdmMatch = session.get("tdm")
	for i in 2:
		var id: int = [killer, _victim][i]
		var g := _pool[i]
		# (Worn as they wear it: a story's mercenaries in their own uniform.)
		var p: NetPlayer = session.players.get(id)
		g.set_team(p.look if p and p.look >= 0 else (tdm.team_of(id) if tdm else -1))
		g.set_outfit(p.outfit if p else {})
		g.visible = true
		_ghosts[id] = g
	_hide_players(true)
	# The player's own camera is moved there and given back as it was.
	_view = session.local_player.camera
	_view_fov = _view.fov
	session.local_player.camera_held = true
	_view.fov = 72.0


func _stop() -> void:
	_died_at = 0
	final = false
	if not playing:
		return
	playing = false
	for g: SoldierModel in _ghosts.values():
		if g.has_meta("down"):
			g.remove_meta("down")
			g.revive()
		g.visible = false
	_ghosts.clear()
	_hide_players(false)
	var lp: NetPlayer = session.local_player
	if lp:
		lp.camera_held = false
	if is_instance_valid(_view):
		_view.fov = _view_fov
	_view = null


func _hide_players(hide: bool) -> void:
	for id in session.players:
		(session.players[id] as NetPlayer).replay_hidden = hide


## Everything as it was at `at` (msec).
func _show(at: int) -> void:
	var pose_a: Dictionary = {}
	var pose_b: Dictionary = {}
	var t := 0.0
	for i in _frames.size():
		if int(_frames[i][0]) >= at:
			pose_b = _frames[i][1]
			pose_a = _frames[i - 1][1] if i > 0 else pose_b
			var ta: int = _frames[i - 1][0] if i > 0 else _frames[i][0]
			t = 0.0 if int(_frames[i][0]) == ta else clampf(float(at - ta) / float(int(_frames[i][0]) - ta), 0.0, 1.0)
			break
	if pose_b.is_empty():
		return
	for id: int in _ghosts:
		if not pose_a.has(id) or not pose_b.has(id):
			continue
		var a: Array = pose_a[id]
		var b: Array = pose_b[id]
		var g: SoldierModel = _ghosts[id]
		var feet: Vector3 = (a[0] as Vector3).lerp(b[0], t)
		var speed := (b[0] as Vector3).distance_to(a[0]) / RECORD_EVERY
		g.global_position = feet
		g.rotation = Vector3(0.0, lerp_angle(a[1], b[1], t), 0.0)
		g.visible = bool(b[5]) or id == _victim
		g.set_weapon(b[6])
		if b.size() > 7:
			g.set_model(b[7][0], b[7][1], b[7][2])
		g.animate(speed, clampf(remap(float(b[3]), NetPlayer.EYE_STAND, NetPlayer.EYE_CROUCH, 0.0, 1.0), 0.0, 1.0), lerpf(a[2], b[2], t))
		if id == _victim and not bool(b[5]) and not g.has_meta("down"):
			g.set_meta("down", true)
			g.die(Vector3.ZERO, Basis(Vector3.UP, float(b[1])) * Vector3.BACK * 1.5)
		if id == killer:
			var yaw := lerp_angle(a[1], b[1], t)
			var pitch := lerpf(a[2], b[2], t)
			var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
			var eye := feet + Vector3(0, lerpf(a[3], b[3], t), 0)
			if is_instance_valid(_view):
				_view.global_transform = Transform3D(look, eye + look * Vector3(ASIDE, ABOVE, BEHIND))
	# The killer's shots fired by now, again.
	var fx: RangeFx = session.get("_fx")
	while _shot_i < _shots.size() and int(_shots[_shot_i][0]) <= at:
		var s: Array = _shots[_shot_i]
		_shot_i += 1
		if int(s[1]) != killer or int(s[0]) < _died_at - int(REPLAY_FROM * 1000.0) or fx == null:
			continue
		var g2: SoldierModel = _ghosts.get(killer)
		var from: Vector3 = g2.muzzle_global() if g2 else s[2]
		fx.shot(from, s[3], RangeFx.Surface.NONE, Vector3.UP, killer, 0 if s[5] else 1)
		replayed_shots += 1
		if s[5]:
			fx.muzzle_flash(from, ((s[3] as Vector3) - from).normalized())
			# Heard as it was (the weapon's own report, from where the killer stood).
			var datas: Array = session.get("weapon_datas")
			var data: WeaponData = datas[clampi(int(s[4]), 0, datas.size() - 1)]
			fx.gunshot(data.sound_kind(), from, false, data.sound_pitch)
