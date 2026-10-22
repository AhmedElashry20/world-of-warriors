class_name Loadout
extends RefCounted
## The weapons a player carries (slot 0 the rifle, slot 1 the pistol) and which one is in the
## hands. Stepped with the same input frames as WeaponSim, on the server and in client
## prediction. Switching takes the new weapon's equip_time, during which it cannot fire, aim or
## reload; a reload in progress is abandoned (the magazine stays as it was).

var weapons: Array[WeaponSim] = []
var slot := 0
## Seconds until the weapon in the hands is ready.
var equip_left := 0.0


func _init(datas: Array = []) -> void:
	for d: WeaponData in datas:
		weapons.append(WeaponSim.new(d))
	if weapons.is_empty():
		weapons.append(WeaponSim.new())


func current() -> WeaponSim:
	return weapons[slot]


func is_equipping() -> bool:
	return equip_left > 0.0


## Full ammo in every weapon (respawn). The weapon in the hands stays there, ready.
func refill() -> void:
	for w in weapons:
		w.refill()
	equip_left = 0.0


## As WeaponSim.step, plus "switched": true on the tick the weapon changes.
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
	var out: Dictionary
	if equip_left > 0.0:
		equip_left = maxf(equip_left - dt, 0.0)
		# Still drawing: the weapon only settles (spread, recoil); trigger, aim and reload wait.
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
	return out


func to_array() -> Array:
	var a := [slot, equip_left]
	for w in weapons:
		a.append(w.to_array())
	return a


func from_array(a: Array) -> void:
	if a.size() != 2 + weapons.size():
		return
	slot = clampi(int(a[0]), 0, weapons.size() - 1)
	equip_left = a[1]
	for i in weapons.size():
		weapons[i].from_array(a[2 + i])
