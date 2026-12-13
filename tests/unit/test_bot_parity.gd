extends TestCase
## Bots as strong as the player they fight (the owner, Dec 13): a bot's hit on a player is worth
## at most the player's own best gun; a bot's vest or helmet keeps off no more than the player's.
## And a quick tap of the fire button, out of a run, shoots at once.

const RANGE := preload("res://scenes/range/range.gd")
const DT := 1.0 / 60.0


func _guns(paths: Array) -> Loadout:
	var datas: Array = []
	for p: String in paths:
		datas.append(load("res://data/weapons/%s.tres" % p))
	return Loadout.new(datas)


func test_same_gun_same_damage() -> void:
	check_near(RANGE.parity_factor(_guns(["rifle", "pistol"]), _guns(["rifle", "pistol"])), 1.0, "a bot with the player's own guns hurts as much")


func test_weaker_player_weaker_bot() -> void:
	var bot := _guns(["rifle", "pistol"])
	var human := _guns(["pistol", "pistol"])
	var f: float = RANGE.parity_factor(bot, human)
	check(f < 1.0, "a player with only a pistol takes less from a bot's rifle (%.2f)" % f)
	check(f >= RANGE.PARITY_FLOOR, "but still gets hurt")


func test_stronger_player_no_bonus_to_bot() -> void:
	check_near(RANGE.parity_factor(_guns(["pistol", "pistol"]), _guns(["rifle", "pistol"])), 1.0, "a bot never hits harder than its gun")


func test_empty_guns_are_no_power() -> void:
	var human := _guns(["rifle", "pistol"])
	for w: WeaponSim in human.weapons:
		w.ammo = 0
		w.reserve = 0
	check_near(RANGE.parity_factor(_guns(["rifle", "pistol"]), human), RANGE.PARITY_FLOOR, "a player with no rounds left: the floor")


func test_gear_cap() -> void:
	check_eq(RANGE.gear_cap(0.0, 3), -1, "a worn-out vest is none")
	check_eq(RANGE.gear_cap(50.0, 1), 0, "level 1")
	check_eq(RANGE.gear_cap(50.0, 3), 2, "level 3")


func test_fire_out_of_a_run_is_quick() -> void:
	var l := _guns(["rifle", "pistol"])
	var run := NetInput.new()
	run.buttons = NetInput.SPRINT
	for i in 30:
		l.step(run, DT, 4.6, true, true, 4.6, 7)
	var fire := NetInput.new()
	fire.buttons = NetInput.FIRE
	var first := -1
	for i in 30:
		var out := l.step(fire, DT, 0.0, true, false, 4.6, 7)
		if (out["shots"] as Array).size() > 0:
			first = i
			break
	check(first >= 0 and first <= 3, "the first shot comes within 3 ticks of the trigger out of a run (tick %d)" % first)
