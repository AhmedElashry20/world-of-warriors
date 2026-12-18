class_name Loadout
extends RefCounted
## The weapons a player carries and which one is in the hands: slot 0 the primary (one of the
## catalog's long guns, chosen by the player, changed at the next respawn), slot 1 the pistol
## (catalog entry 1), slot 2 a second long gun picked up off the ground (PUBG's two primaries;
## none at a respawn). The catalog is every weapon there is (`weapons`, one WeaponSim each); only
## the two carried ones are used and sent to clients. Stepped with the same input frames as WeaponSim, on the server and in client
## prediction. Switching takes the new weapon's equip_time, during which it cannot fire, aim or
## reload; a reload in progress is abandoned (the magazine stays as it was).
##
## Grenades: holding the grenade button pulls the pin and cooks it (the fuse runs in the hand;
## held for the whole fuse, it goes off there); letting go throws it. While cooking and for
## THROW_RECOVER after the throw the weapon cannot fire or aim. With SMOKE held the one pulled is a
## smoke grenade (PUBG's), from its own count.

const GRENADES := 2
const SMOKES := 1
const THROW_RECOVER := 0.45
## Healing (PUBG's): a bandage gives HEAL_BANDAGE over BANDAGE_TIME, a first-aid kit brings the
## player up to HEAL_CAP over KIT_TIME; neither above HEAL_CAP. While healing the weapon cannot be
## used; sprinting or jumping stops it (the item is kept). Carried up to the MAX counts; a respawn
## gives START_BANDAGES (none in a combat operation: found in the houses).
const HEAL_BANDAGE := 15.0
const BANDAGE_TIME := 4.0
const KIT_TIME := 6.0
const HEAL_CAP := 75.0
const MAX_BANDAGES := 10
## Grenades one can carry of each kind (picked up as loot in a combat operation, as PUBG's).
const MAX_GRENADES := 4
const MAX_SMOKES := 3
const MAX_FLASHES := 3
const MAX_KITS := 3
const START_BANDAGES := 2
## A syringe (the owner: "if the blood is low, the cure is a syringe that raises it"): the most
## the player carries, the time it takes to inject, and the health it brings the player up to
## (all the way: above a kit's HEAL_CAP). HEAL takes it first when carried.
const MAX_SYRINGES := 2
const SYRINGE_TIME := 5.0
const SYRINGE_TO := 100.0
## Pills (the owner: "pills, boosters he takes any time, that raise his energy"): BOOST takes one
## at any health, in PILL_TIME, adding PILL_BOOST to the energy (0..100, PUBG's boost bar). The
## energy runs down by BOOST_DRAIN a second, heals BOOST_REGEN a second while above 0 (up to
## the most health), and above BOOST_FAST makes the run BOOST_SPEED faster.
const MAX_PILLS := 5
const PILL_TIME := 2.0
const PILL_BOOST := 40.0
const BOOST_MAX := 100.0
## (0.6 until 2026-12-12: the owner's phone test, "the energy runs out"; a pill now lasts some
## 2 min 15 s, as PUBG's energy drink.)
const BOOST_DRAIN := 0.3
const BOOST_REGEN := 0.5
const BOOST_FAST := 60.0
const BOOST_SPEED := 1.06
## A backpack (PUBG's three levels; 0: none): each level carries more of each thing, added to the
## MAX counts above (bandages, first-aid kits, frags, smokes, flashes, syringes, pills).
const PACK_LEVELS := 3
const PACK_EXTRA := {
	"bandages": [0, 5, 10, 15], "kits": [0, 1, 2, 3], "grenades": [0, 1, 2, 3], "smokes": [0, 1, 1, 2],
	"flashes": [0, 1, 1, 2], "syringes": [0, 1, 2, 3], "pills": [0, 2, 4, 6],
}
const _BASE_MAX := {"bandages": MAX_BANDAGES, "kits": MAX_KITS, "grenades": MAX_GRENADES, "smokes": MAX_SMOKES,
	"flashes": MAX_FLASHES, "syringes": MAX_SYRINGES, "pills": MAX_PILLS}

