class_name VoiceMic
extends Node
## Voice chat's talking side: while `channel` is held (TEAM, ALL or SQUAD; -1: not talking) the
## microphone, read from the Mic bus's capture effect, is brought down to VoiceCodec.RATE, cut into
## FRAME packets and handed to `send` (Range.send_voice). The microphone is only opened when the
## player has turned voice chat on (Settings.voice_mic): opening it asks the device for leave (a
## Mac shows a dialog, Android asks for RECORD_AUDIO). feed() takes samples from anywhere, so the
## same path is tested without a microphone.

## Called with (channel, packet) for every FRAME-long packet.
var send: Callable
## What is being said to now: VoiceCodec.TEAM, VoiceCodec.ALL, VoiceCodec.SQUAD, or -1.
var channel := -1
## Packets sent (for tools and tests).
var sent := 0

var _carry := [0.0, 0.0, 0]
var _pending := PackedFloat32Array()
var _player: AudioStreamPlayer
var _capture: AudioEffectCapture
## Set while a phone's talk button is held (so the keys' release does not stop it).
var _touch_talking := false


## Starts (or stops, -1) talking on `ch`. The microphone opens the first time, if allowed.
func talk(ch: int) -> void:
	if ch == channel:
		return
	channel = ch
	_pending.clear()
	_carry = [0.0, 0.0, 0]
	if ch >= 0 and _player == null and Settings.voice_mic:
		_open_mic()
	if _player:
		_player.stream_paused = ch < 0


func _open_mic() -> void:
	if OS.get_name() == "Android":
		OS.request_permission("android.permission.RECORD_AUDIO")
	var bus := AudioServer.get_bus_index(AudioSetup.MIC)
	if bus < 0:
		return
	_capture = AudioServer.get_bus_effect(bus, AudioSetup.MIC_CAPTURE) as AudioEffectCapture
	_player = AudioStreamPlayer.new()
	_player.stream = AudioStreamMicrophone.new()
	_player.bus = AudioSetup.MIC
	add_child(_player)
	_player.play()


func _process(_dt: float) -> void:
	# Held keys (a phone's button sets `channel` through talk()).
	if Input.is_action_pressed("voice_squad"):
		talk(VoiceCodec.SQUAD)
	elif Input.is_action_pressed("voice_team"):
		talk(VoiceCodec.TEAM)
	elif Input.is_action_pressed("voice_all"):
		talk(VoiceCodec.ALL)
	elif channel >= 0 and not _touch_talking:
		talk(-1)
	if _capture == null or channel < 0:
		if _capture:
			_capture.clear_buffer()
		return
	var n := _capture.get_frames_available()
	if n > 0:
		feed(_capture.get_buffer(n), AudioServer.get_mix_rate())


## Where a phone's talk button talks: to the squad when the player has squad mates, else to the
## team, and to everyone in a match with no teams (free-for-all, where TEAM reaches nobody).
static func phone_channel(has_squad: bool, has_team: bool) -> int:
	if has_squad:
		return VoiceCodec.SQUAD
	return VoiceCodec.TEAM if has_team else VoiceCodec.ALL


## A phone's talk button: held (TEAM, ALL or SQUAD), let go (-1).
func touch_talk(ch: int) -> void:
	_touch_talking = ch >= 0
	talk(ch)


## Stereo frames at `rate` from the microphone (or a test): mixed to mono, brought down to
## VoiceCodec.RATE, and sent in whole FRAME packets while talking; nothing while not.
func feed(frames: PackedVector2Array, rate: float) -> void:
	if channel < 0:
		return
	var mono := PackedFloat32Array()
	mono.resize(frames.size())
	for i in frames.size():
		mono[i] = (frames[i].x + frames[i].y) * 0.5
	_pending.append_array(VoiceCodec.downsample(mono, rate, _carry))
	while _pending.size() >= VoiceCodec.FRAME:
		var packet := VoiceCodec.encode(_pending.slice(0, VoiceCodec.FRAME))
		_pending = _pending.slice(VoiceCodec.FRAME)
		sent += 1
		if send.is_valid():
			send.call(channel, packet)
