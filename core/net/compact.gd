class_name Compact
extends RefCounted
## Arrays of numbers (a player's own state, NetPlayer.snapshot) in fewer bytes than var_to_bytes, which
## gives every number a 4-byte header: 656 bytes for one's own state at 100 players, with the others'
## brief states over the 1,392 a packet carries, so every snapshot went in two pieces. Here a small
## whole number is one byte, a float five, 0.0 one. Floats go as 32 bits (positions and speeds are
## 32-bit already; a timer or the stamina moves by under a millionth of itself).

const NIL := 0
const FALSE := 1
const TRUE := 2
const I8 := 3
const I16 := 4
const I32 := 5
const I64 := 6
const F32 := 7
const F0 := 8
const ARR := 9
const STR := 10
const BYTES := 11
const OTHER := 12
## Whole numbers 0..SMALL_MAX are their own byte, SMALL + n.
const SMALL := 64
const SMALL_MAX := 191


static func pack(v: Variant) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	_write(b, v)
	return b.data_array


## The value back; null for bytes that are not one (cut, or not ours).
static func unpack(data: PackedByteArray) -> Variant:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var ok := [true]
	var v: Variant = _read(b, ok)
	return v if ok[0] and b.get_position() == data.size() else null


static func _write(b: StreamPeerBuffer, v: Variant) -> void:
	match typeof(v):
		TYPE_NIL:
			b.put_u8(NIL)
		TYPE_BOOL:
			b.put_u8(TRUE if v else FALSE)
		TYPE_INT:
			var n: int = v
			if n >= 0 and n <= SMALL_MAX - SMALL:
				b.put_u8(SMALL + n)
			elif n >= -128 and n <= 127:
				b.put_u8(I8)
				b.put_8(n)
			elif n >= -32768 and n <= 32767:
				b.put_u8(I16)
				b.put_16(n)
			elif n >= -2147483648 and n <= 2147483647:
				b.put_u8(I32)
				b.put_32(n)
			else:
				b.put_u8(I64)
				b.put_64(n)
		TYPE_FLOAT:
			if v == 0.0:
				b.put_u8(F0)
			else:
				b.put_u8(F32)
				b.put_float(v)
		TYPE_ARRAY:
			var a: Array = v
			b.put_u8(ARR)
			b.put_u16(a.size())
			for x: Variant in a:
				_write(b, x)
		TYPE_STRING, TYPE_STRING_NAME:
			var s := String(v).to_utf8_buffer()
			b.put_u8(STR)
			b.put_u16(s.size())
			b.put_data(s)
		TYPE_PACKED_BYTE_ARRAY:
			b.put_u8(BYTES)
			b.put_u16((v as PackedByteArray).size())
			b.put_data(v)
		_:
			var raw := var_to_bytes(v)
			b.put_u8(OTHER)
			b.put_u16(raw.size())
			b.put_data(raw)


static func _read(b: StreamPeerBuffer, ok: Array) -> Variant:
	if b.get_available_bytes() < 1:
		ok[0] = false
		return null
	var tag := b.get_u8()
	if tag >= SMALL and tag <= SMALL_MAX:
		return tag - SMALL
	var need: int = {I8: 1, I16: 2, I32: 4, I64: 8, F32: 4, ARR: 2, STR: 2, BYTES: 2, OTHER: 2}.get(tag, 0)
	if b.get_available_bytes() < need:
		ok[0] = false
		return null
	match tag:
		NIL:
			return null
		FALSE:
			return false
		TRUE:
			return true
		I8:
			return b.get_8()
		I16:
			return b.get_16()
		I32:
			return b.get_32()
		I64:
			return b.get_64()
		F32:
			return b.get_float()
		F0:
			return 0.0
		ARR:
			var n := b.get_u16()
			var a := []
			for i in n:
				a.append(_read(b, ok))
				if not ok[0]:
					return null
			return a
		STR, BYTES, OTHER:
			var n := b.get_u16()
			if b.get_available_bytes() < n:
				ok[0] = false
				return null
			var raw: PackedByteArray = b.get_data(n)[1]
			if tag == STR:
				return raw.get_string_from_utf8()
			if tag == BYTES:
				return raw
			return bytes_to_var(raw)
	ok[0] = false
	return null