var weapons: Array[WeaponSim] = []
var slot := 0
## Catalog index of the primary weapon, and the one chosen for the next life (-1: no change).
var primary := 0
## Catalog index of the second long gun (-1: none).
var primary2 := -1
## The slot asked for in the last input (see step).
var asked_last := 0
var next_primary := -1
## The primary chosen as the player's kit: a respawn hands it back after one picked up off the
## ground (server side).
var class_primary := 0
## Seconds until the weapon in the hands is ready.
var equip_left := 0.0
var grenades := GRENADES
var smokes := SMOKES
## Stun grenades (Call of Duty's flashbang), from their own count: FLASH with GRENADE.
const FLASHES := 1
var flashes := FLASHES
## The grenade cooking is a stun grenade.
var cook_flash := false
var bandages := START_BANDAGES
var kits := 0
var syringes := 0
var pills := 0
## The energy pills give (0..BOOST_MAX).
var boost := 0.0
## The backpack's level (0: none).
var pack := 0
## Seconds left of the healing under way (0: none), and which: "bandage", "kit", "syringe" or
## "pills".
var heal_left := 0.0
var heal_kind := ""
## The player's health now (set by its body before each step) and what heals it: on_heal.call(hp).
var hp_now := 100.0
## The body's leg is hurt, and it is bleeding (set by its body before each step, as hp_now).
var limb_hurt := false
var bleeding := false
## The body's steadiness on every weapon's cone (a hurt arm shakes it: Wow::Loadout::AimFactor).
var aim_factor := 1.0
var kick_factor := 1.0
var on_heal := Callable()
## The grenade cooking is a smoke.
var cook_smoke := false
## Seconds the grenade in the hand has been cooking (0: none in the hand; -1: the button must be
## released before the next one).
var cook := 0.0
## Seconds until the throwing arm is back on the weapon.
var throw_left := 0.0
## A gun mounted on a vehicle the player stands at (a technical's machine gun or rockets): in the
## hands instead of their own while there (Vehicle.gun; null: their own).
var mounted: WeaponSim = null
## The weapon put away (NetInput.HOLSTER): empty hands, the fists up. The trigger then punches:
## one every PUNCH_TIME, left and right in turn (PUBG's fists). Drawn again, the weapon takes its
## equip_time to come up.
var holstered := false
var punch_left := 0.0
var punch_side := 0
const PUNCH_TIME := 0.5
## A punch's damage and reach (from the eye to the body hit, m), and how square in front it must be
## (the cosine of the widest angle off the look).
const PUNCH_DAMAGE := 16.0
const PUNCH_REACH := 1.7
const PUNCH_CONE := 0.7


func _init(datas: Array = []) -> void:
	for d: WeaponData in datas:
		weapons.append(WeaponSim.new(d))
	if weapons.is_empty():
		weapons.append(WeaponSim.new())


func current() -> WeaponSim:
	if mounted:
		return mounted
	return weapons[held_index()]


## Catalog index of the weapon in the hands.
func held_index() -> int:
	if slot == 2 and primary2 >= 0:
		return primary2
	return primary if slot == 0 or weapons.size() < 2 else 1


## Chooses the primary weapon for the next life (any catalog entry but the pistol).
func choose_primary(index: int) -> void:
	if index >= 0 and index < weapons.size() and (index != 1 or weapons.size() == 1):
		next_primary = index


func is_equipping() -> bool:
	return equip_left > 0.0


## The weapon cannot be used: being drawn, a grenade in the hand or just thrown, or healing.
func is_busy() -> bool:
	return equip_left > 0.0 or cook > 0.0 or throw_left > 0.0 or heal_left > 0.0


## The most of `what` ("bandages", "kits", "grenades", "smokes", "flashes", "syringes", "pills")
## carried with the backpack worn.
func max_of(what: String) -> int:
	return int(_BASE_MAX[what]) + int(PACK_EXTRA[what][clampi(pack, 0, PACK_LEVELS)])


## How long using `kind` takes (seconds).
static func use_time(kind: String) -> float:
	match kind:
		"kit":
			return KIT_TIME
		"syringe":
			return SYRINGE_TIME
		"pills":
			return PILL_TIME
	return BANDAGE_TIME


