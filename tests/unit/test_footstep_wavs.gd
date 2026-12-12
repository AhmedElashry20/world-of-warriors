extends TestCase
## The footsteps (short Ogg recordings) played from WAVs decoded once in memory (2026-12-04,
## performance: an Ogg stream's play() set its decoder up each time, 0.44 ms a step).

const STEP := "res://assets/audio/footsteps/footstep_gravel_000.ogg"


func test_every_footstep_plays_from_a_wav_as_long_as_its_recording() -> void:
	var sounds := RangeFx.load_sounds()
	var steps := 0
	var all_wav := true
	for name: String in sounds:
		if not name.begins_with("footstep_"):
			continue
		steps += 1
		var s: AudioStream = sounds[name]
		var ogg: AudioStream = load("res://assets/audio/footsteps/%s.ogg" % name)
		all_wav = all_wav and s is AudioStreamWAV and (s as AudioStreamWAV).format == AudioStreamWAV.FORMAT_16_BITS \
				and absf(s.get_length() - ogg.get_length()) < 0.01
	check_eq(steps, 61, "the 61 footsteps (43, then grass, wading and metal: 18 more)")
	check(all_wav, "each a 16-bit WAV as long as its recording")
	check(RangeFx.load_sounds()["footstep_gravel_000"] == sounds["footstep_gravel_000"], "decoded once, the same WAV after")


func test_the_wav_gives_the_recordings_own_samples() -> void:
	var ogg: AudioStreamOggVorbis = load(STEP)
	var wav := RangeFx.decoded_ogg(ogg) as AudioStreamWAV
	check(wav != null, "a WAV")
	if wav == null:
		return
	var want := int(round(ogg.get_length() * AudioServer.get_mix_rate()))
	# The Ogg as the game played it (its own playback, read in the same pieces), and the WAV's.
	var pb := ogg.instantiate_playback()
	pb.start(0.0)
	var heard := PackedVector2Array()
	while pb.is_playing() and heard.size() < want:
		heard.append_array(pb.mix_audio(1.0, mini(4096, want - heard.size())))
	var wp := wav.instantiate_playback()
	wp.start(0.0)
	var now := wp.mix_audio(1.0, want)
	var best := INF
	var best_off := 0
	for off in range(-4, 5):
		var worst := 0.0
		for i in range(8, mini(now.size(), heard.size()) - 8):
			worst = maxf(worst, maxf(absf(now[i].x - heard[i + off].x), absf(now[i].y - heard[i + off].y)))
		if worst < best:
			best = worst
			best_off = off
	check(best <= 2.0 / 32768.0, "the same samples to a 16-bit step (worst %.6f, %d frames apart)" % [best, best_off])
	check(absi(best_off) <= 2, "at most two frames apart (%d)" % best_off)


func test_a_long_recording_is_left_as_it_is() -> void:
	var long_one: AudioStreamOggVorbis = load("res://assets/audio/music/%s" % Array(DirAccess.get_files_at("res://assets/audio/music")).filter(func(f: String) -> bool: return f.ends_with(".ogg"))[0])
	check(long_one.get_length() > RangeFx.OGG_AS_WAV_MOST, "the music is longer (%.0f s)" % long_one.get_length())
	check(RangeFx.decoded_ogg(long_one) == long_one, "and stays an Ogg stream")
