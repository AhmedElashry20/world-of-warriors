class_name LivingVoice
extends RefCounted
## A Living World person's spoken line as the backend sends it (backend/app/adpcm.py: IMA ADPCM in a
## "WVA1" stream) turned into a sound the test bed can play: the GDScript twin of the Unreal rules'
## Wow::Voice::Decode, tested against the same file the backend made
## (unreal/RulesTests/data/voice_fixture.wva).

const BLOCK := 256
const PER_BLOCK := (BLOCK - 4) * 2 + 1
const MAX_SAMPLES := 16000 * 120
const STEPS := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107,
	118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166,
	1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845,
	8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
const MOVE := [-1, -1, -1, -1, 2, 4, 6, 8, -1, -1, -1, -1, 2, 4, 6, 8]


## {"rate": int, "pcm": PackedByteArray (16-bit little-endian mono)}, or {} when `data` is not a whole
## WVA1 stream.
static func decode(data: PackedByteArray) -> Dictionary:
	if data.size() < 12 or data.slice(0, 4).get_string_from_ascii() != "WVA1":
		return {}
	var rate := data.decode_u32(4)
	var count := data.decode_u32(8)
	if rate < 4000 or rate > 48000 or count > MAX_SAMPLES:
		return {}
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var n := 0
	var pos := 12
	while pos + 4 <= data.size() and n < count:
		var pred := data.decode_s16(pos)
		var index := data[pos + 2]
		if index > 88:
			return {}
		var end := mini(pos + BLOCK, data.size())
		var start := n
		pcm.encode_s16(n * 2, pred)
		n += 1
		for i in range(pos + 4, end):
			var b := data[i]
			for half in 2:
				if n >= count or n - start >= PER_BLOCK:
					break
				var code := (b & 0x0F) if half == 0 else (b >> 4)
				var step: int = STEPS[index]
				var diff := step >> 3
				if code & 4:
					diff += step
				if code & 2:
					diff += step >> 1
				if code & 1:
					diff += step >> 2
				pred = clampi(pred - diff if code & 8 else pred + diff, -32768, 32767)
				index = clampi(index + int(MOVE[code]), 0, 88)
				pcm.encode_s16(n * 2, pred)
				n += 1
		pos = end
	if n != count:
		return {}
	return {"rate": rate, "pcm": pcm}


## A playable sound of the line ({} decoded: null).
static func stream(data: PackedByteArray) -> AudioStreamWAV:
	var d := decode(data)
	if d.is_empty():
		return null
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = int(d["rate"])
	s.stereo = false
	s.data = d["pcm"]
	return s
