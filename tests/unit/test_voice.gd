extends TestCase
## Voice chat's coding and routing (VoiceCodec): the server's choice of who hears whom.


func test_mu_law_round_trip() -> void:
	var worst := 0.0
	for s in [-32768, -20000, -1000, -10, 0, 10, 1000, 20000, 32767]:
		var back := VoiceCodec.decode_sample(VoiceCodec.encode_sample(s))
		# Mu-law keeps about 2-3% of the value (more for quiet sounds, which matter in speech).
		worst = maxf(worst, absf(back - s) / maxf(absf(s), 256.0))
		check(signi(back) == signi(s) or absi(s) < 16, "sign kept for %d (got %d)" % [s, back])
	check(worst < 0.04, "every sample comes back within 4%% (worst %.3f)" % worst)
	check_eq(VoiceCodec.encode(PackedFloat32Array([0.0, 0.5, -0.5])).size(), 3, "a byte a sample")


func test_a_tone_survives_coding() -> void:
	# 440 Hz at 48 kHz for 0.1 s, down to 8 kHz, coded and decoded: still 440 Hz, about as loud.
	var src := PackedFloat32Array()
	for i in 4800:
		src.append(0.6 * sin(TAU * 440.0 * i / 48000.0))
	var down := VoiceCodec.downsample(src, 48000.0)
	check(absi(down.size() - 800) <= 1, "0.1 s at 48 kHz becomes 800 samples at 8 kHz (%d)" % down.size())
	var back := VoiceCodec.decode(VoiceCodec.encode(down))
	var crossings := 0
	var peak := 0.0
	for i in range(1, back.size()):
		if (back[i - 1] < 0.0) != (back[i] < 0.0):
			crossings += 1
		peak = maxf(peak, absf(back[i]))
	check(absi(crossings - 88) <= 2, "the tone keeps its pitch (%d zero crossings, 88 expected)" % crossings)
	check(peak > 0.5 and peak < 0.65, "and its loudness (peak %.2f)" % peak)


func test_downsample_carries_across_calls() -> void:
	var carry := [0.0, 0.0, 0]
	var total := 0
	for k in 10:
		total += VoiceCodec.downsample(PackedFloat32Array([0.1, 0.1, 0.1, 0.1, 0.1, 0.1, 0.1]), 44100.0, carry).size()
	# 70 samples at 44.1 kHz are 12.7 samples at 8 kHz, whatever way they come in.
	check(total == 12 or total == 13, "chunks add up as one stream (%d)" % total)


func test_routing_by_team() -> void:
	var teams := {1: 0, 2: 0, 3: 1, 4: 1, 5: 0}
	check_eq(VoiceCodec.route(1, VoiceCodec.TEAM, teams), [2, 5] as Array[int], "team: only the sender's team, not the sender")
	check_eq(VoiceCodec.route(3, VoiceCodec.TEAM, teams), [4] as Array[int], "the other team's talk stays with them")
	check_eq(VoiceCodec.route(1, VoiceCodec.ALL, teams).size(), 4, "everyone: all but the sender")
	check_eq(VoiceCodec.route(1, 7, teams), [2, 5] as Array[int], "a bad channel is team, not everyone")
	check_eq(VoiceCodec.route(9, VoiceCodec.TEAM, teams), [] as Array[int], "someone not in the match reaches nobody")
	check_eq(VoiceCodec.route(1, VoiceCodec.TEAM, {1: -1, 2: -1}), [] as Array[int], "no teams (free for all): team reaches nobody")
	check_eq(VoiceCodec.route(1, VoiceCodec.ALL, teams, {2: {1: true}}), [3, 4, 5] as Array[int], "a player who muted the sender does not hear them")