## What HEAL would use now ("syringe", "kit", "bandage" or "" for nothing: not hurt enough, none
## carried). A syringe first: it brings the most back. A hurt leg (limb_hurt) takes a kit, even at
## full health: the kit mends it (Wow::Loadout::HealChoice's bLimbHurt).
func heal_choice() -> String:
	if syringes > 0 and hp_now < SYRINGE_TO:
		return "syringe"
	if limb_hurt and kits > 0:
		return "kit"
	if hp_now >= HEAL_CAP:
		# Not hurt enough to heal, but a bleeding is bound (Wow::Loadout's bBleeding).
		if bleeding:
			return "bandage" if bandages > 0 else ("kit" if kits > 0 else "")
		return ""
	if kits > 0 and hp_now < HEAL_CAP - HEAL_BANDAGE:
		return "kit"
	if bandages > 0:
		return "bandage"
	return "kit" if kits > 0 else ""


## Steps the healing: starts on HEAL, stops on a jump, a shot or a weapon change (`switched`),
## and on its end uses the item and heals (on_heal). Returns the item used this tick ("" none).
## (A push to sprint while healing is a walk, NetPlayer: the owner, Dec 17, "ميقدرش ياخد علاج وهو
## ماشي"; on the phone the stick past its ring is the sprint, and it stopped every bandage.)
func _step_heal(input: NetInput, dt: float, sprinting: bool, switched := false) -> String:
	if heal_left > 0.0:
		if sprinting or switched or input.has(NetInput.JUMP) or input.has(NetInput.FIRE):
			heal_left = 0.0
			heal_kind = ""
			return ""
		heal_left -= dt
		if heal_left > 0.0:
			return ""
		heal_left = 0.0
		var used := heal_kind
		heal_kind = ""
		if used == "pills":
			if pills <= 0:
				return ""
			pills -= 1
			boost = minf(boost + PILL_BOOST, BOOST_MAX)
			return used
		var to := minf(hp_now + HEAL_BANDAGE, HEAL_CAP)
		match used:
			"kit":
				if kits <= 0:
					return ""
				kits -= 1
				to = HEAL_CAP
			"syringe":
				if syringes <= 0:
					return ""
				syringes -= 1
				to = SYRINGE_TO
			_:
				if bandages <= 0:
					return ""
				bandages -= 1
		if on_heal.is_valid():
			on_heal.call(maxf(to, hp_now))
		return used
	if (input.has(NetInput.HEAL) or input.has(NetInput.BOOST)) and not sprinting and cook == 0.0 and throw_left <= 0.0:
		var pick := heal_choice() if input.has(NetInput.HEAL) else ("pills" if pills > 0 and boost < BOOST_MAX - 1.0 else "")
		if pick != "":
			heal_kind = pick
			heal_left = use_time(pick)
			current().reload_left = 0.0
	return ""


## The energy runs down over `dt`; returns the health it gives back meanwhile (BOOST_REGEN a
## second while there is any).
func step_boost(dt: float) -> float:
	if boost <= 0.0:
		return 0.0
	var had := boost
	boost = maxf(boost - BOOST_DRAIN * dt, 0.0)
	return BOOST_REGEN * dt * (1.0 if boost > 0.0 else had / maxf(BOOST_DRAIN * dt, 0.0001))


## The run's speed factor the energy gives (BOOST_SPEED above BOOST_FAST, else 1).
func boost_speed() -> float:
	return BOOST_SPEED if boost > BOOST_FAST else 1.0


## Full ammo in every weapon (respawn). The weapon in the hands stays there, ready.
func refill() -> void:
	if next_primary >= 0:
		class_primary = next_primary
		next_primary = -1
	primary = class_primary
	primary2 = -1
	if slot == 2:
		slot = 0
	for w in weapons:
		w.refill()
	equip_left = 0.0
	heal_left = 0.0
	heal_kind = ""
	bandages = START_BANDAGES
	kits = 0
	syringes = 0
	pills = 0
	boost = 0.0
	pack = 0
	grenades = GRENADES
	smokes = SMOKES
	flashes = FLASHES
	cook = 0.0
	throw_left = 0.0


