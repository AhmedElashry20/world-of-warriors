class_name Attachments
extends RefCounted
## Weapon attachments (PUBG's), as bits on a held weapon (WeaponSim.mods), one of each slot:
##   the muzzle: a SUPPRESSOR (the shot is quieter: heard over SUPPRESSED_REACH of the usual reach,
##     and not marked for the other side) or a COMPENSATOR (COMPENSATOR_KICK of the kick, up and
##     to the side);
##   the magazine: an EXTENDED magazine (a third more rounds, rounded up: 30 → 40, 15 → 20);
##   the grip: a vertical GRIP (GRIP_KICK of the upward kick);
##   the side rail: a LASER (LASER_HIP of the hip-fire spread).
## Each one's numbers and its slot are its Resource file (AttachmentData, DIR).
## Pure rules, no nodes: the server and the owning client's prediction agree. The numbers are in
## data/export (tools/export_neutral.gd) for the M5 Pro's engine.

const SUPPRESSOR := 1
const COMPENSATOR := 2
const EXTENDED := 4
const GRIP := 8
const LASER := 16
const MUZZLE := SUPPRESSOR | COMPENSATOR
## Every attachment's bit, in the order they are shown.
const BITS: Array[int] = [SUPPRESSOR, COMPENSATOR, EXTENDED, GRIP, LASER]

## Each attachment is one Resource file (AttachmentData) in this folder, named by its id: what it
## changes is set there (no script edit). The constants below are what they are when a file is
## missing.
const DIR := "res://data/weapons/attachments/"
const SUPPRESSED_REACH := 0.4
const COMPENSATOR_KICK := 0.75
const GRIP_KICK := 0.85
const EXTENDED_SHARE := 1.0 / 3.0
const LASER_HIP := 0.7

## Each attachment's id (its file, its item's translation) by bit.
const IDS := {SUPPRESSOR: "suppressor", COMPENSATOR: "compensator", EXTENDED: "extended_mag", GRIP: "vertical_grip", LASER: "laser"}

static var _data := {}
## The fitted attachments' shares multiplied together, worked out once for every set of bits (the
## weapon's step reads them each shot and each frame: an array index, no lookups).
static var _up: PackedFloat32Array
static var _side: PackedFloat32Array
static var _aim: PackedFloat32Array
static var _hip: PackedFloat32Array
static var _built := false


## Attachment `bit`'s rules: its file, else the defaults above.
static func of(bit: int) -> AttachmentData:
	if _data.has(bit):
		return _data[bit]
	var id: String = IDS.get(bit, "")
	var d: AttachmentData = null
	var path := DIR + id + ".tres"
	if id != "" and ResourceLoader.exists(path):
		d = load(path) as AttachmentData
	if d == null:
		d = _fallback(bit, id)
	_data[bit] = d
	return d


static func _fallback(bit: int, id: String) -> AttachmentData:
	var d := AttachmentData.new()
	d.id = id
	d.bit = bit
	match bit:
		SUPPRESSOR:
			d.heard_share = SUPPRESSED_REACH
		COMPENSATOR:
			d.kick_up_kept = COMPENSATOR_KICK
			d.kick_side_kept = COMPENSATOR_KICK
		EXTENDED:
			d.slot = "magazine"
			d.socket = "mag"
			d.extra_share = EXTENDED_SHARE
		GRIP:
			d.slot = "grip"
			d.socket = "fore"
			d.kick_up_kept = GRIP_KICK
		LASER:
			d.slot = "side"
			d.socket = "side"
			d.hip_spread_kept = LASER_HIP
	return d


## Attachment `id`'s rules (null for an id that is none).
static func by_id(id: String) -> AttachmentData:
	for bit: int in IDS:
		if IDS[bit] == id:
			return of(bit)
	return null


## One number of attachment `id`'s file (a property of AttachmentData), else `fallback`.
static func number(id: String, key: String, fallback: float) -> float:
	var d := by_id(id)
	if d == null:
		return fallback
	var v: Variant = d.get(key)
	return float(v) if v is float or v is int else fallback


## Forgets what was read (a test that changes a file's numbers).
static func reload() -> void:
	_data.clear()
	_built = false


static func _tables() -> void:
	_built = true
	var every := 0
	for b: int in BITS:
		every |= b
	_up = PackedFloat32Array()
	_side = PackedFloat32Array()
	_aim = PackedFloat32Array()
	_hip = PackedFloat32Array()
	for mods in every + 1:
		var up := 1.0
		var side := 1.0
		var aim := 1.0
		var hip := 1.0
		for b: int in BITS:
			if mods & b:
				var d := of(b)
				up *= d.kick_up_kept
				side *= d.kick_side_kept
				aim *= d.aim_time_share
				hip *= d.hip_spread_kept
		_up.append(up)
		_side.append(side)
		_aim.append(aim)
		_hip.append(hip)


static func _at(table: int, mods: int) -> float:
	if not _built:
		_tables()
	if mods < 0 or mods >= _up.size():
		return 1.0
	match table:
		0:
			return _up[mods]
		1:
			return _side[mods]
		2:
			return _aim[mods]
	return _hip[mods]


static func suppressed_reach() -> float:
	return of(SUPPRESSOR).heard_share


static func compensator_kick() -> float:
	return of(COMPENSATOR).kick_up_kept


static func grip_kick() -> float:
	return of(GRIP).kick_up_kept


static func extended_share() -> float:
	return of(EXTENDED).extra_share


## A magazine of `base` rounds with these attachments.
static func magazine(base: int, mods: int) -> int:
	# (A hair under, so a third of 30 is 10 and not 11 from the share's last decimal.)
	return base + (ceili(base * extended_share() - 0.0001) if mods & EXTENDED else 0)


## The share of the time to raise the sights (the fitted attachments' aim_time_share).
static func aim_time(mods: int) -> float:
	return _at(2, mods)


## The share of the hip-fire spread kept (a laser's).
static func hip_spread(mods: int) -> float:
	return _at(3, mods)


## The share of the upward kick kept.
static func kick_up(mods: int) -> float:
	return _at(0, mods)


## The share of the side kick kept.
static func kick_side(mods: int) -> float:
	return _at(1, mods)


## `mods` with attachment `bit` fitted: it replaces the one in its slot (a muzzle the other muzzle).
static func fit(mods: int, bit: int) -> int:
	return (mods & ~slot_bits(bit)) | bit


## The bits that share attachment `bit`'s slot (itself among them).
static func slot_bits(bit: int) -> int:
	var slot := of(bit).slot
	var bits := 0
	for b: int in BITS:
		if of(b).slot == slot:
			bits |= b
	return bits


## The numbers, for data/export.
static func table() -> Dictionary:
	var t := {}
	for b: int in BITS:
		var d := of(b)
		t[d.id] = {"bit": b, "slot": d.slot, "socket": d.socket, "heard_share": d.heard_share,
			"kick_up": d.kick_up_kept, "kick_side": d.kick_side_kept, "extra_share": d.extra_share,
			"aim_time": d.aim_time_share, "hip_spread": d.hip_spread_kept}
	return t
