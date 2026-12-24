class_name Voice
extends Node
## Voice chat on a client: plays the voices the server passes down (VoiceCodec's mu-law packets),
## one stream per speaker on the Voice bus, so two people talking at once are both heard.
## (The microphone side, VoiceCodec.downsample and encode in FRAME packets, comes with step 3.)

## Seconds of voice a speaker's stream holds: enough to ride over a late packet, little enough
## not to fall behind the talk.
const BUFFER := 0.4
## A speaker who has said nothing for this long gives their stream back (msec).
const QUIET_MS := 5000

## peer id -> [AudioStreamPlayer, its playback, the last packet's time (msec)]
var _speakers := {}
## Who is talking now (peer id -> the time of their last packet, msec), for the screen to show.
var talking := {}
## Who this player silenced (peer id -> true): dropped here too, whatever the server passes down.
var muted := {}


## A packet from `sender`: decoded and queued on their stream.
func play_packet(sender: int, bytes: PackedByteArray) -> void:
	if muted.has(sender):
		return
	var s: Array = _speakers.get(sender, [])
	if s.is_empty():
		var player := AudioStreamPlayer.new()
		var gen := AudioStreamGenerator.new()
		gen.mix_rate = VoiceCodec.RATE
		gen.buffer_length = BUFFER
		player.stream = gen
		player.bus = &"Voice" if AudioServer.get_bus_index(&"Voice") >= 0 else &"Master"
		add_child(player)
		player.play()
		s = [player, player.get_stream_playback(), 0]
		_speakers[sender] = s
	var playback: AudioStreamGeneratorPlayback = s[1]
	var samples := VoiceCodec.decode(bytes)
	var room := playback.get_frames_available()
	for i in mini(samples.size(), room):
		playback.push_frame(Vector2(samples[i], samples[i]))
	s[2] = Time.get_ticks_msec()
	talking[sender] = s[2]


## Silences `sender` at once (what they were saying stops mid-word), or lets them be heard again.
func set_muted(sender: int, on: bool) -> void:
	if not on:
		muted.erase(sender)
		return
	muted[sender] = true
	talking.erase(sender)
	if _speakers.has(sender):
		(_speakers[sender][0] as Node).queue_free()
		_speakers.erase(sender)


func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	for id: int in _speakers.keys():
		if now - int(_speakers[id][2]) > QUIET_MS:
			(_speakers[id][0] as Node).queue_free()
			_speakers.erase(id)
			talking.erase(id)


## How many speakers have a stream now.
func speakers() -> int:
	return _speakers.size()