## As WeaponSim.step, plus "switched": true on the tick the weapon changes and "throw": the
## seconds the grenade cooked, on the tick one leaves the hand; "pin": true when one is pulled.
func step(input: NetInput, dt: float, speed: float, grounded: bool, sprinting: bool, run_speed: float, seed_base: int) -> Dictionary:
	if mounted:
		# At a mounted gun: only it, steady (no switching, healing or grenades).
		var out_m := mounted.step(input, dt, 0.0, true, false, run_speed, seed_base)
		out_m["switched"] = false
		return out_m
	var asked := 1 if input.has(NetInput.SECONDARY) and weapons.size() > 1 else (2 if input.has(NetInput.WEAPON2) and primary2 >= 0 else 0)
	# The weapon changes when the player changes what they ask for, not every tick it differs: a
	# gun picked up is put in the hands by the server (take), and the client's request only catches
	# up a round trip later, it must not pull it straight back out.
	var wanted := slot
	if asked != asked_last:
		wanted = asked
		asked_last = asked
	# A long gun with nothing left to fire stays put away: the other long gun, else the pistol, is
	# in the hands (a combat operation starts so; any empty gun does the same).
	if wanted == 0 and primary_empty() and weapons.size() > 1:
		wanted = 2 if primary2 >= 0 and not _empty(primary2) else 1
	elif wanted == 2 and _empty(primary2) and weapons.size() > 1:
		wanted = 0 if not primary_empty() else 1
	var switched := false
	if wanted != slot:
		var old := current()
		old.reload_left = 0.0
		old.ads = 0.0
		old.burst = 0
		slot = wanted
		equip_left = current().data.equip_time
		switched = true
	var want_fists := input.has(NetInput.HOLSTER)
	if want_fists != holstered:
		holstered = want_fists
		var w := current()
		w.reload_left = 0.0
		w.ads = 0.0
		w.burst = 0
		if not holstered:
			equip_left = w.data.equip_time
		switched = true
	punch_left = maxf(punch_left - dt, 0.0)
	var healed := _step_heal(input, dt, sprinting, switched)
	current().aim_factor = aim_factor
	current().kick_factor = kick_factor
	var thrown := -1.0
	var pulled := false
	throw_left = maxf(throw_left - dt, 0.0)
	if cook > 0.0:
		cook += dt
		if not input.has(NetInput.GRENADE) or cook >= GrenadeSim.FUSE:
			thrown = minf(cook, GrenadeSim.FUSE)
			# Gone off in the hand with the button still down: it must be let go before the next.
			cook = -1.0 if input.has(NetInput.GRENADE) else 0.0
			if cook_flash:
				flashes -= 1
			elif cook_smoke:
				smokes -= 1
			else:
				grenades -= 1
			throw_left = THROW_RECOVER
	elif cook < 0.0:
		if not input.has(NetInput.GRENADE):
			cook = 0.0
	elif input.has(NetInput.GRENADE) and (flashes if input.has(NetInput.FLASH) else (smokes if input.has(NetInput.SMOKE) else grenades)) > 0 \
			and throw_left <= 0.0 and not sprinting:
		# Pin out: a reload in progress is dropped, the aim comes down.
		cook = dt
		cook_flash = input.has(NetInput.FLASH)
		cook_smoke = input.has(NetInput.SMOKE) and not cook_flash
		current().reload_left = 0.0
		pulled = true
	var out: Dictionary
	var punched := false
	if holstered and not is_busy():
		# Empty hands: the weapon (put away) only settles; the trigger throws a punch.
		var away := NetInput.new()
		away.yaw = input.yaw
		away.pitch = input.pitch
		away.buttons = input.buttons & ~(NetInput.FIRE | NetInput.AIM | NetInput.RELOAD)
		out = current().step(away, dt, speed, grounded, sprinting, run_speed, seed_base)
		if input.has(NetInput.FIRE) and punch_left <= 0.0:
			punch_left = PUNCH_TIME
			punch_side = 1 - punch_side
			punched = true
	elif is_busy():
		equip_left = maxf(equip_left - dt, 0.0)
		# Drawing or throwing: the weapon only settles (spread, recoil); trigger, aim and reload wait.
		var held := NetInput.new()
		held.yaw = input.yaw
		held.pitch = input.pitch
		held.buttons = input.buttons & ~(NetInput.FIRE | NetInput.AIM | NetInput.RELOAD)
		out = current().step(held, dt, speed, grounded, sprinting, run_speed, seed_base)
		# A trigger held through the draw does not fire a semi-automatic the moment it is ready.
		if input.has(NetInput.FIRE):
			current().burst = maxi(current().burst, 1)
	else:
		out = current().step(input, dt, speed, grounded, sprinting, run_speed, seed_base)
	out["switched"] = switched
	if healed != "":
		out["healed"] = healed
	if thrown >= 0.0:
		out["throw"] = thrown
		out["throw_smoke"] = cook_smoke
		out["throw_flash"] = cook_flash
	if pulled:
		out["pin"] = true
	if punched:
		out["punch"] = true
	return out


