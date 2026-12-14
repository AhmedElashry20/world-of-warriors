class_name Attachments
extends RefCounted
## Weapon attachments (PUBG's), as bits on a held weapon (WeaponSim.mods), one of each slot:
##   the muzzle: a SUPPRESSOR (the shot is quieter: heard over SUPPRESSED_REACH of the usual reach,
##     and not marked for the other side) or a COMPENSATOR (COMPENSATOR_KICK of the kick, up and
##     to the side);
##   the magazine: an EXTENDED magazine (a third more rounds, rounded up: 30 → 40, 15 → 20);
##   the grip: a vertical GRIP (GRIP_KICK of the upward kick).
## Pure rules, no nodes: the server and the owning client's prediction agree. The numbers are in
## data/export (tools/export_neutral.gd) for the M5 Pro's engine.

const SUPPRESSOR := 1
const COMPENSATOR := 2
const EXTENDED := 4
const GRIP := 8
const MUZZLE := SUPPRESSOR | COMPENSATOR

## The numbers are in data/weapons/attachments.json (changed there, no script edit); these are what
## they are when the file is missing or leaves one out.
const PATH := "res://data/weapons/attachments.json"
const SUPPRESSED_REACH := 0.4
const COMPENSATOR_KICK := 0.75
const GRIP_KICK := 0.85
const EXTENDED_SHARE := 1.0 / 3.0

static var _cfg := {}
static var _read := false


## One number of the data file: `key` of attachment `id`, else `fallback`.
static func number(id: String, key: String, fallback: float) -> float:
	if not _read:
		_read = true
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cfg = d
	var a: Variant = _cfg.get(id)
	return float((a as Dictionary).get(key, fallback)) if a is Dictionary else fallback


static func suppressed_reach() -> float:
	return number("suppressor", "heard_share", SUPPRESSED_REACH)


static func compensator_kick() -> float:
	return number("compensator", "kick_kept", COMPENSATOR_KICK)


static func grip_kick() -> float:
	return number("vertical_grip", "kick_up_kept", GRIP_KICK)


static func extended_share() -> float:
	return number("extended_mag", "extra_share", EXTENDED_SHARE)

## Each attachment's id (for items and translations) by bit.
const IDS := {SUPPRESSOR: "suppressor", COMPENSATOR: "compensator", EXTENDED: "extended_mag", GRIP: "vertical_grip"}


## A magazine of `base` rounds with these attachments.
static func magazine(base: int, mods: int) -> int:
	# (A hair under, so a third of 30 is 10 and not 11 from the share's last decimal.)
	return base + (ceili(base * extended_share() - 0.0001) if mods & EXTENDED else 0)


## The share of the upward kick kept.
static func kick_up(mods: int) -> float:
	return (compensator_kick() if mods & COMPENSATOR else 1.0) * (grip_kick() if mods & GRIP else 1.0)


## The share of the side kick kept.
static func kick_side(mods: int) -> float:
	return compensator_kick() if mods & COMPENSATOR else 1.0


## `mods` with attachment `bit` fitted: a muzzle replaces the other muzzle.
static func fit(mods: int, bit: int) -> int:
	if bit & MUZZLE:
		mods &= ~MUZZLE
	return mods | bit


## The numbers, for data/export.
static func table() -> Dictionary:
	return {"suppressor": {"bit": SUPPRESSOR, "slot": "muzzle", "heard_share": suppressed_reach()},
		"compensator": {"bit": COMPENSATOR, "slot": "muzzle", "kick_up": compensator_kick(), "kick_side": compensator_kick()},
		"extended_mag": {"bit": EXTENDED, "slot": "magazine", "extra_share": extended_share()},
		"vertical_grip": {"bit": GRIP, "slot": "grip", "kick_up": grip_kick()}}
