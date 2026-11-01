extends TestCase
## The test bed decodes the backend's spoken lines as the Unreal rules do: the same file
## (unreal/RulesTests/data/voice_fixture.wva, made by backend/app/adpcm.py) back to the signal.

const FIXTURE := "res://unreal/RulesTests/data/voice_fixture.wva"


func _tone(i: int, n: int) -> float:
	# backend/tests/test_voice.py tone()
	return float(int(9000.0 * sin(TAU * 440.0 * i / 16000.0) * (1.0 - float(i) / n) + 4000.0 * sin(TAU * 1250.0 * i / 16000.0)))


func test_decodes_the_backends_line() -> void:
	var data := FileAccess.get_file_as_bytes(FIXTURE)
	check(data.size() > 12, "the fixture is there")
	var d := LivingVoice.decode(data)
	check(not d.is_empty() and d["rate"] == 16000 and (d["pcm"] as PackedByteArray).size() == 2400, "16 kHz, 1200 samples")
	var pcm: PackedByteArray = d["pcm"]
	var sig := 0.0
	var err := 0.0
	for i in 1200:
		var t := _tone(i, 1200)
		sig += t * t
		err += pow(t - pcm.decode_s16(i * 2), 2)
	check(10.0 * log(sig / maxf(err, 1.0)) / log(10.0) > 20.0, "the signal back, speech-quality")
	check(pcm.decode_s16(0) == int(_tone(0, 1200)), "a block starts with its own sample")
	check(LivingVoice.decode(data.slice(0, data.size() - 40)).is_empty(), "cut short: refused")
	var bad := data.duplicate()
	bad[0] = 88
	check(LivingVoice.decode(bad).is_empty(), "not a WVA1 stream")
	var s := LivingVoice.stream(data)
	check(s != null and s.mix_rate == 16000 and s.format == AudioStreamWAV.FORMAT_16_BITS, "a playable sound")
