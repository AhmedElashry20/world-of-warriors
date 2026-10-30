extends SceneTree
## The microphone on this machine, for real: opens it for `seconds` (default 3) through the same
## muted bus and capture effect voice chat uses, prints how loud it was and how many 40 ms voice
## packets it makes. Needs a real audio driver (not --headless) and audio/driver/enable_input.
##   godot --path . --script res://tools/mic_check.gd -- [seconds]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := float(args[0]) if args.size() > 0 else 3.0
	print("MIC on %s, input %s, enable_input %s" % [OS.get_name(), AudioServer.input_device, ProjectSettings.get_setting("audio/driver/enable_input")])
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, "MicCheck")
	AudioServer.set_bus_mute(bus, true)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(bus, capture)
	var player := AudioStreamPlayer.new()
	player.stream = AudioStreamMicrophone.new()
	player.bus = "MicCheck"
	root.add_child(player)
	player.play()
	# (VoiceMic's own path, without its Settings and key checks, which a --script run lacks.)
	var carry := [0.0, 0.0, 0]
	var down := 0
	var frames := 0
	var sum := 0.0
	var peak := 0.0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < seconds * 1000.0:
		await process_frame
		var n := capture.get_frames_available()
		if n == 0:
			continue
		var buf := capture.get_buffer(n)
		for f in buf:
			var v := (f.x + f.y) * 0.5
			sum += v * v
			peak = maxf(peak, absf(v))
		frames += n
		var mono := PackedFloat32Array()
		for f in buf:
			mono.append((f.x + f.y) * 0.5)
		down += VoiceCodec.downsample(mono, AudioServer.get_mix_rate(), carry).size()
	var rms := sqrt(sum / maxi(frames, 1))
	print("MIC %d frames in %.1f s at %d Hz, rms %.4f, peak %.3f, %d voice packets" % [frames, seconds, AudioServer.get_mix_rate(), rms, peak, down / VoiceCodec.FRAME])
	quit()
