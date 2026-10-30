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
## Seconds left of the healing under way (0: none), and which: "bandage" or "kit".
var heal_left := 0.0
var heal_kind := ""
## The player's health now (set by its body before each step) and what heals it: on_heal.call(hp).
var hp_now := 100.0
var on_heal := Callable()
## The grenade cooking is a smoke.
var cook_smoke := false
## Seconds the grenade in the hand has been cooking (0: none in the hand; -1: the button must be
## released before the next one).
var cook := 0.0
## Seconds until the throwing arm is back on the weapon.
var throw_left := 0.0


func _init(datas: Array = []) -> void:
	for d: WeaponData in datas:
		weapons.append(WeaponSim.new(d))
	if weapons.is_empty():
		weapons.append(WeaponSim.new())


func current() -> WeaponSim:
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


## What HEAL would use now ("kit", "bandage" or "" for nothing: not hurt enough, none carried).
func heal_choice() -> String:
	if hp_now >= HEAL_CAP:
		return ""
	if kits > 0 and hp_now < HEAL_CAP - HEAL_BANDAGE:
		return "kit"
	if bandages > 0:
		return "bandage"
	return "kit" if kits > 0 else ""


## Steps the healing: starts on HEAL, stops on sprint or jump, and on its end uses the item and
## heals (on_heal). Returns the item used this tick ("" none).
func _step_heal(input: NetInput, dt: float, sprinting: bool) -> String:
	if heal_left > 0.0:
		if sprinting or input.has(NetInput.JUMP):
			heal_left = 0.0
			heal_kind = ""
			return ""
		heal_left -= dt
		if heal_left > 0.0:
			return ""
		heal_left = 0.0
		var used := heal_kind
		heal_kind = ""
		var to := HEAL_CAP if used == "kit" else minf(hp_now + HEAL_BANDAGE, HEAL_CAP)
		if used == "kit":
			kits -= 1
		else:
			bandages -= 1
		if on_heal.is_valid():
			on_heal.call(maxf(to, hp_now))
		return used
	if input.has(NetInput.HEAL) and not sprinting and cook == 0.0 and throw_left <= 0.0:
		var pick := heal_choice()
		if pick != "":
			heal_kind = pick
			heal_left = KIT_TIME if pick == "kit" else BANDAGE_TIME
			current().reload_left = 0.0
	return ""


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
	grenades = GRENADES
	smokes = SMOKES
	flashes = FLASHES
	cook = 0.0
	throw_left = 0.0


## As WeaponSim.step, plus "switched": true on the tick the weapon changes and "throw": the
## seconds the grenade cooked, on the tick one leaves the hand; "pin": true when one is pulled.
func step(input: NetInput, dt: float, speed: float, grounded: bool, sprinting: bool, run_speed: float, seed_base: int) -> Dictionary:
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
	var healed := _step_heal(input, dt, sprinting)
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
	if is_busy():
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
	return out


## The fields to_array() sends before the carried weapons.
const FIXED := 16


func to_array() -> Array:
	var a := [slot, equip_left, grenades, cook, throw_left, primary, smokes, cook_smoke, primary2, asked_last, bandages, kits, heal_left, heal_kind, flashes, cook_flash]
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


## Empties the long gun and puts the pistol in the hands (a combat operation starts with the
## pistol only: long guns are found in the houses).
func strip_primary() -> void:
	primary2 = -1
	bandages = 0
	kits = 0
	weapons[primary].ammo = 0
	weapons[primary].reserve = 0
	if weapons.size() > 1:
		slot = 1
	equip_left = 0.0


## Takes something out of the backpack to leave on the ground (as PUBG's inventory): "gun1" or
## "gun2" (the first or second long gun, with its rounds; the pistol is kept), "bandage" (a roll of
## up to BANDAGE_DROP) or "kit". Returns [kind, count] for the meds and [catalog index, ammo,
## reserve] for a gun; [] when there is none, or while a bandage or kit is being put on.
const BANDAGE_DROP := 3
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
	if was >= 0:
		var old := weapons[was]
		dropped = [was, old.ammo, old.reserve]
		old.reload_left = 0.0
	if into == 2:
		primary2 = kind
	else:
		primary = kind
	var w := weapons[kind]
	w.refill()
	w.ammo = clampi(ammo, 0, w.data.magazine)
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
