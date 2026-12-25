class_name BriefState
extends RefCounted
## A player as everyone else needs them, in 47 bytes (the whole state, NetPlayer.snapshot, was 652,
## nearly all of it the loadout a player's own client alone needs; 8 players took 1.4 Mbit/s to every
## phone): where they are, how they look and what is in their hands. Read back into the array
## NetPlayer.snapshot gives, the loadout's place holding the short one Loadout.from_brief takes.

const SIZE := 47
const HEALS := ["", "bandage", "kit", "syringe", "pills"]


## One player's bytes (`p`: a NetPlayer; not named here, it would compile before the autoloads).
static func encode(p: Node) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	var at: Vector3 = p.global_position
	var v: Vector3 = p.velocity
	var l: Loadout = p.loadout
	var w: WeaponSim = l.current()
	b.put_32(p.peer_id)
	b.put_float(at.x)
	b.put_float(at.y)
	b.put_float(at.z)
	for c: float in [v.x, v.y, v.z]:
		b.put_16(clampi(roundi(c * 100.0), -32767, 32767))
	b.put_u16(roundi(wrapf(p.yaw, 0.0, TAU) / TAU * 65535.0))
	b.put_16(clampi(roundi(p.pitch / PI * 65534.0), -32767, 32767))
	var fall: int = 2 if p.in_plane else (1 if p.chute else (3 if p.freefall else 0))
	b.put_u8((1 if p.grounded else 0) | (2 if p.alive else 0) | (4 if p.knocked else 0) | (8 if p.vault_dive else 0) | (fall << 4) | (64 if w.ads > 0.5 else 0) | (128 if p.haven_left > 0.0 else 0))
	b.put_u8(p.stance())
	b.put_u8(clampi(roundi(p.hp * 2.0), 0, 255))
	b.put_8(clampi(roundi(p.lean * 100.0), -127, 127))
	b.put_u8(_scaled(p.slide_left, 100.0))
	b.put_u8(_scaled(p.vault_left, 100.0))
	b.put_u8(_scaled(p.vault_total, 100.0))
	b.put_u8(l.slot)
	b.put_u8(l.primary)
	b.put_u8(l.primary2 + 1)
	b.put_u8(_scaled(l.equip_left, 100.0))
	b.put_u8(maxi(HEALS.find(l.heal_kind), 0))
	b.put_u8(_scaled(l.heal_left, 20.0))
	b.put_u8(_scaled(l.cook, 40.0))
	b.put_u8(_scaled(l.throw_left, 100.0))
	b.put_u8((1 if l.cook_smoke else 0) | (2 if l.cook_flash else 0) | (4 if l.holstered else 0) | (8 if l.punch_side == 1 else 0)
		| (clampi(roundi(l.punch_left / Loadout.PUNCH_TIME * 15.0), 0, 15) << 4))
	b.put_u8(_scaled(w.reload_left, 40.0))
	b.put_u8(clampi(w.ammo, 0, 255))
	b.put_u8(int(p.armor_level) if p.armor > 0.0 else 0)
	b.put_u8(int(p.helmet_level) if p.helmet > 0.0 else 0)
	b.put_u8(l.pack)
	return b.data_array


static func _scaled(value: float, by: float) -> int:
	return clampi(roundi(value * by), 0, 255)


## Every player in `bytes`, each as a NetPlayer.snapshot array.
static func decode_all(bytes: PackedByteArray) -> Array:
	var out: Array = []
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	while b.get_available_bytes() >= SIZE:
		var id := b.get_32()
		var x := b.get_float()
		var y := b.get_float()
		var z := b.get_float()
		var vx := b.get_16() / 100.0
		var vy := b.get_16() / 100.0
		var vz := b.get_16() / 100.0
		var yaw := wrapf(b.get_u16() / 65535.0 * TAU, -PI, PI)
		var pitch := b.get_16() / 65534.0 * PI
		var flags := b.get_u8()
		var stance := b.get_u8()
		var hp := b.get_u8() / 2.0
		var lean := b.get_8() / 100.0
		var slide := b.get_u8() / 100.0
		var vault_left := b.get_u8() / 100.0
		var vault_total := b.get_u8() / 100.0
		var hands := [b.get_u8(), b.get_u8(), b.get_u8() - 1, b.get_u8() / 100.0, HEALS[mini(b.get_u8(), HEALS.size() - 1)], b.get_u8() / 20.0,
			b.get_u8() / 40.0, b.get_u8() / 100.0, b.get_u8(), b.get_u8() / 40.0, b.get_u8(), flags & 64 != 0]
		var armor := b.get_u8()
		var helmet := b.get_u8()
		hands.append(b.get_u8())
		var vault: Array = [vault_left, Vector3.ZERO, Vector3.ZERO, 0.0, 1 if flags & 8 != 0 else 0, vault_total] if vault_left > 0.0 else []
		out.append([id, x, y, z, vx, vy, vz, yaw, pitch, flags & 1, stance, hp, 1 if flags & 2 != 0 else 0, hands, slide, lean, vault,
			[100.0 if armor > 0 else 0.0, 100.0 if helmet > 0 else 0.0, armor, helmet, 0, 0.0, 0], (flags >> 4) & 3, [1 if flags & 4 != 0 else 0, 0.0, 1.0 if flags & 128 != 0 else 0.0], [0.0, 0.0], 0])
	return out
