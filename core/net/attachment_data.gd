class_name AttachmentData
extends Resource
## One weapon attachment's rules, one Resource file each (data/weapons/attachments/<id>.tres):
## where it goes on the gun and what it changes. Every number is a share of the bare gun's, so 1.0
## (or 0.0 for extra_share) changes nothing; Attachments multiplies the fitted ones together.
## The server and the owning client's prediction both read these (WeaponSim through Attachments).
## A new attachment is a new file here, its bit in Attachments.BITS, and its look in AttachmentModel.

## Its id (the item's translation is "item.<id>") and its bit on WeaponSim.mods (Attachments).
@export var id := ""
@export var bit := 0
## The slot it takes: one attachment a slot, a new one replaces the old ("muzzle", "grip",
## "magazine", "side").
@export var slot := "muzzle"
## The socket on the gun it is fitted to (AttachmentModel: a Marker3D of that name under the gun):
## "muzzle", "fore" (under the handguard), "side" (the handguard's right side), "mag" (the magazine,
## so a reload carries it).
@export var socket := "muzzle"
## The item's picture (assets/ui/items/<picture>.png).
@export var picture := ""

@export_group("Rules")
## How far the shot is heard, of the usual distance (a suppressor's 0.4).
@export_range(0.05, 1.0) var heard_share := 1.0
## The share of the upward kick kept (a compensator's, a grip's).
@export_range(0.1, 1.0) var kick_up_kept := 1.0
## The share of the side kick kept.
@export_range(0.1, 1.0) var kick_side_kept := 1.0
## The rounds added, of the magazine (an extended magazine's third), rounded up.
@export_range(0.0, 2.0) var extra_share := 0.0
## The time to raise the sights, of the gun's own (more than 1: slower).
@export_range(0.5, 1.5) var aim_time_share := 1.0
## The share of the hip-fire spread kept (a laser's).
@export_range(0.3, 1.0) var hip_spread_kept := 1.0
