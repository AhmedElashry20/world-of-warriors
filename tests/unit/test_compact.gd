extends TestCase
## Compact: a player's own state in fewer bytes than var_to_bytes, read back the same.

const STATE := [123456789, -486.33273, 269.0, -239.24132, 30.466619, 0.0, 9.786988, -2.4628394, 0.0, 1, 0, 100.0, 1,
	[0, 0.0, 2, 0.0, 0.0, 0, 1, 0.0, -1, 0, 3, 1, 0.0, "", 0, 0.0, 0, 0, 0.0, 1, [30, 90, 0, 1], [7, 21, 0, 0]],
	0.0, 0.0, [], [100.0, 100.0, 2, 1, 0, 0.0, 0], 2, [0, 0.0], [0.0, 0.0, 80.123456, 0, 0.0], 4211]


func test_round_trip_same_state() -> void:
	var back: Variant = Compact.unpack(Compact.pack(STATE))
	check(back is Array and NetPlayer.same_state(STATE, back), "the state back, numbers within a thousandth")


func test_types_kept() -> void:
	var back: Array = Compact.unpack(Compact.pack([0, 0.0, 7, 7.5, -3, 300, -70000, 5000000000, "نمر", true, null, PackedByteArray([1, 2])]))
	check(back[0] is int and back[1] is float and back[2] is int and back[3] is float, "whole numbers stay whole, floats float")
	check(back[4] == -3 and back[5] == 300 and back[6] == -70000 and back[7] == 5000000000, "negative, 16, 32 and 64-bit ones")
	check(back[8] == "نمر" and back[9] == true and back[10] == null and back[11] == PackedByteArray([1, 2]), "text, bool, null, bytes")


func test_smaller() -> void:
	var a := Compact.pack(STATE).size()
	var b := var_to_bytes(STATE).size()
	check(a * 2 < b, "under half of var_to_bytes (%d against %d bytes)" % [a, b])


func test_cut_or_junk_is_null() -> void:
	var full := Compact.pack(STATE)
	check(Compact.unpack(full.slice(0, full.size() - 3)) == null, "cut bytes: nothing")
	check(Compact.unpack(PackedByteArray([250, 1, 2])) == null, "an unknown tag: nothing")
	check(Compact.unpack(full + PackedByteArray([0])) == null, "a byte too many: nothing")