## The fields to_array() sends before the carried weapons.
const FIXED := 23


func to_array() -> Array:
	var a := [slot, equip_left, grenades, cook, throw_left, primary, smokes, cook_smoke, primary2, asked_last, bandages, kits, heal_left, heal_kind, flashes, cook_flash,
		syringes, pills, boost, pack, holstered, punch_left, punch_side]
	for i in _carried():
		a.append(weapons[i].to_array())
	return a


func from_array(a: Array) -> void:
	if a.size() < FIXED:
		return
	var second := clampi(int(a[8]), -1, weapons.size() - 1)
	var keep := primary2
	primary2 = second
	if a.size() != FIXED + _carried().size():
		primary2 = keep
		return
	slot = clampi(int(a[0]), 0, 2 if primary2 >= 0 else mini(weapons.size(), 2) - 1)
	equip_left = a[1]
	grenades = a[2]
	cook = a[3]
	throw_left = a[4]
	primary = clampi(int(a[5]), 0, weapons.size() - 1)
	smokes = a[6]
	cook_smoke = a[7]
	var carried := _carried()
	for i in carried.size():
		weapons[carried[i]].from_array(a[FIXED + i])
	asked_last = int(a[9])
	bandages = int(a[10])
	kits = int(a[11])
	heal_left = float(a[12])
	heal_kind = String(a[13])
	flashes = int(a[14])
	cook_flash = bool(a[15])
	syringes = int(a[16])
	pills = int(a[17])
	boost = float(a[18])
	pack = int(a[19])
	holstered = bool(a[20])
	punch_left = float(a[21])
	punch_side = int(a[22])


## Another player's hands as BriefState reads them: what their body shows, not what they carry:
## [slot, primary, primary2, equip_left, heal_kind, heal_left, cook, throw_left, cook flags,
## held weapon's reload_left, ammo, aimed, pack].
func from_brief(a: Array) -> void:
	primary = clampi(int(a[1]), 0, weapons.size() - 1)
	primary2 = clampi(int(a[2]), -1, weapons.size() - 1)
	slot = clampi(int(a[0]), 0, 2 if primary2 >= 0 else mini(weapons.size(), 2) - 1)
	equip_left = a[3]
	heal_kind = a[4]
	heal_left = a[5]
	cook = a[6]
	throw_left = a[7]
	cook_smoke = int(a[8]) & 1 != 0
	cook_flash = int(a[8]) & 2 != 0
	# (The fists: put away, which hand, and how far into a punch in 16ths: BriefState.)
	holstered = int(a[8]) & 4 != 0
	punch_side = 1 if int(a[8]) & 8 != 0 else 0
	punch_left = float((int(a[8]) >> 4) & 15) / 15.0 * PUNCH_TIME
	pack = int(a[12])
	var held := weapons[held_index()]
	held.reload_left = a[9]
	held.ammo = int(a[10])
	held.ads = 1.0 if a[11] else 0.0


## Empties the long gun and puts the pistol in the hands (a combat operation starts with the
## pistol only: long guns are found in the houses).
func strip_primary() -> void:
	primary2 = -1
	bandages = 0
	kits = 0
	syringes = 0
	pills = 0
	boost = 0.0
	pack = 0
	weapons[primary].ammo = 0
	weapons[primary].reserve = 0
	if weapons.size() > 1:
		slot = 1
	equip_left = 0.0


