class_name SpectateCam
extends Camera3D
## After falling in a combat operation (one life a round), the view follows a teammate who is
## still standing, from over their shoulder, until the next round; the fire button moves on to the
## next teammate. Client side only: it only watches what the snapshots already show.

var session: Node
## The teammate watched (0: none).
var watching := 0
var _was_firing := false
## Steps asked for by the HUD's ‹ and › (HudWatch), taken on the next frame.
var _asked := 0


## Moves to another teammate: 1 the next, -1 the one before.
func cycle(step: int) -> void:
	_asked += step


## The teammate `step` places on from `now` in `mates` (the first when `now` is not among them).
static func next_in(mates: Array, now: int, step: int) -> int:
	if mates.is_empty():
		return 0
	var i := mates.find(now)
	if i < 0:
		return mates[0]
	return mates[posmod(i + step, mates.size())]


func _ready() -> void:
	near = 0.05


## Seconds after the squad's last one falls before the others are watched, and how long it is out.
const RIVALS_AFTER := 3.0
var _out_for := 0.0


## Everyone still standing, in order (for a squad that is out).
static func rivals_left(s: Node) -> Array:
	var out: Array = []
	for id: int in s.players:
		var p: NetPlayer = s.players[id]
		if p.alive and not p.in_plane and p != s.local_player:
			out.append(id)
	out.sort()
	return out


func _process(dt: float) -> void:
	var me: NetPlayer = session.local_player if session else null
	var tdm: TdmMatch = session.get("tdm") if session else null
	var on: bool = me != null and not me.alive and tdm != null and session.get("match_mode") == "op" and tdm.phase == TdmMatch.Phase.PLAYING
	if not on:
		_asked = 0
		_out_for = 0.0
		if current and me and me.camera:
			me.camera.make_current()
		watching = 0
		return
	var mates := team_left(session, tdm.team_of(me.peer_id))
	_out_for = _out_for + dt if mates.is_empty() else 0.0
	# The squad is out: the rest of the match can be watched to its end, whoever brought the player
	# down first. ("Spectate" on the card left the view on their own body until the round was over.)
	if _out_for > RIVALS_AFTER:
		mates = rivals_left(session)
		if watching == 0 and mates.has(session.killed_by):
			watching = session.killed_by
	if mates.is_empty():
		watching = 0
		return
	var firing := Input.is_action_pressed("attack")
	if not mates.has(watching):
		watching = next_in(mates, watching, 1)
	elif firing and not _was_firing:
		watching = next_in(mates, watching, 1)
	elif _asked != 0:
		watching = next_in(mates, watching, _asked)
	_asked = 0
	_was_firing = firing
	var t: NetPlayer = session.players[watching]
	var facing := Basis(Vector3.UP, t.yaw)
	var eye := t.global_position + Vector3(0, t.eye_height(), 0)
	# Over the shoulder, short of any wall behind (it went through them: the owner's phone, Oct
	# 31, watching a bot on a roof from inside the house behind, its outer walls unseen and its
	# windows in the air).
	var offset := facing * Vector3(0.55, 0.35, 2.4)
	var reach := offset.length()
	var out := NetPlayer.clear_reach(get_world_3d().direct_space_state, eye, offset / reach, reach, [t.get_rid()])
	var want := eye + offset / reach * out
	# Eased after the teammate, but only where the eyes see it clear of walls too (the teammate
	# turning swings the eased spot round through other walls).
	var eased := global_position.lerp(want, 1.0 - exp(-10.0 * dt)) if current else want
	var gap := eye.distance_to(eased)
	var clear := gap < 0.01 or NetPlayer.clear_reach(get_world_3d().direct_space_state, eye, (eased - eye) / gap, gap, [t.get_rid()]) >= gap - 0.01
	global_position = eased if clear else want
	look_at(eye + facing * Vector3(0, 0, -8.0))
	if not current:
		fov = me.camera.fov
		keep_aspect = me.camera.keep_aspect
		make_current()


## The ids of the players on `team` still standing, in order.
static func team_left(s: Node, team: int) -> Array:
	var out: Array = []
	var tdm: TdmMatch = s.get("tdm")
	for id in s.players:
		var p: NetPlayer = s.players[id]
		if p.alive and tdm.team_of(id) == team and p != s.local_player:
			out.append(id)
	out.sort()
	return out
