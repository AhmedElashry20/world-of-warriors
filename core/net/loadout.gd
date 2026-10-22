class_name Loadout
extends RefCounted
## The weapons a player carries (slot 0 the rifle, slot 1 the pistol) and which one is in the
## hands. Stepped with the same input frames as WeaponSim, on the server and in client
## prediction. Switching takes the new weapon's equip_time, during which it cannot fire, aim or
## reload; a reload in progress is abandoned (the magazine stays as it was).
##
## Grenades: holding the grenade button pulls the pin and cooks it (the fuse runs in the hand;
## held for the whole fuse, it goes off there); letting go throws it. While cooking and for
## THROW_RECOVER after the throw the weapon cannot fire or aim.

const GRENADES := 2
const THROW_RECOVER := 0.45

var weapons: Array[WeaponSim] = []
var slot := 0
## Seconds until the weapon in the hands is ready.
var equip_left := 0.0
var grenades := GRENADES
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
	return weapons[slot]


func is_equipping() -> bool:
	return equip_left > 0.0


## The weapon cannot be used: being drawn, or a grenade in the hand or just thrown.
func is_busy() -> bool:
	return equip_left > 0.0 or cook > 0.0 or throw_left > 0.0


## Full ammo in every weapon (respawn). The weapon in the hands stays there, ready.
func refill() -> void:
	for w in weapons:
		w.refill()
	equip_left = 0.0
	grenades = GRENADES
	cook = 0.0
	throw_left = 0.0


## As WeaponSim.step, plus "switched": true on the tick the weapon changes and "throw": the
## seconds the grenade cooked, on the tick one leaves the hand; "pin": true when one is pulled.
func step(input: NetInput, dt: float, speed: float, grounded: bool, sprinting: bool, run_speed: float, seed_base: int) -> Dictionary:
	var wanted := 1 if input.has(NetInput.SECONDARY) and weapons.size() > 1 else 0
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
			grenades -= 1
			throw_left = THROW_RECOVER
	elif cook < 0.0:
		if not input.has(NetInput.GRENADE):
			cook = 0.0
	elif input.has(NetInput.GRENADE) and grenades > 0 and throw_left <= 0.0 and not sprinting:
		# Pin out: a reload in progress is dropped, the aim comes down.
		cook = dt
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
	if pulled:
		out["pin"] = true
	return out


func to_array() -> Array:
	var a := [slot, equip_left, grenades, cook, throw_left]
	for w in weapons:
		a.append(w.to_array())
	return a


func from_array(a: Array) -> void:
	if a.size() != 5 + weapons.size():
		return
	slot = clampi(int(a[0]), 0, weapons.size() - 1)
	equip_left = a[1]
	grenades = a[2]
	cook = a[3]
	throw_left = a[4]
	for i in weapons.size():
		weapons[i].from_array(a[5 + i])