## Takes something out of the backpack to leave on the ground (as PUBG's inventory): "gun1" or
## "gun2" (the first or second long gun, with its rounds; the pistol is kept), "bandage" (a roll of
## up to BANDAGE_DROP), "kit", "syringe" or "pills" (up to PILL_DROP). Returns [kind, count] for
## the meds and [catalog index, ammo,
## reserve] for a gun; [] when there is none, or while a bandage or kit is being put on.
const BANDAGE_DROP := 3
const PILL_DROP := 2
func drop(what: String) -> Array:
	if heal_left > 0.0:
		return []
	match what:
		"gun1", "gun2":
			var index := primary if what == "gun1" else primary2
			if _empty(index) and not (what == "gun2" and index >= 0):
				return []
			var w := weapons[index]
			var out := [index, w.ammo, w.reserve]
			w.reload_left = 0.0
			var in_hands := (slot == 0) if what == "gun1" else (slot == 2)
			if what == "gun1":
				w.ammo = 0
				w.reserve = 0
			else:
				primary2 = -1
			# Out of the hands: the other long gun if it has rounds, else the pistol.
			if in_hands:
				slot = 2 if what == "gun1" and primary2 >= 0 else (0 if what == "gun2" and not _empty(primary) else mini(weapons.size(), 2) - 1)
				equip_left = current().data.equip_time
			return out
		"bandage":
			if bandages <= 0:
				return []
			var n := mini(bandages, BANDAGE_DROP)
			bandages -= n
			return ["bandage", n]
		"kit":
			if kits <= 0:
				return []
			kits -= 1
			return ["kit", 1]
		"syringe":
			if syringes <= 0:
				return []
			syringes -= 1
			return ["syringe", 1]
		"pills":
			if pills <= 0:
				return []
			var n := mini(pills, PILL_DROP)
			pills -= n
			return ["pills", n]
	return []


## True when the long gun has nothing left to fire.
func primary_empty() -> bool:
	return _empty(primary)


func _empty(index: int) -> bool:
	return index < 0 or (weapons[index].ammo == 0 and weapons[index].reserve == 0)


## Picks up a long gun off the ground: catalog entry `kind` with `ammo` in the magazine and
## `reserve` spare, into the hands (drawn: equip time). As PUBG: into an empty slot (the first
## long gun's if it has nothing to fire, else the second's if there is none); with both full, in
## place of the long gun in the hands (the first when the pistol is). The same gun as one carried
## takes that one's place. Returns what was dropped for it: [kind, ammo, reserve] (the old gun as
## it was; kind -1: nothing).
func take(kind: int, ammo: int, reserve: int) -> Array:
	kind = clampi(kind, 0, weapons.size() - 1)
	var into := 0
	if kind == primary2:
		into = 2
	elif kind == primary or primary_empty():
		into = 0
	elif primary2 < 0 and weapons.size() > 1:
		into = 2
	elif slot == 2:
		into = 2
	var was := primary2 if into == 2 else primary
	var dropped := [-1, 0, 0]
	# The attachments go over to the gun taken (PUBG's: they move to the new one); none else.
	var moved := 0
	if was >= 0:
		var old := weapons[was]
		dropped = [was, old.ammo, old.reserve]
		old.reload_left = 0.0
		moved = old.mods
		if was != kind:
			old.mods = 0
	if into == 2:
		primary2 = kind
	else:
		primary = kind
	var w := weapons[kind]
	if was != kind:
		w.mods = moved
	w.refill()
	w.ammo = clampi(ammo, 0, w.magazine())
	w.reserve = maxi(reserve, 0)
	slot = into
	equip_left = w.data.equip_time
	return dropped


## Catalog indices of the weapons carried: the primary, then the pistol.
func _carried() -> Array[int]:
	var out: Array[int] = [primary]
	if weapons.size() > 1:
		out.append(1)
	if primary2 >= 0:
		out.append(primary2)
	return out