func test_routing_by_squad() -> void:
	# Team 0: 1, 2, 5, 6; team 1: 3, 4. Squad "AAAAAA": 1, 2 and 3 (3 pushed onto the other team).
	var teams := {1: 0, 2: 0, 3: 1, 4: 1, 5: 0, 6: 0}
	var squads := {1: "AAAAAA", 2: "AAAAAA", 3: "AAAAAA", 6: "BBBBBB"}
	check_eq(VoiceCodec.route(1, VoiceCodec.SQUAD, teams, {}, squads), [2] as Array[int], "squad: the mates on the sender's team only")
	check_eq(VoiceCodec.route(3, VoiceCodec.SQUAD, teams, {}, squads), [] as Array[int], "a mate on the other team reaches nobody of theirs")
	check_eq(VoiceCodec.route(5, VoiceCodec.SQUAD, teams, {}, squads), [1, 2, 6] as Array[int], "no code: squad talk is team talk")
	check_eq(VoiceCodec.route(1, VoiceCodec.TEAM, teams, {}, squads), [2, 5, 6] as Array[int], "team talk still reaches the whole team")
	check_eq(VoiceCodec.route(1, VoiceCodec.SQUAD, teams, {2: {1: true}}, squads), [] as Array[int], "a mate who muted the sender does not hear them")


func test_packets() -> void:
	var p := PackedByteArray()
	check(not VoiceCodec.valid_packet(p), "an empty packet is dropped")
	p.resize(VoiceCodec.FRAME)
	check(VoiceCodec.valid_packet(p), "a frame is passed on")
	p.resize(VoiceCodec.FRAME + 1)
	check(not VoiceCodec.valid_packet(p), "a longer one is dropped (no flooding the server)")


func test_mic_packets() -> void:
	var mic := VoiceMic.new()
	var got: Array = []
	mic.send = func(ch: int, packet: PackedByteArray) -> void: got.append([ch, packet.size()])
	# One second of a 300 Hz tone at 48 kHz, in chunks as a microphone gives it.
	var frames := PackedVector2Array()
	for i in 48000:
		var v := 0.4 * sin(TAU * 300.0 * i / 48000.0)
		frames.append(Vector2(v, v))
	mic.feed(frames, 48000.0)
	check(got.is_empty(), "not talking: nothing is sent")
	mic.talk(VoiceCodec.TEAM)
	for k in 10:
		mic.feed(frames.slice(k * 4800, (k + 1) * 4800), 48000.0)
	check(got.size() == 25, "talking, a second of sound is 25 packets of 40 ms (%d)" % got.size())
	check(got.all(func(g: Array) -> bool: return g[0] == VoiceCodec.TEAM and g[1] == VoiceCodec.FRAME), "each a full frame, on the team channel")
	mic.talk(-1)
	mic.feed(frames, 48000.0)
	check(got.size() == 25, "let go: nothing more")
	mic.free()


## A phone's talk button: to the squad when there is one, else the team, else everyone.
func test_phone_channel() -> void:
	check_eq(VoiceMic.phone_channel(true, true), VoiceCodec.SQUAD, "with squad mates: the squad")
	check_eq(VoiceMic.phone_channel(false, true), VoiceCodec.TEAM, "no squad: the team")
	check_eq(VoiceMic.phone_channel(false, false), VoiceCodec.ALL, "no teams (free-for-all): everyone")


## The talk button: hidden with nobody to hear; held it talks, let go it stops; it stays while
## driving.
func test_touch_talk_button() -> void:
	var t := TouchControls.new()
	t.size = Vector2(1280, 720)
	var said: Array = []
	t.talk_changed.connect(func(held: bool) -> void: said.append(held))
	var at := Vector2(1280 * 0.06, 720 * 0.21)
	check(not t._shows("talk"), "nobody to hear: no talk button")
	t._touch(0, at, true)
	check(said.is_empty() and not t.talking, "a finger there does nothing then")
	t._touch(0, at, false)
	t.can_talk = true
	t._touch(1, at, true)
	check(t.talking and said == [true], "held: talking")
	t._touch(1, at, false)
	check(not t.talking and said == [true, false], "let go: stops")
	t._touch(2, at, true)
	t.can_talk = false
	check(not t.talking and said == [true, false, true, false], "the last other person leaves mid-talk: it stops")
	t._touch(2, at, false)
	t.can_talk = true
	t.driving = true
	check(t._shows("talk"), "driving: still there")
	t.free()


## A phone's talk button sets the channel, and letting go clears it.
func test_mic_touch_talk() -> void:
	var mic := VoiceMic.new()
	mic.touch_talk(VoiceCodec.SQUAD)
	check(mic.channel == VoiceCodec.SQUAD and mic._touch_talking, "held on the phone: talking to the squad")
	mic.touch_talk(-1)
	check_eq(mic.channel, -1, "let go: not talking")
	mic.free()
