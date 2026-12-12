class_name SkyAudio
extends Node3D
## The sound of the drop (a battle royale's ride down): the four engines of the plane, heard inside
## the cabin while aboard and from the ground as it passes over; the air rushing past in the free
## fall, louder and higher the faster the dive; the parachute's crack as it opens (one's own close
## by, another player's from up to `chute_open_reach` metres off) and its canopy fluttering all the
## way down. The levels come from AudioMix ("sky" in data/audio/mix.json). Presentation only.

const WIND := "res://assets/audio/world/sky_wind.wav"
const FLAP := "res://assets/audio/world/chute_flap.wav"
const DRONE := "res://assets/audio/world/plane_drone.wav"
const OPEN := "res://assets/audio/world/chute_open.wav"
## Silence for a loop (it is stopped below this) and how fast a loop's level follows (dB a second).
const SILENT_DB := -60.0
const FADE_DB := 70.0

## The range or online session (players, the local player, the plane), set by whoever adds this.
var session: Node
## How many parachute cracks were played (tests).
var opened := 0

var _wind: AudioStreamPlayer
var _flap: AudioStreamPlayer
var _cabin: AudioStreamPlayer
var _flyover: AudioStreamPlayer3D
var _open_own: AudioStreamPlayer
var _open_far: AudioStreamPlayer3D
## Each player's parachute last frame (peer id → bool), so an opening is heard once.
var _chutes: Dictionary = {}


func _ready() -> void:
	_wind = _loop(WIND, AudioSetup.AMBIENCE)
	_flap = _loop(FLAP, AudioSetup.SFX)
	_cabin = _loop(DRONE, AudioSetup.AMBIENCE)
	_flyover = AudioStreamPlayer3D.new()
	_flyover.stream = load(DRONE)
	_flyover.bus = AudioSetup.SFX
	_flyover.unit_size = AudioMix.num("sky", "flyover_unit", 120.0)
	_flyover.max_distance = AudioMix.num("sky", "flyover_max", 2600.0)
	_flyover.volume_db = AudioMix.num("sky", "flyover_db", 4.0)
	_flyover.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(_flyover)
	_open_own = AudioStreamPlayer.new()
	_open_own.stream = load(OPEN)
	_open_own.bus = AudioSetup.SFX
	add_child(_open_own)
	_open_far = AudioStreamPlayer3D.new()
	_open_far.stream = load(OPEN)
	_open_far.bus = AudioSetup.SFX
	_open_far.unit_size = 12.0
	_open_far.max_distance = AudioMix.num("sky", "chute_open_reach", 160.0)
	add_child(_open_far)


func _loop(path: String, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.bus = bus
	p.volume_db = SILENT_DB
	add_child(p)
	return p


func _process(dt: float) -> void:
	if session == null:
		return
	var me: NetPlayer = session.get("local_player")
	var aboard := me != null and me.in_plane
	var wind_db := SILENT_DB
	var flap_db := SILENT_DB
	if me != null and me.freefall:
		var fall := maxf(-me.velocity.y, 0.0)
		wind_db = AudioMix.sky_wind_db(fall)
		_wind.pitch_scale = AudioMix.sky_wind_pitch(fall)
	elif me != null and me.chute:
		wind_db = AudioMix.num("sky", "chute_wind_db", -22.0)
		flap_db = AudioMix.flap_db(maxf(-me.velocity.y, 0.0))
		_wind.pitch_scale = 0.85
	_ease(_wind, wind_db, dt)
	_ease(_flap, flap_db, dt)
	_ease(_cabin, AudioMix.num("sky", "cabin_db", -9.0) if aboard else SILENT_DB, dt)
	# The plane from outside: anyone off it hears it go over (and away).
	var at: Vector3 = session.call("plane_position") if session.has_method("plane_position") else Vector3.INF
	if aboard or not at.is_finite():
		if _flyover.playing:
			_flyover.stop()
	else:
		_flyover.global_position = at
		if not _flyover.playing:
			_flyover.play(randf() * 3.0)
	_listen_for_chutes(me)


## A loop eased to `target` dB; started when it rises out of silence, stopped back in it.
func _ease(p: AudioStreamPlayer, target: float, dt: float) -> void:
	p.volume_db = move_toward(p.volume_db, target, FADE_DB * dt)
	if p.volume_db > SILENT_DB + 1.0 and not p.playing:
		p.play(randf() * 2.0)
	elif p.volume_db <= SILENT_DB + 1.0 and p.playing:
		p.stop()


func _listen_for_chutes(me: NetPlayer) -> void:
	var players: Dictionary = session.get("players") if session.get("players") is Dictionary else {}
	for id: Variant in players:
		var p := players[id] as NetPlayer
		if p == null or not is_instance_valid(p):
			continue
		var was := bool(_chutes.get(id, p.chute))
		_chutes[id] = p.chute
		if p.chute and not was:
			chute_opened(p, p == me)


## A parachute opening: one's own close in the ears, another's where it is (if near enough).
func chute_opened(p: NetPlayer, own: bool) -> void:
	opened += 1
	if own:
		_open_own.play()
	else:
		_open_far.global_position = p.global_position + Vector3.UP * 2.0
		_open_far.play()
