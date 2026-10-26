class_name Loadout
extends RefCounted
## The weapons a player carries and which one is in the hands: slot 0 the primary (one of the
## catalog's long guns, chosen by the player, changed at the next respawn), slot 1 the pistol
## (catalog entry 1). The catalog is every weapon there is (`weapons`, one WeaponSim each); only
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

var weapons: Array[WeaponSim] = []
var slot := 0
## Catalog index of the primary weapon, and the one chosen for the next life (-1: no change).
var primary := 0
var next_primary := -1
## The primary chosen as the player's kit: a respawn hands it back after one picked up off the
## ground (server side).
var class_primary := 0
## Seconds until the weapon in the hands is ready.
var equip_left := 0.0
var grenades := GRENADES
var smokes := SMOKES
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
	return primary if slot == 0 or weapons.size() < 2 else 1


## Chooses the primary weapon for the next life (any catalog entry but the pistol).
func choose_primary(index: int) -> void:
	if index >= 0 and index < weapons.size() and (index != 1 or weapons.size() == 1):
		next_primary = index


func is_equipping() -> bool:
	return equip_left > 0.0


## The weapon cannot be used: being drawn, or a grenade in the hand or just thrown.
func is_busy() -> bool:
	return equip_left > 0.0 or cook > 0.0 or throw_left > 0.0


## Full ammo in every weapon (respawn). The weapon in the hands stays there, ready.
func refill() -> void:
	if next_primary >= 0:
		class_primary = next_primary
		next_primary = -1
	primary = class_primary
	for w in weapons:
		w.refill()
	equip_left = 0.0
	grenades = GRENADES
	smokes = SMOKES
	cook = 0.0
	throw_left = 0.0


## As WeaponSim.step, plus "switched": true on the tick the weapon changes and "throw": the
## seconds the grenade cooked, on the tick one leaves the hand; "pin": true when one is pulled.
func step(input: NetInput, dt: float, speed: float, grounded: bool, sprinting: bool, run_speed: float, seed_base: int) -> Dictionary:
	var wanted := 1 if input.has(NetInput.SECONDARY) and weapons.size() > 1 else 0
	# A long gun with nothing left to fire stays put away: the pistol is in the hands (a combat
	# operation starts so; any empty gun does the same).
	if wanted == 0 and primary_empty() and weapons.size() > 1:
		wanted = 1
	var switched := false
	if wanted != slot:
		var old := current()
		old.reload_left = 0.0
		old.ads = 0.0
		old.burst = 0
		slot = wanted
		equip_left = current().data.equip_time
		switched = true
	var thrown := -1.0
	var pulled := false
	throw_left = maxf(throw_left - dt, 0.0)
	if cook > 0.0:
		cook += dt
		if not input.has(NetInput.GRENADE) or cook >= GrenadeSim.FUSE:
			thrown = minf(cook, GrenadeSim.FUSE)
			# Gone off in the hand with the button still down: it must be let go before the next.
			cook = -1.0 if input.has(NetInput.GRENADE) else 0.0
			if cook_smoke:
				smokes -= 1
			else:
				grenades -= 1
			throw_left = THROW_RECOVER
	elif cook < 0.0:
		if not input.has(NetInput.GRENADE):
			cook = 0.0
	elif input.has(NetInput.GRENADE) and (smokes if input.has(NetInput.SMOKE) else grenades) > 0 and throw_left <= 0.0 and not sprinting:
		# Pin out: a reload in progress is dropped, the aim comes down.
		cook = dt
		cook_smoke = input.has(NetInput.SMOKE)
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
	if thrown >= 0.0:
		out["throw"] = thrown
		out["throw_smoke"] = cook_smoke
	if pulled:
		out["pin"] = true
	return out


func to_array() -> Array:
	var a := [slot, equip_left, grenades, cook, throw_left, primary, smokes, cook_smoke]
	for i in _carried():
		a.append(weapons[i].to_array())
	return a


func from_array(a: Array) -> void:
	if a.size() != 8 + mini(weapons.size(), 2):
		return
	slot = clampi(int(a[0]), 0, mini(weapons.size(), 2) - 1)
	equip_left = a[1]
	grenades = a[2]
	cook = a[3]
	throw_left = a[4]
	primary = clampi(int(a[5]), 0, weapons.size() - 1)
	smokes = a[6]
	cook_smoke = a[7]
	var carried := _carried()
	for i in carried.size():
		weapons[carried[i]].from_array(a[8 + i])


## Picks up a primary off the ground: catalog entry `kind` with `ammo` in the magazine and
## `reserve` spare, into the hands (drawn: equip time). Returns what was dropped for it:
## [kind, ammo, reserve] (the old primary as it was).
## Empties the long gun and puts the pistol in the hands (a combat operation starts with the
## pistol only: long guns are found in the houses).
func strip_primary() -> void:
	weapons[primary].ammo = 0
	weapons[primary].reserve = 0
	if weapons.size() > 1:
		slot = 1
	equip_left = 0.0


## True when the long gun has nothing left to fire.
func primary_empty() -> bool:
	return weapons[primary].ammo == 0 and weapons[primary].reserve == 0


func take(kind: int, ammo: int, reserve: int) -> Array:
	var old := current() if slot == 0 else weapons[primary]
	var dropped := [primary, old.ammo, old.reserve]
	old.reload_left = 0.0
	primary = clampi(kind, 0, weapons.size() - 1)
	var w := weapons[primary]
	w.refill()
	w.ammo = clampi(ammo, 0, w.data.magazine)
	w.reserve = maxi(reserve, 0)
	slot = 0
	equip_left = w.data.equip_time
	return dropped


## Catalog indices of the weapons carried: the primary, then the pistol.
func _carried() -> Array[int]:
	var out: Array[int] = [primary]
	if weapons.size() > 1:
		out.append(1)
	return out
