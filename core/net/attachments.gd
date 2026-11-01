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

const SUPPRESSED_REACH := 0.4
const COMPENSATOR_KICK := 0.75
const GRIP_KICK := 0.85
const EXTENDED_SHARE := 1.0 / 3.0

## Each attachment's id (for items and translations) by bit.
const IDS := {SUPPRESSOR: "suppressor", COMPENSATOR: "compensator", EXTENDED: "extended_mag", GRIP: "vertical_grip"}


## A magazine of `base` rounds with these attachments.
static func magazine(base: int, mods: int) -> int:
	return base + (ceili(base * EXTENDED_SHARE) if mods & EXTENDED else 0)


## The share of the upward kick kept.
static func kick_up(mods: int) -> float:
	return (COMPENSATOR_KICK if mods & COMPENSATOR else 1.0) * (GRIP_KICK if mods & GRIP else 1.0)


## The share of the side kick kept.
static func kick_side(mods: int) -> float:
	return COMPENSATOR_KICK if mods & COMPENSATOR else 1.0


## `mods` with attachment `bit` fitted: a muzzle replaces the other muzzle.
static func fit(mods: int, bit: int) -> int:
	if bit & MUZZLE:
		mods &= ~MUZZLE
	return mods | bit


## The numbers, for data/export.
static func table() -> Dictionary:
	return {"suppressor": {"bit": SUPPRESSOR, "slot": "muzzle", "heard_share": SUPPRESSED_REACH},
		"compensator": {"bit": COMPENSATOR, "slot": "muzzle", "kick_up": COMPENSATOR_KICK, "kick_side": COMPENSATOR_KICK},
		"extended_mag": {"bit": EXTENDED, "slot": "magazine", "extra_share": EXTENDED_SHARE},
		"vertical_grip": {"bit": GRIP, "slot": "grip", "kick_up": GRIP_KICK}}
